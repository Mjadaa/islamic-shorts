import 'package:geolocator/geolocator.dart';

import 'models.dart';

/// Main Palestinian cities for manual selection (no GPS needed).
const palestineCities = [
  PrayerLocation(lat: 31.7683, lng: 35.2137, city: 'القدس', countryCode: 'PS'),
  PrayerLocation(lat: 31.9038, lng: 35.2034, city: 'رام الله', countryCode: 'PS'),
  PrayerLocation(lat: 32.2211, lng: 35.2544, city: 'نابلس', countryCode: 'PS'),
  PrayerLocation(lat: 31.5326, lng: 35.0998, city: 'الخليل', countryCode: 'PS'),
  PrayerLocation(lat: 31.5017, lng: 34.4668, city: 'غزة', countryCode: 'PS'),
  PrayerLocation(lat: 32.4594, lng: 35.2955, city: 'جنين', countryCode: 'PS'),
  PrayerLocation(lat: 32.3104, lng: 35.0286, city: 'طولكرم', countryCode: 'PS'),
  PrayerLocation(lat: 31.7054, lng: 35.2024, city: 'بيت لحم', countryCode: 'PS'),
  PrayerLocation(lat: 31.8667, lng: 35.4500, city: 'أريحا', countryCode: 'PS'),
  PrayerLocation(lat: 32.1896, lng: 34.9706, city: 'قلقيلية', countryCode: 'PS'),
  PrayerLocation(lat: 31.3462, lng: 34.3063, city: 'خان يونس', countryCode: 'PS'),
  PrayerLocation(lat: 31.2969, lng: 34.2435, city: 'رفح', countryCode: 'PS'),
];

const _tzCountry = {
  'Asia/Hebron': 'PS',
  'Asia/Gaza': 'PS',
  'Asia/Jerusalem': 'PS',
  'Asia/Amman': 'JO',
  'Asia/Riyadh': 'SA',
  'Africa/Cairo': 'EG',
  'Asia/Damascus': 'SY',
  'Asia/Beirut': 'LB',
};

/// Country code for official-timetable corrections, from the zone Aladhan reports.
String countryForTimezone(String tz) => _tzCountry[tz] ?? '';

class LocationUnavailable implements Exception {
  const LocationUnavailable(this.reason);
  final String reason;
}

/// One GPS fix (coarse is enough for prayer times). The city name comes later from
/// the user or stays «موقعي الحالي».
Future<PrayerLocation> currentLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) throw const LocationUnavailable('خدمة الموقع متوقفة في الجهاز');
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
  if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
    throw const LocationUnavailable('لم يُمنح إذن الموقع');
  }
  final p = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 20)),
  );
  return PrayerLocation(lat: p.latitude, lng: p.longitude, city: 'موقعي الحالي', countryCode: '');
}
