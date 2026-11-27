import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/shell.dart';
import 'app/theme.dart';
import 'feed/feed_api.dart';
import 'reels/clip_player.dart';
import 'reels/reels_bootstrap.dart';
import 'reels/reels_tab.dart';
import 'store/local_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final store = await LocalStore.open();
  final feed = FeedApi(client: http.Client(), cacheDir: await getApplicationSupportDirectory());
  runApp(IslamicShortsApp(prefs: prefs, store: store, feed: feed));
}

class IslamicShortsApp extends StatefulWidget {
  const IslamicShortsApp({super.key, required this.prefs, required this.store, required this.feed});
  final SharedPreferences prefs;
  final LocalStore store;
  final FeedApi feed;

  @override
  State<IslamicShortsApp> createState() => _IslamicShortsAppState();
}

class _IslamicShortsAppState extends State<IslamicShortsApp> {
  final _player = YoutubeClipPlayer();

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مقاطع العلماء',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: appLocalizationsDelegates,
      home: AppShell(
        initialIndex: AppShell.reelsTab,
        pages: [
          const _Soon('صفحة اليوم'),
          ReelsBootstrap(
            loadIndex: widget.feed.index,
            builder: (index) => ReelsTab(
              index: index,
              feed: widget.feed,
              store: widget.store,
              player: _player,
              prefs: widget.prefs,
            ),
          ),
          const _Soon('المكتبة'),
          const _Soon('المحفوظات'),
        ],
      ),
    );
  }
}

class _Soon extends StatelessWidget {
  const _Soon(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Center(
        child: Text('$title — قريبًا', style: Theme.of(context).textTheme.titleLarge),
      );
}
