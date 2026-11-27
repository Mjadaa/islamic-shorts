import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../feed/feed_api.dart';
import '../prayer/aladhan.dart';
import '../prayer/location.dart';
import '../prayer/models.dart';
import '../prayer/prayer_repo.dart';
import '../prayer/prayer_settings.dart';
import 'flip_detector.dart';
import 'scheduler.dart';

const _dua = 'اللهم رب هذه الدعوة التامة والصلاة القائمة، آتِ محمدًا الوسيلة والفضيلة، وابعثه المقام المحمود الذي وعدته';
const _currentKey = 'adhan.current';

/// Exact alarms that survive Doze and reboots. `alarmClock` uses AlarmManager.setAlarmClock,
/// the most reliable kind on Xiaomi/MIUI.
class AndroidAlarms implements AlarmBackend {
  @override
  Future<void> oneShotAt(DateTime at, int id, {bool persist = true}) => AndroidAlarmManager.oneShotAt(
        at,
        id,
        adhanAlarmCallback,
        alarmClock: true,
        allowWhileIdle: true,
        exact: true,
        wakeup: true,
        rescheduleOnReboot: persist,
      );

  @override
  Future<void> cancel(int id) => AndroidAlarmManager.cancel(id);
}

/// Notification channel for the adhan: high importance, visible on the lock screen.
/// The sound is played by the service itself so it can be stopped by a flip.
void initAdhanNotifications() {
  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'adhan_v1',
      channelName: 'الأذان',
      channelDescription: 'إشعار الأذان في وقت كل صلاة',
      channelImportance: NotificationChannelImportance.HIGH,
      priority: NotificationPriority.HIGH,
      visibility: NotificationVisibility.VISIBILITY_PUBLIC,
      showWhen: true,
    ),
    iosNotificationOptions: const IOSNotificationOptions(),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.nothing(),
      allowWakeLock: true,
      // never restart a killed adhan from the beginning
      allowAutoRestart: false,
      stopWithTask: false,
    ),
  );
}

String _hm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// Shows the adhan now (used by alarms and by «تجربة الأذان»).
Future<void> startAdhan(AdhanInfo info, SharedPreferences prefs) async {
  await prefs.setString(_currentKey, jsonEncode(info.toJson()));
  initAdhanNotifications();
  if (await FlutterForegroundTask.isRunningService) await FlutterForegroundTask.stopService();
  final result = await FlutterForegroundTask.startService(
    serviceId: 700,
    serviceTypes: [ForegroundServiceTypes.mediaPlayback],
    notificationTitle: 'حان الآن موعد أذان ${prayerNames[info.prayer]}',
    notificationText: '${_hm(info.time)} · ${info.city} · ${info.hijri}\n$_dua',
    notificationButtons: const [NotificationButton(id: 'stop', text: 'إيقاف الأذان')],
    callback: adhanTaskStart,
  );
  if (result is ServiceRequestFailure) {
    // Shown on the device setup page, so a failed adhan isn't silent.
    await prefs.setString(lastAdhanErrorKey, '${DateTime.now().toIso8601String()} · ${result.error}');
  }
}

const lastAdhanErrorKey = 'adhan.lastError';

/// Alarm entry point (runs in a background isolate, even when the app is closed).
@pragma('vm:entry-point')
Future<void> adhanAlarmCallback(int id) async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final scheduler = AdhanScheduler(AndroidAlarms(), prefs);
  if (id == AdhanScheduler.reminderId) {
    // Re-arm first: if the system kills this background work, tomorrow still retries.
    await AndroidAlarms().oneShotAt(DateTime.now().add(const Duration(days: 1)), AdhanScheduler.reminderId);
    await renewSchedule(prefs); // fetch the coming months and set the next 30 days
    return;
  }
  final info = await scheduler.takeDue(id, DateTime.now().toUtc());
  if (info == null) return; // already played, or replayed long after its time (e.g. reboot)
  await startAdhan(info, prefs);
}

@pragma('vm:entry-point')
void adhanTaskStart() => FlutterForegroundTask.setTaskHandler(AdhanTaskHandler());

/// Runs inside the foreground service: plays the adhan and stops on button, flip or end.
class AdhanTaskHandler extends TaskHandler {
  AudioPlayer? _player;
  StreamSubscription<void>? _flip;
  Timer? _safety;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(_currentKey);
    final info = raw == null ? null : AdhanInfo.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    // A restart by the system (after a kill) or a stale adhan must not replay from the start.
    if (starter == TaskStarter.system || info == null || DateTime.now().toUtc().difference(info.time) > const Duration(minutes: 6)) {
      _stop();
      return;
    }
    final s = PrayerSettings.load(prefs);
    final path = info.prayer == Prayer.fajr ? (s.fajrSoundPath ?? s.soundPath) : s.soundPath;

    _safety = Timer(const Duration(minutes: 6), _stop);
    _flip = flips(accelerometerEventStream().map((e) => (DateTime.now(), e.z))).listen((_) => _stop());

    if (path == null || !File(path).existsSync()) {
      // No sound chosen yet: the notification still shows; nothing to play.
      _safety = Timer(const Duration(minutes: 2), _stop);
      return;
    }
    // "Notification" usage: Android mutes it in silent, vibrate and Do Not Disturb.
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration(
      androidAudioAttributes: AndroidAudioAttributes(
        usage: AndroidAudioUsage.notification,
        contentType: AndroidAudioContentType.music,
      ),
      androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientMayDuck,
    ));
    final player = _player = AudioPlayer();
    player.processingStateStream.listen((st) {
      if (st == ProcessingState.completed) _stop();
    });
    try {
      await player.setFilePath(path);
      await player.play();
    } catch (_) {
      _stop();
    }
  }

  void _stop() => FlutterForegroundTask.stopService();

  @override
  void onNotificationButtonPressed(String id) {
    if (id == 'stop') _stop();
  }

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _safety?.cancel();
    await _flip?.cancel();
    await _player?.dispose();
  }
}

Map<Prayer, int> _parseCorrections(String json, String country) {
  final all = jsonDecode(json) as Map<String, dynamic>;
  final c = (all[country] as Map?) ?? const {};
  return {
    for (final e in aladhanKeys.entries)
      if (c[e.value] is int) e.key: c[e.value] as int,
  };
}

/// Prayer repo for the saved settings, with the official-timetable corrections.
Future<PrayerRepo?> prayerRepoFor(SharedPreferences prefs, http.Client client) async {
  final s = PrayerSettings.load(prefs);
  final loc = s.location;
  if (loc == null) return null;
  final dir = Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}prayer');
  final plain = PrayerRepo(Aladhan(client), dir, method: s.methodOverride);
  final now = DateTime.now();
  await plain.ensureCached(now, loc);
  try {
    final res = await client.get(Uri.parse('${feedBase}prayer_corrections.json')).timeout(const Duration(seconds: 15));
    if (res.statusCode == 200) await prefs.setString('prayer.corrections', utf8.decode(res.bodyBytes));
  } catch (_) {
    // offline: use the last copy
  }
  final days = await plain.days(DateTime(now.year, now.month), loc);
  final country = loc.countryCode.isNotEmpty ? loc.countryCode : (days.isEmpty ? '' : countryForTimezone(days.first.tz));
  final corr = _parseCorrections(prefs.getString('prayer.corrections') ?? '{}', country);
  return PrayerRepo(Aladhan(client), dir, method: s.methodOverride, corrections: corr, userOffsets: s.offsets);
}

/// Fetches/caches times and (re)schedules the next 30 days of adhan alarms.
Future<void> renewSchedule(SharedPreferences prefs, {http.Client? client}) async {
  final c = client ?? http.Client();
  final repo = await prayerRepoFor(prefs, c);
  if (repo == null) return;
  final s = PrayerSettings.load(prefs);
  final now = DateTime.now();
  final days = await repo.days(DateTime(now.year, now.month), s.location!);
  await AdhanScheduler(AndroidAlarms(), prefs).reschedule(days, s, now.toUtc());
}


/// The adhan is turned off (user request): cancel every alarm a previous version scheduled.
Future<void> disableAdhan(SharedPreferences prefs) async {
  final scheduler = AdhanScheduler(AndroidAlarms(), prefs);
  await scheduler.cancelAll();
  for (final id in [AdhanScheduler.reminderId, AdhanScheduler.testId]) {
    await AndroidAlarms().cancel(id);
  }
  await prefs.remove('adhan.info');
  if (await FlutterForegroundTask.isRunningService) await FlutterForegroundTask.stopService();
}
