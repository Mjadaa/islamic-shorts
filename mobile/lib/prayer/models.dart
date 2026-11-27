import 'package:timezone/data/latest.dart' as tzdata;

enum Prayer { fajr, sunrise, dhuhr, asr, maghrib, isha }

const prayerNames = {
  Prayer.fajr: 'الفجر',
  Prayer.sunrise: 'الشروق',
  Prayer.dhuhr: 'الظهر',
  Prayer.asr: 'العصر',
  Prayer.maghrib: 'المغرب',
  Prayer.isha: 'العشاء',
};

/// The five prayers that get an adhan (sunrise is shown but has none).
const adhanPrayers = [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha];

const aladhanKeys = {
  Prayer.fajr: 'Fajr',
  Prayer.sunrise: 'Sunrise',
  Prayer.dhuhr: 'Dhuhr',
  Prayer.asr: 'Asr',
  Prayer.maghrib: 'Maghrib',
  Prayer.isha: 'Isha',
};

bool _tzReady = false;

/// Loads the timezone database once (Aladhan times are local to the city's zone).
void initPrayerTimeZones() {
  if (_tzReady) return;
  tzdata.initializeTimeZones();
  _tzReady = true;
}

class PrayerLocation {
  const PrayerLocation({required this.lat, required this.lng, required this.city, required this.countryCode});
  final double lat;
  final double lng;
  final String city;

  /// ISO 3166 alpha-2, used for official-timetable corrections (e.g. "PS").
  final String countryCode;

  String get key => '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}';

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng, 'city': city, 'cc': countryCode};
  factory PrayerLocation.fromJson(Map<String, dynamic> j) => PrayerLocation(
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        city: j['city'] as String? ?? '',
        countryCode: j['cc'] as String? ?? '',
      );
}

class PrayerDay {
  const PrayerDay({required this.date, required this.hijri, required this.tz, required this.times});

  /// Local calendar date in the city's timezone (time part 00:00).
  final DateTime date;
  final String hijri;
  final String tz;

  /// Prayer instants in UTC.
  final Map<Prayer, DateTime> times;
}

class MonthResult {
  const MonthResult(this.days, this.methodId, this.methodName);
  final List<PrayerDay> days;
  final int methodId;
  final String methodName;
}

/// Shift times by official corrections plus the user's own minutes.
PrayerDay applyOffsets(PrayerDay d, Map<Prayer, int> corrections, Map<Prayer, int> user) => PrayerDay(
      date: d.date,
      hijri: d.hijri,
      tz: d.tz,
      times: {
        for (final e in d.times.entries)
          e.key: e.value.add(Duration(minutes: (corrections[e.key] ?? 0) + (user[e.key] ?? 0))),
      },
    );
