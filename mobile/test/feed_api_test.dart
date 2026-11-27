import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:islamic_shorts/feed/feed_api.dart';
import 'package:islamic_shorts/feed/models.dart';

const base = 'https://example.test/v1/';

final indexJson = {
  'version': 1,
  'updated': '2026-11-27T13:38:53Z',
  'total': 3,
  'max_duration_seconds': 180,
  'scholars': [
    {'name': 'ابن عثيمين', 'count': 2},
    {'name': 'ابن باز', 'count': 1},
  ],
  'channels': [
    {'id': 'UCa', 'name': 'قناة أ', 'scholar': 0},
    {'id': 'UCb', 'name': 'قناة ب', 'scholar': 1},
  ],
  'topics': [
    {'name': 'الصلاة', 'count': 1},
  ],
  'shards': [
    {
      'file': 'shards/000.json',
      'count': 3,
      'scholars': {'0': 2, '1': 1},
      'topics': {'0': 1},
    },
  ],
};

final shardJson = [
  ['vid1', 0, 60, 'حكم صلاة الوتر', 20250601, [0]],
  ['vid2', 0, 45, 'درس', 0, <int>[]],
  ['vid3', 1, 30, 'فتوى'], // v1-format row
];

http.Client client(Map<String, Object> routes, {bool offline = false}) => MockClient((req) async {
      if (offline) throw const SocketException('offline');
      final path = req.url.toString().replaceFirst(base, '');
      final body = routes[path];
      if (body == null) return http.Response('not found', 404);
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});
    });

void main() {
  late Directory cache;
  setUp(() => cache = Directory.systemTemp.createTempSync('feed'));
  tearDown(() => cache.deleteSync(recursive: true));

  test('parses the index', () async {
    final api = FeedApi(base: base, client: client({'index.json': indexJson}), cacheDir: cache);
    final r = await api.index();
    expect(r.fromCache, isFalse);
    final idx = r.value;
    expect(idx.total, 3);
    expect(idx.scholars.first.name, 'ابن عثيمين');
    expect(idx.channels[1].scholar, 1);
    expect(idx.topics.single.name, 'الصلاة');
    expect(idx.shards.single.scholars, {0: 2, 1: 1});
    expect(idx.shards.single.topics, {0: 1});
    expect(idx.updated, DateTime.utc(2026, 11, 27, 13, 38, 53));
  });

  test('parses shard rows including v1 4-field rows', () async {
    final api = FeedApi(base: base, client: client({'shards/000.json': shardJson}), cacheDir: cache);
    final clips = await api.shard('shards/000.json');
    expect(clips.map((c) => c.id), ['vid1', 'vid2', 'vid3']);
    expect(clips.first.day, 20250601);
    expect(clips.first.topics, [0]);
    expect(clips.last.day, 0);
    expect(clips.last.topics, isEmpty);
    expect(clips.last.channel, 1);
  });

  test('index falls back to the cached copy when offline', () async {
    await FeedApi(base: base, client: client({'index.json': indexJson}), cacheDir: cache).index();
    final offline = FeedApi(base: base, client: client({}, offline: true), cacheDir: cache);
    final r = await offline.index();
    expect(r.fromCache, isTrue);
    expect(r.value.total, 3);
  });

  test('offline without cache throws FeedUnavailable', () async {
    final offline = FeedApi(base: base, client: client({}, offline: true), cacheDir: cache);
    expect(offline.index(), throwsA(isA<FeedUnavailable>()));
  });

  test('older index without topics still parses', () async {
    final old = Map<String, Object>.from(indexJson)..remove('topics');
    final api = FeedApi(base: base, client: client({'index.json': old}), cacheDir: cache);
    expect((await api.index()).value.topics, isEmpty);
  });
}
