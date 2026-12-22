import 'package:echo_nest/app/theme.dart';
import 'package:echo_nest/app/widgets/echo_nest_logo.dart';
import 'package:echo_nest/app/widgets/song_tile.dart';
import 'package:echo_nest/core/providers.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songsAsync = ref.watch(allSongsStreamProvider);
    final playbackState = ref.watch(playbackStateStreamProvider).asData?.value;
    final handler = ref.read(audioHandlerProvider);
    final library = ref.read(libraryRepositoryProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: songsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Error loading library: $err')),
          data: (songs) {
            if (songs.isEmpty) {
              return _FirstLaunchView(onImportTap: () => context.push('/import'));
            }

            final recentlyAdded = [...songs]
              ..sort((a, b) => b.song.createdAt.compareTo(a.song.createdAt));
            final favorites = songs.where((s) => s.isFavorite).toList();
            final recentlyPlayed = songs
                .where((s) => s.song.lastPlayedAt != null)
                .toList()
              ..sort((a, b) => b.song.lastPlayedAt!.compareTo(a.song.lastPlayedAt!));
            final mostPlayed = songs.where((s) => s.song.playCount > 0).toList()
              ..sort((a, b) => b.song.playCount.compareTo(a.song.playCount));

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const EchoNestLogo(size: 36),
                            const SizedBox(width: 10),
                            Text(
                              'echo nest',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              tooltip: 'Download from URL',
                              icon: const Icon(Icons.download_for_offline_outlined),
                              onPressed: () => context.push('/download'),
                            ),
                            IconButton(
                              tooltip: 'Import music',
                              icon: const Icon(Icons.add_circle_outline_rounded),
                              onPressed: () => context.push('/import'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Welcome home',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          children: [
                            ActionChip(
                              label: const Text('All songs'),
                              backgroundColor: theme.colorScheme.primary,
                              labelStyle: TextStyle(
                                color: theme.colorScheme.onPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                              onPressed: () => context.go('/library'),
                            ),
                            ActionChip(
                              label: Text('Favorites (${favorites.length})'),
                              onPressed: () => context.go('/library?tab=favorites'),
                            ),
                            ActionChip(
                              label: const Text('Playlists'),
                              onPressed: () => context.go('/playlists'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (recentlyAdded.isNotEmpty)
                  _buildSection(
                    context,
                    title: 'Recently added',
                    songs: recentlyAdded.take(5).toList(),
                    currentSongId: playbackState?.currentSong?.id,
                    onPlay: (list, idx) => handler.playQueue(list, startIndex: idx),
                    onFavorite: (s) => library.setFavorite(s.id, !s.isFavorite),
                  ),
                if (recentlyPlayed.isNotEmpty)
                  _buildSection(
                    context,
                    title: 'Recently played',
                    songs: recentlyPlayed.take(5).toList(),
                    currentSongId: playbackState?.currentSong?.id,
                    onPlay: (list, idx) => handler.playQueue(list, startIndex: idx),
                    onFavorite: (s) => library.setFavorite(s.id, !s.isFavorite),
                  ),
                if (favorites.isNotEmpty)
                  _buildSection(
                    context,
                    title: 'Favorites',
                    songs: favorites.take(5).toList(),
                    currentSongId: playbackState?.currentSong?.id,
                    onPlay: (list, idx) => handler.playQueue(list, startIndex: idx),
                    onFavorite: (s) => library.setFavorite(s.id, !s.isFavorite),
                  ),
                if (mostPlayed.isNotEmpty)
                  _buildSection(
                    context,
                    title: 'Most played',
                    songs: mostPlayed.take(5).toList(),
                    currentSongId: playbackState?.currentSong?.id,
                    onPlay: (list, idx) => handler.playQueue(list, startIndex: idx),
                    onFavorite: (s) => library.setFavorite(s.id, !s.isFavorite),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            );
          },
        ),
      ),
    );
  }

  SliverList _buildSection(
    BuildContext context, {
    required String title,
    required List<SongView> songs,
    required int? currentSongId,
    required void Function(List<SongView>, int) onPlay,
    required void Function(SongView) onFavorite,
  }) {
    final theme = Theme.of(context);
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            );
          }
          final song = songs[index - 1];
          return SongTile(
            song: song,
            isPlaying: song.id == currentSongId,
            onTap: () => onPlay(songs, index - 1),
            onToggleFavorite: () => onFavorite(song),
          );
        },
        childCount: songs.length + 1,
      ),
    );
  }
}

class _FirstLaunchView extends StatelessWidget {
  const _FirstLaunchView({required this.onImportTap});

  final VoidCallback onImportTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const EchoNestLogo(size: 36),
              const SizedBox(width: 10),
              Text(
                'echo nest',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const Spacer(),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your music, at home.',
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Import audio files you own or are authorized to use. Echo Nest copies them into private app storage so your library stays offline-ready and never depends on a cloud service.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: EchoColors.coral,
                        foregroundColor: EchoColors.darkBackground,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: onImportTap,
                      icon: const Icon(Icons.library_add_rounded),
                      label: const Text(
                        'Add your music',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

