import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/feed/feed_api.dart';
import 'package:islamic_shorts/feed/models.dart';
import 'package:islamic_shorts/reels/clip_source.dart';
import 'package:islamic_shorts/reels/filters.dart';

class FakeFeed implements ClipFeed {
  FakeFeed(this.shards, this.recentRows);
  final Map<String, List<Clip>> shards;
  final List<Clip> recentRows;
  int shardCalls = 0;

  @override
  Future<List<Clip>> shard(String file) async {
    shardCalls++;
    return shards[file]!;
  }

  @override
  Future<List<Clip>> recent() async => recentRows;
}

class _NoRecent implements ClipFeed {
  _NoRecent(this.inner);
  final FakeFeed inner;
  @override
  Future<List<Clip>> shard(String file) => inner.shard(file);
  @override
  Future<List<Clip>> recent() async => throw Exception('HTTP 404 for recent.json');
}

Clip clip(String id, int ch, {int day = 0, List<int> topics = const []}) =>
    Clip(id: id, channel: ch, seconds: 60, title: id, day: day, topics: topics);

late FeedIndex index;
late FakeFeed feed;

void setUpFeed() {
  final s0 = [for (var i = 0; i < 10; i++) clip('a$i', 0, day: 20240100 + i)];
  final s1 = [for (var i = 0; i < 10; i++) clip('b$i', 1, day: 20250100 + i, topics: i.isEven ? [0] : [])];
  final s2 = [for (var i = 0; i < 10; i++) clip('c$i', 2, day: 20230100 + i, topics: [1])];
  feed = FakeFeed({'s0': s0, 's1': s1, 's2': s2}, [...s1, ...s0, ...s2]..sort((a, b) => b.day.compareTo(a.day)));
  index = FeedIndex(
    updated: DateTime.utc(2026),
    total: 30,
    scholars: const [Scholar('أ', 10), Scholar('ب', 10), Scholar('ج', 10)],
    channels: const [Channel('UC0', 'ق0', 0), Channel('UC1', 'ق1', 1), Channel('UC2', 'ق2', 2)],
    topics: const [Topic('الصلاة', 5), Topic('الصيام', 10)],
    shards: const [
      ShardMeta('s0', 10, {0: 10}, {}),
      ShardMeta('s1', 10, {1: 10}, {0: 5}),
      ShardMeta('s2', 10, {2: 10}, {1: 10}),
    ],
  );
}

ClipSource source({Set<int> scholars = const {}, Set<int> topics = const {}, bool newest = false, Set<String> seen = const {}, Set<String> hiddenClips = const {}, Set<String> hiddenChannels = const {}}) =>
    ClipSource(
      api: feed,
      index: index,
      filters: ReelFilters(scholars: scholars, topics: topics, newestFirst: newest),
      seen: {...seen},
      hiddenClips: hiddenClips,
      hiddenChannelIds: hiddenChannels,
      random: Random(1),
    );

Future<List<Clip>> drain(ClipSource s) async {
  final all = <Clip>[];
  for (var i = 0; i < 20; i++) {
    all.addAll(await s.next(5));
  }
  return all;
}

void main() {
  setUp(setUpFeed);

  test('only selected scholars', () async {
    final all = await drain(source(scholars: {0}));
    expect(all.length, 10);
    expect(all.every((c) => c.channel == 0), isTrue);
    expect(feed.shardCalls, 1); // shards without the scholar are never downloaded
  });

  test('topic filter', () async {
    final all = await drain(source(topics: {0}));
    expect(all.map((c) => c.id).toSet(), {'b0', 'b2', 'b4', 'b6', 'b8'});
  });

  test('seen, hidden clips and hidden channels never returned, no duplicates', () async {
    final s = source(seen: {'a1'}, hiddenClips: {'b2'}, hiddenChannels: {'UC2'});
    final all = await drain(s);
    final ids = all.map((c) => c.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(ids, isNot(contains('a1')));
    expect(ids, isNot(contains('b2')));
    expect(ids.any((id) => id.startsWith('c')), isFalse);
    expect(ids.length, 18);
    expect(s.exhausted, isTrue);
  });

  test('newest first comes from recent, filtered, in day order', () async {
    final s = source(newest: true, hiddenChannels: {'UC1'}, seen: {'a9'});
    final first = await s.next(3);
    expect(first.map((c) => c.id), ['a8', 'a7', 'a6']);
  });

  test('newest first falls back to random shards when recent.json is missing', () async {
    final broken = _NoRecent(feed);
    final s = ClipSource(
      api: broken,
      index: index,
      filters: const ReelFilters(scholars: {0}, newestFirst: true),
      seen: {},
      hiddenClips: <String>{},
      hiddenChannelIds: <String>{},
      random: Random(1),
    );
    expect((await s.next(3)).length, 3);
  });

  test('nothing left → empty and exhausted', () async {
    final s = source(scholars: {2}, topics: {0});
    expect(await s.next(5), isEmpty);
    expect(s.exhausted, isTrue);
  });
}
