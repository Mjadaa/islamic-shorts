import '../core/arabic.dart';
import '../feed/feed_api.dart';
import '../feed/models.dart';

/// Title search over the whole reels catalog. Loads every shard once (on first search)
/// and keeps normalized titles in memory.
class ClipSearch {
  ClipSearch(this.api, this.index);
  final ClipFeed api;
  final FeedIndex index;
  List<(Clip, String)>? _all;

  Future<List<(Clip, String)>> _load() async => _all ??= [
        for (final s in index.shards)
          for (final c in await api.shard(s.file)) (c, ' ${normalizeAr(c.title)} '),
      ];

  Future<List<Clip>> query(String q, {int limit = 50}) async {
    final words = normalizeAr(q).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final out = <Clip>[];
    for (final (clip, title) in await _load()) {
      if (words.every(title.contains)) {
        out.add(clip);
        if (out.length >= limit) break;
      }
    }
    return out;
  }
}
