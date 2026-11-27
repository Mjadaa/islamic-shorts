# Plan 2: Flutter Foundation + Reels Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the Capacitor v1 app with a Flutter app (`mobile/`) that has the four-tab shell, a smooth reels feed with the 11 approved features, local storage that survives updates, and a signed APK built and released by GitHub Actions as an in-place update of v1.

**Architecture:** Pure-Dart logic (feed client, clip selection, search, link parsing, version check) is separated from widgets and unit-tested with fakes. One `YoutubePlayerController` is reused across pages (`loadVideoById`), wrapped behind a `ClipPlayer` interface so widget tests use a fake. Local data lives in SQLite (`sqflite`); small preferences in `shared_preferences`. State via `flutter_riverpod`.

**Tech Stack:** Flutter 3.41.9 / Dart 3.11.5 (same as the user's machine and CI), packages pinned to Dart-3.11-compatible versions: `youtube_player_iframe 6.0.4`, `flutter_riverpod 3.3.2`, `go_router 17.5.0`, `sqflite 2.4.2+1`, `shared_preferences 2.5.6`, `http 1.6.0`, `path_provider 2.1.6`, `share_plus 13.3.1`, `url_launcher 6.3.3`, `package_info_plus 10.2.2`, `cached_network_image 3.4.1`; dev: `sqflite_common_ffi` (version compatible with sqflite 2.4.2+1), `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-11-27-islamic-app-v2-design.md`

## Global Constraints
- Flutter `3.41.9` pinned in CI (`subosito/flutter-action`, `flutter-version: 3.41.9`).
- `applicationId` and namespace exactly `com.islamicshorts.app`; release signed with the existing keystore (secrets `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, PKCS12, alias `islamicshorts`) so v2 installs over v1.
- `versionCode` = `github.run_number` of `apk.yml` (continues above v1's 2), `versionName` = `2.0.<run_number>`.
- App name «مقاطع العلماء»; Arabic, RTL everywhere (`Locale('ar')`, `GlobalMaterialLocalizations`).
- Visual identity: ink `#0F2A2B` / `#17393A`, brass `#C8A35A`, paper `#F1EBDD`, mist `#A9B8B3`; video background black. Noto Naskh Arabic for headings and the scholar name (the distinctive element), Noto Sans Arabic for everything else, **bundled** as assets (OFL), never fetched at runtime.
- Feed base `https://mjadaa.github.io/islamic-shorts/v1/`. Row format `[id, channel_index, seconds, title, day, topics]`; tolerate rows with only the first 4 fields (day=0, topics=[]).
- YouTube only via the IFrame player; no download, no background playback.
- No repeats: a clip shown on screen for ≥1 s is recorded as seen and never offered again until history is cleared.
- Report link target: `https://github.com/Mjadaa/islamic-shorts/issues/new` (prefilled title/body).
- Update check: `https://api.github.com/repos/Mjadaa/islamic-shorts/releases/latest`, at most once per day.
- Out of scope here (later plans): Today page content, Library, prayer times/adhan, About page. Their tabs show a simple placeholder.

## Review Focus
1. Offline start or Pages down → app shows the last cached index and says the feed could not be refreshed; no crash, no blank screen. Test in Task 3.
2. A clip that YouTube refuses to embed (error 100/101/150/153) → marked seen and skipped automatically. Test in Task 6.
3. Filters that leave nothing (e.g., one scholar + one rare topic, all watched) → «شاهدت كل المقاطع لهذا الاختيار» with actions, not an endless spinner. Test in Task 4.
4. A hidden channel's clips never appear again, including from `recent.json` in newest-first mode. Test in Task 4.
5. Upgrading from v1 (same id, same key) installs over it; v2 starts with empty history and no crash on first launch. Verified in Task 9 on the user's phone.

---

### Task 1: Project scaffold, theme, RTL shell, CI build

**Files:**
- Create: `mobile/` via `flutter create --org com.islamicshorts --project-name islamic_shorts --platforms android mobile`, then edit `mobile/android/app/build.gradle.kts` (namespace/applicationId `com.islamicshorts.app`, release `signingConfig` read from `mobile/android/key.properties` when present: `storeFile`, `storePassword`, `keyAlias`, `keyPassword`, `storeType=pkcs12`), `mobile/android/app/src/main/AndroidManifest.xml` (label «مقاطع العلماء», INTERNET permission).
- Create: `mobile/assets/fonts/NotoNaskhArabic.ttf`, `mobile/assets/fonts/NotoSansArabic.ttf` (from `github.com/google/fonts` `ofl/notonaskharabic` and `ofl/notosansarabic`, OFL), declared in `pubspec.yaml`.
- Create: `mobile/lib/main.dart`, `mobile/lib/app/theme.dart`, `mobile/lib/app/shell.dart` (bottom bar: اليوم · مقاطع · المكتبة · المحفوظات; Today/Library show «قريبًا»).
- Replace: `.github/workflows/apk.yml` → Flutter build (Java 17 temurin, `flutter pub get`, `flutter test`, write `key.properties` + `.p12` from secrets into `$RUNNER_TEMP`, `flutter build apk --release --build-number ${{ github.run_number }} --build-name 2.0.${{ github.run_number }}`, `gh release create v2.0.<n>` with the APK). Trigger on `mobile/**` and the workflow file.
- Test: `mobile/test/shell_test.dart`

**Interfaces:**
- Produces: `AppColors` (`ink`, `ink2`, `brass`, `paper`, `mist`), `AppText.naskh` / `AppText.sans` font family names, `buildTheme() -> ThemeData`, `AppShell` widget with `tabs` (index 1 = reels).

- [ ] **Step 1:** Scaffold with `flutter create` (local Flutter 3.41.9), add the pinned dependencies, run `flutter pub get` → resolves.
- [ ] **Step 2: Failing test** `shell_test.dart`: pumping the app shows four tab labels in Arabic, `Directionality.of(context) == TextDirection.rtl`, tapping «مقاطع» switches the body.
- [ ] **Step 3:** Run `flutter test test/shell_test.dart` → FAIL.
- [ ] **Step 4:** Implement theme + shell + fonts.
- [ ] **Step 5:** Run `flutter test` → PASS; `flutter build apk --debug` locally → builds.
- [ ] **Step 6:** Commit `feat(mobile): Flutter scaffold, theme and RTL shell` and `ci: Flutter APK build` (workflow verified in Task 9).

### Task 2: Models and feed client with offline cache

**Files:**
- Create: `mobile/lib/feed/models.dart`, `mobile/lib/feed/feed_api.dart`
- Test: `mobile/test/feed_api_test.dart`

**Interfaces:**
- Produces:
  - `class Clip { String id; int channel; int seconds; String title; int day; List<int> topics; }` with `Clip.fromRow(List row)` (4-field rows → `day: 0, topics: []`).
  - `class FeedIndex { DateTime updated; int total; List<Scholar> scholars; List<Channel> channels; List<Topic> topics; List<ShardMeta> shards; }` (`Scholar{name,count}`, `Channel{id,name,scholar}`, `Topic{name,count}`, `ShardMeta{file,count, Map<int,int> scholars, Map<int,int> topics}`), `FeedIndex.fromJson`.
  - `class FeedApi { FeedApi({required String base, required http.Client client, required Directory cacheDir}); Future<FeedResult<FeedIndex>> index(); Future<List<Clip>> shard(String file); Future<List<Clip>> recent(); }` where `FeedResult<T>{T value; bool fromCache;}`. `index()` writes a cache copy on success and returns it with `fromCache: true` on network failure; throws `FeedUnavailable` only when there is no cache.

- [ ] **Step 1: Failing tests** (fake `http.Client` via `MockClient`): parses a real-shaped index (copy a trimmed `index.json` into `test/fixtures/`); 4-field rows parse; offline after one success returns cached with `fromCache: true`; offline with no cache throws `FeedUnavailable`.
- [ ] **Step 2:** `flutter test test/feed_api_test.dart` → FAIL. **Step 3:** Implement. **Step 4:** → PASS.
- [ ] **Step 5:** Commit `feat(mobile): feed models and client with offline cache`

### Task 3: Local store (history, saved, hidden, counters)

**Files:**
- Create: `mobile/lib/store/local_store.dart`
- Test: `mobile/test/local_store_test.dart` (uses `sqflite_common_ffi` in-memory)

**Interfaces:**
- Produces: `class LocalStore { static Future<LocalStore> open({String? path}); Future<Set<String>> seenIds(); Future<void> markSeen(String key); Future<void> clearSeen(); Future<void> save(SavedItem item); Future<void> unsave(String key); Future<List<SavedItem>> saved({String? kind}); Future<bool> isSaved(String key); Future<void> hideClip(String id); Future<void> hideChannel(String channelId); Future<void> unhideChannel(String channelId); Future<Set<String>> hiddenClips(); Future<Set<String>> hiddenChannels(); Future<int> bumpToday(); Future<int> todayCount(); }` and `class SavedItem { String key; String kind; Map<String,dynamic> data; DateTime at; }` (`kind` values used later: `clip`, `hadith`, `poster`, `fatwa`, `article`, `khotba`, `audio`, `dhikr`, `link`).
  - Tables: `seen(key TEXT PRIMARY KEY, at INTEGER)`, `saved(key TEXT PRIMARY KEY, kind TEXT, data TEXT, at INTEGER)`, `hidden(key TEXT PRIMARY KEY, type TEXT)`, `daily(day TEXT PRIMARY KEY, count INTEGER)`; schema `version: 1` with an `onUpgrade` hook for later plans.

- [ ] **Step 1: Failing tests** — 100,000 `markSeen` inside one batch then `seenIds()` returns them (size check) in under 2 s; save/unsave/isSaved; hidden channels roundtrip; `bumpToday` increments and resets on a new day (inject clock).
- [ ] **Step 2:** → FAIL. **Step 3:** Implement (`markSeen` uses `INSERT OR IGNORE`; expose `markSeenBatch` for the test). **Step 4:** → PASS.
- [ ] **Step 5:** Commit `feat(mobile): local store for history, saved and hidden`

### Task 4: Clip selection (filters, newest-first, hidden, no repeats)

**Files:**
- Create: `mobile/lib/reels/clip_source.dart`, `mobile/lib/reels/filters.dart`
- Test: `mobile/test/clip_source_test.dart`

**Interfaces:**
- Consumes: `FeedApi`, `FeedIndex`, `Clip`.
- Produces:
  - `class ReelFilters { Set<int> scholars; Set<int> topics; bool newestFirst; }` (empty set = all), persisted by `FiltersRepo` in shared_preferences keys `reels.scholars`, `reels.topics`, `reels.newest`.
  - `class ClipSource { ClipSource({required FeedApi api, required FeedIndex index, required ReelFilters filters, required Set<String> seen, required Set<String> hiddenClips, required Set<String> hiddenChannelIds, Random? random}); Future<List<Clip>> next(int n); bool get exhausted; }` — port of v1 `source.js`: weighted random shard choice by count of clips matching the selected scholars (and topics when set, using `ShardMeta.topics`), each shard used once per session, shuffle, skip seen/queued/hidden. `newestFirst`: drain `recent.json` (filtered the same way, sorted by `day` desc) before falling back to random shards.

- [ ] **Step 1: Failing tests** with a fake API (3 shards): only selected scholars returned; topic filter respected; seen and hidden-channel clips never returned (also from recent); no duplicates across 10 `next(5)` calls; newest-first returns recent clips in `day` order first; everything filtered out → `next` returns `[]` and `exhausted == true`.
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS.
- [ ] **Step 5:** Commit `feat(mobile): clip selection with filters, newest-first and no repeats`

### Task 5: Pure helpers — Arabic search, link parsing, report and update check

**Files:**
- Create: `mobile/lib/core/arabic.dart`, `mobile/lib/reels/search.dart`, `mobile/lib/links/parse_link.dart`, `mobile/lib/core/report.dart`, `mobile/lib/core/update_check.dart`
- Test: `mobile/test/helpers_test.dart`

**Interfaces:**
- Produces:
  - `String normalizeAr(String s)` — same rules as `collector/content/common.py::normalize_ar` (diacritics, tatweel, hashtags, alef/ya/ta-marbuta, `عبد X` joined, `ابن`→`بن`).
  - `class ClipSearch { ClipSearch(FeedApi api, FeedIndex index); Future<List<Clip>> query(String q, {int limit = 50}); }` — loads all shards lazily once (cached in memory), matches when every normalized query word appears in the normalized title.
  - `ParsedLink parseLink(String raw)` — port of v1 `links.js` (TikTok `/video/<digits>` → `https://www.tiktok.com/player/v1/<id>?rel=0&description=0`; Instagram `reel|reels|p|tv` → `/embed/`; YouTube shorts/watch/youtu.be → `ytId`; vm/vt.tiktok short links and other hosts → Arabic error strings identical to v1).
  - `Uri reportUri(Clip clip, String channelName)` — issue title `بلاغ عن مقطع: <id>`, body with title, channel, `https://www.youtube.com/watch?v=<id>` and a line for the reason.
  - `bool isNewer(String latestTag, String current)` (tags like `v2.0.14` vs `2.0.9`), `class UpdateCheck { Future<UpdateInfo?> check({required String current, required DateTime now}); }` (at most once per 24 h, stored in shared_preferences).

- [ ] **Step 1: Failing tests** — `normalizeAr` cases copied from the Python tests; search `"الوتر"` finds `"حكم صلاة الوتر"` and `"صلاه الوتر"` input works; all v1 link cases (same URLs as the v1 node check: tiktok full, vm short, instagram reels, youtube shorts, youtu.be, garbage, other host); `isNewer("v2.0.14","2.0.9") == true`, `isNewer("v2.0.9","2.0.9") == false`; report URI contains the encoded video URL.
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS.
- [ ] **Step 5:** Commit `feat(mobile): Arabic search, link parsing, report and update check`

### Task 6: Reels screen with the single reused player

**Files:**
- Create: `mobile/lib/reels/clip_player.dart` (interface + `YoutubeClipPlayer`), `mobile/lib/reels/reels_page.dart`, `mobile/lib/reels/clip_overlay.dart`, `mobile/lib/links/link_embed.dart` (WebView for TikTok/Instagram slides, via `webview_flutter` already pulled in by `youtube_player_iframe`)
- Test: `mobile/test/reels_page_test.dart` (with `FakeClipPlayer`)

**Interfaces:**
- Consumes: `ClipSource`, `LocalStore`, `FeedIndex`.
- Produces: `abstract class ClipPlayer { Stream<PlayerEvent> get events; Future<void> load(String id); Future<void> play(); Future<void> pause(); Future<void> setRate(double r); Future<void> seekToStart(); Widget view(); }`, `PlayerEvent` = `playing | paused | ended | error(int code)`; progress via `Stream<double> progress`.
  - Behavior: vertical `PageView`; the single player view is shown on the current page only (thumbnail `https://i.ytimg.com/vi/<id>/hqdefault.jpg` elsewhere); transparent gesture layer above it: tap = play/pause, double-tap = save as favorite (`SavedItem(kind: 'clip')`, heart animation), long-press = action sheet; overlay shows title (2 lines), scholar name in Naskh with the brass rule, channel, «فتح على يوتيوب», 2px brass progress line; `markSeen` after 1 s on screen; `bumpToday` per clip; on `error` → markSeen, toast «هذا المقطع غير متاح، ننتقل للتالي», advance; prefetch next page when 3 from the end; exhausted → end page with «اختيار مشايخ آخرين».
  - Manual links appear in the feed as in v1 (25% chance per slot while unwatched links exist); TikTok/Instagram slides embed in a WebView occupying the top 74%, swipe on the info area.

- [ ] **Step 1: Failing widget tests** — first clip loads into the fake player and becomes seen after 1 s (`tester.pump(1s)`); swipe → player `load(next.id)`; double-tap → `isSaved` true; error event → advances to next page and marks seen; exhausted source → end page text visible.
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS.
- [ ] **Step 5:** Commit `feat(mobile): reels screen with single reused YouTube player`

### Task 7: Reels features — speed, end behavior, long-press actions, filters & search UI, break reminder

**Files:**
- Create: `mobile/lib/reels/actions_sheet.dart`, `mobile/lib/reels/filter_sheet.dart`, `mobile/lib/reels/search_page.dart`, `mobile/lib/settings/reels_settings.dart`
- Modify: `mobile/lib/reels/reels_page.dart`, `mobile/lib/reels/clip_overlay.dart`
- Test: `mobile/test/reels_features_test.dart`

**Interfaces:**
- Produces: `class ReelsSettings { double defaultRate (1.0|1.25|1.5); bool loop; int breakAfter (0 = off, else e.g. 20/40/60); }` in shared_preferences keys `reels.rate`, `reels.loop`, `reels.breakAfter`.
  - Speed button on the overlay cycles 1× → 1.25× → 1.5× and calls `setRate`.
  - `ended` event: `loop` → `seekToStart`+`play`; otherwise advance.
  - Long-press sheet: «لا أريد هذا المقطع» (`hideClip` + advance), «إخفاء هذه القناة» (`hideChannel` + rebuild source), «مشاركة» (`share_plus`, text = title + YouTube URL), «إبلاغ» (`url_launcher` `reportUri`, external app), «حفظ/إزالة من المحفوظات».
  - Filter sheet: scholars (multi-select, counts) + topics (chips, counts) + «الأحدث أولًا» switch; applying rebuilds `ClipSource`.
  - Search page: text field → `ClipSearch.query` → list; tapping a result opens a reels view seeded with that clip first.
  - Break reminder: when `todayCount` hits a multiple of `breakAfter`, pause and show «شاهدت N مقطعًا اليوم. خذ استراحة؟» with «متابعة» / «إغلاق المقاطع».
  - Settings (reels part): default speed, loop vs next, newest-first default, break reminder (off/20/40/60), hidden channels list with «إظهار», clear history (confirm dialog).

- [ ] **Step 1: Failing widget tests** — speed button sets 1.25 then 1.5 then 1.0 on the fake; `ended` with `loop=false` advances, with `loop=true` seeks to start; «إخفاء هذه القناة» removes that channel's later clips; break dialog appears at count 20 when `breakAfter=20`.
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS.
- [ ] **Step 5:** Commit `feat(mobile): speed, loop, actions, filters, search and break reminder`

### Task 8: Saved tab (clips + links for now) and update banner

**Files:**
- Create: `mobile/lib/saved/saved_page.dart`, `mobile/lib/core/update_banner.dart`, `mobile/lib/links/links_page.dart` (add/remove manual links, as in v1)
- Test: `mobile/test/saved_test.dart`

**Interfaces:**
- Consumes: `LocalStore.saved`, `UpdateCheck`.
- Produces: Saved tab grouped by `kind` with a kind filter (only `clip` and `link` exist now; Plan 4 adds the rest); tapping a clip opens it in the reels view; swipe to remove. Update banner at the top of the shell when `UpdateCheck` reports a newer release: «يتوفر تحديث (2.0.N)» → opens the release page.

- [ ] **Step 1: Failing tests** — saved clip appears and unsave removes it; update banner shown for a newer tag and hidden otherwise.
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS.
- [ ] **Step 5:** Commit `feat(mobile): saved tab and update banner`

### Task 9: Release v2.0 build and retire v1

**Files:**
- Delete: `app/` (Capacitor v1), `.claude/launch.json` entry for it.
- Modify: `README.md` (app section: Flutter, how to build locally, APK from Releases).

- [ ] **Step 1:** Push the branch's merge to main (ask first), let `apk.yml` run; expected: `flutter test` passes in CI, release `v2.0.<n>` with `islamic-shorts-2.0.<n>.apk`; `apksigner verify --print-certs` in the log shows the same certificate digest as v1.0.2.
- [ ] **Step 2:** User installs the APK over v1 on the Xiaomi phone: app opens on the reels tab without uninstalling v1; clips play, swipe, double-tap save, long-press sheet, filters, search work.
- [ ] **Step 3:** Delete `app/`, update README, commit `chore: retire Capacitor v1 app`.
