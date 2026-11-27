# Plan 3: Prayer Times + Adhan Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Accurate prayer times for the user's location (Palestine first, any country) from Aladhan with the country's official method, and an adhan at each prayer that plays the full adhan, respects silent/vibrate/DND, shows clearly on the lock screen, and stops by button or by flipping the phone face-down — reliable on Xiaomi.

**Architecture:** Pure-Dart prayer layer (Aladhan client, month cache, corrections, next-prayer logic) unit-tested with fakes. Scheduling uses `android_alarm_manager_plus` exact alarms (allowWhileIdle, wakeup, rescheduleOnReboot) for the next 30 days; each alarm wakes a Dart callback that starts a `flutter_foreground_task` service which posts the lock-screen notification (silent channel, public visibility, «إيقاف الأذان» button), checks the ringer mode via a tiny `MethodChannel` in `MainActivity` (`AudioManager.getRingerMode()`), plays the adhan asset with `just_audio` only in normal ringer mode, and listens to `sensors_plus` accelerometer to stop on a face-down flip. The collector publishes `prayer_corrections.json`.

**Tech Stack:** Flutter 3.41.9; `android_alarm_manager_plus 5.1.2`, `flutter_foreground_task 10.0.0`, `just_audio 0.10.6`, `sensors_plus 7.1.1`, `geolocator 14.1.2`, `permission_handler 13.0.2`, `android_intent_plus 6.1.0`, `device_info_plus 13.3.0`, `timezone 0.11.2`; Python collector for corrections.

**Spec:** `docs/superpowers/specs/2026-11-27-islamic-app-v2-design.md` (§8.2 المواقيت والأذان)

## Global Constraints
- Prayer times come only from Aladhan (`https://api.aladhan.com/v1/calendar/{year}/{month}?latitude=&longitude=` or `/v1/calendarByCity/{year}/{month}?city=&country=`); no in-app astronomical calculation.
- Method: Aladhan's automatic choice by location by default (Palestine → 23, Jordan Ministry of Awqaf); manual override offers only Sunni methods (exclude ids 0 and 7).
- Corrections: `site/v1/prayer_corrections.json` `{"<country code>": {"Fajr": int, "Dhuhr": int, "Asr": int, "Maghrib": int, "Isha": int}}` applied automatically, plus user ±minutes per prayer.
- Hijri date from Aladhan, user adjustment −2…+2 days.
- Cache the current and next month; works offline until the end of the cached range.
- Adhan: full recording; plays only when ringer mode is normal (silent/vibrate/DND → notification without sound); stops via notification button or face-down flip (z-axis < −8 m/s² for ≥ 0.6 s); Fajr may use a separate recording.
- Adhan recordings: freely licensed only (CC0 / CC BY-SA / public domain) with attribution in About. Candidates from Wikimedia Commons are listed in Task 6; the user picks after listening.
- Notification text: prayer name, time, city, Hijri date, and the post-adhan supplication «اللهم رب هذه الدعوة التامة…».
- Xiaomi/Redmi/POCO (MIUI/HyperOS), Huawei, Oppo, Vivo: guided setup (autostart, no battery restrictions, lock in recents) with a «تجربة الأذان بعد دقيقة» test.
- If the user hasn't opened the app for 25 days, a final scheduled notification asks them to open it so prayer times can be renewed.

## Review Focus
1. A day with Aladhan unreachable at month change → cached next month used; if nothing is cached, the Today card says times are unavailable instead of showing wrong ones.
2. DST/timezone change in the cached month → alarms use the timezone Aladhan returns per day, not the device's at scheduling time.
3. Phone on vibrate at Maghrib → notification appears, no sound.
4. Reboot → alarms restored without opening the app.
5. User changes location or method → all future alarms are replaced, none duplicated.

---

### Task 1: Aladhan client, month cache, corrections, next prayer
**Files:** `mobile/lib/prayer/models.dart`, `aladhan.dart`, `prayer_repo.dart`; test `mobile/test/prayer_test.dart`
**Produces:** `PrayerDay{DateTime date; String hijri; String tz; Map<Prayer, DateTime> times}` (`enum Prayer {fajr, sunrise, dhuhr, asr, maghrib, isha}`), `Aladhan.month(year, month, Location loc, {int? method}) -> MonthResult{List<PrayerDay> days; int methodId; String methodName}`, `PrayerRepo.ensureCached(now)`, `PrayerRepo.today(now)`, `PrayerRepo.next(now) -> (Prayer, DateTime)`, `applyCorrections(day, corrections, userOffsets)`.
- [ ] Failing tests with recorded Aladhan JSON fixtures (Ramallah, Gaza, London): parse times with `(EET)` suffixes, timezone per day, method id 23 for Palestine; cache read when offline; corrections + user offsets added; `next()` across midnight returns tomorrow's Fajr.
- [ ] Implement → pass → commit.

### Task 2: Location + settings model
**Files:** `mobile/lib/prayer/location.dart`, `prayer_settings.dart`; test `prayer_settings_test.dart`
**Produces:** `Location{double lat, lng; String city; String countryCode}` (GPS once via `geolocator`, or manual: Palestinian cities list — القدس، رام الله، نابلس، الخليل، غزة، جنين، طولكرم، بيت لحم، أريحا، قلقيلية، خان يونس، رفح — plus free-text city/country via `calendarByCity`), `PrayerSettings{methodOverride, offsets per prayer, hijriAdjust, enabled per prayer, voice, fajrVoice}` in shared_preferences.
- [ ] Tests for persistence and the Sunni-only method list → implement → commit.

### Task 3: Publish Palestine corrections from the collector
**Files:** `collector/prayer_corrections.py`, `prayer_corrections.json` (repo root, source of truth), `collector/build_site.py`; test `collector/tests/test_prayer_corrections.py`
- [ ] Compare Aladhan (method 23) with the official Palestinian Ministry of Awqaf timetable for Ramallah/Gaza for at least 7 sample days; record the per-prayer differences. If a constant offset exists, write it to `prayer_corrections.json` under `"PS"`; otherwise leave `{}` and note it.
- [ ] Publish the file to `site/v1/prayer_corrections.json`; test that build copies it and rejects non-integer values → commit.

### Task 4: Alarm scheduling
**Files:** `mobile/lib/adhan/scheduler.dart`; test `scheduler_test.dart` (fake alarm backend)
**Produces:** `AdhanScheduler.reschedule(List<PrayerDay> days, PrayerSettings s, DateTime now)` — cancels all previous ids, schedules enabled prayers for the next 30 days (alarm id = yyyymmdd*10 + prayer index), plus the "open the app" reminder on day 25; called on app start, after settings/location change and on month cache refresh.
- [ ] Tests: no duplicates after two reschedules; disabled prayers skipped; past times skipped; ids stable → implement → commit.

### Task 5: Adhan playback service + lock-screen notification + flip-to-stop
**Files:** `mobile/lib/adhan/adhan_service.dart`, `mobile/lib/adhan/flip_detector.dart`, `mobile/android/app/src/main/kotlin/.../MainActivity.kt` (ringer-mode channel), `AndroidManifest.xml` (permissions: `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `POST_NOTIFICATIONS`, `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION`, `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`; service declarations for alarm manager and foreground task); test `flip_detector_test.dart`
**Produces:** `FlipDetector(Stream<AccelerometerEvent>)` → `Stream<void> flipped` (z < −8 for ≥ 600 ms); `AdhanService.start(prayer, time, city, hijri)` → notification + sound (normal ringer only) + stop on button/flip/end.
- [ ] Unit test the flip detector with synthetic sensor streams (brief dip ignored, sustained face-down fires once) → implement.
- [ ] Device check on the user's Xiaomi: «تجربة الأذان بعد دقيقة» with the phone locked — notification on lock screen, adhan sounds; on vibrate → silent notification; flip → stops; button → stops → commit.

### Task 6: Adhan recordings
- [ ] The user listens and picks (one main, optionally one for Fajr) from freely licensed Wikimedia Commons recordings:
  - «Beautiful adhan.ogg» — CC0, 154 s
  - «Azan.ogg» — CC BY-SA 4.0, 183 s (Andrewler)
  - «Islamic call to worship.oga» — CC BY-SA 4.0, 210 s (Mahfoudou)
  - «The Adhan - Aaqib Azeez.mp3» — CC BY-SA 4.0, 86 s
- [ ] Add chosen files to `mobile/assets/adhan/`, attribution to `ABOUT` data → commit.

### Task 7: Prayer settings UI + Xiaomi setup + Today prayer card
**Files:** `mobile/lib/prayer/prayer_settings_page.dart`, `mobile/lib/adhan/device_setup_page.dart`, `mobile/lib/today/prayer_card.dart`; tests `prayer_ui_test.dart`
- [ ] Settings page (location, method, offsets, Hijri adjust, per-prayer toggles, voices, test adhan); device setup page (detect manufacturer via `device_info_plus`, open autostart/battery screens via `android_intent_plus`, fall back to app settings); Today tab shows the prayer card (next prayer + countdown + five times) until Plan 4 builds the full Today page.
- [ ] Widget tests: countdown text, "times unavailable" state, toggling a prayer reschedules → implement → commit.

### Task 8: Release and verify on the phone
- [ ] Merge (ask first), CI builds v2.0.n; on the Xiaomi: grant permissions through the setup screen, test adhan with the phone locked for one real prayer time and one test alarm, reboot and confirm the next prayer still fires.
