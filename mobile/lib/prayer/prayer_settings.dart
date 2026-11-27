import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Aladhan methods offered for manual override (Sunni only: ids 0 and 7 are excluded).
const sunniMethods = <(int, String)>[
  (23, 'وزارة الأوقاف الأردنية'),
  (4, 'أم القرى، مكة المكرمة'),
  (5, 'الهيئة المصرية العامة للمساحة'),
  (3, 'رابطة العالم الإسلامي'),
  (8, 'منطقة الخليج'),
  (9, 'الكويت'),
  (10, 'قطر'),
  (16, 'دبي'),
  (1, 'جامعة العلوم الإسلامية، كراتشي'),
  (2, 'الجمعية الإسلامية لأمريكا الشمالية'),
  (11, 'سنغافورة'),
  (12, 'اتحاد المنظمات الإسلامية في فرنسا'),
  (13, 'رئاسة الشؤون الدينية، تركيا'),
  (14, 'الإدارة الدينية لمسلمي روسيا'),
  (15, 'لجنة رؤية الهلال'),
  (17, 'ماليزيا'),
  (18, 'تونس'),
  (19, 'الجزائر'),
  (20, 'إندونيسيا'),
  (21, 'المغرب'),
  (22, 'لشبونة'),
];

class PrayerSettings {
  const PrayerSettings({
    this.location,
    this.methodOverride,
    this.offsets = const {},
    this.hijriAdjust = 0,
    this.enabled = const {},
    this.soundPath,
    this.fajrSoundPath,
  });

  final PrayerLocation? location;

  /// null = Aladhan's automatic official method for the location.
  final int? methodOverride;

  /// User minutes per prayer (±).
  final Map<Prayer, int> offsets;
  final int hijriAdjust;

  /// Adhan on/off per prayer.
  final Map<Prayer, bool> enabled;

  /// Adhan audio chosen from the phone (null = bundled default).
  final String? soundPath;
  final String? fajrSoundPath;

  static const _key = 'prayer.settings';

  factory PrayerSettings.load(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    final j = raw == null ? const <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;
    Map<Prayer, T> byPrayer<T>(Object? m) => {
          for (final e in ((m as Map?) ?? const {}).entries)
            if (Prayer.values.any((p) => p.name == e.key)) Prayer.values.byName(e.key as String): e.value as T,
        };
    return PrayerSettings(
      location: j['location'] == null ? null : PrayerLocation.fromJson(j['location'] as Map<String, dynamic>),
      methodOverride: j['method'] as int?,
      offsets: byPrayer<int>(j['offsets']),
      hijriAdjust: j['hijriAdjust'] as int? ?? 0,
      enabled: {for (final p in adhanPrayers) p: true, ...byPrayer<bool>(j['enabled'])},
      soundPath: j['sound'] as String?,
      fajrSoundPath: j['fajrSound'] as String?,
    );
  }

  Future<void> save(SharedPreferences prefs) => prefs.setString(
        _key,
        jsonEncode({
          'location': location?.toJson(),
          'method': methodOverride,
          'offsets': {for (final e in offsets.entries) e.key.name: e.value},
          'hijriAdjust': hijriAdjust,
          'enabled': {for (final e in enabled.entries) e.key.name: e.value},
          'sound': soundPath,
          'fajrSound': fajrSoundPath,
        }),
      );

  PrayerSettings copyWith({
    PrayerLocation? location,
    int? methodOverride,
    bool clearMethod = false,
    Map<Prayer, int>? offsets,
    int? hijriAdjust,
    Map<Prayer, bool>? enabled,
    String? soundPath,
    String? fajrSoundPath,
  }) =>
      PrayerSettings(
        location: location ?? this.location,
        methodOverride: clearMethod ? null : (methodOverride ?? this.methodOverride),
        offsets: offsets ?? this.offsets,
        hijriAdjust: hijriAdjust ?? this.hijriAdjust,
        enabled: enabled ?? this.enabled,
        soundPath: soundPath ?? this.soundPath,
        fajrSoundPath: fajrSoundPath ?? this.fajrSoundPath,
      );
}
