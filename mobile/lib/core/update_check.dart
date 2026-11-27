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
  const UpdateInfo(this.version, this.pageUrl);
  final String version;
  final String pageUrl;
}

/// Checks GitHub Releases for a newer APK, at most once a day.
class UpdateCheck {
  UpdateCheck(this.client, this.prefs);
  final http.Client client;
  final SharedPreferences prefs;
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
      return isNewer(tag, current) ? UpdateInfo(tag.replaceFirst('v', ''), j['html_url'] as String) : null;
    } catch (_) {
      return null;
    }
  }
}
