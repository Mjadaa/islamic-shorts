import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';

/// Aladhan API client. Without a `method`, Aladhan picks the official authority
/// for the coordinates (Palestine and Jordan → 23, Makkah → 4 Umm al-Qura, …).
class Aladhan {
  Aladhan(this.client);
  final http.Client client;

  static Uri monthUri(int year, int month, PrayerLocation loc, {int? method}) =>
      Uri.https('api.aladhan.com', '/v1/calendar/$year/$month', {
        'latitude': '${loc.lat}',
        'longitude': '${loc.lng}',
        if (method != null) 'method': '$method',
      });

  Future<Map<String, dynamic>> raw(int year, int month, PrayerLocation loc, {int? method}) async {
    final res = await client.get(monthUri(year, month, loc, method: method)).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw http.ClientException('Aladhan HTTP ${res.statusCode}');
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  Future<MonthResult> month(int year, int month, PrayerLocation loc, {int? method}) async =>
      parseMonth(await raw(year, month, loc, method: method));

  static MonthResult parseMonth(Map<String, dynamic> json) {
    initPrayerTimeZones();
    final days = <PrayerDay>[];
    var methodId = 0;
    var methodName = '';
    for (final d in json['data'] as List) {
      final meta = d['meta'] as Map<String, dynamic>;
      final zone = tz.getLocation(meta['timezone'] as String);
      final method = meta['method'] as Map<String, dynamic>;
      methodId = (method['id'] as num).toInt();
      methodName = method['name'] as String? ?? '';
      final g = (d['date']['gregorian']['date'] as String).split('-'); // dd-mm-yyyy
      final y = int.parse(g[2]), m = int.parse(g[1]), day = int.parse(g[0]);
      final h = d['date']['hijri'] as Map<String, dynamic>;
      final times = <Prayer, DateTime>{};
      for (final e in aladhanKeys.entries) {
        final hm = (d['timings'][e.value] as String).split(' ').first.split(':');
        times[e.key] = tz.TZDateTime(zone, y, m, day, int.parse(hm[0]), int.parse(hm[1])).toUtc();
      }
      days.add(PrayerDay(
        date: DateTime(y, m, day),
        hijri: '${int.parse(h['day'] as String)} ${h['month']['ar']} ${h['year']}',
        tz: zone.name,
        times: times,
      ));
    }
    return MonthResult(days, methodId, methodName);
  }
}
