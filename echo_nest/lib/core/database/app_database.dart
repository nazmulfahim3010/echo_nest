import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

enum SongStatus { ok, missing, corrupt }

enum TagType { genre, mood, custom }

@TableIndex(name: 'idx_songs_title', columns: {#title})
@TableIndex(name: 'idx_songs_content_hash', columns: {#contentHash})
@TableIndex(name: 'idx_songs_album_id', columns: {#albumId})
@TableIndex(name: 'idx_songs_last_played_at', columns: {#lastPlayedAt})
class Songs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get albumId => integer().nullable().references(Albums, #id, onDelete: KeyAction.setNull)();
  IntColumn get artworkId => integer().nullable().references(Artworks, #id, onDelete: KeyAction.setNull)();
  TextColumn get title => text()();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  TextColumn get filePath => text()();
  TextColumn get fileFormat => text()();
  IntColumn get fileSize => integer().withDefault(const Constant(0))();
  TextColumn get contentHash => text()();
  IntColumn get trackNo => integer().nullable()();
  IntColumn get discNo => integer().nullable()();
  TextColumn get language => text().nullable()();
  TextColumn get tempo => text().nullable()();
  TextColumn get vocalType => text().nullable()();
  IntColumn get bitrate => integer().nullable()();
  IntColumn get sampleRate => integer().nullable()();
  TextColumn get sourceUrl => text().nullable()();
  TextColumn get metadataSource => text().withDefault(const Constant('embedded'))();
  TextColumn get status => textEnum<SongStatus>().withDefault(Constant(SongStatus.ok.name))();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  IntColumn get playCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastPlayedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

class Artists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get sortName => text().nullable()();
  IntColumn get artworkId => integer().nullable().references(Artworks, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_song_artists_song', columns: {#songId})
@TableIndex(name: 'idx_song_artists_artist', columns: {#artistId})
class SongArtists extends Table {
  IntColumn get songId => integer().references(Songs, #id, onDelete: KeyAction.cascade)();
  IntColumn get artistId => integer().references(Artists, #id, onDelete: KeyAction.cascade)();
  TextColumn get role => text().withDefault(const Constant('primary'))();
  IntColumn get position => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {songId, artistId, role};
}

class Albums extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  IntColumn get albumArtistId => integer().nullable().references(Artists, #id, onDelete: KeyAction.setNull)();
  IntColumn get releaseYear => integer().nullable()();
  IntColumn get artworkId => integer().nullable().references(Artworks, #id, onDelete: KeyAction.setNull)();
}

@TableIndex(name: 'idx_artworks_hash', columns: {#contentHash})
class Artworks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get localPath => text()();
  TextColumn get source => text().withDefault(const Constant('embedded'))();
  TextColumn get contentHash => text()();
}

class Tags extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => textEnum<TagType>()();
  TextColumn get name => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {type, name},
      ];
}

@TableIndex(name: 'idx_song_tags_song', columns: {#songId})
@TableIndex(name: 'idx_song_tags_tag', columns: {#tagId})
class SongTags extends Table {
  IntColumn get songId => integer().references(Songs, #id, onDelete: KeyAction.cascade)();
  IntColumn get tagId => integer().references(Tags, #id, onDelete: KeyAction.cascade)();
  TextColumn get source => text().withDefault(const Constant('user'))();
  RealColumn get confidence => real().withDefault(const Constant(1.0))();

  @override
  Set<Column> get primaryKey => {songId, tagId};
}

class Playlists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  IntColumn get artworkId => integer().nullable().references(Artworks, #id, onDelete: KeyAction.setNull)();
  BoolColumn get isSmart => boolean().withDefault(const Constant(false))();
  TextColumn get rulesJson => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_playlist_songs_playlist', columns: {#playlistId, #position})
@TableIndex(name: 'idx_playlist_songs_song', columns: {#songId})
class PlaylistSongs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get playlistId => integer().references(Playlists, #id, onDelete: KeyAction.cascade)();
  IntColumn get songId => integer().references(Songs, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_queue_items_position', columns: {#position})
class QueueItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get songId => integer().references(Songs, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  IntColumn get originalPosition => integer()();
}

class PlaybackStates extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get currentQueueItemId => integer().nullable().references(QueueItems, #id, onDelete: KeyAction.setNull)();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  TextColumn get repeatMode => text().withDefault(const Constant('off'))();
  BoolColumn get shuffleEnabled => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_history_song', columns: {#songId})
@TableIndex(name: 'idx_history_started', columns: {#startedAt})
class ListeningHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get songId => integer().references(Songs, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get startedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get completedAt => dateTime().nullable()();
  IntColumn get listenedDurationMs => integer().withDefault(const Constant(0))();
}

@DriftDatabase(tables: [
  Songs,
  Artists,
  SongArtists,
  Albums,
  Artworks,
  Tags,
  SongTags,
  Playlists,
  PlaylistSongs,
  QueueItems,
  PlaybackStates,
  ListeningHistory,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.e);

  factory AppDatabase.inMemory() {
    return AppDatabase.forTesting(NativeDatabase.memory());
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationSupportDirectory();
    final dbFile = File(p.join(dir.path, 'echo_nest.sqlite'));
    return NativeDatabase.createInBackground(dbFile);
  });
}

