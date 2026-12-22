import 'package:echo_nest/features/home/presentation/home_screen.dart';
import 'package:echo_nest/features/import/presentation/import_screen.dart';
import 'package:echo_nest/features/import/presentation/url_download_screen.dart';
import 'package:echo_nest/features/library/presentation/library_screen.dart';
import 'package:echo_nest/features/playback/presentation/mini_player.dart';
import 'package:echo_nest/features/playback/presentation/now_playing_screen.dart';
import 'package:echo_nest/features/playlists/presentation/playlist_detail_screen.dart';
import 'package:echo_nest/features/playlists/presentation/playlists_screen.dart';
import 'package:echo_nest/features/search/presentation/search_screen.dart';
import 'package:echo_nest/features/settings/presentation/settings_screen.dart';
import 'package:echo_nest/features/splash/presentation/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

final GoRouter echoRouter = GoRouter(
  initialLocation: '/splash',
  routes: [
    GoRoute(
      path: '/splash',
      builder: (context, state) => const SplashScreen(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return _EchoScaffoldShell(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const HomeScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/library',
              builder: (context, state) => LibraryScreen(
                initialTab: state.uri.queryParameters['tab'],
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/search',
              builder: (context, state) => const SearchScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/playlists',
              builder: (context, state) => const PlaylistsScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/import',
      builder: (context, state) => const ImportScreen(),
    ),
    GoRoute(
      path: '/download',
      builder: (context, state) => const UrlDownloadScreen(),
    ),
    GoRoute(
      path: '/now-playing',
      builder: (context, state) => const NowPlayingScreen(),
    ),
    GoRoute(
      path: '/playlists/:id',
      builder: (context, state) {
        final id = int.parse(state.pathParameters['id']!);
        final name = (state.extra as String?) ?? 'Playlist';
        return PlaylistDetailScreen(playlistId: id, playlistName: name);
      },
    ),
  ],
);

class _EchoScaffoldShell extends StatelessWidget {
  const _EchoScaffoldShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          NavigationBar(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: (index) {
              navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              );
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.library_music_outlined),
                selectedIcon: Icon(Icons.library_music_rounded),
                label: 'Library',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_rounded),
                label: 'Search',
              ),
              NavigationDestination(
                icon: Icon(Icons.queue_music_outlined),
                selectedIcon: Icon(Icons.queue_music_rounded),
                label: 'Playlists',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

