import 'package:echo_nest/core/database/app_database.dart';

class SongView {
  const SongView({
    required this.song,
    this.artistName,
    this.albumTitle,
    this.artworkPath,
    this.genres = const [],
    this.moods = const [],
    this.customTags = const [],
  });

  final Song song;
  final String? artistName;
  final String? albumTitle;
  final String? artworkPath;
  final List<String> genres;
  final List<String> moods;
  final List<String> customTags;

  int get id => song.id;
  String get title => song.title;
  String get displayArtist => artistName?.isNotEmpty == true ? artistName! : 'Unknown Artist';
  String get displayAlbum => albumTitle?.isNotEmpty == true ? albumTitle! : 'Unknown Album';
  Duration get duration => Duration(milliseconds: song.durationMs);
  bool get isFavorite => song.isFavorite;
  bool get isMissing => song.status == SongStatus.missing;
  bool get isCorrupt => song.status == SongStatus.corrupt;
}

enum LibrarySort {
  dateAddedDesc,
  titleAsc,
  artistAsc,
  playCountDesc,
  lastPlayedDesc,
  durationDesc,
}

class LibraryFilter {
  const LibraryFilter({
    this.query = '',
    this.genre,
    this.mood,
    this.language,
    this.customTag,
    this.favoritesOnly = false,
    this.sort = LibrarySort.dateAddedDesc,
  });

  final String query;
  final String? genre;
  final String? mood;
  final String? language;
  final String? customTag;
  final bool favoritesOnly;
  final LibrarySort sort;

  LibraryFilter copyWith({
    String? query,
    String? Function()? genre,
    String? Function()? mood,
    String? Function()? language,
    String? Function()? customTag,
    bool? favoritesOnly,
    LibrarySort? sort,
  }) {
    return LibraryFilter(
      query: query ?? this.query,
      genre: genre != null ? genre() : this.genre,
      mood: mood != null ? mood() : this.mood,
      language: language != null ? language() : this.language,
      customTag: customTag != null ? customTag() : this.customTag,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      sort: sort ?? this.sort,
    );
  }
}

class SongMetadataUpdate {
  const SongMetadataUpdate({
    this.title,
    this.artistName,
    this.albumTitle,
    this.language,
    this.tempo,
    this.genres,
    this.moods,
    this.customTags,
  });

  final String? title;
  final String? artistName;
  final String? albumTitle;
  final String? language;
  final String? tempo;
  final List<String>? genres;
  final List<String>? moods;
  final List<String>? customTags;
}

