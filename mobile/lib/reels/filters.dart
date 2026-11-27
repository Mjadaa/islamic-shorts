import 'package:shared_preferences/shared_preferences.dart';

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

class FiltersRepo {
  const FiltersRepo(this.prefs);
  final SharedPreferences prefs;

  static Set<int> _ints(List<String>? l) => {for (final s in l ?? const <String>[]) ?int.tryParse(s)};

  ReelFilters load() => ReelFilters(
        scholars: _ints(prefs.getStringList('reels.scholars')),
        topics: _ints(prefs.getStringList('reels.topics')),
        newestFirst: prefs.getBool('reels.newest') ?? false,
      );

  Future<void> save(ReelFilters f) async {
    await prefs.setStringList('reels.scholars', [for (final i in f.scholars) '$i']);
    await prefs.setStringList('reels.topics', [for (final i in f.topics) '$i']);
    await prefs.setBool('reels.newest', f.newestFirst);
  }
}
