import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../adhan/adhan_service.dart';
import '../adhan/device_setup_page.dart';
import '../adhan/scheduler.dart';
import '../app/theme.dart';
import 'location.dart';
import 'models.dart';
import 'prayer_settings.dart';

/// Location, calculation method, per-prayer adhan and offsets, adhan sound, device setup.
class PrayerSettingsPage extends StatefulWidget {
  const PrayerSettingsPage({super.key, required this.prefs});
  final SharedPreferences prefs;
  @override
  State<PrayerSettingsPage> createState() => _PrayerSettingsPageState();
}

class _PrayerSettingsPageState extends State<PrayerSettingsPage> {
  late PrayerSettings _s = PrayerSettings.load(widget.prefs);
  bool _busy = false;

  Future<void> _apply(PrayerSettings s) async {
    setState(() {
      _s = s;
      _busy = true;
    });
    await s.save(widget.prefs);
    await FlutterForegroundTask.requestNotificationPermission();
    try {
      await renewSchedule(widget.prefs);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useGps() async {
    try {
      final loc = await currentLocation();
      await _apply(_s.copyWith(location: loc));
    } on LocationUnavailable catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.reason)));
    }
  }

  Future<void> _pickSound({required bool fajr}) async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    final src = files.isEmpty ? null : files.single.path;
    if (src == null) return;
    final dir = await getApplicationSupportDirectory();
    final dest = File('${dir.path}${Platform.pathSeparator}${fajr ? 'adhan_fajr' : 'adhan'}${src.substring(src.lastIndexOf('.'))}');
    await File(src).copy(dest.path); // keep our own copy even if the original is moved
    await _apply(fajr ? _s.copyWith(fajrSoundPath: dest.path) : _s.copyWith(soundPath: dest.path));
  }

  Future<void> _testAdhan() async {
    await FlutterForegroundTask.requestNotificationPermission();
    await AdhanScheduler(AndroidAlarms(), widget.prefs).scheduleTest(DateTime.now().toUtc(), _s);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سيُؤذَّن بعد دقيقة. اقفل الشاشة وانتظر.'), duration: Duration(seconds: 5)),
      );
    }
  }

  String _name(String? path) => path == null ? 'لم يُختر صوت بعد' : path.split(Platform.pathSeparator).last;

  @override
  Widget build(BuildContext context) {
    final loc = _s.location;
    return Scaffold(
      appBar: AppBar(
        title: const Text('المواقيت والأذان'),
        backgroundColor: AppColors.ink,
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null,
      ),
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
          const _Head('الأذان وتعديل الدقائق'),
          for (final p in adhanPrayers)
            ListTile(
              title: Text(prayerNames[p]!),
              subtitle: Text('${(_s.offsets[p] ?? 0) >= 0 ? '+' : ''}${_s.offsets[p] ?? 0} دقيقة'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.remove), tooltip: 'دقيقة أقل',
                    onPressed: () => _apply(_s.copyWith(offsets: {..._s.offsets, p: (_s.offsets[p] ?? 0) - 1}))),
                IconButton(icon: const Icon(Icons.add), tooltip: 'دقيقة أكثر',
                    onPressed: () => _apply(_s.copyWith(offsets: {..._s.offsets, p: (_s.offsets[p] ?? 0) + 1}))),
                Switch(value: _s.enabled[p] ?? true, onChanged: (v) => _apply(_s.copyWith(enabled: {..._s.enabled, p: v}))),
              ]),
            ),
          const _Head('صوت الأذان'),
          ListTile(
            title: const Text('اختر صوت الأذان من جوالك'),
            subtitle: Text(_name(_s.soundPath)),
            trailing: const Icon(Icons.library_music_outlined),
            onTap: () => _pickSound(fajr: false),
          ),
          ListTile(
            title: const Text('صوت خاص للفجر (اختياري)'),
            subtitle: Text(_s.fajrSoundPath == null ? 'نفس صوت الأذان' : _name(_s.fajrSoundPath)),
            trailing: const Icon(Icons.library_music_outlined),
            onTap: () => _pickSound(fajr: true),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('الأذان لا يصدر صوتًا إذا كان الجوال على الصامت أو الاهتزاز أو «عدم الإزعاج». لإيقافه: زر «إيقاف الأذان» أو اقلب الجوال على وجهه.',
                style: TextStyle(color: AppColors.mist, fontSize: 13, height: 1.6)),
          ),
          const _Head('التأكد من عمل الأذان'),
          ListTile(
            leading: const Icon(Icons.phone_android),
            title: const Text('إعداد الجوال للأذان'),
            subtitle: const Text('مهم لأجهزة شاومي وهواوي وأوبو وفيفو'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DeviceSetupPage())),
          ),
          ListTile(
            leading: const Icon(Icons.alarm),
            title: const Text('تجربة الأذان بعد دقيقة'),
            enabled: loc != null,
            onTap: _testAdhan,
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
