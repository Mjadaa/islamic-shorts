import 'dart:io';

import 'package:flutter/material.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'adhan/adhan_service.dart';
import 'app/shell.dart';
import 'app/theme.dart';
import 'content/content_api.dart';
import 'core/update_banner.dart';
import 'core/update_check.dart';
import 'feed/feed_api.dart';
import 'feed/models.dart';
import 'library/library_page.dart';
import 'reels/clip_player.dart';
import 'reels/reels_bootstrap.dart';
import 'reels/reels_tab.dart';
import 'saved/saved_page.dart';
import 'store/local_store.dart';
import 'today/today_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final store = await LocalStore.open();
  final client = http.Client();
  final support = await getApplicationSupportDirectory();
  final feed = FeedApi(client: client, cacheDir: support);
  final content = ContentApi(client: client, cacheDir: Directory('${support.path}${Platform.pathSeparator}content'));
  final version = (await PackageInfo.fromPlatform()).version;
  final abis = (await DeviceInfoPlugin().androidInfo).supportedAbis;
  await AndroidAlarmManager.initialize();
  initAdhanNotifications();
  renewSchedule(prefs, client: client).ignore(); // refresh times and the next 30 days of adhan
  runApp(IslamicShortsApp(prefs: prefs, store: store, feed: feed, client: client, version: version, abis: abis, content: content));
}

class IslamicShortsApp extends StatefulWidget {
  const IslamicShortsApp({super.key, required this.prefs, required this.store, required this.feed, required this.client, required this.version, required this.abis, required this.content});
  final SharedPreferences prefs;
  final LocalStore store;
  final FeedApi feed;
  final http.Client client;
  final String version;
  final List<String> abis;
  final ContentApi content;

  @override
  State<IslamicShortsApp> createState() => _IslamicShortsAppState();
}

class _IslamicShortsAppState extends State<IslamicShortsApp> {
  final _player = YoutubeClipPlayer();
  final _shell = GlobalKey<AppShellState>();
  final _reels = GlobalKey<ReelsTabState>();
  final _saved = GlobalKey<SavedPageState>();
  FeedIndex? _index;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  void _onTab(int i) {
    if (i != AppShell.reelsTab) _player.pause();
    if (i == 3) _saved.currentState?.reload();
  }

  void _openClip(Clip clip) {
    _shell.currentState?.select(AppShell.reelsTab);
    _reels.currentState?.playClip(clip);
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
        key: _shell,
        initialIndex: AppShell.reelsTab,
        onTabChanged: _onTab,
        banner: UpdateBanner(
          check: () => UpdateCheck(widget.client, widget.prefs, abis: widget.abis).check(current: widget.version, now: DateTime.now()),
        ),
        pages: [
          TodayPage(
            prefs: widget.prefs,
            client: widget.client,
            content: widget.content,
            store: widget.store,
            onOpenReels: () => _shell.currentState?.select(AppShell.reelsTab),
          ),
          ReelsBootstrap(
            loadIndex: () async {
              final r = await widget.feed.index();
              setState(() => _index = r.value);
              return r;
            },
            builder: (index) => ReelsTab(
              key: _reels,
              index: index,
              feed: widget.feed,
              store: widget.store,
              player: _player,
              prefs: widget.prefs,
              onLeave: () => _shell.currentState?.select(0),
            ),
          ),
          LibraryPage(content: widget.content, store: widget.store),
          SavedPage(key: _saved, store: widget.store, index: _index, onOpenClip: _openClip),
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
