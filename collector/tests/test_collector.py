import json
import tempfile
import unittest
from pathlib import Path

from collector.build_site import build, normalize_title
from collector.collect import Collector, accept, parse_duration
from collector.suggest import suggest
from collector.youtube import ApiError, QuotaExceeded, YouTube


def video(vid, seconds=60, embeddable=True, privacy="public", live="none", title=None, published="2024-01-01T00:00:00Z"):
    return {
        "id": vid,
        "snippet": {"title": title or f"title {vid}", "publishedAt": published, "liveBroadcastContent": live},
        "contentDetails": {"duration": f"PT{seconds // 60}M{seconds % 60}S"},
        "status": {"embeddable": embeddable, "privacyStatus": privacy},
    }


class FakeYouTube(YouTube):
    """Serves playlists/videos from memory; quota accounting is the real one."""

    def __init__(self, playlists, videos, budget=10_000, page_size=50):
        super().__init__("test-key", budget)
        self.playlists = playlists  # playlist_id -> [(video_id, published)] newest first
        self.video_db = videos      # video_id -> resource
        self.page_size = page_size
        self.calls = []

    def _request(self, endpoint, params):
        self.calls.append((endpoint, dict(params)))
        if endpoint == "playlistItems":
            pid = params["playlistId"]
            if pid not in self.playlists:
                raise ApiError(404, "playlistNotFound")
            token = params.get("pageToken")
            if token == "bad":
                raise ApiError(400, "invalidPageToken")
            start = int(token or 0)
            rows = self.playlists[pid][start:start + self.page_size]
            nxt = start + self.page_size
            data = {"items": [{"contentDetails": {"videoId": v, "videoPublishedAt": p}} for v, p in rows]}
            if nxt < len(self.playlists[pid]):
                data["nextPageToken"] = str(nxt)
            return data
        if endpoint == "videos":
            return {"items": [self.video_db[i] for i in params["id"].split(",") if i in self.video_db]}
        if endpoint == "search":
            return {"items": [{"snippet": {"channelId": "UCnew", "title": "new", "description": ""}},
                              {"snippet": {"channelId": "UCa", "title": "known", "description": ""}}]}
        raise AssertionError(endpoint)


def config(*channels, **extra):
    return {"max_duration_seconds": 180, "store_max_seconds": 600, **extra, "channels": [
        {"channel_id": cid, "name": cid, "scholar": scholar, "status": status}
        for cid, scholar, status in channels
    ]}


def pub(i):
    return f"2024-01-{i:02d}T00:00:00Z" if i < 29 else f"2024-02-{i - 28:02d}T00:00:00Z"


class UnitTests(unittest.TestCase):
    def test_parse_duration(self):
        self.assertEqual(parse_duration("PT59S"), 59)
        self.assertEqual(parse_duration("PT1M5S"), 65)
        self.assertEqual(parse_duration("PT2H"), 7200)
        self.assertEqual(parse_duration("P1DT1S"), 86401)
        self.assertEqual(parse_duration("P0D"), 0)
        self.assertEqual(parse_duration(None), 0)

    def test_accept_filters(self):
        self.assertEqual(accept(video("a", 90), 600)[1], 90)
        self.assertIsNone(accept(video("a", 700), 600))
        self.assertIsNone(accept(video("a", embeddable=False), 600))
        self.assertIsNone(accept(video("a", privacy="unlisted"), 600))
        self.assertIsNone(accept(video("a", live="upcoming"), 600))
        self.assertIsNone(accept(video("a", 0), 600))

    def test_normalize_title(self):
        self.assertEqual(normalize_title("حُكمُ الصّلاةِ #shorts"), normalize_title("حكم الصلاة!!"))
        self.assertEqual(normalize_title("إحسان"), normalize_title("احسان"))


class CollectorTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())

    def make(self, n_videos=120, budget=10_000, page_size=50):
        ids = [f"v{i:03d}" for i in range(n_videos)]
        # newest first; v000 is newest
        playlist = [(v, pub(n_videos - i) if n_videos - i < 57 else "2024-02-28T00:00:00Z") for i, v in enumerate(ids)]
        videos = {v: video(v, seconds=30 if i % 3 else 400) for i, v in enumerate(ids)}
        return FakeYouTube({"UUa": playlist}, videos, budget, page_size), ids

    def collector(self, yt, cfg=None):
        cfg = cfg or config(("UCa", "S", "approved"), ("UCx", "S", "proposed"))
        return Collector(yt, cfg, self.tmp, log=lambda *_: None)

    def test_full_backfill_stores_everything_under_store_max(self):
        yt, ids = self.make()
        self.collector(yt).run()
        db = json.loads((self.tmp / "db" / "UCa.json").read_text(encoding="utf-8"))
        self.assertEqual(len(db), 120)  # 400s videos kept (store_max 600) for later
        state = json.loads((self.tmp / "state.json").read_text(encoding="utf-8"))
        self.assertTrue(state["channels"]["UCa"]["backfill"]["done"])
        self.assertNotIn("UCx", state["channels"])  # proposed channels are ignored
        self.assertEqual(yt.used, 6)  # 3 playlist pages + 3 videos calls

    def test_budget_spreads_backfill_across_runs(self):
        yt, _ = self.make(budget=2)
        remaining = self.collector(yt).run()
        self.assertEqual(remaining, 1)
        self.assertEqual(len(json.loads((self.tmp / "db" / "UCa.json").read_text(encoding="utf-8"))), 50)
        # next day: fresh budget continues from the saved token
        yt2, _ = self.make(budget=10_000)
        self.collector(yt2).run()
        self.assertEqual(len(json.loads((self.tmp / "db" / "UCa.json").read_text(encoding="utf-8"))), 120)
        first_page_call = [c for c in yt2.calls if c[0] == "playlistItems"]
        self.assertTrue(any(c[1].get("pageToken") == "50" for c in first_page_call))

    def test_head_sync_picks_up_new_uploads_only(self):
        yt, _ = self.make()
        self.collector(yt).run()
        yt.playlists["UUa"].insert(0, ("new1", "2024-03-02T00:00:00Z"))
        yt.playlists["UUa"].insert(0, ("new2", "2024-03-03T00:00:00Z"))
        yt.video_db["new1"] = video("new1")
        yt.video_db["new2"] = video("new2", embeddable=False)
        yt.calls.clear()
        yt.used = 0
        self.collector(yt).run()
        db = json.loads((self.tmp / "db" / "UCa.json").read_text(encoding="utf-8"))
        self.assertIn("new1", db)
        self.assertNotIn("new2", db)
        self.assertEqual(yt.used, 2)  # one playlist page + one videos call
        self.assertEqual(yt.calls[1][1]["id"], "new2,new1")

    def test_head_sync_survives_deleted_head_video(self):
        yt, _ = self.make()
        self.collector(yt).run()
        del yt.playlists["UUa"][0]  # newest known video deleted
        yt.playlists["UUa"].insert(0, ("new1", "2024-03-02T00:00:00Z"))
        yt.video_db["new1"] = video("new1")
        yt.used = 0
        self.collector(yt).run()
        self.assertEqual(yt.used, 2)

    def test_missing_channel_is_skipped_not_fatal(self):
        yt, _ = self.make()
        cfg = config(("UCgone", "S", "approved"), ("UCa", "S", "approved"))
        self.collector(yt, cfg).run()
        state = json.loads((self.tmp / "state.json").read_text(encoding="utf-8"))
        self.assertEqual(state["channels"]["UCgone"]["error"], "playlistNotFound")
        self.assertTrue(state["channels"]["UCa"]["backfill"]["done"])

    def test_expired_page_token_restarts(self):
        yt, _ = self.make()
        c = self.collector(yt)
        c.ch_state("UCa")["backfill"]["token"] = "bad"
        c.run()
        self.assertEqual(len(c.db("UCa")), 120)

    def test_google_quota_error_stops_and_saves(self):
        yt, _ = self.make()
        original = yt._request

        def flaky(endpoint, params):
            if endpoint == "playlistItems" and params.get("pageToken") == "100":
                raise QuotaExceeded("quotaExceeded")
            return original(endpoint, params)

        yt._request = flaky
        self.collector(yt).run()
        state = json.loads((self.tmp / "state.json").read_text(encoding="utf-8"))
        self.assertEqual(state["channels"]["UCa"]["backfill"]["token"], "100")
        self.assertEqual(len(json.loads((self.tmp / "db" / "UCa.json").read_text(encoding="utf-8"))), 100)


class NetworkTests(unittest.TestCase):
    """Timeouts while reading a response are transient: retry, and if they persist stop gracefully."""

    def setUp(self):
        import collector.youtube as yt_mod
        self.mod = yt_mod
        self.orig_urlopen = yt_mod.urllib.request.urlopen
        self.orig_sleep = yt_mod.time.sleep
        yt_mod.time.sleep = lambda s: None

    def tearDown(self):
        self.mod.urllib.request.urlopen = self.orig_urlopen
        self.mod.time.sleep = self.orig_sleep

    def fake_urlopen(self, failures):
        import io
        calls = {"n": 0}

        class Resp(io.BytesIO):
            def __enter__(self):
                return self

            def __exit__(self, *a):
                return False

        def urlopen(url, timeout=None):
            calls["n"] += 1
            if calls["n"] <= failures:
                raise TimeoutError("The read operation timed out")
            return Resp(b'{"items": [], "nextPageToken": null}')

        self.mod.urllib.request.urlopen = urlopen
        return calls

    def test_read_timeout_is_retried(self):
        calls = self.fake_urlopen(failures=2)
        items, nxt = YouTube("k", 10).playlist_page("UUa")
        self.assertEqual(items, [])
        self.assertEqual(calls["n"], 3)

    def test_persistent_timeout_stops_run_gracefully_and_saves(self):
        from collector.youtube import NetworkError
        self.fake_urlopen(failures=10_000)
        with self.assertRaises(NetworkError):
            YouTube("k", 10).playlist_page("UUa")
        tmp = Path(tempfile.mkdtemp())
        c = Collector(YouTube("k", 100), config(("UCa", "S", "approved")), tmp, log=lambda *_: None)
        c.run()  # must not raise
        self.assertTrue((tmp / "state.json").exists())


class BuildTests(unittest.TestCase):
    def test_build_filters_dedupes_and_shards(self):
        tmp = Path(tempfile.mkdtemp())
        (tmp / "data" / "db").mkdir(parents=True)
        a = {f"a{i}": [f"clip {i}", 60, "2024-01-01T00:00:00Z"] for i in range(5000)}
        a["long"] = ["long one", 400, "2024-01-01T00:00:00Z"]
        b = {"b_dup": ["Clip 1 #shorts", 60, "2024-05-01T00:00:00Z"],  # re-upload of a1, same scholar
             "b_other": ["clip 1", 61, "2024-05-01T00:00:00Z"]}       # different length -> kept
        c = {"c1": ["clip 1", 60, "2024-05-01T00:00:00Z"]}            # same title, other scholar -> kept
        for name, db in {"UCa": a, "UCb": b, "UCc": c, "UCx": {"x": ["x", 10, ""]}}.items():
            (tmp / "data" / "db" / f"{name}.json").write_text(json.dumps(db), encoding="utf-8")
        cfg = config(("UCa", "S1", "approved"), ("UCb", "S1", "approved"),
                     ("UCc", "S2", "approved"), ("UCx", "S3", "proposed"))
        index = build(cfg, tmp / "data", tmp / "site")
        self.assertEqual(index["total"], 5000 + 1 + 1)
        self.assertEqual([s["name"] for s in index["scholars"]], ["S1", "S2"])
        self.assertEqual(len(index["shards"]), 2)
        rows = []
        for s in index["shards"]:
            rows += json.loads((tmp / "site" / "v1" / s["file"]).read_text(encoding="utf-8"))
        ids = {r[0] for r in rows}
        self.assertEqual(len(rows), index["total"])
        self.assertIn("a1", ids)
        self.assertNotIn("b_dup", ids)
        self.assertNotIn("long", ids)
        self.assertIn("b_other", ids)
        self.assertIn("c1", ids)
        self.assertEqual(sum(s["count"] for s in index["shards"]), index["total"])


class FeedEnrichmentTests(unittest.TestCase):
    """Topics, publish day and the recent list (Plan 1, Task 8)."""

    TOPICS = [("الصلاة", ["صلاه", "الوتر"]), ("الصيام", ["صيام", "رمضان"])]

    def setUp(self):
        from collector.topics import load_topics
        self.tmp = Path(tempfile.mkdtemp())
        (self.tmp / "data" / "db").mkdir(parents=True)
        db = {f"v{i:04d}": [f"درس {i}", 60, f"2024-{1 + i % 12:02d}-{1 + i % 28:02d}T00:00:00Z"] for i in range(1500)}
        db["wtr"] = ["حكم صلاة الوتر", 60, "2025-06-01T10:00:00Z"]
        db["ram"] = ["فضل صيام رمضان", 70, ""]
        (self.tmp / "data" / "db" / "UCa.json").write_text(json.dumps(db, ensure_ascii=False), encoding="utf-8")
        self.cfg = config(("UCa", "S1", "approved"))
        self.topics = [(name, kws) for name, kws in self.TOPICS]
        self.index = build(self.cfg, self.tmp / "data", self.tmp / "site", topics=self.topics)
        self.rows = []
        for s in self.index["shards"]:
            self.rows += json.loads((self.tmp / "site" / "v1" / s["file"]).read_text(encoding="utf-8"))
        self.by_id = {r[0]: r for r in self.rows}

    def test_classify_and_v1_compatible_rows(self):
        from collector.topics import classify
        self.assertEqual(classify("حكم صلاة الوتر", self.topics), [0])
        row = self.by_id["wtr"]
        self.assertEqual(row[:4], ["wtr", 0, 60, "حكم صلاة الوتر"])
        self.assertEqual(row[4], 20250601)
        self.assertEqual(row[5], [0])
        self.assertEqual(self.by_id["ram"][4:], [0, [1]])

    def test_topic_counts(self):
        self.assertEqual(self.index["topics"], [{"name": "الصلاة", "count": 1}, {"name": "الصيام", "count": 1}])
        published = json.loads((self.tmp / "site" / "v1" / "index.json").read_text(encoding="utf-8"))
        totals = {}
        for s in published["shards"]:
            for k, v in s["topics"].items():
                totals[k] = totals.get(k, 0) + v
        self.assertEqual(totals, {"0": 1, "1": 1})

    def test_recent_list(self):
        recent = json.loads((self.tmp / "site" / "v1" / "recent.json").read_text(encoding="utf-8"))
        self.assertEqual(len(recent), 1000)
        self.assertEqual(recent[0][0], "wtr")
        days = [r[4] for r in recent]
        self.assertEqual(days, sorted(days, reverse=True))

    def test_topics_file_loads(self):
        from collector.topics import load_topics
        topics = load_topics(Path(__file__).resolve().parents[2] / "topics.json")
        self.assertGreaterEqual(len(topics), 16)
        self.assertTrue(all(kws for _, kws in topics))


class SuggestTests(unittest.TestCase):
    def test_only_unknown_channels_are_suggested(self):
        yt = FakeYouTube({}, {}, budget=250)
        cfg = config(("UCa", "S1", "approved"), ("UCb", "S2", "approved"), ("UCc", "S3", "approved"))
        out = suggest(yt, cfg, [], "2026-11-27")
        self.assertEqual([c["channel_id"] for c in out], ["UCnew"])
        self.assertEqual(out[0]["queries"], ["S1", "S2"])  # budget allowed 2 searches
        self.assertEqual(yt.used, 200)


if __name__ == "__main__":
    unittest.main()
