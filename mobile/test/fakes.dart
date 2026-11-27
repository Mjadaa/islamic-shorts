import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:islamic_shorts/feed/feed_api.dart';
import 'package:islamic_shorts/feed/models.dart';
import 'package:islamic_shorts/reels/clip_player.dart';
import 'package:islamic_shorts/store/local_store.dart';

class FakeClipPlayer implements ClipPlayer {
  final loads = <String>[];
  final rates = <double>[];
  var plays = 0, pauses = 0, seeks = 0;
  final _events = StreamController<PlayerEvent>.broadcast();
  final _progress = StreamController<double>.broadcast();

  void emit(PlayerEvent e) => _events.add(e);

  @override
  Stream<PlayerEvent> get events => _events.stream;
  @override
  Stream<double> get progress => _progress.stream;
  @override
  Future<void> load(String id) async => loads.add(id);
  @override
  Future<void> play() async => plays++;
  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> setRate(double r) async => rates.add(r);
  @override
  Future<void> seekToStart() async => seeks++;
  @override
  Widget view() => const SizedBox.expand();
  @override
  void dispose() {}
}

class FakeStore implements ReelsStore, SavedStore {
  final items = <String, SavedItem>{};
  final seen = <String>{};
  final savedKeys = <String>{};
  final hiddenClipIds = <String>{};
  final hiddenChannelIds = <String>{};
  var today = 0;

  @override
  Future<void> markSeen(String key) async => seen.add(key);
  @override
  Future<int> bumpToday() async => ++today;
  @override
  Future<int> todayCount() async => today;
  @override
  Future<void> save(SavedItem item) async {
    savedKeys.add(item.key);
    items[item.key] = item;
  }
  @override
  Future<void> unsave(String key) async {
    savedKeys.remove(key);
    items.remove(key);
  }
  @override
  Future<bool> isSaved(String key) async => savedKeys.contains(key);
  @override
  Future<void> hideClip(String id) async => hiddenClipIds.add(id);
  @override
  Future<void> hideChannel(String channelId) async => hiddenChannelIds.add(channelId);
  @override
  Future<void> unhideChannel(String channelId) async => hiddenChannelIds.remove(channelId);
  @override
  Future<Set<String>> seenIds() async => {...seen};
  @override
  Future<void> clearSeen() async => seen.clear();
  @override
  Future<Set<String>> hiddenClips() async => {...hiddenClipIds};
  @override
  Future<Set<String>> hiddenChannels() async => {...hiddenChannelIds};
  @override
  Future<List<SavedItem>> saved({String? kind}) async =>
      [for (final i in items.values) if (kind == null || i.kind == kind) i];
}

class ListFeed implements ClipFeed {
  ListFeed(this.clips);
  final List<Clip> clips;
  @override
  Future<List<Clip>> recent() async => const [];
  @override
  Future<List<Clip>> shard(String file) async => clips;
}

FeedIndex oneShardIndex(int count) => FeedIndex(
      updated: DateTime.utc(2026),
      total: count,
      scholars: const [Scholar('ابن عثيمين', 1), Scholar('ابن باز', 1)],
      channels: const [Channel('UC0', 'قناة أ', 0), Channel('UC1', 'قناة ب', 1)],
      topics: const [],
      shards: [ShardMeta('s0', count, const {0: 1, 1: 1}, const {})],
    );
