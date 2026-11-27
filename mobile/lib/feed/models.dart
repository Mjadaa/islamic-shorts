/// Data published by the collector at `<base>/index.json` and `<base>/shards/NNN.json`.
library;

class Clip {
  const Clip({required this.id, required this.channel, required this.seconds, required this.title, this.day = 0, this.topics = const []});

  final String id;
  final int channel;
  final int seconds;
  final String title;

  /// Publish date as YYYYMMDD, 0 when unknown.
  final int day;
  final List<int> topics;

  /// Row: `[id, channel_index, seconds, title, day?, topics?]` (v1 rows have only the first four).
  factory Clip.fromRow(List<dynamic> row) => Clip(
        id: row[0] as String,
        channel: (row[1] as num).toInt(),
        seconds: (row[2] as num).toInt(),
        title: row[3] as String,
        day: row.length > 4 ? (row[4] as num).toInt() : 0,
        topics: row.length > 5 ? [for (final t in row[5] as List) (t as num).toInt()] : const [],
      );

  String get youtubeUrl => 'https://www.youtube.com/watch?v=$id';
  String get thumbnail => 'https://i.ytimg.com/vi/$id/hqdefault.jpg';

  @override
  bool operator ==(Object other) => other is Clip && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class Scholar {
  const Scholar(this.name, this.count);
  final String name;
  final int count;
}

class Channel {
  const Channel(this.id, this.name, this.scholar);
  final String id;
  final String name;
  final int scholar;
}

class Topic {
  const Topic(this.name, this.count);
  final String name;
  final int count;
}

class ShardMeta {
  const ShardMeta(this.file, this.count, this.scholars, this.topics);
  final String file;
  final int count;
  final Map<int, int> scholars;
  final Map<int, int> topics;
}

Map<int, int> _intMap(Object? m) =>
    {for (final e in ((m as Map?) ?? const {}).entries) int.parse(e.key as String): (e.value as num).toInt()};

class FeedIndex {
  const FeedIndex({required this.updated, required this.total, required this.scholars, required this.channels, required this.topics, required this.shards});

  final DateTime updated;
  final int total;
  final List<Scholar> scholars;
  final List<Channel> channels;
  final List<Topic> topics;
  final List<ShardMeta> shards;

  factory FeedIndex.fromJson(Map<String, dynamic> j) => FeedIndex(
        updated: DateTime.parse(j['updated'] as String),
        total: (j['total'] as num).toInt(),
        scholars: [for (final s in j['scholars'] as List) Scholar(s['name'] as String, (s['count'] as num).toInt())],
        channels: [for (final c in j['channels'] as List) Channel(c['id'] as String, c['name'] as String, (c['scholar'] as num).toInt())],
        topics: [for (final t in (j['topics'] as List?) ?? const []) Topic(t['name'] as String, (t['count'] as num).toInt())],
        shards: [
          for (final s in j['shards'] as List)
            ShardMeta(s['file'] as String, (s['count'] as num).toInt(), _intMap(s['scholars']), _intMap(s['topics'])),
        ],
      );

  String scholarOf(Clip c) => scholars[channels[c.channel].scholar].name;
}
