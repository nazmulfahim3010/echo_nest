import 'package:echo_nest/app/widgets/song_tile.dart';
import 'package:echo_nest/core/providers.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';
import 'package:echo_nest/features/library/presentation/metadata_editor_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key, this.initialTab});

  final String? initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songsAsync = ref.watch(allSongsStreamProvider);
    final playbackState = ref.watch(playbackStateStreamProvider).asData?.value;
    final handler = ref.read(audioHandlerProvider);
    final library = ref.read(libraryRepositoryProvider);
    final playlistsAsync = ref.watch(playlistsStreamProvider);

    final initialIndex = initialTab == 'favorites' ? 4 : 0;

    return DefaultTabController(
      length: 5,
      initialIndex: initialIndex,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Library'),
          actions: [
            IconButton(
              tooltip: 'Download from URL',
              icon: const Icon(Icons.download_for_offline_outlined),
              onPressed: () => context.push('/download'),
            ),
            IconButton(
              tooltip: 'Import audio',
              icon: const Icon(Icons.library_add_rounded),
              onPressed: () => context.push('/import'),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Songs'),
              Tab(text: 'Artists'),
              Tab(text: 'Albums'),
              Tab(text: 'Genres'),
              Tab(text: 'Favorites'),
            ],
          ),
        ),
        body: songsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Error: $err')),
          data: (songs) {
            if (songs.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Your private library is empty.'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => context.push('/import'),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Import music'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/download'),
                      icon: const Icon(Icons.download_for_offline_outlined),
                      label: const Text('Download from URL'),
                    ),
                  ],
                ),
              );
            }

            return TabBarView(
              children: [
                _SongListTab(
                  songs: songs,
                  currentSongId: playbackState?.currentSong?.id,
                  onPlay: (list, idx) => handler.playQueue(list, startIndex: idx),
                  onToggleFavorite: (s) => library.setFavorite(s.id, !s.isFavorite),
                  onAddToQueue: handler.addToQueue,
                  onAddToPlaylist: (s) => _pickPlaylist(context, ref, s, playlistsAsync.asData?.value ?? []),
                  onEditMetadata: (s) => _openMetadataEditor(context, s),
                  onDelete: (s) => _confirmDelete(context, ref, s),
                ),
                _GroupedTab(
                  groups: _groupBy(songs, (s) => s.displayArtist),
                  icon: Icons.person_rounded,
                  onPlayGroup: (list) => handler.playQueue(list),
                ),
                _GroupedTab(
                  groups: _groupBy(songs, (s) => s.displayAlbum),
                  icon: Icons.album_rounded,
                  onPlayGroup: (list) => handler.playQueue(list),
                ),
                _GroupedTab(
                  groups: _groupByGenres(songs),
                  icon: Icons.category_rounded,
                  onPlayGroup: (list) => handler.playQueue(list),
                ),
                _SongListTab(
                  songs: songs.where((s) => s.isFavorite).toList(),
                  currentSongId: playbackState?.currentSong?.id,
                  onPlay: (list, idx) => handler.playQueue(list, startIndex: idx),
                  onToggleFavorite: (s) => library.setFavorite(s.id, !s.isFavorite),
                  onAddToQueue: handler.addToQueue,
                  onAddToPlaylist: (s) => _pickPlaylist(context, ref, s, playlistsAsync.asData?.value ?? []),
                  onEditMetadata: (s) => _openMetadataEditor(context, s),
                  onDelete: (s) => _confirmDelete(context, ref, s),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Map<String, List<SongView>> _groupBy(List<SongView> songs, String Function(SongView) keyFn) {
    final map = <String, List<SongView>>{};
    for (final song in songs) {
      map.putIfAbsent(keyFn(song), () => []).add(song);
    }
    return Map.fromEntries(map.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
  }

  Map<String, List<SongView>> _groupByGenres(List<SongView> songs) {
    final map = <String, List<SongView>>{};
    for (final song in songs) {
      if (song.genres.isEmpty) {
        map.putIfAbsent('Uncategorized', () => []).add(song);
      } else {
        for (final g in song.genres) {
          map.putIfAbsent(g, () => []).add(song);
        }
      }
    }
    return Map.fromEntries(map.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
  }

  void _openMetadataEditor(BuildContext context, SongView song) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => MetadataEditorSheet(song: song),
    );
  }

  Future<void> _pickPlaylist(
    BuildContext context,
    WidgetRef ref,
    SongView song,
    List<dynamic> playlists,
  ) async {
    if (playlists.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create a playlist first in the Playlists tab.')),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Add to playlist', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          ),
          for (final item in playlists)
            ListTile(
              leading: const Icon(Icons.playlist_play_rounded),
              title: Text(item.playlist.name),
              subtitle: Text('${item.trackCount} tracks'),
              onTap: () async {
                await ref.read(playlistRepositoryProvider).addTracks(item.playlist.id, [song.id]);
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Added "${song.title}" to ${item.playlist.name}')),
                  );
                }
              },
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, SongView song) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove track?'),
        content: Text('Delete "${song.title}" from Echo Nest\'s private storage?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(libraryRepositoryProvider).removeSong(song.id);
    }
  }
}

class _SongListTab extends StatelessWidget {
  const _SongListTab({
    required this.songs,
    required this.currentSongId,
    required this.onPlay,
    required this.onToggleFavorite,
    required this.onAddToQueue,
    required this.onAddToPlaylist,
    required this.onEditMetadata,
    required this.onDelete,
  });

  final List<SongView> songs;
  final int? currentSongId;
  final void Function(List<SongView>, int) onPlay;
  final void Function(SongView) onToggleFavorite;
  final void Function(SongView) onAddToQueue;
  final void Function(SongView) onAddToPlaylist;
  final void Function(SongView) onEditMetadata;
  final void Function(SongView) onDelete;

  @override
  Widget build(BuildContext context) {
    if (songs.isEmpty) {
      return const Center(child: Text('No songs in this view yet.'));
    }
    return ListView.builder(
      itemCount: songs.length,
      itemBuilder: (context, index) {
        final song = songs[index];
        return SongTile(
          song: song,
          isPlaying: song.id == currentSongId,
          onTap: () => onPlay(songs, index),
          onToggleFavorite: () => onToggleFavorite(song),
          onAddToQueue: () => onAddToQueue(song),
          onAddToPlaylist: () => onAddToPlaylist(song),
          onEditMetadata: () => onEditMetadata(song),
          onDelete: () => onDelete(song),
        );
      },
    );
  }
}

class _GroupedTab extends StatelessWidget {
  const _GroupedTab({
    required this.groups,
    required this.icon,
    required this.onPlayGroup,
  });

  final Map<String, List<SongView>> groups;
  final IconData icon;
  final void Function(List<SongView>) onPlayGroup;

  @override
  Widget build(BuildContext context) {
    final entries = groups.entries.toList();
    return ListView.builder(
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        return ListTile(
          leading: CircleAvatar(child: Icon(icon)),
          title: Text(entry.key),
          subtitle: Text('${entry.value.length} tracks'),
          trailing: IconButton(
            tooltip: 'Play all',
            icon: const Icon(Icons.play_arrow_rounded),
            onPressed: () => onPlayGroup(entry.value),
          ),
          onTap: () => onPlayGroup(entry.value),
        );
      },
    );
  }
}

