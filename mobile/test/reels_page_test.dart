import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/app/theme.dart';
import 'package:islamic_shorts/feed/feed_api.dart';
import 'package:islamic_shorts/feed/models.dart';
import 'package:islamic_shorts/reels/clip_player.dart';
import 'package:islamic_shorts/reels/clip_source.dart';
import 'package:islamic_shorts/reels/filters.dart';
import 'package:islamic_shorts/reels/reels_page.dart';

import 'fakes.dart';

late FakeClipPlayer player;
late FakeStore store;

Widget app(List<Clip> clips, {ClipFeed? feed}) {
  final index = oneShardIndex(clips.length);
  final seen = <String>{};
  return MaterialApp(
    theme: buildTheme(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: appLocalizationsDelegates,
    home: Scaffold(
      body: ReelsPage(
        index: index,
        player: player,
        store: store,
        thumbnailBuilder: (_) => const ColoredBox(color: Colors.black),
        makeSource: () => ClipSource(
          api: feed ?? ListFeed(clips),
          index: index,
          filters: const ReelFilters(),
          seen: seen,
          hiddenClips: <String>{},
          hiddenChannelIds: <String>{},
          random: Random(3),
        ),
      ),
    ),
  );
}

List<Clip> clips(int n) => [for (var i = 0; i < n; i++) Clip(id: 'v$i', channel: i % 2, seconds: 60, title: 'عنوان $i')];

Future<void> swipeUp(WidgetTester tester) async {
  await tester.fling(find.byType(PageView), const Offset(0, -500), 1500);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    player = FakeClipPlayer();
    store = FakeStore();
  });

  testWidgets('first clip loads and is recorded as seen after 1 s', (tester) async {
    await tester.pumpWidget(app(clips(8)));
    await tester.pumpAndSettle();
    expect(player.loads, hasLength(1));
    final first = player.loads.single;
    expect(store.seen, isEmpty);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(store.seen, {first});
    expect(store.today, 1);
    // overlay shows the scholar name for the clip
    expect(find.text('عنوان ${first.substring(1)}'), findsOneWidget);
  });

  testWidgets('swiping loads the next clip into the same player', (tester) async {
    await tester.pumpWidget(app(clips(8)));
    await tester.pumpAndSettle();
    await swipeUp(tester);
    expect(player.loads, hasLength(2));
    expect(player.loads[0], isNot(player.loads[1]));
  });

  testWidgets('double tap saves the clip', (tester) async {
    await tester.pumpWidget(app(clips(8)));
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.byType(PageView));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(store.savedKeys, {'clip:${player.loads.first}'});
  });

  testWidgets('single tap toggles play/pause', (tester) async {
    await tester.pumpWidget(app(clips(8)));
    await tester.pumpAndSettle();
    player.emit(const PlayerEvent.playing());
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(player.pauses, 1);
  });

  testWidgets('a clip YouTube refuses is marked seen and skipped', (tester) async {
    await tester.pumpWidget(app(clips(8)));
    await tester.pumpAndSettle();
    final first = player.loads.single;
    player.emit(const PlayerEvent.error(150));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(store.seen, contains(first));
    expect(player.loads, hasLength(2));
    expect(find.text('هذا المقطع غير متاح، ننتقل للتالي'), findsOneWidget);
  });

  testWidgets('exhausted feed shows the end page', (tester) async {
    await tester.pumpWidget(app(clips(1)));
    await tester.pumpAndSettle();
    await swipeUp(tester);
    expect(find.text('شاهدت كل المقاطع المتاحة لهذا الاختيار. تُضاف مقاطع جديدة كل يوم.'), findsOneWidget);
  });

  testWidgets('failed load shows a retry page, retry loads clips', (tester) async {
    final feed = FlakyFeed(clips(8));
    await tester.pumpWidget(app(clips(8), feed: feed));
    await tester.pumpAndSettle();
    expect(find.text('تعذّر تحميل المقاطع. تحقق من اتصالك بالإنترنت ثم أعد المحاولة.'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(player.loads, hasLength(1));
  });
}

class FlakyFeed implements ClipFeed {
  FlakyFeed(this.clips);
  final List<Clip> clips;
  var failNext = true;
  @override
  Future<List<Clip>> recent() async => const [];
  @override
  Future<List<Clip>> shard(String file) async {
    if (failNext) {
      failNext = false;
      throw Exception('offline');
    }
    return clips;
  }
}
