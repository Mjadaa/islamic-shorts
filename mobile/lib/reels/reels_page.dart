import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app/theme.dart';
import '../feed/models.dart';
import '../links/parse_link.dart';
import '../store/local_store.dart';
import 'clip_overlay.dart';
import 'clip_player.dart';
import 'clip_source.dart';

/// One page of the feed: a YouTube clip, or a manual TikTok/Instagram link.
sealed class FeedItem {
  const FeedItem();
  String get key;
}

class ClipItem extends FeedItem {
  const ClipItem(this.clip, {this.manualUrl});
  final Clip clip;

  /// Set when this clip came from a manually added YouTube link.
  final String? manualUrl;
  @override
  String get key => manualUrl ?? clip.id;
}

class LinkItem extends FeedItem {
  const LinkItem(this.link);
  final ParsedLink link;
  @override
  String get key => link.url!;
}

FeedItem itemForLink(ParsedLink l) => l.platform == 'youtube'
    ? ClipItem(Clip(id: l.ytId!, channel: -1, seconds: 0, title: ''), manualUrl: l.url)
    : LinkItem(l);

/// Vertical clip feed. A single [ClipPlayer] sits behind the pages and is shown only
/// on the settled current page; pages draw the thumbnail, text and gesture layer.
class ReelsPage extends StatefulWidget {
  const ReelsPage({
    super.key,
    required this.index,
    required this.player,
    required this.store,
    required this.makeSource,
    this.manualLinks = const [],
    this.thumbnailBuilder,
    this.onOpenFilters,
    this.overlayTrailing,
    this.onClipCounted,
    this.onEnded,
    this.onLongPress,
    this.rate = 1.0,
  });

  final FeedIndex index;
  final ClipPlayer player;
  final ReelsStore store;
  final ClipSource Function() makeSource;
  final List<ParsedLink> manualLinks;
  final Widget Function(Clip clip)? thumbnailBuilder;
  final VoidCallback? onOpenFilters;

  /// Extra control in the overlay's meta row (Task 7: speed button).
  final Widget? overlayTrailing;

  /// Called with today's clip count each time a clip counts as watched.
  final void Function(int todayCount)? onClipCounted;

  /// What to do when a clip ends. Default: replay it.
  final Future<void> Function(ReelsPageState page)? onEnded;

  final void Function(ReelsPageState page, FeedItem item)? onLongPress;

  /// Playback speed, re-applied to every clip (YouTube resets it per video).
  final double rate;

  @override
  State<ReelsPage> createState() => ReelsPageState();
}

class ReelsPageState extends State<ReelsPage> with WidgetsBindingObserver {
  final _pages = PageController();
  final _items = <FeedItem>[];
  final _random = Random();
  late ClipSource _source;
  late List<ParsedLink> _links;
  late final StreamSubscription<PlayerEvent> _sub;
  Timer? _seenTimer, _heartTimer, _errorTimer;
  int _current = 0;
  bool _playing = false;
  bool _scrolling = false;
  bool _loading = false;
  bool _heart = false;
  bool _loadFailed = false;
  int _generation = 0;
  int _errorsInARow = 0;

  /// YouTube codes meaning "this video can't be embedded" (permanent): remember them as watched.
  static const _permanentErrors = {100, 101, 150, 152};

  List<FeedItem> get items => _items;
  int get current => _current;
  ClipPlayer get player => widget.player;

  @override
  void initState() {
    super.initState();
    _sub = widget.player.events.listen(_onEvent);
    WidgetsBinding.instance.addObserver(this);
    restart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // No background playback (YouTube terms): pause whenever the app leaves the foreground.
    if (state != AppLifecycleState.resumed) widget.player.pause();
  }

  @override
  void dispose() {
    _seenTimer?.cancel();
    _heartTimer?.cancel();
    _errorTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _sub.cancel();
    _pages.dispose();
    super.dispose();
  }

  /// Rebuilds the feed from scratch (after filters change, history cleared, …).
  Future<void> restart() async {
    final gen = ++_generation; // results of an older load are dropped
    _source = widget.makeSource();
    _links = [...widget.manualLinks.where((l) => !_source.seen.contains(l.url))]..shuffle(_random);
    _loading = false;
    _errorsInARow = 0;
    setState(() {
      _items.clear();
      _current = 0;
      _playing = false;
      _loadFailed = false;
    });
    if (_pages.hasClients) _pages.jumpToPage(0);
    await _loadMore();
    if (gen == _generation && _items.isNotEmpty) _activate(0);
  }

  Future<void> _loadMore() async {
    if (_loading || _source.exhausted) return;
    _loading = true;
    final gen = _generation;
    try {
      final clips = await _source.next(6);
      if (gen != _generation) return;
      final batch = <FeedItem>[for (final c in clips) ClipItem(c)];
      for (var i = batch.length; i >= 0 && _links.isNotEmpty; i--) {
        if (_random.nextDouble() < .25) batch.insert(i, itemForLink(_links.removeLast()));
      }
      if (batch.isEmpty && _links.isNotEmpty) batch.add(itemForLink(_links.removeLast()));
      if (mounted) {
        setState(() {
          _items.addAll(batch);
          _loadFailed = false;
        });
      }
    } catch (e) {
      if (gen != _generation || !mounted) return;
      if (_items.isEmpty) {
        setState(() => _loadFailed = true);
      } else {
        _toast('تعذّر تحميل مقاطع إضافية. تحقق من الاتصال.');
      }
    } finally {
      if (gen == _generation) _loading = false;
    }
  }

  void _activate(int i) {
    _seenTimer?.cancel();
    final item = _items[i];
    setState(() => _playing = false);
    if (item is ClipItem) {
      widget.player.load(item.clip.id).catchError((_) {}); // player errors arrive as events
    } else {
      widget.player.pause();
    }
    _seenTimer = Timer(const Duration(seconds: 1), () async {
      if (!mounted || _current != i) return;
      _source.markSeen(item.key);
      await widget.store.markSeen(item.key);
      final count = await widget.store.bumpToday();
      widget.onClipCounted?.call(count);
    });
    if (i >= _items.length - 3) _loadMore();
  }

  void _onEvent(PlayerEvent e) {
    if (!mounted) return;
    switch (e.kind) {
      case PlayerEventKind.playing:
        _errorsInARow = 0;
        if (widget.rate != 1.0) widget.player.setRate(widget.rate); // YouTube resets speed per video
        setState(() => _playing = true);
      case PlayerEventKind.paused:
        setState(() => _playing = false);
      case PlayerEventKind.ended:
        if (widget.onEnded != null) {
          widget.onEnded!(this);
        } else {
          widget.player.seekToStart().then((_) => widget.player.play());
        }
      case PlayerEventKind.error:
        _seenTimer?.cancel(); // a clip that never played wasn't watched
        final i = _current;
        if (i < _items.length && _permanentErrors.contains(e.code)) {
          _source.markSeen(_items[i].key);
          widget.store.markSeen(_items[i].key);
        }
        _errorsInARow++;
        _errorTimer?.cancel();
        if (_errorsInARow >= 3) {
          // Something is wrong with the player or the network, not with one clip: stop skipping.
          _toast('تعذّر تشغيل المقاطع الآن. تحقق من الاتصال ثم اسحب للمحاولة مجددًا.');
          return;
        }
        _toast('هذا المقطع غير متاح، ننتقل للتالي');
        _errorTimer = Timer(const Duration(milliseconds: 900), () {
          if (mounted && _current == i) next();
        });
    }
  }

  ClipSource get source => _source;

  /// Drops upcoming (not yet shown) items matching [test]; advances if the current one matches.
  void removeUpcoming(bool Function(FeedItem item) test) {
    final currentMatches = _current < _items.length && test(_items[_current]);
    setState(() {
      for (var i = _items.length - 1; i > _current; i--) {
        if (test(_items[i])) _items.removeAt(i);
      }
    });
    if (_items.length - _current < 4) _loadMore();
    if (currentMatches) next();
  }

  /// Puts [clip] right after the current page and moves to it (search results).
  void playNext(Clip clip) {
    setState(() => _items.insert(_current + 1, ClipItem(clip)));
    next();
  }

  /// Moves to the next page (used for errors, "next" end behavior, hidden clips).
  void next() {
    if (_pages.hasClients && _current + 1 < _items.length + (_source.exhausted ? 1 : 0)) {
      _pages.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(milliseconds: 2600)));
  }

  Future<void> _togglePlay() async => _playing ? widget.player.pause() : widget.player.play();

  Future<void> _save(FeedItem item) async {
    final data = switch (item) {
      ClipItem(:final clip) => {'id': clip.id, 'title': clip.title, 'channel': clip.channel, 'seconds': clip.seconds},
      LinkItem(:final link) => link.toJson(),
    };
    await widget.store.save(SavedItem(key: '${item is ClipItem ? 'clip' : 'link'}:${item.key}', kind: item is ClipItem ? 'clip' : 'link', data: data, at: DateTime.now()));
    setState(() => _heart = true);
    _heartTimer?.cancel();
    _heartTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _heart = false);
    });
  }

  String _scholarOf(Clip c) => c.channel < 0 ? 'مقطع أضفته' : widget.index.scholarOf(c);
  String _channelOf(Clip c) => c.channel < 0 ? 'يوتيوب' : widget.index.channels[c.channel].name;

  @override
  Widget build(BuildContext context) {
    final currentIsClip = _current < _items.length && _items[_current] is ClipItem;
    final showVideo = currentIsClip && _playing && !_scrolling;
    // The player layer stays mounted even when there are no pages, so it never re-initializes.
    final Widget? emptyState = _items.isNotEmpty
        ? null
        : _loadFailed
            ? _MessagePage(
                text: 'تعذّر تحميل المقاطع. تحقق من اتصالك بالإنترنت ثم أعد المحاولة.',
                action: 'إعادة المحاولة',
                onAction: restart,
              )
            : _source.exhausted
                ? _EndPage(onOpenFilters: widget.onOpenFilters)
                : null;
    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: Colors.black)),
        Positioned.fill(
          child: AnimatedOpacity(
            opacity: showVideo ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: IgnorePointer(child: widget.player.view()),
          ),
        ),
        NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollStartNotification && n.dragDetails != null && !_scrolling) {
              setState(() => _scrolling = true);
            } else if (n is ScrollEndNotification && _scrolling) {
              setState(() => _scrolling = false);
            }
            return false;
          },
          child: PageView.builder(
            controller: _pages,
            scrollDirection: Axis.vertical,
            itemCount: _items.length + (_source.exhausted ? 1 : 0),
            onPageChanged: (i) {
              _current = i;
              if (i < _items.length) _activate(i);
              setState(() {});
            },
            itemBuilder: (context, i) {
              if (i >= _items.length) return _EndPage(onOpenFilters: widget.onOpenFilters);
              final item = _items[i];
              final active = i == _current;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (item case ClipItem(:final clip) when !(active && showVideo))
                    widget.thumbnailBuilder?.call(clip) ?? Image.network(clip.thumbnail, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox()),
                  if (item is LinkItem && active)
                    Positioned(top: 0, left: 0, right: 0, bottom: MediaQuery.sizeOf(context).height * .26, child: _LinkEmbed(item.link)),
                  Positioned.fill(
                    top: item is LinkItem ? MediaQuery.sizeOf(context).height * .74 : 0,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: item is ClipItem ? _togglePlay : null,
                      onDoubleTap: () => _save(item),
                      onLongPress: widget.onLongPress == null ? null : () => widget.onLongPress!(this, item),
                    ),
                  ),
                  if (active && item is ClipItem && !_playing && !_scrolling)
                    const IgnorePointer(child: Center(child: Icon(Icons.play_arrow_rounded, size: 64, color: Color(0xCCF1EBDD)))),
                  if (active && _heart)
                    const IgnorePointer(child: Center(child: Icon(Icons.favorite, size: 96, color: AppColors.brass))),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: switch (item) {
                      ClipItem(:final clip) => ClipOverlay(
                          title: clip.title,
                          scholar: _scholarOf(clip),
                          channel: _channelOf(clip),
                          youtubeUrl: clip.youtubeUrl,
                          progress: active ? widget.player.progress : null,
                          trailing: active ? widget.overlayTrailing : null,
                        ),
                      LinkItem(:final link) => ClipOverlay(
                          title: '',
                          scholar: platformNames[link.platform] ?? '',
                          channel: 'مقطع أضفته',
                        ),
                    },
                  ),
                ],
              );
            },
          ),
        ),
        ?emptyState,
      ],
    );
  }
}

class _EndPage extends StatelessWidget {
  const _EndPage({this.onOpenFilters});
  final VoidCallback? onOpenFilters;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppColors.ink,
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('شاهدت كل المقاطع المتاحة لهذا الاختيار. تُضاف مقاطع جديدة كل يوم.',
                  style: TextStyle(fontSize: 17, height: 1.8)),
              const SizedBox(height: 20),
              if (onOpenFilters != null) FilledButton(onPressed: onOpenFilters, child: const Text('اختيار مشايخ آخرين')),
            ],
          ),
        ),
      );
}

class _LinkEmbed extends StatefulWidget {
  const _LinkEmbed(this.link);
  final ParsedLink link;
  @override
  State<_LinkEmbed> createState() => _LinkEmbedState();
}

class _LinkEmbedState extends State<_LinkEmbed> {
  late final WebViewController _web = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(Colors.black)
    ..loadRequest(Uri.parse(widget.link.embed!));

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _web);
}

class _MessagePage extends StatelessWidget {
  const _MessagePage({required this.text, required this.action, required this.onAction});
  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppColors.ink,
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(text, style: const TextStyle(fontSize: 17, height: 1.8)),
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(action)),
            ],
          ),
        ),
      );
}
