import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:echo_nest/features/backup/data/backup_service.dart';
import 'package:echo_nest/features/import/data/import_service.dart';
import 'package:echo_nest/features/import/data/url_download_service.dart';
import 'package:echo_nest/features/library/data/library_repository.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';
import 'package:echo_nest/features/playback/data/echo_audio_handler.dart';
import 'package:echo_nest/features/playback/domain/playback_models.dart';
import 'package:echo_nest/features/playlists/data/playlist_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final privateStorageProvider = Provider<PrivateStorageService>((ref) {
  return PrivateStorageService();
});

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  return LibraryRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(privateStorageProvider),
  );
});

final playlistRepositoryProvider = Provider<PlaylistRepository>((ref) {
  return PlaylistRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(libraryRepositoryProvider),
  );
});

final importServiceProvider = Provider<ImportService>((ref) {
  return ImportService(
    ref.watch(appDatabaseProvider),
    ref.watch(privateStorageProvider),
  );
});

final urlDownloadServiceProvider = Provider<UrlDownloadService>((ref) {
  return UrlDownloadService(
    ref.watch(privateStorageProvider),
    ref.watch(importServiceProvider),
  );
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    ref.watch(appDatabaseProvider),
    ref.watch(privateStorageProvider),
  );
});

/// Overridden in `main.dart` with the initialized [AudioService.init] handler.
final audioHandlerProvider = Provider<EchoAudioHandler>((ref) {
  return EchoAudioHandler(
    db: ref.watch(appDatabaseProvider),
    library: ref.watch(libraryRepositoryProvider),
  );
});

final playbackStateStreamProvider = StreamProvider<EchoPlaybackState>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  yield handler.currentState;
  yield* handler.stateStream;
});

final allSongsStreamProvider = StreamProvider<List<SongView>>((ref) {
  return ref.watch(libraryRepositoryProvider).watchAllSongs();
});

final playlistsStreamProvider = StreamProvider<List<PlaylistWithCount>>((ref) {
  return ref.watch(playlistRepositoryProvider).watchPlaylists();
});

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.dark;

  void setThemeMode(ThemeMode mode) => state = mode;
}

final recordHistoryProvider = NotifierProvider<RecordHistoryNotifier, bool>(RecordHistoryNotifier.new);

class RecordHistoryNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void toggle(bool value) {
    state = value;
    ref.read(audioHandlerProvider).setRecordHistory(value);
  }
}

