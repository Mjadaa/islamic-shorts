import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/core/arabic.dart';
import 'package:islamic_shorts/core/report.dart';
import 'package:islamic_shorts/core/update_check.dart';
import 'package:islamic_shorts/feed/feed_api.dart';
import 'package:islamic_shorts/feed/models.dart';
import 'package:islamic_shorts/links/parse_link.dart';
import 'package:islamic_shorts/reels/search.dart';

class _Feed implements ClipFeed {
  @override
  Future<List<Clip>> recent() async => [];
  @override
  Future<List<Clip>> shard(String file) async => file == 's0'
      ? const [Clip(id: 'w', channel: 0, seconds: 60, title: 'حكم صلاة الوتر'), Clip(id: 'x', channel: 0, seconds: 60, title: 'فضل الصيام')]
      : const [Clip(id: 'y', channel: 0, seconds: 60, title: 'صلاةُ الوتر بعد الفجر #shorts')];
}

void main() {
  group('normalizeAr (same rules as the collector)', () {
    test('variants', () {
      expect(normalizeAr('عبدالعزيز'), normalizeAr('عبد العزيز'));
      expect(normalizeAr('حُكمُ الصّلاةِ #shorts'), normalizeAr('حكم الصلاة'));
      expect(normalizeAr('ابن باز'), normalizeAr('بن باز'));
      expect(normalizeAr('إحسان'), normalizeAr('احسان'));
      expect(normalizeAr('حكم الصلاة!!'), 'حكم الصلاه');
    });
  });

  test('search finds titles containing every query word', () async {
    final index = FeedIndex(
      updated: DateTime.utc(2026), total: 3,
      scholars: const [Scholar('أ', 3)], channels: const [Channel('UC0', 'ق', 0)], topics: const [],
      shards: const [ShardMeta('s0', 2, {0: 2}, {}), ShardMeta('s1', 1, {0: 1}, {})],
    );
    final search = ClipSearch(_Feed(), index);
    expect((await search.query('الوتر')).map((c) => c.id).toSet(), {'w', 'y'});
    expect((await search.query('صلاه الوتر')).map((c) => c.id).toSet(), {'w', 'y'});
    expect(await search.query('الزكاة'), isEmpty);
    expect(await search.query('   '), isEmpty);
  });

  group('parseLink (same cases as v1)', () {
    test('tiktok full link', () {
      final r = parseLink('https://www.tiktok.com/@x/video/7312345678901234567?lang=ar');
      expect(r.platform, 'tiktok');
      expect(r.embed, 'https://www.tiktok.com/player/v1/7312345678901234567?rel=0&description=0');
    });
    test('tiktok short link rejected', () {
      expect(parseLink('https://vm.tiktok.com/ZM123/').error, 'الرابط المختصر من تيك توك لا يعمل هنا. افتحه في المتصفح وانسخ الرابط الكامل.');
    });
    test('instagram reels', () {
      expect(parseLink('https://www.instagram.com/reels/C1aBcD_ef/').embed, 'https://www.instagram.com/reel/C1aBcD_ef/embed/');
    });
    test('youtube shorts and youtu.be', () {
      expect(parseLink('https://youtube.com/shorts/dQw4w9WgXcQ?si=1').ytId, 'dQw4w9WgXcQ');
      expect(parseLink('https://youtu.be/dQw4w9WgXcQ').ytId, 'dQw4w9WgXcQ');
    });
    test('garbage and other hosts', () {
      expect(parseLink('hello').error, 'هذا ليس رابطًا صحيحًا.');
      expect(parseLink('https://example.com/x').error, 'الروابط المدعومة: تيك توك، إنستغرام، يوتيوب.');
    });
  });

  test('report uri', () {
    final uri = reportUri(const Clip(id: 'abc', channel: 0, seconds: 60, title: 'عنوان'), 'قناة');
    expect(uri.host, 'github.com');
    expect(uri.path, '/Mjadaa/islamic-shorts/issues/new');
    expect(uri.queryParameters['title'], 'بلاغ عن مقطع: abc');
    expect(uri.queryParameters['body'], contains('https://www.youtube.com/watch?v=abc'));
    expect(uri.queryParameters['body'], contains('قناة'));
  });

  test('a release published after an earlier check is found on the next app start', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var latest = 'v2.0.6';
    final client = MockClient((req) async => http.Response(
          jsonEncode({'tag_name': latest, 'html_url': 'https://page', 'assets': []}),
          200,
        ));
    final check = UpdateCheck(client, prefs);
    final t0 = DateTime(2026, 11, 27, 17, 55);
    expect(await check.check(current: '2.0.6', now: t0), isNull);
    latest = 'v2.0.8'; // published 40 minutes later
    final found = await check.check(current: '2.0.6', now: t0.add(const Duration(minutes: 40)));
    expect(found?.version, '2.0.8');
  });

  group('pickApk', () {
    const assets = [
      {'name': 'islamic-shorts-2.0.5-arm64.apk', 'browser_download_url': 'https://x/arm64.apk'},
      {'name': 'islamic-shorts-2.0.5.apk', 'browser_download_url': 'https://x/universal.apk'},
    ];
    test('arm64 phones get the small arm64 APK', () {
      expect(pickApk(assets, ['arm64-v8a', 'armeabi-v7a']), 'https://x/arm64.apk');
    });
    test('other phones get the universal APK', () {
      expect(pickApk(assets, ['armeabi-v7a']), 'https://x/universal.apk');
    });
    test('release without APKs → null', () {
      expect(pickApk(const [], ['arm64-v8a']), isNull);
    });
  });

  test('version comparison', () {
    expect(isNewer('v2.0.14', '2.0.9'), isTrue);
    expect(isNewer('v2.0.9', '2.0.9'), isFalse);
    expect(isNewer('v1.0.2', '2.0.3'), isFalse);
    expect(isNewer('garbage', '2.0.3'), isFalse);
  });
}
