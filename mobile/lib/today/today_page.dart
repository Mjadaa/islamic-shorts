import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../adhan/adhan_service.dart';
import '../app/theme.dart';
import '../prayer/prayer_settings.dart';
import '../prayer/prayer_settings_page.dart';
import 'prayer_card.dart';

/// The Today tab. For now: the prayer card (the rest of the page comes with Plan 4).
class TodayPage extends StatefulWidget {
  const TodayPage({super.key, required this.prefs, required this.client});
  final SharedPreferences prefs;
  final http.Client client;
  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  final _card = GlobalKey<PrayerCardState>();

  Future<PrayerCardData> _load() async {
    final s = PrayerSettings.load(widget.prefs);
    final repo = await prayerRepoFor(widget.prefs, widget.client);
    if (repo == null || s.location == null) return const PrayerCardData(null, null);
    final now = DateTime.now();
    return PrayerCardData(await repo.day(now, s.location!), await repo.next(now.toUtc(), s.location!));
  }

  Future<void> _openSettings() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PrayerSettingsPage(prefs: widget.prefs)));
    setState(() {}); // city may have changed
    await _card.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final city = PrayerSettings.load(widget.prefs).location?.city;
    return SafeArea(
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Text('اليوم', style: Theme.of(context).textTheme.headlineSmall),
          ),
          PrayerCard(key: _card, city: city, load: _load, onOpenSettings: _openSettings),
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text('حديث اليوم، ووقفة التدبّر، والبوستر، والفتوى… قريبًا هنا.',
                style: TextStyle(color: AppColors.mist)),
          ),
        ],
      ),
    );
  }
}
