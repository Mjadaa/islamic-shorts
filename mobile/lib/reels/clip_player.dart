import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

enum PlayerEventKind { playing, paused, ended, error }

class PlayerEvent {
  const PlayerEvent.playing() : kind = PlayerEventKind.playing, code = 0;
  const PlayerEvent.paused() : kind = PlayerEventKind.paused, code = 0;
  const PlayerEvent.ended() : kind = PlayerEventKind.ended, code = 0;
  const PlayerEvent.error(this.code) : kind = PlayerEventKind.error;
  final PlayerEventKind kind;
  final int code;
}

/// The one video player the reels feed reuses for every clip.
abstract interface class ClipPlayer {
  Stream<PlayerEvent> get events;

  /// Playback position as a fraction 0..1.
  Stream<double> get progress;
  Future<void> load(String id);
  Future<void> play();
  Future<void> pause();
  Future<void> setRate(double rate);
  Future<void> seekToStart();
  Widget view();
  void dispose();
}

/// YouTube IFrame player (embed only, per YouTube's terms). Touches never reach the
/// iframe: the reels page draws its own gesture layer above it.
class YoutubeClipPlayer implements ClipPlayer {
  YoutubeClipPlayer()
      : _controller = YoutubePlayerController(
          params: const YoutubePlayerParams(
            showControls: false,
            showFullscreenButton: false,
            enableCaption: false,
            showVideoAnnotations: false,
            strictRelatedVideos: true,
            playsInline: true,
            pointerEvents: PointerEvents.none,
            interfaceLanguage: 'ar',
          ),
        ) {
    _sub = _controller.stream.listen((v) {
      if (v.hasError) {
        _events.add(PlayerEvent.error(v.error.code));
        return;
      }
      if (v.playerState == _last) return;
      _last = v.playerState;
      switch (v.playerState) {
        case PlayerState.playing:
          _events.add(const PlayerEvent.playing());
        case PlayerState.paused:
          _events.add(const PlayerEvent.paused());
        case PlayerState.ended:
          _events.add(const PlayerEvent.ended());
        default:
      }
    });
    _posSub = _controller.videoStateStream.listen((s) async {
      final d = await _controller.duration;
      if (d > 0) _progress.add((s.position.inMilliseconds / 1000 / d).clamp(0.0, 1.0));
    });
  }

  final YoutubePlayerController _controller;
  final _events = StreamController<PlayerEvent>.broadcast();
  final _progress = StreamController<double>.broadcast();
  late final StreamSubscription<YoutubePlayerValue> _sub;
  late final StreamSubscription<YoutubeVideoState> _posSub;
  PlayerState? _last;

  @override
  Stream<PlayerEvent> get events => _events.stream;
  @override
  Stream<double> get progress => _progress.stream;

  @override
  Future<void> load(String id) {
    _last = null;
    return _controller.loadVideoById(videoId: id);
  }

  @override
  Future<void> play() => _controller.playVideo();
  @override
  Future<void> pause() => _controller.pauseVideo();
  @override
  Future<void> setRate(double rate) => _controller.setPlaybackRate(rate);
  @override
  Future<void> seekToStart() => _controller.seekTo(seconds: 0, allowSeekAhead: true);

  @override
  Widget view() => LayoutBuilder(
        builder: (context, c) => YoutubePlayer(
          controller: _controller,
          aspectRatio: c.maxWidth / c.maxHeight,
          enableFullScreenOnVerticalDrag: false,
          autoFullScreen: false,
          keepAlive: true,
          backgroundColor: const Color(0xFF000000),
        ),
      );

  @override
  void dispose() {
    _sub.cancel();
    _posSub.cancel();
    _events.close();
    _progress.close();
    _controller.close();
  }
}
