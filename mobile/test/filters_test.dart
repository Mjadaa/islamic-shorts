import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/feed/models.dart';
import 'package:islamic_shorts/reels/filters.dart';
import 'package:shared_preferences/shared_preferences.dart';

FeedIndex idx(List<String> scholars, List<String> topics) => FeedIndex(
      updated: DateTime.utc(2026),
      total: 0,
      scholars: [for (final s in scholars) Scholar(s, 1)],
      channels: const [],
      topics: [for (final t in topics) Topic(t, 1)],
      shards: const [],
    );

void main() {
  test('filters survive scholars being removed or reordered', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = FiltersRepo(await SharedPreferences.getInstance());
    final before = idx(['ابن عثيمين', 'ابن باز', 'صالح الفوزان', 'مصطفى العدوي'], ['الصلاة', 'الصيام']);
    await repo.save(const ReelFilters(scholars: {1, 3}, topics: {1}, newestFirst: true), before);

    final after = idx(['ابن عثيمين', 'ابن باز', 'مصطفى العدوي', 'عبد السلام الشويعر'], ['الصيام', 'الصلاة']);
    final f = repo.load(after);
    expect(f.scholars, {1, 2}); // ابن باز, مصطفى العدوي at their new positions
    expect(f.topics, {0}); // الصيام moved
    expect(f.newestFirst, isTrue);
  });

  test('a removed scholar is dropped; if none remain the filter means all', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = FiltersRepo(await SharedPreferences.getInstance());
    await repo.save(const ReelFilters(scholars: {2}), idx(['أ', 'ب', 'صالح الفوزان'], []));
    expect(repo.load(idx(['أ', 'ب'], [])).scholars, isEmpty);
  });
}
