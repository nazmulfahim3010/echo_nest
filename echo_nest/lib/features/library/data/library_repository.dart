import 'package:drift/drift.dart';
import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';

class LibraryRepository {
  LibraryRepository(this._db, this._storage);

  final AppDatabase _db;
  final PrivateStorageService _storage;

  Stream<List<SongView>> watchAllSongs() {
    return _db.select(_db.songs).watch().asyncMap(_hydrateSongs);
  }

  Future<List<SongView>> getSongs([LibraryFilter filter = const LibraryFilter()]) async {
    final rows = await _db.select(_db.songs).get();
    final hydrated = await _hydrateSongs(rows);

    final query = filter.query.trim().toLowerCase();
    final filtered = hydrated.where((item) {
      if (filter.favoritesOnly && !item.isFavorite) return false;
      if (filter.genre != null && !item.genres.contains(filter.genre)) return false;
      if (filter.mood != null && !item.moods.contains(filter.mood)) return false;
      if (filter.customTag != null && !item.customTags.contains(filter.customTag)) return false;
      if (filter.language != null &&
          (item.song.language ?? '').toLowerCase() != filter.language!.toLowerCase()) {
        return false;
      }
      if (query.isNotEmpty) {
        final haystack = [
          item.title,
          item.displayArtist,
          item.displayAlbum,
          item.song.language ?? '',
          ...item.genres,
          ...item.moods,
          ...item.customTags,
        ].join(' ').toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      switch (filter.sort) {
        case LibrarySort.dateAddedDesc:
          return b.song.createdAt.compareTo(a.song.createdAt);
        case LibrarySort.titleAsc:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case LibrarySort.artistAsc:
          return a.displayArtist.toLowerCase().compareTo(b.displayArtist.toLowerCase());
        case LibrarySort.playCountDesc:
          return b.song.playCount.compareTo(a.song.playCount);
        case LibrarySort.lastPlayedDesc:
          final aTime = a.song.lastPlayedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bTime = b.song.lastPlayedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bTime.compareTo(aTime);
        case LibrarySort.durationDesc:
          return b.song.durationMs.compareTo(a.song.durationMs);
      }
    });

    return filtered;
  }

  Future<SongView?> getSongById(int songId) async {
    final row = await (_db.select(_db.songs)..where((s) => s.id.equals(songId))).getSingleOrNull();
    if (row == null) return null;
    final hydrated = await _hydrateSongs([row]);
    return hydrated.firstOrNull;
  }

  Future<void> setFavorite(int songId, bool favorite) async {
    await (_db.update(_db.songs)..where((s) => s.id.equals(songId))).write(
      SongsCompanion(
        isFavorite: Value(favorite),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> markSongStatus(int songId, SongStatus status) async {
    await (_db.update(_db.songs)..where((s) => s.id.equals(songId))).write(
      SongsCompanion(
        status: Value(status),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> recordPlayback(int songId, {required int listenedDurationMs, bool countAsPlay = false}) async {
    final now = DateTime.now();
    await _db.transaction(() async {
      await _db.into(_db.listeningHistory).insert(
            ListeningHistoryCompanion.insert(
              songId: songId,
              startedAt: Value(now.subtract(Duration(milliseconds: listenedDurationMs))),
              completedAt: Value(now),
              listenedDurationMs: Value(listenedDurationMs),
            ),
          );

      final existing = await (_db.select(_db.songs)..where((s) => s.id.equals(songId))).getSingleOrNull();
      if (existing != null) {
        await (_db.update(_db.songs)..where((s) => s.id.equals(songId))).write(
          SongsCompanion(
            playCount: Value(existing.playCount + (countAsPlay ? 1 : 0)),
            lastPlayedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }

  Future<void> clearListeningHistory() async {
    await _db.delete(_db.listeningHistory).go();
  }

  Future<void> updateMetadata(int songId, SongMetadataUpdate update) async {
    await _db.transaction(() async {
      int? albumId;
      int? artistId;

      if (update.artistName != null) {
        final trimmed = update.artistName!.trim();
        if (trimmed.isNotEmpty) {
          artistId = await _getOrCreateArtist(trimmed);
          await (_db.delete(_db.songArtists)..where((sa) => sa.songId.equals(songId))).go();
          await _db.into(_db.songArtists).insert(
                SongArtistsCompanion.insert(songId: songId, artistId: artistId),
                mode: InsertMode.insertOrReplace,
              );
        }
      }

      if (update.albumTitle != null) {
        final trimmed = update.albumTitle!.trim();
        if (trimmed.isNotEmpty) {
          albumId = await _getOrCreateAlbum(trimmed, artistId: artistId);
        }
      }

      await (_db.update(_db.songs)..where((s) => s.id.equals(songId))).write(
        SongsCompanion(
          title: update.title != null ? Value(update.title!.trim()) : const Value.absent(),
          albumId: albumId != null ? Value(albumId) : const Value.absent(),
          language: update.language != null ? Value(update.language!.trim()) : const Value.absent(),
          tempo: update.tempo != null ? Value(update.tempo!.trim()) : const Value.absent(),
          metadataSource: const Value('user'),
          updatedAt: Value(DateTime.now()),
        ),
      );

      if (update.genres != null) {
        await _replaceTagsForSong(songId, TagType.genre, update.genres!);
      }
      if (update.moods != null) {
        await _replaceTagsForSong(songId, TagType.mood, update.moods!);
      }
      if (update.customTags != null) {
        await _replaceTagsForSong(songId, TagType.custom, update.customTags!);
      }
    });
  }

  /// Removes a song's audio file from private storage and marks or deletes its record.
  /// Per System Design 6.3, marks as missing if referenced in playlists, or deletes if unreferenced,
  /// and deletes artwork only when nothing references it.
  Future<void> removeSong(int songId, {bool deleteRecordIfUnused = true}) async {
    final song = await (_db.select(_db.songs)..where((s) => s.id.equals(songId))).getSingleOrNull();
    if (song == null) return;

    await _storage.deletePrivateFile(song.filePath);

    await _db.transaction(() async {
      final playlistRefs = await (_db.select(_db.playlistSongs)
            ..where((ps) => ps.songId.equals(songId)))
          .get();

      if (playlistRefs.isNotEmpty || !deleteRecordIfUnused) {
        await (_db.update(_db.songs)..where((s) => s.id.equals(songId))).write(
          SongsCompanion(
            status: const Value(SongStatus.missing),
            updatedAt: Value(DateTime.now()),
          ),
        );
      } else {
        final artworkId = song.artworkId;
        await (_db.delete(_db.songs)..where((s) => s.id.equals(songId))).go();
        if (artworkId != null) {
          await _deleteOrphanedArtwork(artworkId);
        }
      }
    });
  }

  Future<List<String>> getDistinctTagNames(TagType type) async {
    final rows = await (_db.select(_db.tags)..where((t) => t.type.equals(type.name))).get();
    final names = rows.map((r) => r.name).toList()..sort();
    return names;
  }

  Future<List<String>> getDistinctLanguages() async {
    final rows = await _db.select(_db.songs).get();
    final langs = rows
        .map((s) => s.language?.trim())
        .whereType<String>()
        .where((l) => l.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return langs;
  }

  Future<int> _getOrCreateArtist(String name) async {
    final existing = await (_db.select(_db.artists)..where((a) => a.name.equals(name))).getSingleOrNull();
    if (existing != null) return existing.id;
    return _db.into(_db.artists).insert(ArtistsCompanion.insert(name: name));
  }

  Future<int> _getOrCreateAlbum(String title, {int? artistId}) async {
    final existing = await (_db.select(_db.albums)..where((a) => a.title.equals(title))).getSingleOrNull();
    if (existing != null) return existing.id;
    return _db.into(_db.albums).insert(
          AlbumsCompanion.insert(title: title, albumArtistId: Value(artistId)),
        );
  }

  Future<void> _replaceTagsForSong(int songId, TagType type, List<String> names) async {
    final existingTypeTags = await (_db.select(_db.tags)..where((t) => t.type.equals(type.name))).get();
    final typeTagIds = existingTypeTags.map((t) => t.id).toSet();
    if (typeTagIds.isNotEmpty) {
      await (_db.delete(_db.songTags)
            ..where((st) => st.songId.equals(songId) & st.tagId.isIn(typeTagIds)))
          .go();
    }

    for (final raw in names) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;
      final existingTag = await (_db.select(_db.tags)
            ..where((t) => t.type.equals(type.name) & t.name.equals(clean)))
          .getSingleOrNull();
      final tagId = existingTag?.id ??
          await _db.into(_db.tags).insert(TagsCompanion.insert(type: type, name: clean));
      await _db.into(_db.songTags).insert(
            SongTagsCompanion.insert(songId: songId, tagId: tagId),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  Future<void> _deleteOrphanedArtwork(int artworkId) async {
    final songRefs = await (_db.select(_db.songs)..where((s) => s.artworkId.equals(artworkId))).get();
    final albumRefs = await (_db.select(_db.albums)..where((a) => a.artworkId.equals(artworkId))).get();
    final playlistRefs = await (_db.select(_db.playlists)..where((p) => p.artworkId.equals(artworkId))).get();
    if (songRefs.isEmpty && albumRefs.isEmpty && playlistRefs.isEmpty) {
      final art = await (_db.select(_db.artworks)..where((a) => a.id.equals(artworkId))).getSingleOrNull();
      if (art != null) {
        try {
          await _storage.deletePrivateFile(art.localPath);
        } catch (_) {}
        await (_db.delete(_db.artworks)..where((a) => a.id.equals(artworkId))).go();
      }
    }
  }

  Future<List<SongView>> _hydrateSongs(List<Song> songs) async {
    if (songs.isEmpty) return [];
    final songIds = songs.map((s) => s.id).toList();

    final albums = await _db.select(_db.albums).get();
    final albumMap = {for (final a in albums) a.id: a};

    final artworks = await _db.select(_db.artworks).get();
    final artworkMap = {for (final a in artworks) a.id: a};

    final artists = await _db.select(_db.artists).get();
    final artistMap = {for (final a in artists) a.id: a};

    final songArtistRows = await (_db.select(_db.songArtists)
          ..where((sa) => sa.songId.isIn(songIds)))
        .get();
    final primaryArtistBySong = <int, String>{};
    for (final row in songArtistRows) {
      if (!primaryArtistBySong.containsKey(row.songId)) {
        final artist = artistMap[row.artistId];
        if (artist != null) {
          primaryArtistBySong[row.songId] = artist.name;
        }
      }
    }

    final tags = await _db.select(_db.tags).get();
    final tagMap = {for (final t in tags) t.id: t};
    final songTagRows = await (_db.select(_db.songTags)
          ..where((st) => st.songId.isIn(songIds)))
        .get();

    final genresBySong = <int, List<String>>{};
    final moodsBySong = <int, List<String>>{};
    final customBySong = <int, List<String>>{};

    for (final row in songTagRows) {
      final tag = tagMap[row.tagId];
      if (tag == null) continue;
      switch (tag.type) {
        case TagType.genre:
          genresBySong.putIfAbsent(row.songId, () => []).add(tag.name);
        case TagType.mood:
          moodsBySong.putIfAbsent(row.songId, () => []).add(tag.name);
        case TagType.custom:
          customBySong.putIfAbsent(row.songId, () => []).add(tag.name);
      }
    }

    return songs.map((song) {
      final album = song.albumId != null ? albumMap[song.albumId] : null;
      final artwork = song.artworkId != null ? artworkMap[song.artworkId] : null;
      return SongView(
        song: song,
        artistName: primaryArtistBySong[song.id],
        albumTitle: album?.title,
        artworkPath: artwork?.localPath,
        genres: genresBySong[song.id] ?? const [],
        moods: moodsBySong[song.id] ?? const [],
        customTags: customBySong[song.id] ?? const [],
      );
    }).toList();
  }
}

