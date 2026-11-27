"""Incremental collector: pulls new uploads from every approved channel into data/db/.

Per channel it keeps two cursors in data/state.json:
- head:     the newest uploads seen last time. Each run reads from the top of the
            uploads playlist until it reaches them, so new uploads arrive daily.
- backfill: a page token walking back through the channel's history. Spread over
            several days when the daily quota runs out, round-robin across channels
            so every scholar gets content from day one.

Usage:  YT_API_KEY=... QUOTA_BUDGET=9000 python -m collector.collect
"""
import json
import os
import re
import sys
from pathlib import Path

from .youtube import ApiError, NetworkError, QuotaExceeded, YouTube

ROOT = Path(__file__).resolve().parent.parent
HEAD_KEEP = 100        # IDs remembered at the top of each playlist
MAX_HEAD_PAGES = 20    # safety cap for one channel's head sync per run
DEFAULT_STORE_MAX = 600

_DURATION = re.compile(r"^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$")


def parse_duration(iso):
    """ISO-8601 duration (PT1M5S, P1DT2H) -> seconds. Unknown formats -> 0."""
    m = _DURATION.match(iso or "")
    if not m:
        return 0
    d, h, mi, s = (int(x or 0) for x in m.groups())
    return ((d * 24 + h) * 60 + mi) * 60 + s


def uploads_playlist(channel_id):
    return "UU" + channel_id[2:]


def accept(item, store_max):
    """Return the stored record [title, seconds, published_at] or None if the video is unusable."""
    status = item.get("status", {})
    snippet = item.get("snippet", {})
    if status.get("privacyStatus") != "public" or not status.get("embeddable", False):
        return None
    if snippet.get("liveBroadcastContent", "none") != "none":
        return None
    seconds = parse_duration(item.get("contentDetails", {}).get("duration"))
    if seconds <= 0 or seconds > store_max:
        return None
    return [snippet.get("title", ""), seconds, snippet.get("publishedAt", "")]


def load_json(path, default):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except FileNotFoundError:
        return default


def write_db(path, videos):
    """One video per line, sorted, so git diffs stay small."""
    lines = [f"{json.dumps(k)}:{json.dumps(videos[k], ensure_ascii=False)}" for k in sorted(videos)]
    Path(path).write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")


class Collector:
    def __init__(self, yt, config, data_dir, log=print):
        self.yt = yt
        self.config = config
        self.data_dir = Path(data_dir)
        self.db_dir = self.data_dir / "db"
        self.log = log
        self.store_max = config.get("store_max_seconds", DEFAULT_STORE_MAX)
        self.state = load_json(self.data_dir / "state.json", {"channels": {}})
        self._db = {}
        self._dirty = set()
        self.stats = {"pages": 0, "checked": 0, "added": 0}

    # ---- storage -------------------------------------------------------
    def channels(self):
        return [c for c in self.config["channels"] if c.get("status") == "approved"]

    def ch_state(self, cid):
        return self.state["channels"].setdefault(cid, {"backfill": {"token": None, "done": False, "restarts": 0}})

    def db(self, cid):
        if cid not in self._db:
            self._db[cid] = load_json(self.db_dir / f"{cid}.json", {})
        return self._db[cid]

    def save(self):
        self.db_dir.mkdir(parents=True, exist_ok=True)
        for cid in sorted(self._dirty):
            write_db(self.db_dir / f"{cid}.json", self._db[cid])
        self._dirty.clear()
        (self.data_dir / "state.json").write_text(
            json.dumps(self.state, ensure_ascii=False, indent=1, sort_keys=True) + "\n", encoding="utf-8")

    # ---- core ----------------------------------------------------------
    def process(self, cid, ids):
        """Fetch details for playlist IDs and keep the ones that pass the filter."""
        db = self.db(cid)
        ids = [v for v in dict.fromkeys(ids) if v not in db]
        for i in range(0, len(ids), 50):
            for item in self.yt.videos(ids[i:i + 50]):
                self.stats["checked"] += 1
                rec = accept(item, self.store_max)
                if rec:
                    db[item["id"]] = rec
                    self._dirty.add(cid)
                    self.stats["added"] += 1

    @staticmethod
    def new_head(items, old=None):
        ids = [v for v, _ in items]
        old = old or {"ids": [], "published": None}
        merged = list(dict.fromkeys(ids + old["ids"]))[:HEAD_KEEP]
        dates = [p for _, p in items if p] + ([old["published"]] if old["published"] else [])
        return {"ids": merged, "published": max(dates) if dates else None}

    def sync_head(self, ch):
        """Read from the top of the playlist until reaching videos seen last time."""
        cid = ch["channel_id"]
        st = self.ch_state(cid)
        head = st["head"]
        known, since = set(head["ids"]), head["published"]
        token, top, pages = None, None, 0
        while pages < MAX_HEAD_PAGES:
            items, token = self.yt.playlist_page(uploads_playlist(cid), token)
            pages += 1
            self.stats["pages"] += 1
            if top is None:
                top = items
            fresh, stop = [], False
            for vid, pub in items:
                if vid in known or (pub and since and pub < since):
                    stop = True
                    break
                fresh.append(vid)
            self.process(cid, fresh)
            if stop or not token:
                break
        if top:
            st["head"] = self.new_head(top, head)

    def backfill_page(self, ch):
        """Next page of a channel's history. Returns False when the channel is finished."""
        cid = ch["channel_id"]
        st = self.ch_state(cid)
        bf = st["backfill"]
        try:
            items, nxt = self.yt.playlist_page(uploads_playlist(cid), bf["token"])
        except ApiError as e:
            if e.reason == "invalidPageToken" and bf.get("restarts", 0) < 3:
                self.log(f"  {ch['name']}: page token expired, restarting history walk")
                bf.update(token=None, restarts=bf.get("restarts", 0) + 1)
                return True
            raise
        self.stats["pages"] += 1
        if bf["token"] is None and "head" not in st:
            st["head"] = self.new_head(items)
        self.process(cid, [v for v, _ in items])
        bf["token"] = nxt
        if not nxt:
            bf["done"] = True
            self.log(f"  {ch['name']}: history complete ({len(self.db(cid))} videos kept)")
        return not bf["done"]

    def run(self):
        channels = self.channels()
        self.log(f"{len(channels)} approved channels, budget {self.yt.budget} units")
        try:
            # 1) new uploads on channels we already know (cheap: ~2 units each)
            for ch in channels:
                if "head" in self.ch_state(ch["channel_id"]):
                    self._guarded(ch, self.sync_head)
            # 2) walk history, one page per channel per round
            pending = [c for c in channels if not self.ch_state(c["channel_id"])["backfill"]["done"]]
            while pending:
                for ch in list(pending):
                    if not self.yt.can_afford(2):
                        raise QuotaExceeded("run budget reached")
                    if not self._guarded(ch, self.backfill_page):
                        pending.remove(ch)
                self.save()
        except (QuotaExceeded, NetworkError) as e:
            self.log(f"Stopping: {e}")
        finally:
            self.save()
        remaining = sum(1 for c in channels if not self.ch_state(c["channel_id"])["backfill"]["done"])
        total = sum(len(self.db(c["channel_id"])) for c in channels)
        self.log(f"Used {self.yt.used} units · {self.stats['pages']} pages · "
                 f"{self.stats['checked']} videos checked · {self.stats['added']} added · "
                 f"{total} stored · {remaining} channels still backfilling")
        return remaining

    def _guarded(self, ch, fn):
        """Run a per-channel step; a broken channel is recorded and skipped, not fatal."""
        st = self.ch_state(ch["channel_id"])
        try:
            result = fn(ch)
            st.pop("error", None)
            return result
        except ApiError as e:
            self.log(f"  {ch['name']} ({ch['channel_id']}): {e}; skipping")
            st["error"] = e.reason or str(e.status)
            if e.status == 404:
                st["backfill"]["done"] = True
            return False


def main():
    key = os.environ.get("YT_API_KEY")
    if not key:
        sys.exit("YT_API_KEY is not set")
    budget = int(os.environ.get("QUOTA_BUDGET", "9000"))
    config = load_json(ROOT / "channels.json", None)
    Collector(YouTube(key, budget), config, ROOT / "data").run()


if __name__ == "__main__":
    main()
