import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

const feedBase = 'https://mjadaa.github.io/islamic-shorts/v1/';

class FeedUnavailable implements Exception {
  const FeedUnavailable(this.cause);
  final Object cause;
  @override
  String toString() => 'FeedUnavailable($cause)';
}

class FeedResult<T> {
  const FeedResult(this.value, {required this.fromCache});
  final T value;
  final bool fromCache;
}

/// What clip selection needs from the feed (a fake implements it in tests).
abstract interface class ClipFeed {
  Future<List<Clip>> shard(String file);
  Future<List<Clip>> recent();
}

/// Reads the published feed. The index is cached on disk so the app still opens offline.
class FeedApi implements ClipFeed {
  FeedApi({this.base = feedBase, required this.client, required this.cacheDir});

  final String base;
  final http.Client client;
  final Directory cacheDir;

  File get _indexCache => File('${cacheDir.path}${Platform.pathSeparator}feed-index.json');

  Future<dynamic> _get(String path) async {
    final res = await client.get(Uri.parse(base + path)).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode} for $path');
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  Future<FeedResult<FeedIndex>> index() async {
    try {
      final json = await _get('index.json') as Map<String, dynamic>;
      final idx = FeedIndex.fromJson(json);
      await cacheDir.create(recursive: true);
      await _indexCache.writeAsString(jsonEncode(json));
      return FeedResult(idx, fromCache: false);
    } catch (e) {
      if (await _indexCache.exists()) {
        final json = jsonDecode(await _indexCache.readAsString()) as Map<String, dynamic>;
        return FeedResult(FeedIndex.fromJson(json), fromCache: true);
      }
      throw FeedUnavailable(e);
    }
  }

  @override
  Future<List<Clip>> shard(String file) async => [for (final row in await _get(file) as List) Clip.fromRow(row as List)];

  @override
  Future<List<Clip>> recent() async => shard('recent.json');
}
