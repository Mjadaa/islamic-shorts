import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';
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
///
/// The WebView is rendered inline with [WebViewWidget] instead of the package's
/// `YoutubePlayer` widget: on Android/iOS that widget draws the WebView in a root
/// overlay above the whole app, which would swallow every swipe and tap.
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
    _controller.webViewController.setBackgroundColor(const Color(0xFF000000));
    _ready = _init();
    _sub = _controller.stream.listen((v) {
      if (v.hasError) {
        // The package keeps the last error until something plays; report each one once.
        if (v.error != _lastError) _events.add(PlayerEvent.error(v.error.code));
        _lastError = v.error;
        return;
      }
      _lastError = YoutubeError.none;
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
  YoutubeError _lastError = YoutubeError.none;
  late Future<void> _ready;

  Future<void> _init() => _controller.initWithParams(params: _controller.params);

  @override
  Stream<PlayerEvent> get events => _events.stream;
  @override
  Stream<double> get progress => _progress.stream;

  @override
  Future<void> load(String id) async {
    _last = null;
    _lastError = YoutubeError.none;
    _controller.update(error: YoutubeError.none); // don't let the previous clip's error leak
    try {
      await _ready;
      await _controller.loadVideoById(videoId: id).timeout(const Duration(seconds: 20));
    } catch (_) {
      // e.g. the app started offline and the YouTube script never loaded: re-init for next time
      _ready = _init();
      _events.add(const PlayerEvent.error(-1));
    }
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
  Widget view() => IgnorePointer(child: WebViewWidget(controller: _controller.webViewController));

  @override
  void dispose() {
    _sub.cancel();
    _posSub.cancel();
    _events.close();
    _progress.close();
    _controller.close();
  }
}
