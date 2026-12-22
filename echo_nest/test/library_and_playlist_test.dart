import 'dart:io';

import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:echo_nest/features/backup/data/backup_service.dart';
import 'package:echo_nest/features/import/data/import_service.dart';
import 'package:echo_nest/features/library/data/library_repository.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';
import 'package:echo_nest/features/playlists/data/playlist_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempRoot;
  late AppDatabase db;
  late PrivateStorageService storage;
  late LibraryRepository library;
  late PlaylistRepository playlists;
  late ImportService importer;
  late BackupService backup;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('echo_nest_db_test_');
    db = AppDatabase.inMemory();
    storage = PrivateStorageService(rootOverride: tempRoot);
    library = LibraryRepository(db, storage);
    playlists = PlaylistRepository(db, library);
    importer = ImportService(db, storage);
    backup = BackupService(db, storage);
  });

  tearDown(() async {
    await db.close();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  Future<File> createDummyMp3(String name, {int extraByte = 0}) async {
    final file = File(p.join(tempRoot.path, name));
    await file.writeAsBytes([
      0x49, 0x44, 0x33, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, extraByte,
    ]);
    return file;
  }

  test('imports audio, detects duplicates, edits metadata, and filters', () async {
    final track1 = await createDummyMp3('bristi.mp3', extraByte: 1);
    final badFile = File(p.join(tempRoot.path, 'corrupt.mp3'));
    await badFile.writeAsString('plain text masquerading as mp3');

    final events = await importer.importFiles([track1.path, badFile.path]).toList();
    final done = events.last;
    expect(done.importedCount, 1);
    expect(done.errors.length, 1);

    // Duplicate import defaults to skip
    final dupEvents = await importer.importFiles([track1.path]).toList();
    expect(dupEvents.last.skippedCount, 1);

    var allSongs = await library.getSongs();
    expect(allSongs.length, 1);
    final songId = allSongs.first.id;

    // Update metadata with Bangla language & Rock genre
    await library.updateMetadata(
      songId,
      const SongMetadataUpdate(
        title: 'Bristir Gaan',
        artistName: 'Echo Band',
        language: 'Bangla',
        genres: ['Rock'],
        moods: ['Relaxing'],
      ),
    );
    await library.setFavorite(songId, true);

    final filtered = await library.getSongs(
      const LibraryFilter(
        query: 'bristir',
        genre: 'Rock',
        language: 'Bangla',
        favoritesOnly: true,
      ),
    );
    expect(filtered.length, 1);
    expect(filtered.first.displayArtist, 'Echo Band');
  });

  test('playlist ordering persists and deleting playlist keeps audio', () async {
    final f1 = await createDummyMp3('one.mp3', extraByte: 10);
    final f2 = await createDummyMp3('two.mp3', extraByte: 20);
    await importer.importFiles([f1.path, f2.path]).drain<void>();

    final songs = await library.getSongs(const LibraryFilter(sort: LibrarySort.titleAsc));
    expect(songs.length, 2);

    final plId = await playlists.createPlaylist(name: 'Road Trip');
    await playlists.addTracks(plId, [songs[0].id, songs[1].id]);

    var entries = await playlists.getPlaylistEntries(plId);
    expect(entries.map((e) => e.song.title).toList(), ['one', 'two']);

    await playlists.reorderTracks(plId, 0, 2);
    entries = await playlists.getPlaylistEntries(plId);
    expect(entries.map((e) => e.song.title).toList(), ['two', 'one']);

    await playlists.deletePlaylist(plId);
    final remainingSongs = await library.getSongs();
    expect(remainingSongs.length, 2);
  });

  test('backup export and clean-install restore round-trip', () async {
    final f1 = await createDummyMp3('backup_song.mp3', extraByte: 42);
    await importer.importFiles([f1.path]).drain<void>();
    final songs = await library.getSongs();
    final plId = await playlists.createPlaylist(name: 'Saved Mix');
    await playlists.addTracks(plId, [songs.first.id]);

    final zipFile = await backup.exportBackup();
    expect(await zipFile.exists(), isTrue);

    // Restore into a fresh database & storage root
    final cleanRoot = await Directory.systemTemp.createTemp('echo_nest_restore_');
    final cleanDb = AppDatabase.inMemory();
    final cleanStorage = PrivateStorageService(rootOverride: cleanRoot);
    final cleanBackup = BackupService(cleanDb, cleanStorage);
    final cleanLibrary = LibraryRepository(cleanDb, cleanStorage);

    try {
      final preview = await cleanBackup.inspectBackup(zipFile);
      expect(preview.songCount, 1);
      expect(preview.playlistCount, 1);

      final restoredCount = await cleanBackup.restoreBackup(zipFile);
      expect(restoredCount, 1);

      final restoredSongs = await cleanLibrary.getSongs();
      expect(restoredSongs.length, 1);
      expect(await File(restoredSongs.first.song.filePath).exists(), isTrue);
    } finally {
      await cleanDb.close();
      await cleanRoot.delete(recursive: true);
    }
  });
}

