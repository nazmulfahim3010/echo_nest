import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class StorageUsageReport {
  const StorageUsageReport({
    required this.audioBytes,
    required this.artworkBytes,
    required this.backupBytes,
    required this.tempBytes,
    required this.audioFileCount,
    required this.artworkFileCount,
  });

  final int audioBytes;
  final int artworkBytes;
  final int backupBytes;
  final int tempBytes;
  final int audioFileCount;
  final int artworkFileCount;

  int get totalBytes => audioBytes + artworkBytes + backupBytes + tempBytes;
}

/// Manages Echo Nest's app-private directories:
/// - audio/
/// - artwork/
/// - cache/temporary_imports/
/// - backups/
class PrivateStorageService {
  PrivateStorageService({Directory? rootOverride}) : _rootOverride = rootOverride;

  final Directory? _rootOverride;
  Directory? _cachedRoot;

  static const Set<String> supportedAudioExtensions = {
    '.mp3',
    '.m4a',
    '.aac',
    '.wav',
    '.flac',
    '.ogg',
    '.opus',
  };

  Future<Directory> get rootDir async {
    if (_cachedRoot != null) return _cachedRoot!;
    final base = _rootOverride ?? await getApplicationSupportDirectory();
    final echoRoot = Directory(p.join(base.path, 'echo_nest_private'));
    if (!await echoRoot.exists()) {
      await echoRoot.create(recursive: true);
    }
    _cachedRoot = echoRoot;
    return echoRoot;
  }

  Future<Directory> _ensureSubdir(String relativePath) async {
    final root = await rootDir;
    final dir = Directory(p.join(root.path, relativePath));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> get audioDir => _ensureSubdir('audio');
  Future<Directory> get artworkDir => _ensureSubdir('artwork');
  Future<Directory> get tempImportsDir => _ensureSubdir(p.join('cache', 'temporary_imports'));
  Future<Directory> get backupsDir => _ensureSubdir('backups');

  /// Validates that [extension] is a supported audio format.
  bool isSupportedExtension(String filePath) {
    final ext = p.extension(filePath).toLowerCase();
    return supportedAudioExtensions.contains(ext);
  }

  /// Validates basic audio file magic headers so renamed non-audio files are rejected.
  Future<bool> hasValidAudioHeader(File file) async {
    if (!await file.exists()) return false;
    final length = await file.length();
    if (length < 12) return false;

    final raf = await file.open();
    try {
      final header = await raf.read(16);
      if (header.length < 4) return false;

      // ID3 tag (MP3)
      if (header[0] == 0x49 && header[1] == 0x44 && header[2] == 0x33) return true;
      // MPEG sync frame (MP3/AAC ADTS)
      if (header[0] == 0xFF && (header[1] & 0xE0) == 0xE0) return true;
      // fLaC
      if (header[0] == 0x66 && header[1] == 0x4C && header[2] == 0x61 && header[3] == 0x43) return true;
      // RIFF / WAVE
      if (header[0] == 0x52 && header[1] == 0x49 && header[2] == 0x46 && header[3] == 0x46) return true;
      // OggS (OGG/Opus)
      if (header[0] == 0x4F && header[1] == 0x67 && header[2] == 0x67 && header[3] == 0x53) return true;
      // MP4 / M4A (ftyp at offset 4)
      if (header.length >= 8 &&
          header[4] == 0x66 &&
          header[5] == 0x74 &&
          header[6] == 0x79 &&
          header[7] == 0x70) {
        return true;
      }
      return false;
    } finally {
      await raf.close();
    }
  }

  /// Computes a streaming SHA-256 hash of [file].
  Future<String> computeFileHash(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Computes SHA-256 hash for in-memory bytes (e.g., embedded artwork).
  String computeBytesHash(Uint8List bytes) {
    return sha256.convert(bytes).toString();
  }

  /// Atomically copies [sourceFile] into app-private `audio/` storage using a temp file first.
  /// Returns the final stored [File].
  Future<File> copyAudioToPrivateStorage({
    required File sourceFile,
    required String targetFileName,
  }) async {
    final tempDir = await tempImportsDir;
    final destDir = await audioDir;
    final sanitizedName = p.basename(targetFileName);
    final tempFile = File(p.join(tempDir.path, 'tmp_${DateTime.now().microsecondsSinceEpoch}_$sanitizedName'));
    final destFile = File(p.join(destDir.path, sanitizedName));

    await sourceFile.copy(tempFile.path);
    if (await destFile.exists()) {
      await destFile.delete();
    }
    return tempFile.rename(destFile.path);
  }

  /// Saves artwork bytes into app-private `artwork/` keyed by content hash.
  Future<File> saveArtworkBytes(Uint8List bytes, String contentHash, {String extension = '.jpg'}) async {
    final dir = await artworkDir;
    final ext = extension.startsWith('.') ? extension : '.$extension';
    final file = File(p.join(dir.path, '$contentHash$ext'));
    if (!await file.exists()) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return file;
  }

  /// Deletes a file safely if it lives inside our private storage root.
  Future<void> deletePrivateFile(String filePath) async {
    final root = await rootDir;
    final canonicalRoot = p.normalize(root.path);
    final canonicalTarget = p.normalize(filePath);
    if (!p.isWithin(canonicalRoot, canonicalTarget)) {
      throw ArgumentError('Refusing to delete file outside private storage: $filePath');
    }
    final file = File(canonicalTarget);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Cleans up leftover temporary import files (e.g., after an interrupted import).
  Future<int> cleanupTempImports() async {
    final dir = await tempImportsDir;
    var removed = 0;
    if (await dir.exists()) {
      await for (final entity in dir.list()) {
        if (entity is File) {
          await entity.delete();
          removed++;
        }
      }
    }
    return removed;
  }

  /// Reports storage usage across Echo Nest's private directories.
  Future<StorageUsageReport> getStorageUsage() async {
    final audio = await _measureDir(await audioDir);
    final artwork = await _measureDir(await artworkDir);
    final backups = await _measureDir(await backupsDir);
    final temp = await _measureDir(await tempImportsDir);

    return StorageUsageReport(
      audioBytes: audio.$1,
      artworkBytes: artwork.$1,
      backupBytes: backups.$1,
      tempBytes: temp.$1,
      audioFileCount: audio.$2,
      artworkFileCount: artwork.$2,
    );
  }

  Future<(int, int)> _measureDir(Directory dir) async {
    if (!await dir.exists()) return (0, 0);
    var totalBytes = 0;
    var count = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        totalBytes += await entity.length();
        count++;
      }
    }
    return (totalBytes, count);
  }

  Future<String?> loadCompanionServerUrl() async {
    final file = File(p.join((await rootDir).path, 'companion_server_url.txt'));
    if (!await file.exists()) return null;
    final value = (await file.readAsString()).trim();
    return value.isEmpty ? null : value;
  }

  Future<void> saveCompanionServerUrl(String url) async {
    final file = File(p.join((await rootDir).path, 'companion_server_url.txt'));
    await file.writeAsString(url.trim());
  }
}

