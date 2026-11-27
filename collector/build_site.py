"""Builds the static feed published on GitHub Pages from data/db/.

Output (site/v1/):
  index.json        meta, scholars, channels, shard list with per-scholar counts
  shards/NNN.json   [[video_id, channel_index, seconds, title], ...]

Videos land in shards by a hash of their ID, so every shard is a random mix of
scholars and the app can load one random shard at a time. Re-uploads of the same
clip by different fan channels are collapsed (same scholar + same normalized
title + same length), keeping the oldest upload.
"""
import json
import math
import shutil
from datetime import datetime, timezone
from pathlib import Path

from .collect import ROOT, load_json
from .content.common import normalize_ar as normalize_title
from .content.common import shard_of
from .content.publish import publish_content
from .prayer_corrections import publish_corrections
from .topics import classify, load_topics

SHARD_SIZE = 3000
FORMAT_VERSION = 1
RECENT_SIZE = 1000


def build(config, data_dir, out_dir, now=None, topics=()):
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
    all_rows = []
    for published, vid, ci, seconds, title in videos:
        day = int(published[:10].replace("-", "")) if len(published) >= 10 else 0  # "9999" = no date
        row = [vid, ci, seconds, title, day, classify(title, topics)]
        shards[shard_of(vid, n)].append(row)
        all_rows.append(row)

    out = Path(out_dir) / f"v{FORMAT_VERSION}"
    if out.exists():
        shutil.rmtree(out)
    (out / "shards").mkdir(parents=True)
    shard_meta, per_scholar, per_topic = [], [0] * len(scholars), [0] * len(topics)
    for i, rows in enumerate(shards):
        name = f"shards/{i:03d}.json"
        (out / name).write_text(json.dumps(rows, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        counts, tcounts = {}, {}
        for _, ci, _, _, _, tids in rows:
            s = sch_idx[channels[ci]["scholar"]]
            counts[s] = counts.get(s, 0) + 1
            per_scholar[s] += 1
            for t in tids:
                tcounts[t] = tcounts.get(t, 0) + 1
                per_topic[t] += 1
        shard_meta.append({"file": name, "count": len(rows), "scholars": counts, "topics": tcounts})

    index = {
        "version": FORMAT_VERSION,
        "updated": (now or datetime.now(timezone.utc)).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "total": len(videos),
        "max_duration_seconds": max_seconds,
        "scholars": [{"name": s, "count": per_scholar[i]} for i, s in enumerate(scholars)],
        "channels": [{"id": c["channel_id"], "name": c["name"], "scholar": sch_idx[c["scholar"]]} for c in channels],
        "topics": [{"name": name, "count": per_topic[i]} for i, (name, _) in enumerate(topics)],
        "shards": shard_meta,
    }
    recent = sorted(all_rows, key=lambda r: (-r[4], r[0]))[:RECENT_SIZE]
    (out / "recent.json").write_text(json.dumps(recent, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    (out / "index.json").write_text(json.dumps(index, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    (Path(out_dir) / ".nojekyll").write_text("", encoding="utf-8")
    return index


def main():
    config = load_json(ROOT / "channels.json", None)
    index = build(config, ROOT / "data", ROOT / "site", topics=load_topics(ROOT / "topics.json"))
    manifest = publish_content(ROOT, ROOT / "data", ROOT / "site")
    publish_corrections(ROOT, ROOT / "site")
    print(f"Content: {sum(s['count'] for s in manifest['hadith']['shards'])} hadiths, "
          + ", ".join(f"{k} {v['count']}" for k, v in manifest["islamhouse"].items()))
    print(f"Built {index['total']} videos in {len(index['shards'])} shards")
    for s in index["scholars"]:
        print(f"  {s['name']}: {s['count']}")


if __name__ == "__main__":
    main()
