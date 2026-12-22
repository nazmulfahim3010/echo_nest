import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:echo_nest/app/router.dart';
import 'package:echo_nest/app/theme.dart';
import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:echo_nest/core/providers.dart';
import 'package:echo_nest/features/library/data/library_repository.dart';
import 'package:echo_nest/features/playback/data/echo_audio_handler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  final db = AppDatabase();
  final storage = PrivateStorageService();
  final library = LibraryRepository(db, storage);

  // Clean up any leftover temporary import files from interrupted runs.
  unawaited(storage.cleanupTempImports());

  EchoAudioHandler audioHandler;
  try {
    audioHandler = await AudioService.init(
      builder: () => EchoAudioHandler(db: db, library: library),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.echonest.playback',
        androidNotificationChannelName: 'Echo Nest Playback',
        androidNotificationOngoing: true,
      ),
    );
  } catch (_) {
    audioHandler = EchoAudioHandler(db: db, library: library);
  }

  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        privateStorageProvider.overrideWithValue(storage),
        audioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const EchoNestApp(),
    ),
  );
}

class EchoNestApp extends ConsumerWidget {
  const EchoNestApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Echo Nest',
      debugShowCheckedModeBanner: false,
      theme: EchoTheme.light(),
      darkTheme: EchoTheme.dark(),
      themeMode: themeMode,
      routerConfig: echoRouter,
    );
  }
}
