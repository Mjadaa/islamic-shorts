/// Turns a pasted TikTok / Instagram / YouTube link into something the feed can embed.
/// Only the platforms' own public embed players are used (no scraping). Port of v1 links.js.
class ParsedLink {
  const ParsedLink({this.url, this.platform, this.embed, this.ytId, this.error});
  final String? url;
  final String? platform;
  final String? embed;
  final String? ytId;
  final String? error;
  bool get ok => error == null;

  Map<String, dynamic> toJson() => {'url': url, 'platform': platform, 'embed': embed, 'ytId': ytId};
  factory ParsedLink.fromJson(Map<String, dynamic> j) =>
      ParsedLink(url: j['url'] as String?, platform: j['platform'] as String?, embed: j['embed'] as String?, ytId: j['ytId'] as String?);
}

const platformNames = {'tiktok': 'تيك توك', 'instagram': 'إنستغرام', 'youtube': 'يوتيوب'};

ParsedLink parseLink(String raw) {
  final u = Uri.tryParse(raw.trim());
  if (u == null || !u.hasScheme || u.host.isEmpty) return const ParsedLink(error: 'هذا ليس رابطًا صحيحًا.');
  final host = u.host.replaceFirst(RegExp(r'^(www\.|m\.)'), '');
  final path = u.path;
  final href = u.toString();

  if (host == 'tiktok.com') {
    final m = RegExp(r'/video/(\d+)').firstMatch(path);
    if (m == null) {
      return const ParsedLink(error: 'استخدم رابط المقطع الكامل من تيك توك (فيه ‎/video/‎ ورقم المقطع)، لا الرابط المختصر.');
    }
    return ParsedLink(url: href, platform: 'tiktok', embed: 'https://www.tiktok.com/player/v1/${m[1]}?rel=0&description=0');
  }
  if (host == 'vm.tiktok.com' || host == 'vt.tiktok.com') {
    return const ParsedLink(error: 'الرابط المختصر من تيك توك لا يعمل هنا. افتحه في المتصفح وانسخ الرابط الكامل.');
  }
  if (host == 'instagram.com') {
    final m = RegExp(r'^/(reel|reels|p|tv)/([\w-]+)').firstMatch(path);
    if (m == null) return const ParsedLink(error: 'استخدم رابط منشور أو ريل من إنستغرام.');
    final kind = m[1] == 'reels' ? 'reel' : m[1];
    return ParsedLink(url: href, platform: 'instagram', embed: 'https://www.instagram.com/$kind/${m[2]}/embed/');
  }
  if (host == 'youtube.com' || host == 'youtu.be') {
    final id = host == 'youtu.be'
        ? path.substring(1)
        : path.startsWith('/shorts/')
            ? path.split('/')[2]
            : u.queryParameters['v'];
    if (id == null || !RegExp(r'^[\w-]{11}$').hasMatch(id)) return const ParsedLink(error: 'لم أجد رقم المقطع في رابط يوتيوب.');
    return ParsedLink(url: href, platform: 'youtube', ytId: id);
  }
  return const ParsedLink(error: 'الروابط المدعومة: تيك توك، إنستغرام، يوتيوب.');
}
