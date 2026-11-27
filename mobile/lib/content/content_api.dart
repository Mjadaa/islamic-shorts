import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha1;
import 'package:http/http.dart' as http;

const contentBase = 'https://mjadaa.github.io/islamic-shorts/v1/content/';

class ContentUnavailable implements Exception {
  const ContentUnavailable(this.cause);
  final Object cause;
}

class FileMeta {
  const FileMeta(this.file, this.count);
  final String file;
  final int count;
  factory FileMeta.fromJson(Map<String, dynamic> j) => FileMeta(j['file'] as String, (j['count'] as num).toInt());
}

class HadithCategory {
  const HadithCategory(this.id, this.title, this.parent, this.count);
  final int id;
  final String title;
  final int? parent;
  final int count;
}

class IhSection {
  const IhSection(this.count, this.shards);
  final int count;
  final List<FileMeta> shards;
}

class TafsirBook {
  const TafsirBook(this.slug, this.name);
  final String slug;
  final String name;
}

class Manifest {
  const Manifest({required this.hadithCategories, required this.hadithShards, required this.islamhouse, required this.tadabburSurahs, required this.tafsirCdn, required this.tafsirBooks, required this.sources});
  final List<HadithCategory> hadithCategories;
  final List<FileMeta> hadithShards;
  final Map<String, IhSection> islamhouse;
  final List<int> tadabburSurahs;
  final String tafsirCdn;
  final List<TafsirBook> tafsirBooks;
  final List<(String, String)> sources;

  factory Manifest.fromJson(Map<String, dynamic> j) => Manifest(
        hadithCategories: [
          for (final c in j['hadith']['categories'] as List)
            HadithCategory((c['id'] as num).toInt(), c['title'] as String, (c['parent'] as num?)?.toInt(), (c['count'] as num).toInt()),
        ],
        hadithShards: [for (final s in j['hadith']['shards'] as List) FileMeta.fromJson(s as Map<String, dynamic>)],
        islamhouse: {
          for (final e in (j['islamhouse'] as Map<String, dynamic>).entries)
            e.key: IhSection((e.value['count'] as num).toInt(), [for (final s in e.value['shards'] as List) FileMeta.fromJson(s as Map<String, dynamic>)]),
        },
        tadabburSurahs: [for (final n in j['tadabbur']['surahs'] as List) (n as num).toInt()],
        tafsirCdn: j['tafsir']['cdn'] as String,
        tafsirBooks: [for (final b in j['tafsir']['books'] as List) TafsirBook(b['slug'] as String, b['name'] as String)],
        sources: [for (final s in j['sources'] as List) (s['name'] as String, s['url'] as String)],
      );
}

class Hadith {
  const Hadith({required this.id, required this.title, required this.text, required this.attribution, required this.grade, required this.explanation, required this.hints, required this.categories, required this.url});
  final int id;
  final String title, text, attribution, grade, explanation, url;
  final List<String> hints;
  final List<int> categories;
  String get key => 'hadith:$id';

  factory Hadith.fromJson(Map<String, dynamic> j) => Hadith(
        id: (j['id'] as num).toInt(),
        title: j['title'] as String? ?? '',
        text: j['text'] as String? ?? '',
        attribution: j['attribution'] as String? ?? '',
        grade: j['grade'] as String? ?? '',
        explanation: j['explanation'] as String? ?? '',
        hints: [for (final h in (j['hints'] as List?) ?? const []) '$h'],
        categories: [for (final c in (j['categories'] as List?) ?? const []) (c as num).toInt()],
        url: j['url'] as String? ?? '',
      );
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'text': text, 'attribution': attribution, 'grade': grade, 'explanation': explanation, 'hints': hints, 'categories': categories, 'url': url};
}

class Attachment {
  const Attachment(this.url, this.ext, this.size, this.description);
  final String url, ext, size, description;
}

/// IslamHouse item: poster, fatwa, article, sermon (khotab) or audio lecture.
class IhItem {
  const IhItem({required this.id, required this.type, required this.title, required this.description, required this.html, required this.author, required this.attachments, required this.url});
  final int id;
  final String type, title, description, html, author, url;
  final List<Attachment> attachments;
  String get key => '$type:$id';
  Attachment? get image => attachments.where((a) => const {'JPG', 'JPEG', 'PNG'}.contains(a.ext)).firstOrNull;
  Attachment? get audio => attachments.where((a) => a.ext == 'MP3').firstOrNull;

  factory IhItem.fromJson(Map<String, dynamic> j) => IhItem(
        id: (j['id'] as num).toInt(),
        type: j['type'] as String,
        title: j['title'] as String? ?? '',
        description: j['description'] as String? ?? '',
        html: j['html'] as String? ?? '',
        author: j['author'] as String? ?? '',
        attachments: [
          for (final a in (j['attachments'] as List?) ?? const [])
            Attachment(a['url'] as String? ?? '', a['ext'] as String? ?? '', a['size'] as String? ?? '', a['description'] as String? ?? ''),
        ],
        url: j['url'] as String? ?? '',
      );
  Map<String, dynamic> toJson() => {
        'id': id, 'type': type, 'title': title, 'description': description, 'html': html, 'author': author, 'url': url,
        'attachments': [for (final a in attachments) {'url': a.url, 'ext': a.ext, 'size': a.size, 'description': a.description}],
      };
}

class Dhikr {
  const Dhikr(this.id, this.text, this.repeat, this.audio);
  final int id;
  final String text;
  final int repeat;
  final String audio;
}

class HisnChapter {
  const HisnChapter(this.id, this.title, this.audio, this.items);
  final int id;
  final String title, audio;
  final List<Dhikr> items;
}

class Surah {
  const Surah(this.number, this.name, this.ayahs);
  final int number;
  final String name;
  final List<String> ayahs;
}

/// One ayah's note in a tafsir book or in «تدبر وعمل».
class AyahNote {
  const AyahNote(this.surah, this.ayah, this.text);
  final int surah, ayah;
  final String text;
  String get key => 'tadabbur:$surah:$ayah';
}

/// Reads the published content with an on-disk cache, so anything opened once works offline.
class ContentApi {
  ContentApi({this.base = contentBase, required this.client, required this.cacheDir});
  final String base;
  final http.Client client;
  final Directory cacheDir;
  Manifest? _manifest;

  File _cacheFile(String url) => File('${cacheDir.path}${Platform.pathSeparator}c-${sha1.convert(utf8.encode(url))}.json');

  /// Cache first (instant, works offline); the network refreshes the copy in the background
  /// so the next open shows any update.
  Future<dynamic> _get(String url) async {
    final f = _cacheFile(url);
    if (await f.exists()) {
      try {
        final cached = jsonDecode(await f.readAsString());
        _fetch(url, f).ignore();
        return cached;
      } catch (_) {
        await f.delete(); // corrupted copy: fetch fresh below
      }
    }
    return _fetch(url, f);
  }

  Future<dynamic> _fetch(String url, File f) async {
    try {
      final res = await client.get(Uri.parse(url)).timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final body = utf8.decode(res.bodyBytes);
      final json = jsonDecode(body);
      await cacheDir.create(recursive: true);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(body);
      await tmp.rename(f.path);
      return json;
    } catch (e) {
      throw ContentUnavailable(e);
    }
  }

  Future<Manifest> manifest() async => _manifest ??= Manifest.fromJson(await _get('${base}manifest.json') as Map<String, dynamic>);

  Future<List<Hadith>> hadiths(String file) async => [for (final j in await _get(base + file) as List) Hadith.fromJson(j as Map<String, dynamic>)];

  Future<List<IhItem>> islamhouse(String file) async => [for (final j in await _get(base + file) as List) IhItem.fromJson(j as Map<String, dynamic>)];

  Future<List<HisnChapter>> hisn() async => [
        for (final c in await _get('${base}hisn.json') as List)
          HisnChapter((c['id'] as num).toInt(), c['title'] as String, c['audio'] as String? ?? '', [
            for (final i in c['items'] as List)
              Dhikr((i['id'] as num).toInt(), i['text'] as String, (i['repeat'] as num?)?.toInt() ?? 1, i['audio'] as String? ?? ''),
          ]),
      ];

  Future<List<Surah>> quran() async => [
        for (final s in await _get('${base}quran.json') as List)
          Surah((s['surah'] as num).toInt(), s['name'] as String, [for (final a in s['ayahs'] as List) a as String]),
      ];

  Future<List<AyahNote>> tadabbur(int surah) async =>
      [for (final r in await _get('${base}tadabbur/$surah.json') as List) AyahNote(surah, (r['ayah'] as num).toInt(), r['text'] as String)];

  /// A full tafsir book for one surah, from the pinned CDN.
  Future<List<AyahNote>> tafsir(String slug, int surah) async {
    final m = await manifest();
    return [
      for (final r in await _get('${m.tafsirCdn}$slug/$surah.json') as List)
        AyahNote(surah, ((r['ayah'] ?? 0) as num).toInt(), r['text'] as String? ?? ''),
    ];
  }
}
