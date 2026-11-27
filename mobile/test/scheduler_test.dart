import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/adhan/scheduler.dart';
import 'package:islamic_shorts/prayer/models.dart';
import 'package:islamic_shorts/prayer/prayer_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAlarms implements AlarmBackend {
  final scheduled = <int, DateTime>{};
  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
  final persistent = <int, bool>{};
  @override
  Future<void> oneShotAt(DateTime at, int id, {bool persist = true}) async {
    scheduled[id] = at;
    persistent[id] = persist;
  }
}

List<PrayerDay> days(DateTime start, int n) => [
      for (var i = 0; i < n; i++)
        PrayerDay(
          date: DateTime(start.year, start.month, start.day + i),
          hijri: 'h$i',
          tz: 'Asia/Hebron',
          times: {
            for (final p in Prayer.values)
              p: DateTime.utc(start.year, start.month, start.day + i, 3 + p.index * 2),
          },
        ),
    ];

void main() {
  late FakeAlarms alarms;
  late AdhanScheduler scheduler;
  final now = DateTime.utc(2026, 11, 27, 6); // after fajr (03:00) and sunrise (05:00)

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    alarms = FakeAlarms();
    scheduler = AdhanScheduler(alarms, await SharedPreferences.getInstance());
  });

  const settings = PrayerSettings(location: PrayerLocation(lat: 0, lng: 0, city: 'رام الله', countryCode: 'PS'),
      enabled: {Prayer.fajr: true, Prayer.dhuhr: true, Prayer.asr: true, Prayer.maghrib: true, Prayer.isha: true});

  test('schedules 5 prayers a day for 30 days, skipping the past and sunrise', () async {
    await scheduler.reschedule(days(DateTime(2026, 11, 27), 40), settings, now);
    final prayerAlarms = alarms.scheduled.keys.where((id) => id != AdhanScheduler.reminderId).toList();
    expect(prayerAlarms.length, 4 + 29 * 5); // today: dhuhr, asr, maghrib, isha; then 29 full days
    expect(alarms.scheduled.values.every((t) => t.isAfter(now)), isTrue);
    expect(alarms.scheduled.containsKey(AdhanScheduler.idFor(DateTime(2026, 11, 27), Prayer.fajr)), isFalse);
    expect(alarms.scheduled.keys.any((id) => id != AdhanScheduler.reminderId && id % 10 == Prayer.sunrise.index), isFalse);
  });

  test('details for the alarm callback are stored', () async {
    await scheduler.reschedule(days(DateTime(2026, 11, 27), 3), settings, now);
    final id = AdhanScheduler.idFor(DateTime(2026, 11, 28), Prayer.maghrib);
    final info = scheduler.infoFor(id)!;
    expect(info.prayer, Prayer.maghrib);
    expect(info.city, 'رام الله');
    expect(info.hijri, 'h1');
  });

  test('rescheduling replaces everything, no duplicates; disabled prayers skipped', () async {
    await scheduler.reschedule(days(DateTime(2026, 11, 27), 5), settings, now);
    final off = settings.copyWith(enabled: {...settings.enabled, Prayer.asr: false});
    await scheduler.reschedule(days(DateTime(2026, 11, 27), 5), off, now);
    expect(alarms.scheduled.keys.any((id) => id % 10 == Prayer.asr.index && id != AdhanScheduler.reminderId), isFalse);
    expect(alarms.scheduled.length, 3 + 4 * 4 + 1); // + reminder
  });

  test('a renew reminder is set', () async {
    await scheduler.reschedule(days(DateTime(2026, 11, 27), 3), settings, now);
    expect(alarms.scheduled[AdhanScheduler.reminderId], now.add(const Duration(days: 1)));
  });

  test('test adhan fires in a minute and survives a reschedule', () async {
    await scheduler.scheduleTest(now, settings);
    expect(alarms.scheduled[AdhanScheduler.testId], now.add(const Duration(minutes: 1)));
    expect(scheduler.infoFor(AdhanScheduler.testId)!.city, 'رام الله');
    await scheduler.reschedule(days(DateTime(2026, 11, 27), 2), settings, now);
    expect(alarms.scheduled.containsKey(AdhanScheduler.testId), isTrue);
    expect(scheduler.infoFor(AdhanScheduler.testId), isNotNull);
  });

  test('a fired alarm is consumed once; a stale one (e.g. replayed after reboot) is dropped', () async {
    await scheduler.reschedule(days(DateTime(2026, 11, 27), 3), settings, now);
    final id = AdhanScheduler.idFor(DateTime(2026, 11, 27), Prayer.maghrib); // 11:00 UTC
    final due = DateTime.utc(2026, 11, 27, 11, 0, 30);
    expect((await scheduler.takeDue(id, due))!.prayer, Prayer.maghrib);
    expect(await scheduler.takeDue(id, due), isNull); // consumed
    expect(alarms.scheduled.containsKey(id), isFalse); // cancelled so a reboot can't replay it
    final isha = AdhanScheduler.idFor(DateTime(2026, 11, 27), Prayer.isha); // 13:00 UTC
    expect(await scheduler.takeDue(isha, DateTime.utc(2026, 11, 27, 18)), isNull); // 5 h late → skipped
  });

  test('test adhan is not persisted across reboots and is consumed', () async {
    await scheduler.scheduleTest(now, settings);
    expect(alarms.persistent[AdhanScheduler.testId], isFalse);
    expect(await scheduler.takeDue(AdhanScheduler.testId, now.add(const Duration(minutes: 1))), isNotNull);
    expect(scheduler.infoFor(AdhanScheduler.testId), isNull);
  });

  test('renewal reminder is daily so a missed or offline renewal retries tomorrow', () async {
    await scheduler.reschedule(days(DateTime(2026, 11, 27), 3), settings, now);
    expect(alarms.scheduled[AdhanScheduler.reminderId], now.add(const Duration(days: 1)));
  });
}
