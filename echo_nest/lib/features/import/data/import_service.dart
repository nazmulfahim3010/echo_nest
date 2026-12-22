import 'dart:async';
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:drift/drift.dart';
import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:path/path.dart' as p;

enum DuplicateResolution { skip, replace, keepCopy }

class ImportMetadataOverride {
  const ImportMetadataOverride({
    this.title,
    this.artistName,
    this.albumTitle,
    this.language,
    this.genres = const [],
    this.moods = const [],
    this.customTags = const [],
    this.artworkBytes,
    this.durationMs,
    this.metadataSource = 'user',
  });

  final String? title;
  final String? artistName;
  final String? albumTitle;
  final String? language;
  final List<String> genres;
  final List<String> moods;
  final List<String> customTags;
  final Uint8List? artworkBytes;
  final int? durationMs;
  final String metadataSource;
}

class ImportItemError {
  const ImportItemError({required this.fileName, required this.reason});
  final String fileName;
  final String reason;
}

class ImportProgress {
  const ImportProgress({
    required this.total,
    required this.processed,
    required this.importedCount,
    required this.skippedCount,
    required this.errors,
    this.currentFileName,
    this.isCancelled = false,
    this.isDone = false,
  });

  final int total;
  final int processed;
  final int importedCount;
  final int skippedCount;
  final List<ImportItemError> errors;
  final String? currentFileName;
  final bool isCancelled;
  final bool isDone;

  double get fraction => total == 0 ? 0 : processed / total;
}

typedef DuplicatePromptCallback = Future<DuplicateResolution> Function(
  String fileName,
  Song existingSong,
);

class ImportService {
  ImportService(this._db, this._storage);

  final AppDatabase _db;
  final PrivateStorageService _storage;

  bool _cancelRequested = false;

  void cancelImport() {
    _cancelRequested = true;
  }

  /// Imports a batch of local audio file paths into app-private storage and Drift DB.
  Stream<ImportProgress> importFiles(
    List<String> filePaths, {
    DuplicatePromptCallback? onDuplicate,
  }) async* {
    _cancelRequested = false;
    final total = filePaths.length;
    var processed = 0;
    var imported = 0;
    var skipped = 0;
    final errors = <ImportItemError>[];

    for (final path in filePaths) {
      if (_cancelRequested) {
        yield ImportProgress(
          total: total,
          processed: processed,
          importedCount: imported,
          skippedCount: skipped,
          errors: List.unmodifiable(errors),
          isCancelled: true,
          isDone: true,
        );
        return;
      }

      final fileName = p.basename(path);
      yield ImportProgress(
        total: total,
        processed: processed,
        importedCount: imported,
        skippedCount: skipped,
        errors: List.unmodifiable(errors),
        currentFileName: fileName,
      );

      try {
        final songId = await importSingleFile(File(path), onDuplicate: onDuplicate);
        if (songId != null) {
          imported++;
        } else {
          skipped++;
        }
      } catch (e) {
        errors.add(ImportItemError(fileName: fileName, reason: e.toString()));
      }

      processed++;
    }

    yield ImportProgress(
      total: total,
      processed: processed,
      importedCount: imported,
      skippedCount: skipped,
      errors: List.unmodifiable(errors),
      isDone: true,
    );
  }

  /// Recursively discovers supported audio files in [directoryPath] and imports them.
  Stream<ImportProgress> importFolder(
    String directoryPath, {
    DuplicatePromptCallback? onDuplicate,
  }) async* {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) {
      yield const ImportProgress(
        total: 0,
        processed: 0,
        importedCount: 0,
        skippedCount: 0,
        errors: [ImportItemError(fileName: 'Folder', reason: 'Selected folder does not exist.')],
        isDone: true,
      );
      return;
    }

    final files = <String>[];
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && _storage.isSupportedExtension(entity.path)) {
        files.add(entity.path);
      }
    }
    yield* importFiles(files, onDuplicate: onDuplicate);
  }

  /// Imports a single local audio file with optional [metadataOverride].
  /// Returns the inserted song ID, or `null` if skipped as a duplicate.
  Future<int?> importSingleFile(
    File sourceFile, {
    DuplicatePromptCallback? onDuplicate,
    ImportMetadataOverride? metadataOverride,
  }) async {
    final fileName = p.basename(sourceFile.path);
    if (!await sourceFile.exists()) {
      throw const FileSystemException('File not found');
    }
    if (!_storage.isSupportedExtension(sourceFile.path)) {
      throw FormatException('Unsupported audio extension: ${p.extension(fileName)}');
    }
    if (!await _storage.hasValidAudioHeader(sourceFile)) {
      throw const FormatException('Invalid or corrupted audio header');
    }

    final contentHash = await _storage.computeFileHash(sourceFile);
    final existing = await (_db.select(_db.songs)
          ..where((s) => s.contentHash.equals(contentHash) & s.status.equals(SongStatus.ok.name)))
        .get();

    DuplicateResolution resolution = DuplicateResolution.keepCopy;
    if (existing.isNotEmpty) {
      if (onDuplicate != null) {
        resolution = await onDuplicate(fileName, existing.first);
      } else {
        resolution = DuplicateResolution.skip;
      }
      if (resolution == DuplicateResolution.skip) {
        return null;
      }
    }

    // Extract embedded metadata before copying; missing tags never block import.
    String title = p.basenameWithoutExtension(fileName);
    String? artistName;
    String? albumTitle;
    String? language;
    int durationMs = 0;
    int? trackNo;
    int? discNo;
    int? bitrate;
    int? sampleRate;
    final genres = <String>[];
    final moods = <String>[];
    final customTags = <String>[];
    Uint8List? artworkBytes;

    try {
      final meta = readMetadata(sourceFile, getImage: true);
      if (meta.title != null && meta.title!.trim().isNotEmpty) {
        title = meta.title!.trim();
      }
      if (meta.artist != null && meta.artist!.trim().isNotEmpty) {
        artistName = meta.artist!.trim();
      }
      if (meta.album != null && meta.album!.trim().isNotEmpty) {
        albumTitle = meta.album!.trim();
      }
      if (meta.duration != null) {
        durationMs = meta.duration!.inMilliseconds;
      }
      trackNo = meta.trackNumber;
      discNo = meta.discNumber;
      bitrate = meta.bitrate;
      sampleRate = meta.sampleRate;
      if (meta.genres.isNotEmpty) {
        genres.addAll(meta.genres.map((g) => g.trim()).where((g) => g.isNotEmpty));
      }
      if (meta.pictures.isNotEmpty) {
        artworkBytes = meta.pictures.first.bytes;
      }
    } catch (_) {
      // Fallback gracefully to filename-derived title.
    }

    String metadataSource = 'embedded';
    if (metadataOverride != null) {
      metadataSource = metadataOverride.metadataSource;
      if (metadataOverride.title != null && metadataOverride.title!.trim().isNotEmpty) {
        title = metadataOverride.title!.trim();
      }
      if (metadataOverride.artistName != null) {
        final trimmed = metadataOverride.artistName!.trim();
        artistName = trimmed.isEmpty ? null : trimmed;
      }
      if (metadataOverride.albumTitle != null) {
        final trimmed = metadataOverride.albumTitle!.trim();
        albumTitle = trimmed.isEmpty ? null : trimmed;
      }
      if (metadataOverride.language != null) {
        final trimmed = metadataOverride.language!.trim();
        language = trimmed.isEmpty ? null : trimmed;
      }
      if (metadataOverride.durationMs != null && metadataOverride.durationMs! > 0) {
        durationMs = metadataOverride.durationMs!;
      }
      if (metadataOverride.genres.isNotEmpty) {
        genres
          ..clear()
          ..addAll(metadataOverride.genres.map((g) => g.trim()).where((g) => g.isNotEmpty));
      }
      if (metadataOverride.moods.isNotEmpty) {
        moods.addAll(metadataOverride.moods.map((m) => m.trim()).where((m) => m.isNotEmpty));
      }
      if (metadataOverride.customTags.isNotEmpty) {
        customTags.addAll(metadataOverride.customTags.map((t) => t.trim()).where((t) => t.isNotEmpty));
      }
      if (metadataOverride.artworkBytes != null && metadataOverride.artworkBytes!.isNotEmpty) {
        artworkBytes = metadataOverride.artworkBytes;
      }
    }

    final ext = p.extension(fileName).toLowerCase();
    final uniqueTargetName = '${contentHash.substring(0, 12)}_${DateTime.now().microsecondsSinceEpoch}$ext';
    final storedFile = await _storage.copyAudioToPrivateStorage(
      sourceFile: sourceFile,
      targetFileName: uniqueTargetName,
    );
    final fileSize = await storedFile.length();

    int? artworkId;
    if (artworkBytes != null && artworkBytes.isNotEmpty) {
      final artHash = _storage.computeBytesHash(artworkBytes);
      final existingArt = await (_db.select(_db.artworks)
            ..where((a) => a.contentHash.equals(artHash)))
          .getSingleOrNull();
      if (existingArt != null) {
        artworkId = existingArt.id;
      } else {
        final artFile = await _storage.saveArtworkBytes(artworkBytes, artHash);
        artworkId = await _db.into(_db.artworks).insert(
              ArtworksCompanion.insert(
                localPath: artFile.path,
                contentHash: artHash,
              ),
            );
      }
    }

    late final int insertedSongId;
    await _db.transaction(() async {
      if (resolution == DuplicateResolution.replace && existing.isNotEmpty) {
        for (final old in existing) {
          try {
            await _storage.deletePrivateFile(old.filePath);
          } catch (_) {}
          await (_db.delete(_db.songs)..where((s) => s.id.equals(old.id))).go();
        }
      }

      int? artistId;
      if (artistName != null) {
        final foundArtist = await (_db.select(_db.artists)..where((a) => a.name.equals(artistName!))).getSingleOrNull();
        artistId = foundArtist?.id ??
            await _db.into(_db.artists).insert(ArtistsCompanion.insert(name: artistName));
      }

      int? albumId;
      if (albumTitle != null) {
        final foundAlbum = await (_db.select(_db.albums)..where((a) => a.title.equals(albumTitle!))).getSingleOrNull();
        albumId = foundAlbum?.id ??
            await _db.into(_db.albums).insert(
                  AlbumsCompanion.insert(
                    title: albumTitle,
                    albumArtistId: Value(artistId),
                    artworkId: Value(artworkId),
                  ),
                );
      }

      final songId = await _db.into(_db.songs).insert(
            SongsCompanion.insert(
              title: title,
              albumId: Value(albumId),
              artworkId: Value(artworkId),
              durationMs: Value(durationMs),
              language: Value(language),
              filePath: storedFile.path,
              fileFormat: ext.replaceFirst('.', ''),
              fileSize: Value(fileSize),
              contentHash: contentHash,
              trackNo: Value(trackNo),
              discNo: Value(discNo),
              bitrate: Value(bitrate),
              sampleRate: Value(sampleRate),
              metadataSource: Value(metadataSource),
            ),
          );
      insertedSongId = songId;

      if (artistId != null) {
        await _db.into(_db.songArtists).insert(
              SongArtistsCompanion.insert(songId: songId, artistId: artistId),
              mode: InsertMode.insertOrIgnore,
            );
      }

      await _insertTags(songId, TagType.genre, genres, metadataSource);
      await _insertTags(songId, TagType.mood, moods, metadataSource);
      await _insertTags(songId, TagType.custom, customTags, metadataSource);
    });

    return insertedSongId;
  }

  Future<void> _insertTags(
    int songId,
    TagType type,
    List<String> names,
    String source,
  ) async {
    for (final name in names) {
      final existingTag = await (_db.select(_db.tags)
            ..where((t) => t.type.equals(type.name) & t.name.equals(name)))
          .getSingleOrNull();
      final tagId = existingTag?.id ??
          await _db.into(_db.tags).insert(TagsCompanion.insert(type: type, name: name));
      await _db.into(_db.songTags).insert(
            SongTagsCompanion.insert(
              songId: songId,
              tagId: tagId,
              source: Value(source),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }
}

