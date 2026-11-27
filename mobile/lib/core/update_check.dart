import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

List<int>? _parts(String v) {
  final m = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(v);
  return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m[i]!)];
}

/// True when release tag [latestTag] (e.g. `v2.0.14`) is newer than [current] (e.g. `2.0.9`).
bool isNewer(String latestTag, String current) {
  final a = _parts(latestTag), b = _parts(current);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

class UpdateInfo {
  const UpdateInfo(this.version, this.pageUrl, {this.apkUrl});
  final String version;
  final String pageUrl;

  /// Direct APK download for this phone, when the release has one.
  final String? apkUrl;
}

/// The release asset for this phone: the small arm64 APK on 64-bit ARM, else the universal one.
String? pickApk(List<dynamic> assets, List<String> abis) {
  String? find(bool Function(String name) test) {
    for (final a in assets) {
      final name = (a as Map)['name'] as String? ?? '';
      if (name.endsWith('.apk') && test(name)) return a['browser_download_url'] as String?;
    }
    return null;
  }

  if (abis.contains('arm64-v8a')) {
    final arm = find((n) => n.endsWith('-arm64.apk'));
    if (arm != null) return arm;
  }
  return find((n) => !n.endsWith('-arm64.apk'));
}

/// Checks GitHub Releases for a newer APK, at most once a day.
class UpdateCheck {
  UpdateCheck(this.client, this.prefs, {this.abis = const []});
  final http.Client client;
  final SharedPreferences prefs;

  /// The phone's supported ABIs (device_info_plus), used to pick the APK.
  final List<String> abis;
  static const _api = 'https://api.github.com/repos/Mjadaa/islamic-shorts/releases/latest';
  static const _key = 'update.lastCheck';

  Future<UpdateInfo?> check({required String current, required DateTime now}) async {
    final last = prefs.getInt(_key);
    if (last != null && now.difference(DateTime.fromMillisecondsSinceEpoch(last)) < const Duration(hours: 24)) return null;
    try {
      final res = await client.get(Uri.parse(_api), headers: {'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 15));
      await prefs.setInt(_key, now.millisecondsSinceEpoch);
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final tag = j['tag_name'] as String? ?? '';
      if (!isNewer(tag, current)) return null;
      return UpdateInfo(tag.replaceFirst('v', ''), j['html_url'] as String,
          apkUrl: pickApk(j['assets'] as List? ?? const [], abis));
    } catch (_) {
      return null;
    }
  }
}
