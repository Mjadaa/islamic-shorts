import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:islamic_shorts/content/content_api.dart';

const base = 'https://example.test/v1/content/';
String fx(String name) => File('test/fixtures/$name').readAsStringSync();

final routes = {
  'manifest.json': fx('manifest.json'),
  'hadith/000.json': fx('hadith_000.json'),
  'islamhouse/fatwa/000.json': fx('ih_fatwa.json'),
  'hisn.json': fx('hisn.json'),
  'quran.json': fx('quran.json'),
  'tadabbur/1.json': fx('tadabbur_1.json'),
};

http.Client client({bool offline = false}) => MockClient((req) async {
      if (offline) throw const SocketException('offline');
      final body = routes[req.url.toString().replaceFirst(base, '')];
      return body == null ? http.Response('nf', 404) : http.Response.bytes(body.codeUnits.isEmpty ? [] : _utf8(body), 200);
    });

List<int> _utf8(String s) => const Utf8Codec().encode(s);

void main() {
  late Directory cache;
  setUp(() => cache = Directory.systemTemp.createTempSync('content'));
  tearDown(() => cache.deleteSync(recursive: true));

  test('manifest, hadith, fatwa, hisn, quran, tadabbur parse', () async {
    final api = ContentApi(base: base, client: client(), cacheDir: cache);
    final m = await api.manifest();
    expect(m.hadithShards.first.file, 'hadith/000.json');
    expect(m.islamhouse['fatwa']!.count, greaterThan(0));
    expect(m.tafsirBooks.first.name, 'تفسير السعدي');
    final h = (await api.hadiths('hadith/000.json')).first;
    expect(h.text, isNotEmpty);
    expect(h.hints, isNotEmpty);
    final f = (await api.islamhouse('islamhouse/fatwa/000.json')).first;
    expect(f.author, 'محمد بن صالح العثيمين');
    expect(f.attachments.first.ext, 'MP3');
    final hisn = await api.hisn();
    expect(hisn.first.title, 'أذكار الصباح والمساء');
    expect(hisn.first.items.first.repeat, greaterThan(0));
    expect((await api.quran()).first.ayahs, hasLength(7));
    expect((await api.tadabbur(1)).first.ayah, 1);
  });

  test('works offline from the cache after one load', () async {
    await ContentApi(base: base, client: client(), cacheDir: cache).manifest();
    final offline = ContentApi(base: base, client: client(offline: true), cacheDir: cache);
    expect((await offline.manifest()).hadithShards, isNotEmpty);
  });

  test('offline with nothing cached → ContentUnavailable', () async {
    final offline = ContentApi(base: base, client: client(offline: true), cacheDir: cache);
    expect(offline.manifest(), throwsA(isA<ContentUnavailable>()));
  });

  test('cached content is served at once, without waiting for the network', () async {
    await ContentApi(base: base, client: client(), cacheDir: cache).manifest();
    final hanging = ContentApi(base: base, client: MockClient((_) => Completer<http.Response>().future), cacheDir: cache);
    final m = await hanging.manifest().timeout(const Duration(seconds: 2));
    expect(m.hadithShards, isNotEmpty);
  });
}
