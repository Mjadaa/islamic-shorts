import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/app/theme.dart';
import 'package:islamic_shorts/feed/models.dart';
import 'package:islamic_shorts/reels/clip_player.dart';
import 'package:islamic_shorts/reels/reels_page.dart';
import 'package:islamic_shorts/reels/reels_tab.dart';
import 'package:islamic_shorts/settings/reels_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

late FakeClipPlayer player;
late FakeStore store;

List<Clip> clips(int n) => [for (var i = 0; i < n; i++) Clip(id: 'v$i', channel: i % 2, seconds: 60, title: 'عنوان $i')];

Future<void> pumpTab(WidgetTester tester, {Map<String, Object> prefs = const {}, int n = 12}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  await tester.pumpWidget(MaterialApp(
    theme: buildTheme(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: appLocalizationsDelegates,
    home: Scaffold(
      body: ReelsTab(
        index: oneShardIndex(n),
        feed: ListFeed(clips(n)),
        store: store,
        player: player,
        prefs: sp,
        thumbnailBuilder: (_) => const ColoredBox(color: Colors.black),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    player = FakeClipPlayer();
    store = FakeStore();
  });

  testWidgets('speed button cycles 1.25 → 1.5 → 1', (tester) async {
    await pumpTab(tester);
    await tester.tap(find.text('1×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.25×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5×'));
    await tester.pumpAndSettle();
    expect(player.rates.where((r) => r != 1.0 || player.rates.indexOf(r) > 0), containsAllInOrder([1.25, 1.5, 1.0]));
    expect(find.text('1×'), findsOneWidget);
  });

  testWidgets('ended: next clip when loop is off, replay when on', (tester) async {
    await pumpTab(tester, prefs: {ReelsSettings.loopKey: false});
    player.emit(const PlayerEvent.ended());
    await tester.pumpAndSettle();
    expect(player.loads, hasLength(2));

    await tester.pumpWidget(const SizedBox()); // fresh tree so the new player is used
    player = FakeClipPlayer();
    await pumpTab(tester, prefs: {ReelsSettings.loopKey: true});
    player.emit(const PlayerEvent.ended());
    await tester.pumpAndSettle();
    expect(player.loads, hasLength(1));
    expect(player.seeks, 1);
  });

  testWidgets('hiding a channel removes its upcoming clips', (tester) async {
    await pumpTab(tester);
    final firstId = player.loads.single;
    final channel = int.parse(firstId.substring(1)) % 2;
    await tester.longPress(find.byType(PageView));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إخفاء هذه القناة'));
    await tester.pumpAndSettle();
    expect(store.hiddenChannelIds, {'UC$channel'});
    for (var i = 0; i < 4; i++) {
      await tester.fling(find.byType(PageView), const Offset(0, -500), 1500);
      await tester.pumpAndSettle();
    }
    final later = player.loads.skip(1).map((id) => int.parse(id.substring(1)) % 2);
    expect(later, isNotEmpty);
    expect(later.every((c) => c != channel), isTrue);
  });

  testWidgets('break reminder after N clips', (tester) async {
    await pumpTab(tester, prefs: {ReelsSettings.breakKey: 20});
    store.today = 19;
    await tester.pump(const Duration(milliseconds: 1100)); // first clip counts → 20
    await tester.pumpAndSettle();
    expect(find.text('شاهدت 20 مقطعًا اليوم. خذ استراحة؟'), findsOneWidget);
    expect(player.pauses, greaterThanOrEqualTo(1));
  });

  testWidgets('watched and hidden stay out after the feed restarts', (tester) async {
    await pumpTab(tester);
    final first = player.loads.single;
    await tester.pump(const Duration(milliseconds: 1100)); // watched
    await tester.longPress(find.byType(PageView));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إخفاء هذه القناة'));
    await tester.pumpAndSettle();
    final hiddenCh = int.parse(first.substring(1)) % 2;
    await tester.state<ReelsPageState>(find.byType(ReelsPage)).restart();
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.fling(find.byType(PageView), const Offset(0, -500), 1500);
      await tester.pumpAndSettle();
    }
    final after = player.loads.skip(1).toList();
    expect(after, isNot(contains(first)));
    expect(after.every((id) => int.parse(id.substring(1)) % 2 != hiddenCh), isTrue);
  });

  testWidgets('pauses when the app goes to the background', (tester) async {
    await pumpTab(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(player.pauses, greaterThanOrEqualTo(1));
  });

  testWidgets('player-config error (153) is not saved as watched; 3 errors in a row stop auto-skip', (tester) async {
    await pumpTab(tester);
    final first = player.loads.single;
    player.emit(const PlayerEvent.error(153));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(store.seen, isNot(contains(first)));
    player.emit(const PlayerEvent.error(153));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    final loadsBefore = player.loads.length;
    player.emit(const PlayerEvent.error(153));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(player.loads.length, loadsBefore);
    expect(find.text('تعذّر تشغيل المقاطع الآن. تحقق من الاتصال ثم اسحب للمحاولة مجددًا.'), findsOneWidget);
  });
}
