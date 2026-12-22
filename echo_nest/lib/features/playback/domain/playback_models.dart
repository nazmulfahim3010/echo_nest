import 'package:echo_nest/features/library/domain/library_models.dart';

enum EchoRepeatMode { off, one, all }

class EchoPlaybackState {
  const EchoPlaybackState({
    this.queue = const [],
    this.currentIndex = -1,
    this.isPlaying = false,
    this.isBuffering = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.shuffleEnabled = false,
    this.repeatMode = EchoRepeatMode.off,
    this.errorMessage,
  });

  final List<SongView> queue;
  final int currentIndex;
  final bool isPlaying;
  final bool isBuffering;
  final Duration position;
  final Duration duration;
  final bool shuffleEnabled;
  final EchoRepeatMode repeatMode;
  final String? errorMessage;

  SongView? get currentSong =>
      (currentIndex >= 0 && currentIndex < queue.length) ? queue[currentIndex] : null;

  bool get hasTrack => currentSong != null;

  EchoPlaybackState copyWith({
    List<SongView>? queue,
    int? currentIndex,
    bool? isPlaying,
    bool? isBuffering,
    Duration? position,
    Duration? duration,
    bool? shuffleEnabled,
    EchoRepeatMode? repeatMode,
    String? Function()? errorMessage,
  }) {
    return EchoPlaybackState(
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      shuffleEnabled: shuffleEnabled ?? this.shuffleEnabled,
      repeatMode: repeatMode ?? this.repeatMode,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

