import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../content/content_api.dart';
import '../prayer/models.dart';

class TodaySelection {
  const TodaySelection({this.hadith, this.tadabbur, this.poster, this.fatwa});
  final Hadith? hadith;
  final AyahNote? tadabbur;
  final IhItem? poster;
  final IhItem? fatwa;
}

enum AzkarTime { morning, evening }

/// Morning adhkar between Fajr and Dhuhr, evening between Asr and Isha.
/// Without prayer times: 04:00–12:00 and 15:00–20:00.
AzkarTime? azkarFor(DateTime now, PrayerDay? day) {
  if (day != null) {
    final t = day.times;
    bool between(Prayer a, Prayer b) => !now.isBefore(t[a]!) && now.isBefore(t[b]!);
    if (between(Prayer.fajr, Prayer.dhuhr)) return AzkarTime.morning;
    if (between(Prayer.asr, Prayer.isha)) return AzkarTime.evening;
    return null;
  }
  if (now.hour >= 4 && now.hour < 12) return AzkarTime.morning;
  if (now.hour >= 15 && now.hour < 20) return AzkarTime.evening;
  return null;
}

/// Chooses today's hadith, reflection, poster and fatwa from items never seen before,
/// and keeps the same choice for the whole day (stored per date, so it opens offline).
class TodayPicker {
  TodayPicker(this.prefs, this.seen, {DateTime Function()? clock, this.onSeen}) : clock = clock ?? DateTime.now;
  final SharedPreferences prefs;

  /// Shared watch history (clips and content keys). Picks are added to it.
  final Set<String> seen;
  final DateTime Function() clock;

  /// Persist a key as seen (LocalStore.markSeen in the app).
  final Future<void> Function(String key)? onSeen;

  String get _dayKey {
    final d = clock();
    return 'today.${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<TodaySelection> pick(ContentApi api) async {
    final stored = prefs.getString(_dayKey);
    if (stored != null) return _decode(jsonDecode(stored) as Map<String, dynamic>);

    final d = clock();
    final rnd = Random(d.year * 10000 + d.month * 100 + d.day);
    final m = await api.manifest();
    var unavailable = false; // something failed to load: don't lock today's choice, retry later

    Future<T?> first<T>(List<FileMeta> shards, Future<List<T>> Function(String file) load, String Function(T) key, [bool Function(T)? prefer]) async {
      final order = [...shards]..shuffle(rnd);
      for (final s in order) {
        List<T> items;
        try {
          items = await load(s.file);
        } on ContentUnavailable {
          unavailable = true;
          continue;
        }
        final fresh = items.where((i) => !seen.contains(key(i))).toList()..shuffle(rnd);
        if (fresh.isEmpty) continue;
        if (prefer != null) {
          final good = fresh.where(prefer).toList();
          if (good.isNotEmpty) return good.first;
        }
        return fresh.first;
      }
      return null;
    }

    final hadith = await first<Hadith>(m.hadithShards, api.hadiths, (h) => h.key);
    AyahNote? tadabbur;
    for (final s in [...m.tadabburSurahs]..shuffle(rnd)) {
      try {
        final notes = (await api.tadabbur(s)).where((n) => !seen.contains(n.key)).toList();
        if (notes.isNotEmpty) {
          final short = notes.where((n) => n.text.length < 1200).toList(); // fits a card; long ones only if nothing else
          final pool = short.isNotEmpty ? short : notes;
          tadabbur = pool[rnd.nextInt(pool.length)];
          break;
        }
      } on ContentUnavailable {
        unavailable = true;
        continue;
      }
    }
    final poster = await first<IhItem>(m.islamhouse['poster']?.shards ?? const [], api.islamhouse, (i) => i.key, (i) => i.image != null);
    final fatwa = await first<IhItem>(m.islamhouse['fatwa']?.shards ?? const [], api.islamhouse, (i) => i.key, (i) => i.html.isNotEmpty);

    final sel = TodaySelection(hadith: hadith, tadabbur: tadabbur, poster: poster, fatwa: fatwa);
    if (unavailable) return sel; // shown now, chosen again (and marked seen) once everything loads
    await prefs.setString(_dayKey, jsonEncode({
      'hadith': hadith?.toJson(),
      'tadabbur': tadabbur == null ? null : {'s': tadabbur.surah, 'a': tadabbur.ayah, 't': tadabbur.text},
      'poster': poster?.toJson(),
      'fatwa': fatwa?.toJson(),
    }));
    for (final k in [hadith?.key, tadabbur?.key, poster?.key, fatwa?.key]) {
      if (k == null) continue;
      seen.add(k);
      await onSeen?.call(k);
    }
    return sel;
  }

  static TodaySelection _decode(Map<String, dynamic> j) {
    final t = j['tadabbur'] as Map<String, dynamic>?;
    return TodaySelection(
      hadith: j['hadith'] == null ? null : Hadith.fromJson(j['hadith'] as Map<String, dynamic>),
      tadabbur: t == null ? null : AyahNote((t['s'] as num).toInt(), (t['a'] as num).toInt(), t['t'] as String),
      poster: j['poster'] == null ? null : IhItem.fromJson(j['poster'] as Map<String, dynamic>),
      fatwa: j['fatwa'] == null ? null : IhItem.fromJson(j['fatwa'] as Map<String, dynamic>),
    );
  }
}
