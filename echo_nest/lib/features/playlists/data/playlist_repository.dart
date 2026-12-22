import 'package:drift/drift.dart';
import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/features/library/data/library_repository.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';

class PlaylistWithCount {
  const PlaylistWithCount({
    required this.playlist,
    required this.trackCount,
  });

  final Playlist playlist;
  final int trackCount;
}

class PlaylistEntry {
  const PlaylistEntry({
    required this.playlistSongId,
    required this.position,
    required this.song,
  });

  final int playlistSongId;
  final int position;
  final SongView song;
}

class PlaylistRepository {
  PlaylistRepository(this._db, this._library);

  final AppDatabase _db;
  final LibraryRepository _library;

  Stream<List<PlaylistWithCount>> watchPlaylists() {
    return _db.select(_db.playlists).watch().asyncMap((playlists) async {
      final counts = await _db.select(_db.playlistSongs).get();
      final countMap = <int, int>{};
      for (final row in counts) {
        countMap[row.playlistId] = (countMap[row.playlistId] ?? 0) + 1;
      }
      return playlists
          .map((p) => PlaylistWithCount(playlist: p, trackCount: countMap[p.id] ?? 0))
          .toList();
    });
  }

  Future<int> createPlaylist({required String name, String? description}) {
    return _db.into(_db.playlists).insert(
          PlaylistsCompanion.insert(
            name: name.trim(),
            description: Value(description?.trim()),
          ),
        );
  }

  Future<void> renamePlaylist(int playlistId, String newName, {String? description}) async {
    await (_db.update(_db.playlists)..where((p) => p.id.equals(playlistId))).write(
      PlaylistsCompanion(
        name: Value(newName.trim()),
        description: description != null ? Value(description.trim()) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> deletePlaylist(int playlistId) async {
    // Deleting a playlist removes playlist rows only; audio tracks remain untouched.
    await (_db.delete(_db.playlists)..where((p) => p.id.equals(playlistId))).go();
  }

  Future<List<PlaylistEntry>> getPlaylistEntries(int playlistId) async {
    final rows = await (_db.select(_db.playlistSongs)
          ..where((ps) => ps.playlistId.equals(playlistId))
          ..orderBy([(ps) => OrderingTerm.asc(ps.position)]))
        .get();

    final entries = <PlaylistEntry>[];
    for (final row in rows) {
      final song = await _library.getSongById(row.songId);
      if (song != null) {
        entries.add(
          PlaylistEntry(
            playlistSongId: row.id,
            position: row.position,
            song: song,
          ),
        );
      }
    }
    return entries;
  }

  Future<void> addTracks(int playlistId, List<int> songIds) async {
    await _db.transaction(() async {
      final existing = await (_db.select(_db.playlistSongs)
            ..where((ps) => ps.playlistId.equals(playlistId))
            ..orderBy([(ps) => OrderingTerm.desc(ps.position)]))
          .get();
      var nextPos = existing.isEmpty ? 0 : existing.first.position + 1;
      for (final songId in songIds) {
        await _db.into(_db.playlistSongs).insert(
              PlaylistSongsCompanion.insert(
                playlistId: playlistId,
                songId: songId,
                position: nextPos++,
              ),
            );
      }
      await (_db.update(_db.playlists)..where((p) => p.id.equals(playlistId))).write(
        PlaylistsCompanion(updatedAt: Value(DateTime.now())),
      );
    });
  }

  Future<void> removeEntry(int playlistSongId) async {
    await (_db.delete(_db.playlistSongs)..where((ps) => ps.id.equals(playlistSongId))).go();
  }

  Future<void> reorderTracks(int playlistId, int oldIndex, int newIndex) async {
    await _db.transaction(() async {
      final rows = await (_db.select(_db.playlistSongs)
            ..where((ps) => ps.playlistId.equals(playlistId))
            ..orderBy([(ps) => OrderingTerm.asc(ps.position)]))
          .get();

      if (oldIndex < 0 || oldIndex >= rows.length) return;
      var targetIndex = newIndex;
      if (targetIndex > oldIndex) targetIndex -= 1;
      if (targetIndex < 0 || targetIndex >= rows.length) return;

      final mutable = List<PlaylistSong>.from(rows);
      final moved = mutable.removeAt(oldIndex);
      mutable.insert(targetIndex, moved);

      for (var i = 0; i < mutable.length; i++) {
        await (_db.update(_db.playlistSongs)..where((ps) => ps.id.equals(mutable[i].id))).write(
          PlaylistSongsCompanion(position: Value(i)),
        );
      }
      await (_db.update(_db.playlists)..where((p) => p.id.equals(playlistId))).write(
        PlaylistsCompanion(updatedAt: Value(DateTime.now())),
      );
    });
  }
}

