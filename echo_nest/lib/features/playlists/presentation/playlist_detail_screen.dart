import 'package:echo_nest/app/widgets/song_tile.dart';
import 'package:echo_nest/core/providers.dart';
import 'package:echo_nest/features/playlists/data/playlist_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PlaylistDetailScreen extends ConsumerStatefulWidget {
  const PlaylistDetailScreen({
    super.key,
    required this.playlistId,
    required this.playlistName,
  });

  final int playlistId;
  final String playlistName;

  @override
  ConsumerState<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  List<PlaylistEntry> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entries = await ref.read(playlistRepositoryProvider).getPlaylistEntries(widget.playlistId);
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final handler = ref.read(audioHandlerProvider);
    final repo = ref.read(playlistRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.playlistName),
        actions: [
          if (_entries.isNotEmpty)
            IconButton(
              tooltip: 'Play playlist',
              icon: const Icon(Icons.play_arrow_rounded),
              onPressed: () => handler.playQueue(_entries.map((e) => e.song).toList()),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _entries.isEmpty
              ? const Center(child: Text('This playlist has no tracks yet.'))
              : ReorderableListView.builder(
                  itemCount: _entries.length,
                  onReorder: (oldIndex, newIndex) async {
                    await repo.reorderTracks(widget.playlistId, oldIndex, newIndex);
                    await _load();
                  },
                  itemBuilder: (context, index) {
                    final entry = _entries[index];
                    return Dismissible(
                      key: ValueKey(entry.playlistSongId),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Theme.of(context).colorScheme.error,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete_rounded, color: Colors.white),
                      ),
                      onDismissed: (_) async {
                        final removedSong = entry.song;
                        await repo.removeEntry(entry.playlistSongId);
                        await _load();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Removed "${removedSong.title}"'),
                              action: SnackBarAction(
                                label: 'Undo',
                                onPressed: () async {
                                  await repo.addTracks(widget.playlistId, [removedSong.id]);
                                  await _load();
                                },
                              ),
                            ),
                          );
                        }
                      },
                      child: ListTile(
                        leading: ArtworkThumbnail(
                          artworkPath: entry.song.artworkPath,
                          seedId: entry.song.id,
                        ),
                        title: Text(
                          entry.song.title,
                          style: TextStyle(
                            color: entry.song.isMissing
                                ? Theme.of(context).colorScheme.error
                                : null,
                          ),
                        ),
                        subtitle: Text(
                          entry.song.isMissing
                              ? 'Missing audio file · ${entry.song.displayArtist}'
                              : entry.song.displayArtist,
                        ),
                        trailing: const Icon(Icons.drag_handle_rounded),
                        onTap: () => handler.playQueue(
                          _entries.map((e) => e.song).toList(),
                          startIndex: index,
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

