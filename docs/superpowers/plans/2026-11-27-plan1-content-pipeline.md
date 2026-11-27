# Plan 1: Content Pipeline Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Collect and publish the Salafi text/image content (HadeethEnc hadith with benefits, IslamHouse posters/fatwas/articles/sermons/audios filtered by approved authors, Hisn al-Muslim, Quran + "تدبر وعمل") and enrich the reels feed with topics, dates and a "newest" list.

**Architecture:** New package `collector/content/` with one module per source. Each `sync()` is incremental, resumable across runs, and draws from a shared per-run request budget; a failing source is isolated. `publish.py` turns `data/content/` into static shards under `site/v1/content/`. The daily `collect.yml` job runs YouTube collect, then content sync, then builds the whole site once (one Pages artifact).

**Tech Stack:** Python 3.12 stdlib only (urllib, json, unittest), GitHub Actions, GitHub Pages.

**Spec:** `docs/superpowers/specs/2026-11-27-islamic-app-v2-design.md`

## Roadmap (all v2 plans)
| # | Plan | Depends on |
|---|---|---|
| 1 | Content pipeline (this file) | — |
| 2 | Flutter foundation + reels with the 11 features + APK workflow (replaces `app/`) | 1 (optional fields) |
| 3 | Prayer times (Aladhan + Palestine corrections) + adhan playback + Xiaomi setup | 2 |
| 4 | Today page, Library, Saved, About/sources | 1, 2, 3 |

Plan 1 goes first because its first sync is rate-limited and takes days.

## Global Constraints
- Free only; no API keys except `YT_API_KEY` (already a secret). IslamHouse uses its public key path `paV29H2gm56kvLPy`.
- Nothing from an IslamHouse author is published unless that author is `approved` in `authors.json`. Rule: the **first `prepared_by` entry with `kind == "author"`** must be approved; translators/reviewers/publishers are ignored.
- `authors.json` starts with only the 9 approved scholars (seeded by name match); every other author is added as `proposed` with its item count.
- HadeethEnc, Hisn al-Muslim, Quran text and the tafsir_api are approved wholesale.
- Tafsir books (السعدي، ابن عثيمين، ابن كثير، الميسر، أضواء البيان) are **not** mirrored (tens of MB); the manifest points the app at jsDelivr pinned to commit `311a038bf532fa84566ca1bb2cdbeb210da3d5ed`. Only `tadabbur-wa-amal` is mirrored (needed for Today cards).
- IslamHouse posters are published only when they have an image attachment (`JPG`, `JPEG`, `PNG`); PDF/ZIP/LINK posters are skipped.
- Articles/sermons with no `full_description` are published with title, description and attachments (the app opens the file externally).
- Every published item carries `source` and `url` (original link) for attribution.
- Polite crawling: ≥0.3 s between requests, retry transient errors 4× with backoff, per-run cap `CONTENT_MAX_REQUESTS` (default 3000).
- Reels feed stays readable by the installed v1 app: shard rows keep `[id, channel_index, seconds, title]` as the first four fields.
- Git-friendly storage: one entry per line, sorted keys (reuse `write_db` style).
- Deviation from spec §8.1, decided here: no separate search file. The reels shards already hold every title, so Plan 2 searches by loading shards on demand (cached). Same download size, one less artifact.
- `prayer_corrections.json` (spec §8.2) belongs to Plan 3, not here.

## Review Focus
1. A source answers HTML or garbage instead of JSON (IslamHouse does this for bad paths) → that source stops for this run, others continue, previously collected data is still published. Test in Task 6.
2. Author name variants (`ابن باز` / `بن باز`, diacritics, `عبدالعزيز` vs `عبد العزيز`) → seeding still recognizes the 9 scholars, and does **not** approve `عبد الله بن صالح الفوزان` as `صالح بن فوزان الفوزان`. Test in Task 2.
3. First sync bigger than one run's budget → next run resumes where it stopped without re-fetching stored items. Tests in Tasks 3 and 4.
4. The same hadith listed under several categories → stored once with all its category ids. Test in Task 3.
5. An author is later set to `rejected` → their items disappear from the next published site. Test in Task 7.

---

### Task 1: Shared HTTP + storage helpers

**Files:**
- Create: `collector/content/__init__.py` (empty), `collector/content/common.py`
- Test: `collector/tests/test_content_common.py`

**Interfaces:**
- Consumes: `collector.youtube.NetworkError`, `TRANSIENT`; `collector.collect.load_json`.
- Produces:
  - `class BudgetSpent(Exception)`
  - `class Fetcher` — `Fetcher(max_requests: int, delay: float = 0.3, opener=None)`; `__call__(url: str) -> Any` (parsed JSON); `.used: int`. Raises `BudgetSpent` before exceeding `max_requests`, `NetworkError` after 4 failed tries, `ValueError` if the body is not JSON. `opener(url) -> bytes` is injectable for tests.
  - `save_lines(path: Path, mapping: dict) -> None` — same format as `collect.write_db` (one `"key":value` per line, sorted); creates parent dirs.
  - `normalize_ar(text: str) -> str` — move `normalize_title` logic here; `build_site.normalize_title` becomes an alias import.

- [ ] **Step 1: Write failing tests**
```python
def test_budget_is_enforced():
    f = Fetcher(2, delay=0, opener=lambda u: b'{"a":1}')
    f("x"); f("y")
    with self.assertRaises(BudgetSpent): f("z")
    self.assertEqual(f.used, 2)

def test_transient_errors_retried_then_network_error():   # opener raises TimeoutError 3x then returns
def test_html_body_raises_value_error():                   # opener returns b"<!DOCTYPE html>..."
def test_save_lines_roundtrip():                           # load_json(save_lines(...)) == mapping, keys sorted, one per line
def test_normalize_ar_variants():
    self.assertEqual(normalize_ar("عبدالعزيز"), normalize_ar("عبد العزيز"))   # see Step 3
    self.assertEqual(normalize_ar("حُكمُ الصّلاةِ #shorts"), normalize_ar("حكم الصلاة"))
```
- [ ] **Step 2: Run** `python -m unittest collector.tests.test_content_common -v` → FAIL (module missing).
- [ ] **Step 3: Implement** `common.py`. `normalize_ar` = existing `normalize_title` plus: remove the space in `عبد ال…` compounds (`re.sub(r"\bعبد\s+", "عبد", t)`), and map `ابن ` → `بن `. Real opener uses `urllib.request.urlopen(url, timeout=30)` with a browser-like User-Agent; sleep `delay` before each request; retry on `TRANSIENT` with `2**attempt` backoff.
- [ ] **Step 4: Run** the new tests and the whole suite `python -m unittest discover -s collector/tests -t .` → all PASS (existing `normalize_title` tests still pass through the alias).
- [ ] **Step 5: Commit** `feat(content): shared fetcher, budget and storage helpers`

### Task 2: Approved-authors registry

**Files:**
- Create: `collector/content/authors.py`, `authors.json` (repo root, `{"_doc": "...", "authors": []}`)
- Test: `collector/tests/test_authors.py`

**Interfaces:**
- Consumes: `normalize_ar`, `load_json`.
- Produces:
  - `SEED_SCHOLARS: list[str]` — exactly: `"عبد العزيز بن عبد الله بن باز"`, `"محمد بن صالح العثيمين"`, `"صالح بن فوزان الفوزان"`, `"عبد الرزاق بن عبد المحسن البدر"`, `"مصطفى العدوي"`, `"صالح بن عبد الله العصيمي"`, `"عبد العزيز بن مرزوق الطريفي"`, `"وليد بن راشد السعيدان"`, `"سمير مصطفى"`.
  - `class Authors` — `Authors.load(path) -> Authors`; `.register(prepared_by: list[dict]) -> None` (adds unseen `kind=="author"` entries; status `approved` if `normalize_ar(seed)` is a substring of `normalize_ar(name)` for some seed, else `proposed`; increments `count`); `.main_author(prepared_by) -> dict | None`; `.is_publishable(prepared_by) -> bool`; `.reset_counts()`; `.save(path)` (sorted by status then `-count`).
  - Entry shape in file: `{"id": int, "name": str, "status": "approved"|"proposed"|"rejected", "count": int}`.

- [ ] **Step 1: Write failing tests** — seeding: `"محمد بن صالح العثيمين"`, `"عبدالعزيز بن عبدالله بن باز"`, `"الشيخ صالح بن فوزان الفوزان"` → approved; `"عبد الله بن صالح الفوزان"`, `"وزارة الصحة السعودية"` → proposed. `is_publishable` true only when the first `kind=="author"` entry is approved (a list where entry 0 is a translator with `kind=="translator"` and entry 1 an approved author → true). A manually `rejected` author stays rejected after `register` sees it again. Save/load roundtrip.
- [ ] **Step 2: Run** `python -m unittest collector.tests.test_authors -v` → FAIL.
- [ ] **Step 3: Implement** `authors.py` and the empty `authors.json`.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat(content): approved-authors registry seeded with the 9 scholars`

### Task 3: HadeethEnc sync

**Files:**
- Create: `collector/content/hadeethenc.py`
- Test: `collector/tests/test_hadeethenc.py`

**Interfaces:**
- Consumes: `Fetcher`, `save_lines`, `load_json`.
- Produces: `sync(get: Fetcher, data_dir: Path, log=print) -> dict` (stats `{"listed", "fetched", "stored"}`). Writes:
  - `data/content/hadith/categories.json` — `[{"id": int, "title": str, "parent": int|None, "count": int}]` from `/api/v1/categories/list/?language=ar`.
  - `data/content/hadith/hadiths.json` (save_lines) — `id -> {"title","text","attribution","grade","explanation","hints": [str],"words": [{"word","meaning"}],"categories": [int],"reference","url"}`; `text` = API `hadeeth`; `url` = `https://hadeethenc.com/ar/browse/hadith/<id>`.
  - Uses API base `https://hadeethenc.com/api/v1/`; lists each **root** category with `/hadeeths/list/?language=ar&category_id=<id>&page=<n>&per_page=100` (follow `meta.last_page`), then `/hadeeths/one/?language=ar&id=<id>` only for ids not yet in `hadiths.json`.
  - `hints` / `words_meanings` / `categories` may arrive as JSON lists **or** Python-repr strings; parse both (`ast.literal_eval` fallback).

- [ ] **Step 1: Write failing tests** with a fake `Fetcher` (dict url→payload): two root categories listing ids `{1,2}` and `{2,3}` → 3 detail fetches, hadith 2 stored once with both categories; second run with the same fake fetches 0 details; a run with `max_requests` that allows only 1 detail stores 1 and the next run stores the remaining 2; `hints` given as `"['a', 'b']"` is stored as `["a","b"]`.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat(content): incremental HadeethEnc mirror`

### Task 4: IslamHouse sync

**Files:**
- Create: `collector/content/islamhouse.py`
- Test: `collector/tests/test_islamhouse.py`

**Interfaces:**
- Consumes: `Fetcher`, `Authors`, `save_lines`.
- Produces: `TYPES = ("poster", "fatwa", "articles", "khotab", "audios")`; `sync(get: Fetcher, data_dir: Path, authors: Authors, log=print) -> dict`. Writes `data/content/islamhouse/<type>.json` (save_lines) — `id -> {"type","title","description","html","authors": [{"id","name","kind"}],"attachments": [{"url","ext","size","description"}],"added": int,"url"}`; `html` = `full_description` or `""`; `url` = `https://islamhouse.com/ar/<type>/<id>/`.
  - Listing: `https://api3.islamhouse.com/v3/paV29H2gm56kvLPy/main/<type>/ar/ar/<page>/50/json`, follow `links.next` until empty. Resume point per type stored in `data/content/islamhouse/_state.json` (`{"<type>": {"next_page": int, "complete": bool}}`); once `complete`, later runs only read pages until a page contains no new id.
  - If a listing row has no `attachments` key, fetch its `api_url` (get-item).
  - Calls `authors.register(row["prepared_by"])` for every row; `authors.reset_counts()` happens once per run before listing (counts reflect the current catalog).

- [ ] **Step 1: Write failing tests** — fake listing pages for `poster` (3 rows over 2 pages, one row missing `attachments` → triggers get-item) stores 3 items with attachments; authors registered with counts; budget exhausted mid-type → `_state.json` keeps `next_page` and the next run continues; after `complete`, a new first-page row is picked up and the run stops at the first page with no new ids.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat(content): IslamHouse mirror with author registration`

### Task 5: Hisn al-Muslim, Quran text and «تدبر وعمل»

**Files:**
- Create: `collector/content/hisn.py`, `collector/content/quran.py`
- Test: `collector/tests/test_hisn_quran.py`

**Interfaces:**
- Produces:
  - `hisn.sync(get, data_dir, log=print) -> dict` → `data/content/hisn.json`: `[{"id","title","audio","items": [{"id","text","repeat","audio"}]}]` from `https://www.hisnmuslim.com/api/ar/husn_ar.json` (top key is the language name; take the first value) and each chapter's `TEXT` url (switch `http://` to `https://`). Skips chapters already stored with items (fetched once, chapter-resumable).
  - `quran.sync(get, data_dir, log=print) -> dict` → `data/content/quran/quran.json` (`[{"surah": int, "name": str, "ayahs": [str]}]`, from `https://api.alquran.cloud/v1/quran/quran-uthmani`, fetched only if missing) and `data/content/tadabbur/<surah>.json` (`[{"ayah": int, "text": str}]`, from `https://cdn.jsdelivr.net/gh/spa5k/tafsir_api@311a038bf532fa84566ca1bb2cdbeb210da3d5ed/tafsir/tadabbur-wa-amal/<surah>.json`, only missing surahs).
  - `TAFSIR_CDN = "https://cdn.jsdelivr.net/gh/spa5k/tafsir_api@311a038bf532fa84566ca1bb2cdbeb210da3d5ed/tafsir/"`, `TAFSIR_BOOKS = [("ar-tafsir-as-saadi","تفسير السعدي"),("tafsir-ibn-uthaymeen","تفسير ابن عثيمين"),("ar-tafsir-ibn-kathir","تفسير ابن كثير"),("ar-tafsir-muyassar","التفسير الميسر"),("adwa-al-bayan","أضواء البيان")]` (used by publish).

- [ ] **Step 1: Write failing tests** — hisn: 2 chapters, budget for 1 chapter text → 1 stored with items, next run stores the other; `http://` text url fetched as `https://`. quran: stored once (second run makes 0 requests); tadabbur only fetches missing surahs.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat(content): Hisn al-Muslim, Quran text and tadabbur mirror`

### Task 6: Content sync entry point

**Files:**
- Create: `collector/content/sync.py`
- Test: `collector/tests/test_content_sync.py`

**Interfaces:**
- Consumes: all `sync()` functions, `Authors`, `Fetcher`.
- Produces: `run(get: Fetcher, root: Path, log=print) -> dict[str, str]` (source → `"ok"` | `"budget"` | `"error: <msg>"`) and `main()` reading `CONTENT_MAX_REQUESTS` (default `3000`). Order: `quran`, `hisn`, `hadeethenc`, `islamhouse` (cheap/once-only first). `BudgetSpent` stops the loop; `NetworkError`/`ValueError`/`ApiError`-like failures mark that source and continue. Saves `authors.json` at the end even on failure. Exit code always 0 (the log shows per-source status).

- [ ] **Step 1: Write failing tests** — a fake where `hisn` raises `ValueError("not JSON")` → returns `{"hisn": "error: ...", ...}` and later sources still ran; budget spent during `hadeethenc` → `islamhouse` is `"budget"` and `authors.json` was written.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat(content): sync entry point with per-source isolation`

### Task 7: Publish content to the site

**Files:**
- Create: `collector/content/publish.py`
- Modify: `collector/build_site.py` (`main()` also calls `publish_content`)
- Test: `collector/tests/test_publish_content.py`

**Interfaces:**
- Consumes: data files from Tasks 3–5, `Authors`, `TAFSIR_CDN`, `TAFSIR_BOOKS`.
- Produces (contract for Plan 4): `publish_content(root: Path, data_dir: Path, out_dir: Path) -> dict` writing under `site/v1/content/`:
  - `manifest.json`: `{"updated": iso, "hadith": {"categories": [...], "shards": [{"file","count"}]}, "islamhouse": {"<type>": {"count", "shards": [{"file","count"}]}}, "hisn": "hisn.json", "quran": "quran.json", "tadabbur": {"surahs": [int]}, "tafsir": {"cdn": TAFSIR_CDN, "books": [{"slug","name"}]}, "sources": [{"name","url"}]}`
  - `hadith/NNN.json` — arrays of hadith objects (with `"id"`), 400 per shard, ids hashed into shards like the reels.
  - `islamhouse/<type>/NNN.json` — only publishable items (`Authors.is_publishable`), posters only with an image attachment, each item gets `"author"` = main author name; 200 per shard.
  - `hisn.json`, `quran.json`, `tadabbur/<surah>.json` copied.
  - `sources` lists HadeethEnc, IslamHouse, حصن المسلم, alquran.cloud, tafsir_api, with homepage urls.

- [ ] **Step 1: Write failing tests** — proposed/rejected authors' items absent; approved present with `author`; PDF-only poster absent, JPG poster present; manifest counts equal shard row totals; changing an author to `rejected` and republishing removes their items.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS, whole suite PASS.
- [ ] **Step 5: Commit** `feat(content): publish content shards and manifest`

### Task 8: Reels feed: topics, dates, newest

**Files:**
- Create: `topics.json` (repo root), `collector/topics.py`
- Modify: `collector/build_site.py`
- Test: `collector/tests/test_collector.py` (extend `BuildTests`)

**Interfaces:**
- Produces:
  - `topics.json`: `{"topics": [{"name": str, "keywords": [str]}]}` — initial topics: عقيدة وتوحيد، الصلاة، الطهارة، الصيام، الزكاة والصدقة، الحج والعمرة، القرآن، الأذكار والدعاء، الرقائق والمواعظ، الأسرة والزواج، المعاملات، الأخلاق والآداب، الموت والآخرة، السيرة، طلب العلم، الفتن والبدع — each with 4–10 keywords (builder's call).
  - `topics.classify(title: str, topics: list) -> list[int]` (keyword match on `normalize_ar`).
  - Shard rows become `[id, channel_index, seconds, title, day, topics]` where `day` = `int("YYYYMMDD")` from `publishedAt` (0 if missing) and `topics` = list of topic indexes.
  - `index.json` gains `"topics": [{"name","count"}]` and each shard entry gains `"topics": {idx: count}`.
  - `site/v1/recent.json`: newest 1000 rows (same row format), sorted by `day` desc.

- [ ] **Step 1: Write failing tests** — title `"حكم صلاة الوتر"` classified into الصلاة; rows still start with the v1 four fields; `recent.json` sorted newest first and ≤1000; per-shard topic counts sum to the topic totals.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat(feed): topics, publish day and recent list for reels`

### Task 9: Wire into the daily workflow and verify live

**Files:**
- Modify: `.github/workflows/collect.yml`, `README.md`

- [ ] **Step 1:** In `collect.yml`, add after "Collect new videos": step "Sync content" (`if: ${{ !cancelled() }}`, `env: CONTENT_MAX_REQUESTS: "3000"`, `PYTHONUNBUFFERED: "1"`, `run: python -m collector.content.sync`). The commit step adds `data authors.json`.
- [ ] **Step 2:** README: a section «المحتوى النصي» (sources, `authors.json` review: change `proposed` → `approved`/`rejected`, `topics.json` editing).
- [ ] **Step 3:** Commit, push, dispatch `collect.yml`; when finished, verify: `curl https://mjadaa.github.io/islamic-shorts/v1/content/manifest.json` returns JSON with non-zero `hadith` shards and `hisn`; `authors.json` in the repo lists proposed authors with counts; `v1/index.json` has `topics`.
- [ ] **Step 4:** Commit `ci: daily content sync`.
