import 'package:shared_preferences/shared_preferences.dart';

import '../feed/models.dart';

/// What the user wants to see in the reels feed. Empty sets mean "all".
class ReelFilters {
  const ReelFilters({this.scholars = const {}, this.topics = const {}, this.newestFirst = false});
  final Set<int> scholars;
  final Set<int> topics;
  final bool newestFirst;

  ReelFilters copyWith({Set<int>? scholars, Set<int>? topics, bool? newestFirst}) => ReelFilters(
        scholars: scholars ?? this.scholars,
        topics: topics ?? this.topics,
        newestFirst: newestFirst ?? this.newestFirst,
      );
}

/// Saves filters by scholar/topic **name**, so they stay right when the published
/// list changes order or loses a scholar.
class FiltersRepo {
  const FiltersRepo(this.prefs);
  final SharedPreferences prefs;

  static Set<int> _indexes(List<String>? names, List<String> current) {
    final pos = {for (var i = 0; i < current.length; i++) current[i]: i};
    return {for (final n in names ?? const <String>[]) ?pos[n]};
  }

  ReelFilters load(FeedIndex index) => ReelFilters(
        scholars: _indexes(prefs.getStringList('reels.scholarNames'), [for (final s in index.scholars) s.name]),
        topics: _indexes(prefs.getStringList('reels.topicNames'), [for (final t in index.topics) t.name]),
        newestFirst: prefs.getBool('reels.newest') ?? false,
      );

  Future<void> save(ReelFilters f, FeedIndex index) async {
    await prefs.setStringList('reels.scholarNames', [for (final i in f.scholars) if (i < index.scholars.length) index.scholars[i].name]);
    await prefs.setStringList('reels.topicNames', [for (final i in f.topics) if (i < index.topics.length) index.topics[i].name]);
    await prefs.setBool('reels.newest', f.newestFirst);
  }
}
