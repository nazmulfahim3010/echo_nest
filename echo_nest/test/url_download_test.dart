import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:echo_nest/features/import/data/import_service.dart';
import 'package:echo_nest/features/import/data/url_download_service.dart';
import 'package:echo_nest/features/library/data/library_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempRoot;
  late AppDatabase db;
  late PrivateStorageService storage;
  late LibraryRepository library;
  late ImportService importer;
  late UrlDownloadService downloader;
  late HttpServer server;
  late String baseUrl;

  final validMp3Bytes = Uint8List.fromList([
    0x49, 0x44, 0x33, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x42,
  ]);
  final fakeImageBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('echo_nest_dl_test_');
    db = AppDatabase.inMemory();
    storage = PrivateStorageService(rootOverride: tempRoot);
    library = LibraryRepository(db, storage);
    importer = ImportService(db, storage);
    downloader = UrlDownloadService(storage, importer);

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';

    server.listen((HttpRequest req) async {
      final path = req.uri.path;
      if (path == '/healthz') {
        req.response
          ..statusCode = HttpStatus.ok
          ..write('ok');
        await req.response.close();
      } else if (path == '/info' && req.method == 'POST') {
        await utf8.decodeStream(req);
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'title': 'Server Title',
            'artist': 'Server Artist',
            'album': 'Server Album',
            'duration': 215,
            'thumbnail_url': '$baseUrl/thumb.png',
          }));
        await req.response.close();
      } else if (path == '/thumb.png') {
        req.response
          ..statusCode = HttpStatus.ok
          ..add(fakeImageBytes);
        await req.response.close();
      } else if (path == '/stream' || path == '/direct/track.mp3') {
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType('audio', 'mpeg')
          ..add(validMp3Bytes);
        await req.response.close();
      } else {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      }
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await db.close();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('checks health, fetches info, downloads via companion, and saves custom metadata', () async {
    expect(await downloader.checkCompanionHealth(baseUrl), isTrue);

    final info = await downloader.fetchMediaInfo(
      mediaUrl: 'https://example.com/watch?v=test1234567',
      companionServerUrl: baseUrl,
    );
    expect(info.title, 'Server Title');
    expect(info.artist, 'Server Artist');
    expect(info.album, 'Server Album');
    expect(info.durationSeconds, 215);

    final thumb = await downloader.fetchImageBytes(info.thumbnailUrl!);
    expect(thumb, equals(fakeImageBytes));

    final songId = await downloader.downloadAndImport(
      mediaUrl: 'https://example.com/watch?v=test1234567',
      companionServerUrl: baseUrl,
      format: 'mp3',
      quality: '320',
      metadataOverride: ImportMetadataOverride(
        title: 'Custom Title',
        artistName: 'Custom Artist',
        albumTitle: 'Custom Album',
        language: 'Bangla',
        genres: const ['Acoustic'],
        moods: const ['Relaxing'],
        customTags: const ['Live'],
        artworkBytes: thumb,
        durationMs: 215000,
      ),
    );

    expect(songId, isNotNull);

    final songs = await library.watchAllSongs().first;
    expect(songs.length, 1);
    final saved = songs.first;
    expect(saved.title, 'Custom Title');
    expect(saved.artistName, 'Custom Artist');
    expect(saved.albumTitle, 'Custom Album');
    expect(saved.song.language, 'Bangla');
    expect(saved.song.durationMs, 215000);
    expect(saved.genres, ['Acoustic']);
    expect(saved.moods, ['Relaxing']);
    expect(saved.customTags, ['Live']);
    expect(saved.artworkPath, isNotNull);
    expect(await File(saved.song.filePath).exists(), isTrue);

    // Temp import directory should be cleaned up
    final tempFiles = await (await storage.tempImportsDir).list().toList();
    expect(tempFiles, isEmpty);
  });

  test('downloads direct audio URL without companion server', () async {
    final directUrl = '$baseUrl/direct/track.mp3';
    final info = await downloader.fetchMediaInfo(mediaUrl: directUrl);
    expect(info.isDirectAudio, isTrue);
    expect(info.title, 'track');

    final songId = await downloader.downloadAndImport(
      mediaUrl: directUrl,
      metadataOverride: const ImportMetadataOverride(
        title: 'Direct Song',
        artistName: 'Indie Artist',
      ),
    );

    expect(songId, isNotNull);
    final songs = await library.watchAllSongs().first;
    expect(songs.single.title, 'Direct Song');
    expect(songs.single.artistName, 'Indie Artist');
  });
}
