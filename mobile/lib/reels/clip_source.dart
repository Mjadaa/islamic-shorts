import 'dart:math';

import '../feed/feed_api.dart';
import '../feed/models.dart';
import 'filters.dart';

/// Hands out unwatched clips in random order (or newest first), respecting the
/// scholar/topic filters and hidden clips/channels. Port of v1's source.js.
///
/// Shards are chosen at random weighted by how many matching clips they hold,
/// each shard is downloaded at most once per session, and nothing is returned twice.
class ClipSource {
  ClipSource({
    required this.api,
    required this.index,
    required this.filters,
    required this.seen,
    required Set<String> hiddenClips,
    required Set<String> hiddenChannelIds,
    Random? random,
  })  : _random = random ?? Random(),
        _hiddenClips = hiddenClips,
        _hiddenChannelIds = hiddenChannelIds;

  final ClipFeed api;
  final FeedIndex index;
  final ReelFilters filters;

  /// The sets below are the caller's own (not copies), so watched/hidden items
  /// stay excluded when the feed is rebuilt with a new source.
  final Set<String> seen;
  final Set<String> _hiddenClips;
  final Set<String> _hiddenChannelIds;
  final Random _random;

  final _queued = <String>{};
  final _buffer = <Clip>[];
  final _usedShards = <int>{};
  bool _recentLoaded = false;
  bool _exhausted = false;

  bool get exhausted => _exhausted;

  /// Stop offering a channel's clips from now on (already-buffered ones included).
  void hideChannel(String channelId) => _hiddenChannelIds.add(channelId);

  void hideClip(String id) => _hiddenClips.add(id);

  /// Record a watched clip so this and later sources never offer it again.
  void markSeen(String id) => seen.add(id);

  bool _matches(Clip c) {
    if (c.channel >= index.channels.length || _hiddenChannelIds.contains(index.channels[c.channel].id)) return false;
    final scholar = index.channels[c.channel].scholar;
    if (filters.scholars.isNotEmpty && !filters.scholars.contains(scholar)) return false;
    if (filters.topics.isNotEmpty && !c.topics.any(filters.topics.contains)) return false;
    return !seen.contains(c.id) && !_hiddenClips.contains(c.id) && !_queued.contains(c.id);
  }

  int _weight(ShardMeta s) {
    int sum(Map<int, int> counts, Set<int> selected) =>
        selected.isEmpty ? s.count : selected.fold(0, (a, k) => a + (counts[k] ?? 0));
    final byScholar = sum(s.scholars, filters.scholars);
    if (filters.topics.isEmpty) return byScholar;
    return min(byScholar, sum(s.topics, filters.topics));
  }

  int _pickShard() {
    final open = <(int, int)>[
      for (var i = 0; i < index.shards.length; i++)
        if (!_usedShards.contains(i) && _weight(index.shards[i]) > 0) (i, _weight(index.shards[i])),
    ];
    if (open.isEmpty) return -1;
    var r = _random.nextDouble() * open.fold<int>(0, (a, e) => a + e.$2);
    for (final (i, w) in open) {
      r -= w;
      if (r <= 0) return i;
    }
    return open.last.$1;
  }

  Future<void> _fill() async {
    if (filters.newestFirst && !_recentLoaded) {
      _recentLoaded = true;
      try {
        final recent = (await api.recent()).where(_matches).toList()..sort((a, b) => b.day.compareTo(a.day));
        _buffer.addAll(recent);
      } catch (_) {
        // recent.json missing or unreachable: fall back to random shards
      }
    }
    while (_buffer.isEmpty) {
      final i = _pickShard();
      if (i < 0) return;
      final rows = await api.shard(index.shards[i].file); // throws → shard stays available for a retry
      _usedShards.add(i);
      _buffer.addAll(rows.where(_matches).toList()..shuffle(_random));
    }
  }

  /// Up to [n] clips; fewer (possibly none) once everything matching has been handed out.
  Future<List<Clip>> next(int n) async {
    final out = <Clip>[];
    while (out.length < n) {
      if (_buffer.isEmpty) await _fill();
      if (_buffer.isEmpty) {
        _exhausted = true;
        break;
      }
      final c = _buffer.removeAt(0);
      if (!_matches(c)) continue; // watched/hidden since it was buffered
      _queued.add(c.id);
      out.add(c);
    }
    return out;
  }
}
