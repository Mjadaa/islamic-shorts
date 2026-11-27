import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:islamic_shorts/prayer/aladhan.dart';
import 'package:islamic_shorts/prayer/models.dart';
import 'package:islamic_shorts/prayer/prayer_repo.dart';

const ramallah = PrayerLocation(lat: 31.90, lng: 35.20, city: 'رام الله', countryCode: 'PS');
final fixture = File('test/fixtures/aladhan_ramallah.json').readAsStringSync();

http.Client client({bool offline = false, List<Uri>? log}) => MockClient((req) async {
      log?.add(req.url);
      if (offline) throw const SocketException('offline');
      return http.Response.bytes(utf8.encode(fixture), 200);
    });

void main() {
  setUpAll(initPrayerTimeZones);

  test('parses Aladhan days with local timezone and method', () async {
    final m = await Aladhan(client()).month(2026, 11, ramallah);
    expect(m.methodId, 23);
    final d = m.days.firstWhere((d) => d.date == DateTime(2026, 11, 27));
    expect(d.tz, 'Asia/Hebron');
    expect(d.hijri, '17 جُمادى الآخرة 1448');
    // 04:52 EET (UTC+2) → 02:52 UTC
    expect(d.times[Prayer.fajr], DateTime.utc(2026, 11, 27, 2, 52));
    expect(d.times[Prayer.maghrib], DateTime.utc(2026, 11, 27, 14, 40));
  });

  test('url uses coordinates and optional method', () {
    expect(Aladhan.monthUri(2026, 11, ramallah).toString(),
        'https://api.aladhan.com/v1/calendar/2026/11?latitude=31.9&longitude=35.2');
    expect(Aladhan.monthUri(2026, 11, ramallah, method: 4).queryParameters['method'], '4');
  });

  test('corrections and user offsets shift times', () async {
    final d = (await Aladhan(client()).month(2026, 11, ramallah)).days.first;
    final shifted = applyOffsets(d, {Prayer.fajr: 2, Prayer.isha: -1}, {Prayer.fajr: 1});
    expect(shifted.times[Prayer.fajr], d.times[Prayer.fajr]!.add(const Duration(minutes: 3)));
    expect(shifted.times[Prayer.isha], d.times[Prayer.isha]!.subtract(const Duration(minutes: 1)));
    expect(shifted.times[Prayer.dhuhr], d.times[Prayer.dhuhr]);
  });

  group('repo', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('prayer'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('caches months and works offline', () async {
      final log = <Uri>[];
      final repo = PrayerRepo(Aladhan(client(log: log)), dir);
      await repo.ensureCached(DateTime.utc(2026, 11, 27, 10), ramallah);
      expect(log, hasLength(2)); // this month and next
      final offline = PrayerRepo(Aladhan(client(offline: true)), dir);
      await offline.ensureCached(DateTime.utc(2026, 11, 27, 10), ramallah);
      expect((await offline.day(DateTime(2026, 11, 27), ramallah))!.times[Prayer.fajr], DateTime.utc(2026, 11, 27, 2, 52));
    });

    test('next prayer skips sunrise and crosses midnight', () async {
      final repo = PrayerRepo(Aladhan(client()), dir);
      await repo.ensureCached(DateTime.utc(2026, 11, 27), ramallah);
      final afterFajr = await repo.next(DateTime.utc(2026, 11, 27, 3, 0), ramallah);
      expect(afterFajr!.$1, Prayer.dhuhr); // sunrise is not a prayer
      final afterIsha = await repo.next(DateTime.utc(2026, 11, 27, 17, 0), ramallah);
      expect(afterIsha!.$1, Prayer.fajr);
      expect(afterIsha.$2, DateTime.utc(2026, 11, 28, 2, 53));
    });

    test('no data at all → null, never a made-up time', () async {
      final repo = PrayerRepo(Aladhan(client(offline: true)), dir);
      await repo.ensureCached(DateTime.utc(2026, 11, 27), ramallah);
      expect(await repo.day(DateTime(2026, 11, 27), ramallah), isNull);
      expect(await repo.next(DateTime.utc(2026, 11, 27), ramallah), isNull);
    });
  });

  test('a corrupted month file is refetched, not stuck forever', () async {
    final dir = Directory.systemTemp.createTempSync('prayer-corrupt');
    final repo = PrayerRepo(Aladhan(client()), dir);
    await repo.ensureCached(DateTime.utc(2026, 11, 27), ramallah);
    for (final f in dir.listSync().whereType<File>()) {
      f.writeAsStringSync('{"code":200,"data":[{"timi'); // cut off mid-write
    }
    final again = PrayerRepo(Aladhan(client()), dir);
    await again.ensureCached(DateTime.utc(2026, 11, 27), ramallah);
    expect((await again.day(DateTime(2026, 11, 27), ramallah))!.times[Prayer.fajr], DateTime.utc(2026, 11, 27, 2, 52));
    dir.deleteSync(recursive: true);
  });
}
