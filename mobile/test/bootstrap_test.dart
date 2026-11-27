import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/app/theme.dart';
import 'package:islamic_shorts/feed/feed_api.dart';
import 'package:islamic_shorts/reels/reels_bootstrap.dart';

import 'fakes.dart';

Widget wrap(Widget child) => MaterialApp(
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: appLocalizationsDelegates,
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('no network and no cache → explains and offers retry', (tester) async {
    var calls = 0;
    await tester.pumpWidget(wrap(ReelsBootstrap(
      loadIndex: () async {
        calls++;
        throw const FeedUnavailable('offline');
      },
      builder: (_) => const Text('feed'),
    )));
    await tester.pumpAndSettle();
    expect(find.text('تعذّر تحميل المقاطع. تحقق من اتصالك بالإنترنت ثم أعد المحاولة.'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('cached index opens the feed and says it is not fresh', (tester) async {
    await tester.pumpWidget(wrap(ReelsBootstrap(
      loadIndex: () async => FeedResult(oneShardIndex(3), fromCache: true),
      builder: (_) => const Text('feed'),
    )));
    await tester.pumpAndSettle();
    expect(find.text('feed'), findsOneWidget);
    expect(find.text('تعذّر تحديث المقاطع، تُعرض آخر نسخة محفوظة'), findsOneWidget);
  });
}
