import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme.dart';
import 'location.dart';
import 'models.dart';
import 'prayer_settings.dart';

/// Prayer times settings: location, calculation method and minute adjustments.
/// (The adhan itself is turned off at the user's request; times are display-only.)
class PrayerSettingsPage extends StatefulWidget {
  const PrayerSettingsPage({super.key, required this.prefs});
  final SharedPreferences prefs;
  @override
  State<PrayerSettingsPage> createState() => _PrayerSettingsPageState();
}

class _PrayerSettingsPageState extends State<PrayerSettingsPage> {
  late PrayerSettings _s = PrayerSettings.load(widget.prefs);

  Future<void> _apply(PrayerSettings s) async {
    setState(() => _s = s);
    await s.save(widget.prefs);
  }

  Future<void> _useGps() async {
    try {
      final loc = await currentLocation();
      await _apply(_s.copyWith(location: loc));
    } on LocationUnavailable catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.reason)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر تحديد الموقع. اختر مدينتك من القائمة.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = _s.location;
    return Scaffold(
      appBar: AppBar(title: const Text('مواقيت الصلاة'), backgroundColor: AppColors.ink),
      body: ListView(
        children: [
          const _Head('الموقع'),
          ListTile(
            leading: const Icon(Icons.my_location),
            title: const Text('استخدام موقعي الحالي'),
            subtitle: loc?.city == 'موقعي الحالي' ? const Text('مُفعَّل') : null,
            onTap: _useGps,
          ),
          for (final c in palestineCities)
            ListTile(
              title: Text(c.city),
              trailing: loc?.city == c.city ? const Icon(Icons.check, color: AppColors.brass) : null,
              onTap: () => _apply(_s.copyWith(location: c)),
            ),
          const _Head('طريقة الحساب'),
          ListTile(
            title: const Text('الجهة الرسمية'),
            subtitle: const Text('تلقائي حسب الموقع (فلسطين: وزارة الأوقاف)'),
            trailing: DropdownButton<int?>(
              value: _s.methodOverride,
              items: [
                const DropdownMenuItem(value: null, child: Text('تلقائي')),
                for (final (id, name) in sunniMethods) DropdownMenuItem(value: id, child: Text(name)),
              ],
              onChanged: (v) => _apply(v == null ? _s.copyWith(clearMethod: true) : _s.copyWith(methodOverride: v)),
            ),
          ),
          const _Head('تعديل الدقائق'),
          for (final p in adhanPrayers)
            ListTile(
              title: Text(prayerNames[p]!),
              subtitle: Text('${(_s.offsets[p] ?? 0) >= 0 ? '+' : ''}${_s.offsets[p] ?? 0} دقيقة'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.remove), tooltip: 'دقيقة أقل',
                    onPressed: () => _apply(_s.copyWith(offsets: {..._s.offsets, p: (_s.offsets[p] ?? 0) - 1}))),
                IconButton(icon: const Icon(Icons.add), tooltip: 'دقيقة أكثر',
                    onPressed: () => _apply(_s.copyWith(offsets: {..._s.offsets, p: (_s.offsets[p] ?? 0) + 1}))),
              ]),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.brass)),
      );
}
