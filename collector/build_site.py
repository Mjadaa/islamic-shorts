"""Builds the static feed published on GitHub Pages from data/db/.

Output (site/v1/):
  index.json        meta, scholars, channels, shard list with per-scholar counts
  shards/NNN.json   [[video_id, channel_index, seconds, title], ...]

Videos land in shards by a hash of their ID, so every shard is a random mix of
scholars and the app can load one random shard at a time. Re-uploads of the same
clip by different fan channels are collapsed (same scholar + same normalized
title + same length), keeping the oldest upload.
"""
import hashlib
import json
import math
import re
import shutil
import unicodedata
from datetime import datetime, timezone
from pathlib import Path

from .collect import ROOT, load_json

SHARD_SIZE = 3000
FORMAT_VERSION = 1

_ARABIC_DIACRITICS = re.compile(r"[ؐ-ًؚ-ٰٟۖ-ۭـ]")
_NON_WORD = re.compile(r"[^\w]+")
_HASHTAG = re.compile(r"#\S+")


def normalize_title(title):
    t = unicodedata.normalize("NFKC", title or "")
    t = _HASHTAG.sub(" ", t)
    t = _ARABIC_DIACRITICS.sub("", t)
    t = t.translate(str.maketrans("أإآٱىة", "اااايه"))
    t = _NON_WORD.sub(" ", t.lower())
    return " ".join(t.split())


def shard_of(video_id, n):
    return int(hashlib.sha1(video_id.encode()).hexdigest()[:8], 16) % n


def build(config, data_dir, out_dir, now=None):
    channels = [c for c in config["channels"] if c.get("status") == "approved"]
    max_seconds = config.get("max_duration_seconds", 180)
    scholars = list(dict.fromkeys(c["scholar"] for c in channels))
    sch_idx = {s: i for i, s in enumerate(scholars)}

    best = {}  # dedupe key -> (published, video_id, channel_index, seconds, title)
    for ci, ch in enumerate(channels):
        db = load_json(Path(data_dir) / "db" / f"{ch['channel_id']}.json", {})
        for vid, (title, seconds, published) in db.items():
            if seconds > max_seconds:
                continue
            norm = normalize_title(title)
            key = (ch["scholar"], norm, seconds) if norm else ("id", vid)
            cand = (published or "9999", vid, ci, seconds, title)
            if key not in best or cand < best[key]:
                best[key] = cand

    videos = sorted(best.values(), key=lambda v: v[1])
    n = max(1, math.ceil(len(videos) / SHARD_SIZE))
    shards = [[] for _ in range(n)]
    for _, vid, ci, seconds, title in videos:
        shards[shard_of(vid, n)].append([vid, ci, seconds, title])

    out = Path(out_dir) / f"v{FORMAT_VERSION}"
    if out.exists():
        shutil.rmtree(out)
    (out / "shards").mkdir(parents=True)
    shard_meta, per_scholar = [], [0] * len(scholars)
    for i, rows in enumerate(shards):
        name = f"shards/{i:03d}.json"
        (out / name).write_text(json.dumps(rows, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        counts = {}
        for _, ci, _, _ in rows:
            s = sch_idx[channels[ci]["scholar"]]
            counts[s] = counts.get(s, 0) + 1
            per_scholar[s] += 1
        shard_meta.append({"file": name, "count": len(rows), "scholars": counts})

    index = {
        "version": FORMAT_VERSION,
        "updated": (now or datetime.now(timezone.utc)).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "total": len(videos),
        "max_duration_seconds": max_seconds,
        "scholars": [{"name": s, "count": per_scholar[i]} for i, s in enumerate(scholars)],
        "channels": [{"id": c["channel_id"], "name": c["name"], "scholar": sch_idx[c["scholar"]]} for c in channels],
        "shards": shard_meta,
    }
    (out / "index.json").write_text(json.dumps(index, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    (Path(out_dir) / ".nojekyll").write_text("", encoding="utf-8")
    return index


def main():
    config = load_json(ROOT / "channels.json", None)
    index = build(config, ROOT / "data", ROOT / "site")
    print(f"Built {index['total']} videos in {len(index['shards'])} shards")
    for s in index["scholars"]:
        print(f"  {s['name']}: {s['count']}")


if __name__ == "__main__":
    main()
