import 'package:echo_nest/app/theme.dart';
import 'package:echo_nest/app/widgets/song_tile.dart';
import 'package:echo_nest/core/providers.dart';
import 'package:echo_nest/features/playback/domain/playback_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NowPlayingScreen extends ConsumerWidget {
  const NowPlayingScreen({super.key});

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = d.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playbackStateStreamProvider).asData?.value ?? const EchoPlaybackState();
    final handler = ref.read(audioHandlerProvider);
    final library = ref.read(libraryRepositoryProvider);
    final theme = Theme.of(context);
    final song = state.currentSong;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Now Playing'),
        actions: [
          IconButton(
            tooltip: 'Queue',
            icon: const Icon(Icons.queue_music_rounded),
            onPressed: () => _showQueueSheet(context, ref),
          ),
        ],
      ),
      body: song == null
          ? const Center(child: Text('No track loaded'))
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Column(
                  children: [
                    const Spacer(),
                    ArtworkThumbnail(
                      artworkPath: song.artworkPath,
                      seedId: song.id,
                      size: 260,
                      borderRadius: 28,
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${song.displayArtist} · ${song.displayAlbum}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: song.isFavorite ? 'Unfavorite' : 'Favorite',
                          icon: Icon(
                            song.isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            color: song.isFavorite ? EchoColors.coral : null,
                            size: 28,
                          ),
                          onPressed: () => library.setFavorite(song.id, !song.isFavorite),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Slider(
                      value: state.duration.inMilliseconds > 0
                          ? state.position.inMilliseconds
                              .clamp(0, state.duration.inMilliseconds)
                              .toDouble()
                          : 0,
                      max: state.duration.inMilliseconds > 0
                          ? state.duration.inMilliseconds.toDouble()
                          : 1,
                      onChanged: (val) => handler.seek(Duration(milliseconds: val.round())),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_formatDuration(state.position), style: theme.textTheme.bodySmall),
                          Text(_formatDuration(state.duration), style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          tooltip: 'Shuffle',
                          icon: Icon(
                            Icons.shuffle_rounded,
                            color: state.shuffleEnabled ? theme.colorScheme.primary : null,
                          ),
                          onPressed: handler.toggleShuffle,
                        ),
                        IconButton(
                          tooltip: 'Previous',
                          iconSize: 36,
                          icon: const Icon(Icons.skip_previous_rounded),
                          onPressed: handler.skipToPrevious,
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: EchoColors.coral,
                            foregroundColor: EchoColors.darkBackground,
                            shape: const CircleBorder(),
                            padding: const EdgeInsets.all(20),
                          ),
                          onPressed: state.isPlaying ? handler.pause : handler.play,
                          child: Icon(
                            state.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            size: 36,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next',
                          iconSize: 36,
                          icon: const Icon(Icons.skip_next_rounded),
                          onPressed: handler.skipToNext,
                        ),
                        IconButton(
                          tooltip: 'Repeat',
                          icon: Icon(
                            state.repeatMode == EchoRepeatMode.one
                                ? Icons.repeat_one_rounded
                                : Icons.repeat_rounded,
                            color: state.repeatMode != EchoRepeatMode.off
                                ? theme.colorScheme.primary
                                : null,
                          ),
                          onPressed: handler.cycleRepeatMode,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
    );
  }

  void _showQueueSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final state = ref.watch(playbackStateStreamProvider).asData?.value ??
                const EchoPlaybackState();
            final handler = ref.read(audioHandlerProvider);
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.6,
              builder: (context, scrollController) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                    child: Row(
                      children: [
                        Text('Up Next (${state.queue.length})',
                            style: Theme.of(context).textTheme.titleMedium),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            handler.clearQueue();
                            Navigator.pop(context);
                          },
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: state.queue.length,
                      itemBuilder: (context, index) {
                        final item = state.queue[index];
                        final isCurrent = index == state.currentIndex;
                        return ListTile(
                          leading: ArtworkThumbnail(
                            artworkPath: item.artworkPath,
                            seedId: item.id,
                            size: 40,
                          ),
                          title: Text(
                            item.title,
                            style: TextStyle(
                              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                              color: isCurrent ? Theme.of(context).colorScheme.primary : null,
                            ),
                          ),
                          subtitle: Text(item.displayArtist),
                          trailing: IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => handler.removeFromQueue(index),
                          ),
                          onTap: () => handler.playQueue(state.queue, startIndex: index),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

