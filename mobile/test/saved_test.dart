import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/app/theme.dart';
import 'package:islamic_shorts/core/update_banner.dart';
import 'package:islamic_shorts/core/update_check.dart';
import 'package:islamic_shorts/links/links_page.dart';
import 'package:islamic_shorts/reels/reels_tab.dart';
import 'package:islamic_shorts/saved/saved_page.dart';
import 'package:islamic_shorts/store/local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

Widget wrap(Widget child) => MaterialApp(
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: appLocalizationsDelegates,
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('saved clip is listed, opens, and can be removed', (tester) async {
    final store = FakeStore();
    await store.save(SavedItem(key: 'clip:v1', kind: 'clip', data: {'id': 'v1', 'title': 'حكم صلاة الوتر', 'channel': 0, 'seconds': 60}, at: DateTime(2026)));
    String? opened;
    await tester.pumpWidget(wrap(SavedPage(store: store, index: oneShardIndex(1), onOpenClip: (c) => opened = c.id)));
    await tester.pumpAndSettle();
    expect(find.text('حكم صلاة الوتر'), findsOneWidget);
    expect(find.text('ابن عثيمين'), findsOneWidget);
    await tester.tap(find.text('حكم صلاة الوتر'));
    expect(opened, 'v1');
    await tester.drag(find.text('حكم صلاة الوتر'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(store.items, isEmpty);
    expect(find.text('لا توجد عناصر محفوظة بعد. انقر مرتين على أي مقطع لحفظه.'), findsOneWidget);
  });

  testWidgets('update banner shows only for a newer release', (tester) async {
    await tester.pumpWidget(wrap(UpdateBanner(check: () async => const UpdateInfo('2.0.14', 'https://x'))));
    await tester.pumpAndSettle();
    expect(find.text('يتوفر تحديث (2.0.14)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox()); // fresh state
    await tester.pumpWidget(wrap(UpdateBanner(check: () async => null)));
    await tester.pumpAndSettle();
    expect(find.textContaining('يتوفر تحديث'), findsNothing);
  });

  testWidgets('update button downloads in the app and shows progress', (tester) async {
    final progress = StreamController<UpdateProgress>();
    String? requested;
    await tester.pumpWidget(wrap(UpdateBanner(
      check: () async => const UpdateInfo('2.0.14', 'https://page', apkUrl: 'https://x/a.apk'),
      install: (url) {
        requested = url;
        return progress.stream;
      },
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديث'));
    await tester.pump();
    expect(requested, 'https://x/a.apk');
    progress.add(const UpdateProgress.downloading(40));
    await tester.pump();
    expect(find.text('جارٍ تنزيل التحديث… 40%'), findsOneWidget);
    progress.add(const UpdateProgress.installing());
    await tester.pump();
    await tester.pump();
    expect(find.text('اضغط «تثبيت» في الشاشة التالية'), findsOneWidget);
    await progress.close();
  });

  testWidgets('download failure falls back to the release page button', (tester) async {
    await tester.pumpWidget(wrap(UpdateBanner(
      check: () async => const UpdateInfo('2.0.14', 'https://page', apkUrl: 'https://x/a.apk'),
      install: (url) => Stream.value(const UpdateProgress.failed()),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديث'));
    await tester.pumpAndSettle();
    expect(find.text('تعذّر التنزيل داخل التطبيق'), findsOneWidget);
    expect(find.text('فتح صفحة التنزيل'), findsOneWidget);
  });

  testWidgets('links page adds valid links and explains invalid ones', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(wrap(LinksPage(prefs: prefs)));
    await tester.enterText(find.byType(TextField), 'https://vm.tiktok.com/ZM1/');
    await tester.tap(find.text('إضافة'));
    await tester.pumpAndSettle();
    expect(find.text('الرابط المختصر من تيك توك لا يعمل هنا. افتحه في المتصفح وانسخ الرابط الكامل.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'https://www.instagram.com/reel/ABC_1/');
    await tester.tap(find.text('إضافة'));
    await tester.pumpAndSettle();
    expect(loadManualLinks(prefs).single.embed, 'https://www.instagram.com/reel/ABC_1/embed/');
    expect(find.text('إنستغرام'), findsOneWidget);
  });
}
