import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme.dart';
import '../feed/feed_api.dart';
import '../feed/models.dart';
import '../links/parse_link.dart';
import '../settings/reels_settings.dart';
import '../store/local_store.dart';
import 'actions_sheet.dart';
import 'clip_player.dart';
import 'clip_source.dart';
import 'filter_sheet.dart';
import 'filters.dart';
import 'reels_page.dart';
import 'search.dart';
import 'search_page.dart';

const manualLinksKey = 'links.manual';

List<ParsedLink> loadManualLinks(SharedPreferences prefs) => [
      for (final s in prefs.getStringList(manualLinksKey) ?? const <String>[])
        ParsedLink.fromJson(jsonDecode(s) as Map<String, dynamic>),
    ];

/// The reels tab: feed + top bar (filters, search, settings), speed button,
/// end behavior, long-press actions and the break reminder.
class ReelsTab extends StatefulWidget {
  const ReelsTab({
    super.key,
    required this.index,
    required this.feed,
    required this.store,
    required this.player,
    required this.prefs,
    this.thumbnailBuilder,
    this.onLeave,
  });

  final FeedIndex index;
  final ClipFeed feed;
  final ReelsStore store;
  final ClipPlayer player;
  final SharedPreferences prefs;
  final Widget Function(Clip clip)? thumbnailBuilder;

  /// «إغلاق المقاطع» in the break reminder (e.g. switch to the Today tab).
  final VoidCallback? onLeave;

  @override
  State<ReelsTab> createState() => ReelsTabState();
}

class ReelsTabState extends State<ReelsTab> {
  /// Plays [clip] next (from search or the Saved tab).
  void playClip(Clip clip) => _page.currentState?.playNext(clip);

  final _page = GlobalKey<ReelsPageState>();
  late ReelsSettings _settings = ReelsSettings.load(widget.prefs);
  late ReelFilters _filters = FiltersRepo(widget.prefs).load(widget.index);
  late double _rate = _settings.defaultRate;
  late final ClipSearch _search = ClipSearch(widget.feed, widget.index);
  Set<String>? _seen;
  Set<String> _hiddenClips = {}, _hiddenChannels = {};

  @override
  void initState() {
    super.initState();
    _loadLocal();
  }

  Future<void> _loadLocal() async {
    final seen = {...await widget.store.seenIds()};
    final hc = await widget.store.hiddenClips();
    final hch = await widget.store.hiddenChannels();
    if (!mounted) return;
    setState(() {
      _seen = seen;
      _hiddenClips = {...hc};
      _hiddenChannels = {...hch};
    });
  }

  ClipSource _makeSource() => ClipSource(
        api: widget.feed,
        index: widget.index,
        filters: _filters,
        seen: _seen!,
        hiddenClips: _hiddenClips,
        hiddenChannelIds: _hiddenChannels,
      );

  Future<void> _openFilters() async {
    final f = await showFilterSheet(context, widget.index, _filters);
    if (f == null) return;
    await FiltersRepo(widget.prefs).save(f, widget.index);
    setState(() => _filters = f);
    await _page.currentState?.restart();
  }

  Future<void> _openSearch() async {
    final clip = await Navigator.push<Clip>(
      context,
      MaterialPageRoute(builder: (_) => SearchPage(search: _search, index: widget.index)),
    );
    if (clip != null) _page.currentState?.playNext(clip);
  }

  Future<void> _openSettings() async {
    widget.player.pause();
    final restart = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ReelsSettingsPage(prefs: widget.prefs, store: widget.store, index: widget.index)),
    );
    setState(() {
      _settings = ReelsSettings.load(widget.prefs);
      _rate = _settings.defaultRate;
    });
    if (restart == true) {
      await _loadLocal();
      await _page.currentState?.restart();
    }
  }

  void _cycleRate() {
    final next = reelRates[(reelRates.indexOf(_rate) + 1) % reelRates.length];
    setState(() => _rate = next);
    widget.player.setRate(next);
  }

  Future<void> _onCounted(int count) async {
    final every = _settings.breakAfter;
    if (every <= 0 || count % every != 0 || !mounted) return;
    await widget.player.pause();
    if (!mounted) return;
    final keepGoing = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text('شاهدت $count مقطعًا اليوم. خذ استراحة؟', style: const TextStyle(fontSize: 17, height: 1.7)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إغلاق المقاطع')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('متابعة')),
        ],
      ),
    );
    if (keepGoing == true) {
      await widget.player.play();
    } else {
      widget.onLeave?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_seen == null) return const ColoredBox(color: Colors.black);
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        ReelsPage(
          key: _page,
          index: widget.index,
          player: widget.player,
          store: widget.store,
          makeSource: _makeSource,
          manualLinks: loadManualLinks(widget.prefs).where((l) => !_seen!.contains(l.url)).toList(),
          thumbnailBuilder: widget.thumbnailBuilder,
          onOpenFilters: _openFilters,
          rate: _rate,
          onClipCounted: _onCounted,
          onEnded: (page) async {
            if (_settings.loop) {
              await widget.player.seekToStart();
              await widget.player.play();
            } else {
              page.next();
            }
          },
          onLongPress: (page, item) => showClipActions(context, page, item, store: widget.store, index: widget.index),
          overlayTrailing: TextButton(
            onPressed: _cycleRate,
            style: TextButton.styleFrom(foregroundColor: AppColors.paper, minimumSize: const Size(48, 36)),
            child: Text(rateLabel(_rate), style: const TextStyle(fontSize: 13)),
          ),
        ),
        Positioned(
          top: top + 10,
          left: 12,
          right: 12,
          child: Row(
            children: [
              _Pill(label: filterLabel(widget.index, _filters), onTap: _openFilters),
              const Spacer(),
              _Round(icon: Icons.search, label: 'بحث', onTap: _openSearch),
              const SizedBox(width: 8),
              _Round(icon: Icons.tune, label: 'إعدادات المقاطع', onTap: _openSettings),
            ],
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0x9E0F2A2B),
        shape: const StadiumBorder(side: BorderSide(color: Color(0x47F1EBDD))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              const Icon(Icons.expand_more, size: 18),
            ]),
          ),
        ),
      );
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0x9E0F2A2B),
        shape: const CircleBorder(),
        child: IconButton(icon: Icon(icon), tooltip: label, onPressed: onTap),
      );
}
