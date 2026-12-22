import 'package:echo_nest/app/widgets/song_tile.dart';
import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/providers.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  LibraryFilter _filter = const LibraryFilter();
  List<SongView> _results = [];
  List<String> _genres = [];
  List<String> _languages = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadFiltersAndSearch();
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _loadFiltersAndSearch() async {
    final repo = ref.read(libraryRepositoryProvider);
    final genres = await repo.getDistinctTagNames(TagType.genre);
    final languages = await repo.getDistinctLanguages();
    final results = await repo.getSongs(_filter);
    if (!mounted) return;
    setState(() {
      _genres = genres;
      _languages = languages;
      _results = results;
      _loading = false;
    });
  }

  Future<void> _runSearch(LibraryFilter nextFilter) async {
    setState(() => _filter = nextFilter);
    final results = await ref.read(libraryRepositoryProvider).getSongs(nextFilter);
    if (!mounted) return;
    setState(() => _results = results);
  }

  @override
  Widget build(BuildContext context) {
    final handler = ref.read(audioHandlerProvider);
    final library = ref.read(libraryRepositoryProvider);
    final currentSongId = ref.watch(playbackStateStreamProvider).asData?.value.currentSong?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Search'),
        actions: [
          PopupMenuButton<LibrarySort>(
            tooltip: 'Sort by',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _filter.sort,
            onSelected: (sort) => _runSearch(_filter.copyWith(sort: sort)),
            itemBuilder: (context) => const [
              PopupMenuItem(value: LibrarySort.dateAddedDesc, child: Text('Recently added')),
              PopupMenuItem(value: LibrarySort.titleAsc, child: Text('Title (A-Z)')),
              PopupMenuItem(value: LibrarySort.artistAsc, child: Text('Artist (A-Z)')),
              PopupMenuItem(value: LibrarySort.playCountDesc, child: Text('Most played')),
              PopupMenuItem(value: LibrarySort.lastPlayedDesc, child: Text('Recently played')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _queryController,
              decoration: InputDecoration(
                hintText: 'Title, artist, album, genre, language, tag...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _queryController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _queryController.clear();
                          _runSearch(_filter.copyWith(query: ''));
                        },
                      )
                    : null,
              ),
              onChanged: (val) => _runSearch(_filter.copyWith(query: val)),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Favorites'),
                  selected: _filter.favoritesOnly,
                  onSelected: (v) => _runSearch(_filter.copyWith(favoritesOnly: v)),
                ),
                const SizedBox(width: 8),
                for (final genre in _genres) ...[
                  FilterChip(
                    label: Text(genre),
                    selected: _filter.genre == genre,
                    onSelected: (v) => _runSearch(
                      _filter.copyWith(genre: () => v ? genre : null),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                for (final lang in _languages) ...[
                  FilterChip(
                    label: Text(lang),
                    selected: _filter.language == lang,
                    onSelected: (v) => _runSearch(
                      _filter.copyWith(language: () => v ? lang : null),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _results.isEmpty
                    ? const Center(child: Text('No matching tracks found.'))
                    : ListView.builder(
                        itemCount: _results.length,
                        itemBuilder: (context, index) {
                          final song = _results[index];
                          return SongTile(
                            song: song,
                            isPlaying: song.id == currentSongId,
                            onTap: () => handler.playQueue(_results, startIndex: index),
                            onToggleFavorite: () async {
                              await library.setFavorite(song.id, !song.isFavorite);
                              await _runSearch(_filter);
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

