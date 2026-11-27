import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/prayer/location.dart';
import 'package:islamic_shorts/prayer/models.dart';
import 'package:islamic_shorts/prayer/prayer_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('settings roundtrip', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(PrayerSettings.load(prefs).location, isNull);
    expect(PrayerSettings.load(prefs).enabled[Prayer.fajr], isTrue);
    final s = PrayerSettings.load(prefs).copyWith(
      location: palestineCities.firstWhere((c) => c.city == 'رام الله'),
      methodOverride: 4,
      offsets: {Prayer.isha: 2},
      hijriAdjust: -1,
      enabled: {...PrayerSettings.load(prefs).enabled, Prayer.dhuhr: false},
      soundPath: '/sdcard/adhan.mp3',
    );
    await s.save(prefs);
    final back = PrayerSettings.load(prefs);
    expect(back.location!.countryCode, 'PS');
    expect(back.methodOverride, 4);
    expect(back.offsets[Prayer.isha], 2);
    expect(back.hijriAdjust, -1);
    expect(back.enabled[Prayer.dhuhr], isFalse);
    expect(back.soundPath, '/sdcard/adhan.mp3');
  });

  test('manual method list is Sunni only', () {
    final ids = sunniMethods.map((m) => m.$1).toSet();
    expect(ids.contains(0), isFalse);
    expect(ids.contains(7), isFalse);
    expect(ids.containsAll({4, 23, 5, 3}), isTrue);
  });

  test('Palestinian cities and timezone → country', () {
    expect(palestineCities.length, 12);
    expect(palestineCities.every((c) => c.countryCode == 'PS'), isTrue);
    expect(countryForTimezone('Asia/Hebron'), 'PS');
    expect(countryForTimezone('Asia/Gaza'), 'PS');
    expect(countryForTimezone('Asia/Amman'), 'JO');
    expect(countryForTimezone('Europe/London'), '');
  });
}
