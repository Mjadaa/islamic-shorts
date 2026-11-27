import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:islamic_shorts/app/theme.dart';
import 'package:islamic_shorts/content/content_api.dart';
import 'package:islamic_shorts/library/library_page.dart';

import 'fakes.dart';

const base = 'https://example.test/v1/content/';
String fx(String n) => File('test/fixtures/$n').readAsStringSync();

ContentApi api(Directory cache) {
  final m = jsonDecode(fx('manifest.json')) as Map<String, dynamic>;
  m['islamhouse']['articles'] = {'count': 0, 'shards': []};
  (m['hadith']['categories'] as List).add({'id': 5, 'title': 'الفضائل والآداب', 'parent': null, 'count': 3});
  final r = <String, String>{'manifest.json': jsonEncode(m), 'hisn.json': fx('hisn.json'), 'quran.json': fx('quran.json')};
  for (final s in m['hadith']['shards'] as List) {
    r[s['file'] as String] = fx('hadith_000.json');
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

Future<void> settle(WidgetTester tester, Finder until) async {
  for (var i = 0; i < 60 && until.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
}

Widget wrap(Widget w) => MaterialApp(
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: appLocalizationsDelegates,
      home: Scaffold(body: w),
    );

void main() {
  late Directory cache;
  setUp(() => cache = Directory.systemTemp.createTempSync('lib'));
  tearDown(() {
    try {
      cache.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('sections with counts; empty section explains itself', (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(LibraryPage(content: api(cache), store: FakeStore())));
    await settle(tester, find.text('الأحاديث'));
    for (final t in ['الأحاديث', 'حصن المسلم', 'القرآن الكريم', 'الفتاوى', 'المقالات', 'الخطب', 'المحاضرات الصوتية', 'البوسترات', 'فتاوى المواقع', 'عن التطبيق والمصادر']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await tester.tap(find.text('المقالات'));
    await tester.pumpAndSettle();
    expect(find.text('لا يوجد محتوى في هذا القسم بعد.'), findsOneWidget);
  });

  testWidgets('hadith category lists its hadiths', (tester) async {
    await tester.pumpWidget(wrap(LibraryPage(content: api(cache), store: FakeStore())));
    await settle(tester, find.text('الأحاديث'));
    await tester.tap(find.text('الأحاديث'));
    await tester.pumpAndSettle();
    final first = (jsonDecode(fx('hadith_000.json')) as List).first;
    await tester.tap(find.text('الفضائل والآداب'));
    await settle(tester, find.text(first['title'] as String));
    expect(find.text(first['title'] as String), findsOneWidget);
  });
}
