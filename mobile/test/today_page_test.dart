import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:islamic_shorts/app/theme.dart';
import 'package:islamic_shorts/content/content_api.dart';
import 'package:islamic_shorts/today/today_content.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

const base = 'https://example.test/v1/content/';
String fx(String n) => File('test/fixtures/$n').readAsStringSync();

ContentApi api(Directory cache, {bool withPosters = true}) {
  final m = jsonDecode(fx('manifest.json')) as Map<String, dynamic>;
  m['tadabbur']['surahs'] = [1];
  if (!withPosters) m['islamhouse']['poster'] = {'count': 0, 'shards': []};
  final r = <String, String>{'manifest.json': jsonEncode(m), 'tadabbur/1.json': fx('tadabbur_1.json'), 'quran.json': fx('quran.json')};
  for (final s in m['hadith']['shards'] as List) {
    r[s['file'] as String] = fx('hadith_000.json');
  }
  for (final t in ['poster', 'fatwa']) {
    for (final s in m['islamhouse'][t]['shards'] as List) {
      r[s['file'] as String] = fx('ih_$t.json');
    }
  }
  return ContentApi(
    base: base,
    cacheDir: cache,
    client: MockClient((req) async {
      final b = r[req.url.toString().replaceFirst(base, '')];
      return b == null ? http.Response('nf', 404) : http.Response.bytes(utf8.encode(b), 200);
    }),
  );
}

Future<void> pump(WidgetTester tester, ContentApi content, FakeStore store) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(MaterialApp(
    theme: buildTheme(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: appLocalizationsDelegates,
    home: Scaffold(
      body: SingleChildScrollView(
        child: TodayContent(
          content: content,
          prefs: prefs,
          store: store,
          clock: () => DateTime(2026, 11, 27, 13),
          imageBuilder: (_) => const SizedBox(height: 10),
        ),
      ),
    ),
  ));
  // real file/network-mock I/O: let it run, pumping until the cards appear
  for (var i = 0; i < 60 && find.text('حديث اليوم').evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
}

void main() {
  late Directory cache;
  setUp(() => cache = Directory.systemTemp.createTempSync('todaypage'));
  tearDown(() {
    try {
      cache.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('hadith of the day with expandable lessons, and save', (tester) async {
    final store = FakeStore();
    await pump(tester, api(cache), store);
    expect(find.text('حديث اليوم'), findsOneWidget);
    expect(find.text('وقفة تدبّر'), findsOneWidget);
    expect(find.text('فتوى'), findsOneWidget);
    expect(find.text('بوستر اليوم'), findsOneWidget);
    final hints = (jsonDecode(fx('hadith_000.json')) as List).expand((h) => (h['hints'] as List).cast<String>()).toSet();
    expect(find.text('فوائد الحديث'), findsOneWidget);
    await tester.tap(find.text('فوائد الحديث'));
    await tester.pump();
    expect(hints.any((h) => find.textContaining(h.substring(0, 12)).evaluate().isNotEmpty), isTrue);
    await tester.tap(find.byTooltip('حفظ الحديث'));
    await tester.pump();
    expect(store.savedKeys.single, startsWith('hadith:'));
    expect(store.seen.any((k) => k.startsWith('hadith:')), isTrue);
  });

  testWidgets('no posters published → no poster card', (tester) async {
    await pump(tester, api(cache, withPosters: false), FakeStore());
    expect(find.text('بوستر اليوم'), findsNothing);
    expect(find.text('حديث اليوم'), findsOneWidget);
  });
}
