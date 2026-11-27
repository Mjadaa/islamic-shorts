import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Something the user saved: a clip, hadith, poster, fatwa, article, sermon, audio, dhikr or link.
class SavedItem {
  const SavedItem({required this.key, required this.kind, required this.data, required this.at});
  final String key;
  final String kind;
  final Map<String, dynamic> data;
  final DateTime at;
}

/// The part of the local store the reels feed uses (faked in widget tests).
abstract interface class ReelsStore {
  Future<void> markSeen(String key);
  Future<int> bumpToday();
  Future<int> todayCount();
  Future<void> save(SavedItem item);
  Future<void> unsave(String key);
  Future<bool> isSaved(String key);
  Future<void> hideClip(String id);
  Future<void> hideChannel(String channelId);
  Future<void> unhideChannel(String channelId);
  Future<Set<String>> seenIds();
  Future<void> clearSeen();
  Future<Set<String>> hiddenClips();
  Future<Set<String>> hiddenChannels();
}

/// Saved items list (faked in widget tests).
abstract interface class SavedStore {
  Future<List<SavedItem>> saved({String? kind});
  Future<void> unsave(String key);
}

/// On-device data that must survive app updates: watch history, saved items,
/// hidden clips/channels and the daily clip counter.
class LocalStore implements ReelsStore, SavedStore {
  LocalStore._(this._db, this._clock);

  final Database _db;
  final DateTime Function() _clock;

  static Future<LocalStore> open({String? path, DatabaseFactory? factory, DateTime Function()? clock}) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), 'islamic_shorts.db');
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          final b = db.batch()
            ..execute('CREATE TABLE seen(key TEXT PRIMARY KEY, at INTEGER NOT NULL)')
            ..execute('CREATE TABLE saved(key TEXT PRIMARY KEY, kind TEXT NOT NULL, data TEXT NOT NULL, at INTEGER NOT NULL)')
            ..execute('CREATE INDEX saved_kind ON saved(kind, at)')
            ..execute('CREATE TABLE hidden(key TEXT PRIMARY KEY, type TEXT NOT NULL)')
            ..execute('CREATE TABLE daily(day TEXT PRIMARY KEY, count INTEGER NOT NULL)');
          await b.commit(noResult: true);
        },
        // Later plans add tables here (onUpgrade, version 2+).
      ),
    );
    return LocalStore._(db, clock ?? DateTime.now);
  }

  Future<void> close() => _db.close();

  int get _now => _clock().millisecondsSinceEpoch;
  String get _today {
    final d = _clock();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  // ---- watch history ----
  @override
  Future<Set<String>> seenIds() async =>
      {for (final r in await _db.rawQuery('SELECT key FROM seen')) r['key'] as String};

  @override
  Future<void> markSeen(String key) => _db.rawInsert('INSERT OR IGNORE INTO seen(key, at) VALUES(?, ?)', [key, _now]);

  Future<void> markSeenBatch(Iterable<String> keys) async {
    final b = _db.batch();
    final at = _now;
    for (final k in keys) {
      b.rawInsert('INSERT OR IGNORE INTO seen(key, at) VALUES(?, ?)', [k, at]);
    }
    await b.commit(noResult: true);
  }

  @override
  Future<void> clearSeen() => _db.delete('seen');

  // ---- saved ----
  @override
  Future<void> save(SavedItem item) => _db.insert(
        'saved',
        {'key': item.key, 'kind': item.kind, 'data': jsonEncode(item.data), 'at': item.at.millisecondsSinceEpoch},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<void> unsave(String key) => _db.delete('saved', where: 'key = ?', whereArgs: [key]);

  @override
  Future<bool> isSaved(String key) async =>
      (await _db.query('saved', columns: ['key'], where: 'key = ?', whereArgs: [key], limit: 1)).isNotEmpty;

  @override
  Future<List<SavedItem>> saved({String? kind}) async {
    final rows = await _db.query('saved',
        where: kind == null ? null : 'kind = ?', whereArgs: kind == null ? null : [kind], orderBy: 'at DESC');
    return [
      for (final r in rows)
        SavedItem(
          key: r['key'] as String,
          kind: r['kind'] as String,
          data: jsonDecode(r['data'] as String) as Map<String, dynamic>,
          at: DateTime.fromMillisecondsSinceEpoch(r['at'] as int),
        ),
    ];
  }

  // ---- hidden ----
  Future<void> _hide(String key, String type) =>
      _db.insert('hidden', {'key': '$type:$key', 'type': type}, conflictAlgorithm: ConflictAlgorithm.ignore);
  Future<Set<String>> _hidden(String type) async => {
        for (final r in await _db.query('hidden', columns: ['key'], where: 'type = ?', whereArgs: [type]))
          (r['key'] as String).substring(type.length + 1),
      };

  @override
  Future<void> hideClip(String id) => _hide(id, 'clip');
  @override
  Future<void> hideChannel(String channelId) => _hide(channelId, 'channel');
  @override
  Future<void> unhideChannel(String channelId) => _db.delete('hidden', where: 'key = ?', whereArgs: ['channel:$channelId']);
  @override
  Future<Set<String>> hiddenClips() => _hidden('clip');
  @override
  Future<Set<String>> hiddenChannels() => _hidden('channel');

  // ---- daily counter ----
  @override
  Future<int> todayCount() async {
    final r = await _db.query('daily', columns: ['count'], where: 'day = ?', whereArgs: [_today]);
    return r.isEmpty ? 0 : r.first['count'] as int;
  }

  @override
  Future<int> bumpToday() async {
    final day = _today;
    await _db.rawInsert('INSERT INTO daily(day, count) VALUES(?, 1) ON CONFLICT(day) DO UPDATE SET count = count + 1', [day]);
    return todayCount();
  }
}
