import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:path/path.dart' as p;

class BackupPreview {
  const BackupPreview({
    required this.formatVersion,
    required this.createdAt,
    required this.songCount,
    required this.playlistCount,
  });

  final int formatVersion;
  final DateTime createdAt;
  final int songCount;
  final int playlistCount;
}

/// Local ZIP backup & restore (MVP, unencrypted; explicit notice shown in UI).
class BackupService {
  BackupService(this._db, this._storage);

  final AppDatabase _db;
  final PrivateStorageService _storage;

  static const int currentFormatVersion = 1;

  /// Exports library metadata (JSON), audio files, and artwork into a ZIP archive.
  Future<File> exportBackup({String? customOutputPath}) async {
    final backupsDir = await _storage.backupsDir;
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final outPath = customOutputPath ?? p.join(backupsDir.path, 'echo_nest_backup_$stamp.zip');

    final songs = await _db.select(_db.songs).get();
    final artists = await _db.select(_db.artists).get();
    final songArtists = await _db.select(_db.songArtists).get();
    final albums = await _db.select(_db.albums).get();
    final artworks = await _db.select(_db.artworks).get();
    final tags = await _db.select(_db.tags).get();
    final songTags = await _db.select(_db.songTags).get();
    final playlists = await _db.select(_db.playlists).get();
    final playlistSongs = await _db.select(_db.playlistSongs).get();

    final archive = Archive();
    final checksums = <String, String>{};

    // Add audio files
    for (final song in songs) {
      final f = File(song.filePath);
      if (await f.exists()) {
        final bytes = await f.readAsBytes();
        final entryName = 'audio/${p.basename(song.filePath)}';
        checksums[entryName] = sha256.convert(bytes).toString();
        archive.addFile(ArchiveFile(entryName, bytes.length, bytes));
      }
    }

    // Add artwork files
    for (final art in artworks) {
      final f = File(art.localPath);
      if (await f.exists()) {
        final bytes = await f.readAsBytes();
        final entryName = 'artwork/${p.basename(art.localPath)}';
        checksums[entryName] = sha256.convert(bytes).toString();
        archive.addFile(ArchiveFile(entryName, bytes.length, bytes));
      }
    }

    final libraryPayload = {
      'songs': songs
          .map((s) => {
                'id': s.id,
                'title': s.title,
                'durationMs': s.durationMs,
                'fileName': p.basename(s.filePath),
                'fileFormat': s.fileFormat,
                'fileSize': s.fileSize,
                'contentHash': s.contentHash,
                'language': s.language,
                'tempo': s.tempo,
                'isFavorite': s.isFavorite,
                'playCount': s.playCount,
                'albumId': s.albumId,
                'artworkId': s.artworkId,
              })
          .toList(),
      'artists': artists.map((a) => {'id': a.id, 'name': a.name}).toList(),
      'songArtists': songArtists.map((sa) => {'songId': sa.songId, 'artistId': sa.artistId}).toList(),
      'albums': albums.map((a) => {'id': a.id, 'title': a.title, 'artworkId': a.artworkId}).toList(),
      'artworks': artworks
          .map((a) => {
                'id': a.id,
                'fileName': p.basename(a.localPath),
                'contentHash': a.contentHash,
              })
          .toList(),
      'tags': tags.map((t) => {'id': t.id, 'type': t.type.name, 'name': t.name}).toList(),
      'songTags': songTags.map((st) => {'songId': st.songId, 'tagId': st.tagId}).toList(),
      'playlists': playlists
          .map((pl) => {
                'id': pl.id,
                'name': pl.name,
                'description': pl.description,
              })
          .toList(),
      'playlistSongs': playlistSongs
          .map((ps) => {
                'playlistId': ps.playlistId,
                'songId': ps.songId,
                'position': ps.position,
              })
          .toList(),
    };

    final libraryBytes = utf8.encode(jsonEncode(libraryPayload));
    checksums['library.json'] = sha256.convert(libraryBytes).toString();
    archive.addFile(ArchiveFile('library.json', libraryBytes.length, libraryBytes));

    final manifest = {
      'formatVersion': currentFormatVersion,
      'createdAt': DateTime.now().toIso8601String(),
      'songCount': songs.length,
      'playlistCount': playlists.length,
      'checksums': checksums,
    };
    final manifestBytes = utf8.encode(jsonEncode(manifest));
    archive.addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));

    final encoded = ZipEncoder().encode(archive);
    final outFile = File(outPath);
    await outFile.writeAsBytes(encoded, flush: true);
    return outFile;
  }

  /// Validates archive structure, version, path safety, and checksums without modifying the DB.
  Future<BackupPreview> inspectBackup(File zipFile) async {
    final bytes = await zipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    final manifestFile = archive.findFile('manifest.json');
    if (manifestFile == null) {
      throw const FormatException('Invalid backup: missing manifest.json');
    }

    final manifest = jsonDecode(utf8.decode(manifestFile.content as List<int>)) as Map<String, dynamic>;
    final version = manifest['formatVersion'] as int? ?? 0;
    if (version != currentFormatVersion) {
      throw FormatException('Unsupported backup version: $version');
    }

    final checksums = (manifest['checksums'] as Map<String, dynamic>?) ?? {};
    for (final entry in archive.files) {
      if (entry.isFile) {
        if (entry.name.contains('..') || p.isAbsolute(entry.name)) {
          throw FormatException('Unsafe path in backup archive: ${entry.name}');
        }
        if (entry.name != 'manifest.json') {
          final expected = checksums[entry.name] as String?;
          if (expected == null) {
            throw FormatException('Missing checksum for ${entry.name}');
          }
          final actual = sha256.convert(entry.content as List<int>).toString();
          if (actual != expected) {
            throw FormatException('Checksum mismatch for ${entry.name}');
          }
        }
      }
    }

    return BackupPreview(
      formatVersion: version,
      createdAt: DateTime.parse(manifest['createdAt'] as String),
      songCount: manifest['songCount'] as int? ?? 0,
      playlistCount: manifest['playlistCount'] as int? ?? 0,
    );
  }

  /// Restores songs, artwork, and playlists from a validated backup ZIP, merging by contentHash.
  Future<int> restoreBackup(File zipFile) async {
    await inspectBackup(zipFile);
    final bytes = await zipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    final libraryEntry = archive.findFile('library.json');
    if (libraryEntry == null) {
      throw const FormatException('Invalid backup: missing library.json');
    }

    final payload = jsonDecode(utf8.decode(libraryEntry.content as List<int>)) as Map<String, dynamic>;
    final songsJson = (payload['songs'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final artworksJson = (payload['artworks'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final artistsJson = (payload['artists'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final songArtistsJson = (payload['songArtists'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final playlistsJson = (payload['playlists'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final playlistSongsJson = (payload['playlistSongs'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();

    var restoredSongs = 0;
    final oldSongIdToNew = <int, int>{};
    final oldArtworkIdToNew = <int, int>{};
    final oldArtistIdToNew = <int, int>{};

    // Restore artwork files
    for (final art in artworksJson) {
      final oldId = art['id'] as int;
      final hash = art['contentHash'] as String;
      final fileName = p.basename(art['fileName'] as String);
      final existing = await (_db.select(_db.artworks)..where((a) => a.contentHash.equals(hash))).getSingleOrNull();
      if (existing != null) {
        oldArtworkIdToNew[oldId] = existing.id;
        continue;
      }
      final zipArt = archive.findFile('artwork/$fileName');
      if (zipArt != null) {
        final saved = await _storage.saveArtworkBytes(
          Uint8List.fromList(zipArt.content as List<int>),
          hash,
          extension: p.extension(fileName),
        );
        final newId = await _db.into(_db.artworks).insert(
              ArtworksCompanion.insert(localPath: saved.path, contentHash: hash),
            );
        oldArtworkIdToNew[oldId] = newId;
      }
    }

    // Restore artists
    for (final artist in artistsJson) {
      final oldId = artist['id'] as int;
      final name = artist['name'] as String;
      final existing = await (_db.select(_db.artists)..where((a) => a.name.equals(name))).getSingleOrNull();
      oldArtistIdToNew[oldId] = existing?.id ?? await _db.into(_db.artists).insert(ArtistsCompanion.insert(name: name));
    }

    // Restore songs (merging by contentHash)
    final audioDir = await _storage.audioDir;
    for (final s in songsJson) {
      final oldId = s['id'] as int;
      final hash = s['contentHash'] as String;
      final existing = await (_db.select(_db.songs)..where((row) => row.contentHash.equals(hash))).getSingleOrNull();
      if (existing != null) {
        oldSongIdToNew[oldId] = existing.id;
        continue;
      }

      final fileName = p.basename(s['fileName'] as String);
      final zipAudio = archive.findFile('audio/$fileName');
      if (zipAudio == null) continue;

      final destFile = File(p.join(audioDir.path, fileName));
      await destFile.writeAsBytes(zipAudio.content as List<int>, flush: true);

      final oldArtId = s['artworkId'] as int?;
      final newSongId = await _db.into(_db.songs).insert(
            SongsCompanion.insert(
              title: s['title'] as String,
              durationMs: Value(s['durationMs'] as int? ?? 0),
              filePath: destFile.path,
              fileFormat: s['fileFormat'] as String? ?? 'mp3',
              fileSize: Value(s['fileSize'] as int? ?? 0),
              contentHash: hash,
              language: Value(s['language'] as String?),
              tempo: Value(s['tempo'] as String?),
              isFavorite: Value(s['isFavorite'] as bool? ?? false),
              playCount: Value(s['playCount'] as int? ?? 0),
              artworkId: Value(oldArtId != null ? oldArtworkIdToNew[oldArtId] : null),
            ),
          );
      oldSongIdToNew[oldId] = newSongId;
      restoredSongs++;
    }

    for (final sa in songArtistsJson) {
      final newSongId = oldSongIdToNew[sa['songId'] as int];
      final newArtistId = oldArtistIdToNew[sa['artistId'] as int];
      if (newSongId != null && newArtistId != null) {
        await _db.into(_db.songArtists).insert(
              SongArtistsCompanion.insert(songId: newSongId, artistId: newArtistId),
              mode: InsertMode.insertOrIgnore,
            );
      }
    }

    // Restore playlists
    final oldPlaylistIdToNew = <int, int>{};
    for (final pl in playlistsJson) {
      final oldId = pl['id'] as int;
      final newId = await _db.into(_db.playlists).insert(
            PlaylistsCompanion.insert(
              name: pl['name'] as String,
              description: Value(pl['description'] as String?),
            ),
          );
      oldPlaylistIdToNew[oldId] = newId;
    }

    for (final ps in playlistSongsJson) {
      final newPlaylistId = oldPlaylistIdToNew[ps['playlistId'] as int];
      final newSongId = oldSongIdToNew[ps['songId'] as int];
      if (newPlaylistId != null && newSongId != null) {
        await _db.into(_db.playlistSongs).insert(
              PlaylistSongsCompanion.insert(
                playlistId: newPlaylistId,
                songId: newSongId,
                position: ps['position'] as int? ?? 0,
              ),
            );
      }
    }

    return restoredSongs;
  }
}

