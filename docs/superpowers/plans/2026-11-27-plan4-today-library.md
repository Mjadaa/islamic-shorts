# Plan 4: Today, Library, Saved — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Turn the published text content (Plan 1) into the app's Today page, a Library to browse it, and Saved for every kind.

**Architecture:** `ContentApi` reads `site/v1/content/manifest.json` and its files with an on-disk cache (works offline after first load). A pure `TodayPicker` chooses today's hadith / tadabbur / poster / fatwa from unseen items, stable for the whole day (stored by date). Library screens are thin lists/readers over `ContentApi`. Saved stores a small JSON snapshot so items open without network.

**Spec:** `docs/superpowers/specs/2026-11-27-islamic-app-v2-design.md` §8.2 (صفحة اليوم، المكتبة، المحفوظات)

## Global Constraints
- Content base `https://mjadaa.github.io/islamic-shorts/v1/content/`; manifest format from Plan 1 Task 7.
- Today items never repeat: shown item keys (`hadith:<id>`, `tadabbur:<s>:<a>`, `poster:<id>`, `fatwa:<id>`) go into the same seen history as clips; the day's picks are stored per date so reopening the app shows the same items all day.
- Azkar of the time: morning between Fajr and Dhuhr, evening between Asr and Isha (from the prayer card's times; fallback 04:00–12:00 / 15:00–20:00 when no location).
- IslamHouse sections may be empty until authors are approved → friendly empty state, never an error.
- Tafsir books load from the pinned jsDelivr CDN in the manifest, per surah, cached.
- RTL, brand palette, Naskh for headings and sacred text.

## Review Focus
1. Offline after a first visit → Today and opened library items still show from cache.
2. Manifest has zero posters/fatwas → those Today cards are simply absent.
3. All hadiths seen → Today hadith card says so instead of crashing.
4. A saved item opens with no network (snapshot).

---
### Task 1: ContentApi + models (tests: parse real-shaped manifest, cache offline, missing file → error state)
### Task 2: TodayPicker (tests: stable per day, unseen only, new day → new picks, exhausted → null; azkar window)
### Task 3: Today page (date header, prayer card, azkar card, hadith card with «فوائد الحديث» and save, tadabbur card, poster card, fatwa card) — widget test with fake ContentApi
### Task 4: Library: hadith categories → list → reader; Hisn chapters → reader with repeat counter + audio; Quran surahs → ayahs + tafsir/tadabbur sheet; IslamHouse sections (posters gallery, fatwas/articles/sermons/audios lists, attachments opened externally) — widget tests for empty states and navigation
### Task 5: Saved for all kinds (snapshot open), About/sources page; wire tabs; release
