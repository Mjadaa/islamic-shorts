import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:islamic_shorts/content/content_api.dart';
import 'package:islamic_shorts/prayer/models.dart';
import 'package:islamic_shorts/today/today_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const base = 'https://example.test/v1/content/';
String fx(String n) => File('test/fixtures/$n').readAsStringSync();

Map<String, String> routes() {
  final m = jsonDecode(fx('manifest.json')) as Map<String, dynamic>;
  final r = <String, String>{'manifest.json': fx('manifest.json'), 'tadabbur/1.json': fx('tadabbur_1.json')};
  for (final s in m['hadith']['shards'] as List) {
    r[s['file'] as String] = fx('hadith_000.json');
  }
  for (final t in ['poster', 'fatwa']) {
    for (final s in m['islamhouse'][t]['shards'] as List) {
      r[s['file'] as String] = fx('ih_$t.json');
    }
  }
  m['tadabbur']['surahs'] = [1];
  r['manifest.json'] = jsonEncode(m);
  return r;
}

ContentApi api(Directory cache, {bool offline = false, bool hadithDown = false}) {
  final r = routes();
  if (hadithDown) r.removeWhere((k, _) => k.startsWith('hadith/'));
  return ContentApi(
    base: base,
    cacheDir: cache,
    client: MockClient((req) async {
      if (offline) throw const SocketException('offline');
      final b = r[req.url.toString().replaceFirst(base, '')];
      return b == null ? http.Response('nf', 404) : http.Response.bytes(utf8.encode(b), 200);
    }),
  );
}

void main() {
  late Directory cache;
  late SharedPreferences prefs;
  setUp(() async {
    cache = Directory.systemTemp.createTempSync('today');
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  tearDown(() => cache.deleteSync(recursive: true));

  final hadithIds = [for (final h in jsonDecode(fx('hadith_000.json')) as List) (h['id'] as num).toInt()];

  test('picks once per day and returns the same items all day, even offline', () async {
    final seen = <String>{};
    final day = DateTime(2026, 11, 27, 9);
    final first = await TodayPicker(prefs, seen, clock: () => day).pick(api(cache));
    expect(first.hadith, isNotNull);
    expect(first.tadabbur, isNotNull);
    expect(first.poster, isNotNull);
    expect(first.fatwa, isNotNull);
    expect(seen, contains(first.hadith!.key));
    final again = await TodayPicker(prefs, seen, clock: () => day.add(const Duration(hours: 8))).pick(api(cache, offline: true));
    expect(again.hadith!.id, first.hadith!.id);
    expect(again.poster!.id, first.poster!.id);
  });

  test('never repeats a seen hadith; a new day brings a new one', () async {
    final seen = {for (final id in hadithIds.take(1)) 'hadith:$id'};
    final d1 = await TodayPicker(prefs, seen, clock: () => DateTime(2026, 11, 27)).pick(api(cache));
    expect(d1.hadith!.id, isNot(hadithIds.first));
    final d2 = await TodayPicker(prefs, seen, clock: () => DateTime(2026, 11, 28)).pick(api(cache));
    expect(d2.hadith!.id, isNot(d1.hadith!.id));
    expect(d2.hadith!.id, isNot(hadithIds.first));
  });

  test('everything seen → no hadith card instead of a repeat', () async {
    final seen = {for (final id in hadithIds) 'hadith:$id'};
    final d = await TodayPicker(prefs, seen, clock: () => DateTime(2026, 11, 27)).pick(api(cache));
    expect(d.hadith, isNull);
  });

  test('azkar of the time follow prayer times', () {
    final day = PrayerDay(date: DateTime(2026, 11, 27), hijri: '', tz: 'Asia/Hebron', times: {
      Prayer.fajr: DateTime(2026, 11, 27, 4, 52),
      Prayer.sunrise: DateTime(2026, 11, 27, 6, 18),
      Prayer.dhuhr: DateTime(2026, 11, 27, 11, 27),
      Prayer.asr: DateTime(2026, 11, 27, 14, 17),
      Prayer.maghrib: DateTime(2026, 11, 27, 16, 40),
      Prayer.isha: DateTime(2026, 11, 27, 18, 1),
    });
    expect(azkarFor(DateTime(2026, 11, 27, 7), day), AzkarTime.morning);
    expect(azkarFor(DateTime(2026, 11, 27, 15), day), AzkarTime.evening);
    expect(azkarFor(DateTime(2026, 11, 27, 13), day), isNull);
    expect(azkarFor(DateTime(2026, 11, 27, 8), null), AzkarTime.morning);
    expect(azkarFor(DateTime(2026, 11, 27, 22), null), isNull);
  });

  test('a category that fails to load is not locked in for the day', () async {
    final seen = <String>{};
    final day = DateTime(2026, 11, 27, 9);
    final first = await TodayPicker(prefs, seen, clock: () => day).pick(api(cache, hadithDown: true));
    expect(first.hadith, isNull);
    final retry = await TodayPicker(prefs, seen, clock: () => day.add(const Duration(minutes: 5))).pick(api(cache));
    expect(retry.hadith, isNotNull);
  });
}
