import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/app/theme.dart';
import 'package:islamic_shorts/prayer/models.dart';
import 'package:islamic_shorts/today/prayer_card.dart';

Widget wrap(Widget child) => MaterialApp(
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: appLocalizationsDelegates,
      home: Scaffold(body: child),
    );

final now = DateTime.utc(2026, 11, 27, 13, 35);
final day = PrayerDay(
  date: DateTime(2026, 11, 27),
  hijri: '17 جمادى الآخرة 1448',
  tz: 'Asia/Hebron',
  times: {
    Prayer.fajr: DateTime.utc(2026, 11, 27, 2, 52),
    Prayer.sunrise: DateTime.utc(2026, 11, 27, 4, 18),
    Prayer.dhuhr: DateTime.utc(2026, 11, 27, 9, 27),
    Prayer.asr: DateTime.utc(2026, 11, 27, 12, 17),
    Prayer.maghrib: DateTime.utc(2026, 11, 27, 14, 40),
    Prayer.isha: DateTime.utc(2026, 11, 27, 16, 1),
  },
);

void main() {
  testWidgets('shows next prayer, countdown, city and the five times', (tester) async {
    await tester.pumpWidget(wrap(PrayerCard(
      city: 'رام الله',
      load: () async => PrayerCardData(day, (Prayer.maghrib, day.times[Prayer.maghrib]!)),
      clock: () => now,
      onOpenSettings: () {},
    )));
    await tester.pump();
    await tester.pump();
    expect(find.text('المغرب'), findsWidgets);
    expect(find.text('بعد 01:05:00'), findsOneWidget);
    expect(find.textContaining('رام الله'), findsOneWidget);
    expect(find.textContaining('17 جمادى الآخرة 1448'), findsOneWidget);
    for (final n in ['الفجر', 'الشروق', 'الظهر', 'العصر', 'العشاء']) {
      expect(find.text(n), findsOneWidget);
    }
  });

  testWidgets('no data → says so instead of showing wrong times', (tester) async {
    await tester.pumpWidget(wrap(PrayerCard(
      city: 'رام الله',
      load: () async => const PrayerCardData(null, null),
      clock: () => now,
      onOpenSettings: () {},
    )));
    await tester.pump();
    await tester.pump();
    expect(find.text('المواقيت غير متاحة الآن. تحقق من الاتصال بالإنترنت.'), findsOneWidget);
  });

  testWidgets('no location yet → asks to choose a city', (tester) async {
    var opened = false;
    await tester.pumpWidget(wrap(PrayerCard(
      city: null,
      load: () async => const PrayerCardData(null, null),
      clock: () => now,
      onOpenSettings: () => opened = true,
    )));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('اختيار المدينة'));
    expect(opened, isTrue);
  });
}
