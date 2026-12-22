import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:drift/drift.dart';
import 'package:echo_nest/core/database/app_database.dart' hide PlaybackState;
import 'package:echo_nest/features/library/data/library_repository.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';
import 'package:echo_nest/features/playback/domain/playback_models.dart';
import 'package:just_audio/just_audio.dart';

/// Single audio handler owning the sole [AudioPlayer] instance for Echo Nest.
/// Keeps the Flutter UI, Android media notification, lock screen, and headset controls in sync.
class EchoAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  EchoAudioHandler({
    required AppDatabase db,
    required LibraryRepository library,
  })  : _db = db,
        _library = library {
    _init();
  }

  final AppDatabase _db;
  final LibraryRepository _library;
  final AudioPlayer _player = AudioPlayer();

  final StreamController<EchoPlaybackState> _stateController =
      StreamController<EchoPlaybackState>.broadcast();

  EchoPlaybackState _currentState = const EchoPlaybackState();
  EchoPlaybackState get currentState => _currentState;
  Stream<EchoPlaybackState> get stateStream => _stateController.stream;

  bool _recordHistory = true;
  bool _playCountedForCurrentTrack = false;
  DateTime? _lastSaveTime;

  void setRecordHistory(bool enabled) {
    _recordHistory = enabled;
  }

  Future<void> _init() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      session.becomingNoisyEventStream.listen((_) => pause());
      session.interruptionEventStream.listen((event) {
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(0.35);
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              pause();
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(1.0);
            case AudioInterruptionType.pause:
              play();
            case AudioInterruptionType.unknown:
              break;
          }
        }
      });
    } catch (_) {
      // Desktop or test environments may not have a full AudioSession platform implementation.
    }

    _player.playerStateStream.listen((playerState) {
      final playing = playerState.playing;
      final processing = playerState.processingState;
      final buffering = processing == ProcessingState.loading ||
          processing == ProcessingState.buffering;

      _emit(
        _currentState.copyWith(
          isPlaying: playing,
          isBuffering: buffering,
        ),
      );
      _broadcastMediaPlaybackState(playing, processing);

      if (processing == ProcessingState.completed) {
        _handleTrackCompleted();
      }
    });

    _player.positionStream.listen((pos) {
      _emit(_currentState.copyWith(position: pos));
      _checkPlayCountThreshold(pos);
      _throttledPersistState();
    });

    _player.durationStream.listen((dur) {
      if (dur != null) {
        _emit(_currentState.copyWith(duration: dur));
      }
    });

    await _restorePersistedQueue();
  }

  void _emit(EchoPlaybackState next) {
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  void _broadcastMediaPlaybackState(bool playing, ProcessingState processing) {
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (processing) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: playing,
        updatePosition: _player.position,
      ),
    );
  }

  Future<void> playQueue(List<SongView> songs, {int startIndex = 0}) async {
    if (songs.isEmpty) return;
    final clampedIndex = startIndex.clamp(0, songs.length - 1);
    _emit(
      _currentState.copyWith(
        queue: List.unmodifiable(songs),
        currentIndex: clampedIndex,
        errorMessage: () => null,
      ),
    );
    await _persistQueue();
    await _loadAndPlayIndex(clampedIndex);
  }

  Future<void> addToQueue(SongView song) async {
    final nextQueue = [..._currentState.queue, song];
    _emit(_currentState.copyWith(queue: List.unmodifiable(nextQueue)));
    await _persistQueue();
    if (_currentState.currentIndex == -1) {
      await _loadAndPlayIndex(0);
    }
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _currentState.queue.length) return;
    final nextQueue = [..._currentState.queue]..removeAt(index);
    var nextIndex = _currentState.currentIndex;

    if (nextQueue.isEmpty) {
      await stop();
      _emit(_currentState.copyWith(queue: const [], currentIndex: -1));
      await _persistQueue();
      return;
    }

    if (index < nextIndex) {
      nextIndex -= 1;
    } else if (index == nextIndex) {
      nextIndex = nextIndex.clamp(0, nextQueue.length - 1);
      _emit(_currentState.copyWith(queue: List.unmodifiable(nextQueue), currentIndex: nextIndex));
      await _persistQueue();
      await _loadAndPlayIndex(nextIndex);
      return;
    }

    _emit(_currentState.copyWith(queue: List.unmodifiable(nextQueue), currentIndex: nextIndex));
    await _persistQueue();
  }

  Future<void> clearQueue() async {
    await stop();
    _emit(_currentState.copyWith(
      queue: const [],
      currentIndex: -1,
      position: Duration.zero,
      duration: Duration.zero,
    ));
    await _persistQueue();
  }

  Future<void> toggleShuffle() async {
    final next = !_currentState.shuffleEnabled;
    _emit(_currentState.copyWith(shuffleEnabled: next));
    await _player.setShuffleModeEnabled(next);
    await _persistPlaybackState();
  }

  Future<void> cycleRepeatMode() async {
    final next = switch (_currentState.repeatMode) {
      EchoRepeatMode.off => EchoRepeatMode.all,
      EchoRepeatMode.all => EchoRepeatMode.one,
      EchoRepeatMode.one => EchoRepeatMode.off,
    };
    _emit(_currentState.copyWith(repeatMode: next));
    await _persistPlaybackState();
  }

  @override
  Future<void> play() async {
    if (!_currentState.hasTrack) return;
    await _player.play();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    await _persistPlaybackState();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    await _persistPlaybackState();
    await super.stop();
  }

  @override
  Future<void> skipToNext() async {
    final queue = _currentState.queue;
    if (queue.isEmpty) return;
    var nextIndex = _currentState.currentIndex + 1;
    if (nextIndex >= queue.length) {
      if (_currentState.repeatMode == EchoRepeatMode.all) {
        nextIndex = 0;
      } else {
        await stop();
        return;
      }
    }
    await _loadAndPlayIndex(nextIndex);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_player.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final queue = _currentState.queue;
    if (queue.isEmpty) return;
    var prevIndex = _currentState.currentIndex - 1;
    if (prevIndex < 0) {
      prevIndex = _currentState.repeatMode == EchoRepeatMode.all ? queue.length - 1 : 0;
    }
    await _loadAndPlayIndex(prevIndex);
  }

  Future<void> _handleTrackCompleted() async {
    if (_currentState.repeatMode == EchoRepeatMode.one) {
      await seek(Duration.zero);
      await play();
      return;
    }
    await skipToNext();
  }

  Future<void> _loadAndPlayIndex(int index, {int attempts = 0}) async {
    final queue = _currentState.queue;
    if (index < 0 || index >= queue.length) return;

    if (attempts >= queue.length) {
      _emit(
        _currentState.copyWith(
          isPlaying: false,
          errorMessage: () => 'No playable tracks found in the queue.',
        ),
      );
      return;
    }

    final songView = queue[index];
    final file = File(songView.song.filePath);
    if (!await file.exists()) {
      await _library.markSongStatus(songView.id, SongStatus.missing);
      _emit(
        _currentState.copyWith(
          errorMessage: () => 'Missing file: ${songView.title}. Skipping.',
        ),
      );
      final nextIndex = (index + 1) % queue.length;
      if (nextIndex != index || attempts == 0) {
        await _loadAndPlayIndex(nextIndex, attempts: attempts + 1);
      }
      return;
    }

    try {
      _playCountedForCurrentTrack = false;
      _emit(
        _currentState.copyWith(
          currentIndex: index,
          position: Duration.zero,
          duration: songView.duration,
          errorMessage: () => null,
        ),
      );

      mediaItem.add(
        MediaItem(
          id: songView.id.toString(),
          title: songView.title,
          artist: songView.displayArtist,
          album: songView.displayAlbum,
          duration: songView.duration,
          artUri: songView.artworkPath != null ? Uri.file(songView.artworkPath!) : null,
        ),
      );

      await _player.setAudioSource(AudioSource.file(file.path));
      await _player.play();
      await _persistPlaybackState();
    } catch (e) {
      await _library.markSongStatus(songView.id, SongStatus.corrupt);
      _emit(
        _currentState.copyWith(
          errorMessage: () => 'Cannot play ${songView.title}: $e',
        ),
      );
      final nextIndex = (index + 1) % queue.length;
      await _loadAndPlayIndex(nextIndex, attempts: attempts + 1);
    }
  }

  void _checkPlayCountThreshold(Duration pos) {
    if (_playCountedForCurrentTrack || !_recordHistory) return;
    final song = _currentState.currentSong;
    if (song == null) return;
    final totalMs = song.song.durationMs;
    final listenedMs = pos.inMilliseconds;
    // System Design 5.2: at least half the track or 4 minutes heard.
    final halfTrack = totalMs > 0 && listenedMs >= totalMs ~/ 2;
    final fourMinutes = listenedMs >= const Duration(minutes: 4).inMilliseconds;
    if (halfTrack || fourMinutes) {
      _playCountedForCurrentTrack = true;
      unawaited(_library.recordPlayback(
        song.id,
        listenedDurationMs: listenedMs,
        countAsPlay: true,
      ));
    }
  }

  void _throttledPersistState() {
    final now = DateTime.now();
    if (_lastSaveTime != null && now.difference(_lastSaveTime!) < const Duration(seconds: 5)) {
      return;
    }
    _lastSaveTime = now;
    unawaited(_persistPlaybackState());
  }

  Future<void> _persistQueue() async {
    await _db.transaction(() async {
      await _db.delete(_db.queueItems).go();
      for (var i = 0; i < _currentState.queue.length; i++) {
        await _db.into(_db.queueItems).insert(
              QueueItemsCompanion.insert(
                songId: _currentState.queue[i].id,
                position: i,
                originalPosition: i,
              ),
            );
      }
    });
    await _persistPlaybackState();
  }

  Future<void> _persistPlaybackState() async {
    final rows = await (_db.select(_db.queueItems)
          ..orderBy([(q) => OrderingTerm.asc(q.position)]))
        .get();
    final idx = _currentState.currentIndex;
    final currentQueueItemId = (idx >= 0 && idx < rows.length) ? rows[idx].id : null;

    await _db.delete(_db.playbackStates).go();
    await _db.into(_db.playbackStates).insert(
          PlaybackStatesCompanion.insert(
            currentQueueItemId: Value(currentQueueItemId),
            positionMs: Value(_currentState.position.inMilliseconds),
            repeatMode: Value(_currentState.repeatMode.name),
            shuffleEnabled: Value(_currentState.shuffleEnabled),
          ),
        );
  }

  Future<void> _restorePersistedQueue() async {
    final queueRows = await (_db.select(_db.queueItems)
          ..orderBy([(q) => OrderingTerm.asc(q.position)]))
        .get();
    if (queueRows.isEmpty) return;

    final songs = <SongView>[];
    for (final row in queueRows) {
      final song = await _library.getSongById(row.songId);
      if (song != null) songs.add(song);
    }
    if (songs.isEmpty) return;

    final stateRow = await _db.select(_db.playbackStates).getSingleOrNull();
    var restoredIndex = 0;
    if (stateRow?.currentQueueItemId != null) {
      final match = queueRows.indexWhere((q) => q.id == stateRow!.currentQueueItemId);
      if (match >= 0 && match < songs.length) restoredIndex = match;
    }

    final repeatMode = EchoRepeatMode.values.firstWhere(
      (m) => m.name == stateRow?.repeatMode,
      orElse: () => EchoRepeatMode.off,
    );

    _emit(
      _currentState.copyWith(
        queue: List.unmodifiable(songs),
        currentIndex: restoredIndex,
        repeatMode: repeatMode,
        shuffleEnabled: stateRow?.shuffleEnabled ?? false,
        position: Duration(milliseconds: stateRow?.positionMs ?? 0),
        duration: songs[restoredIndex].duration,
      ),
    );
  }

  Future<void> disposeHandler() async {
    await _player.dispose();
    await _stateController.close();
  }
}
