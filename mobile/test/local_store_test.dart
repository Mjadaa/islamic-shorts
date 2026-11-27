import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/store/local_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late LocalStore store;
  var now = DateTime(2026, 11, 27, 10);

  setUp(() async {
    now = DateTime(2026, 11, 27, 10);
    store = await LocalStore.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi, clock: () => now);
  });
  tearDown(() => store.close());

  test('large watch history stays fast', () async {
    final ids = [for (var i = 0; i < 100000; i++) 'v$i'];
    final sw = Stopwatch()..start();
    await store.markSeenBatch(ids);
    final seen = await store.seenIds();
    sw.stop();
    expect(seen.length, 100000);
    expect(seen.contains('v99999'), isTrue);
    expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('markSeen is idempotent and clearSeen empties history', () async {
    await store.markSeen('a');
    await store.markSeen('a');
    expect(await store.seenIds(), {'a'});
    await store.clearSeen();
    expect(await store.seenIds(), isEmpty);
  });

  test('save, isSaved, list by kind, unsave', () async {
    await store.save(SavedItem(key: 'clip:a', kind: 'clip', data: {'id': 'a', 'title': 'ت'}, at: now));
    await store.save(SavedItem(key: 'link:x', kind: 'link', data: {'url': 'x'}, at: now));
    expect(await store.isSaved('clip:a'), isTrue);
    expect((await store.saved(kind: 'clip')).single.data['title'], 'ت');
    expect((await store.saved()).length, 2);
    await store.unsave('clip:a');
    expect(await store.isSaved('clip:a'), isFalse);
  });

  test('hidden clips and channels', () async {
    await store.hideClip('v1');
    await store.hideChannel('UCa');
    await store.hideChannel('UCb');
    await store.unhideChannel('UCb');
    expect(await store.hiddenClips(), {'v1'});
    expect(await store.hiddenChannels(), {'UCa'});
  });

  test('daily counter resets on a new day', () async {
    expect(await store.bumpToday(), 1);
    expect(await store.bumpToday(), 2);
    expect(await store.todayCount(), 2);
    now = DateTime(2026, 11, 28, 0, 5);
    expect(await store.todayCount(), 0);
    expect(await store.bumpToday(), 1);
  });
}
