"""Publishes collected content as static files under site/v1/content/ (contract for the app).

manifest.json describes everything; items are split into shards by a hash of their
id so the app can load one random shard at a time, as with the reels feed.
"""
import json
import math
import shutil
from datetime import datetime, timezone
from pathlib import Path

from ..collect import load_json
from .authors import Authors
from .common import shard_of
from .islamhouse import TYPES
from .quran import TAFSIR_BOOKS, TAFSIR_CDN

HADITH_SHARD = 400
ISLAMHOUSE_SHARD = 200
IMAGE_EXTS = {"JPG", "JPEG", "PNG"}
SOURCES = [
    {"name": "HadeethEnc", "url": "https://hadeethenc.com/ar/home"},
    {"name": "IslamHouse", "url": "https://islamhouse.com/ar/"},
    {"name": "حصن المسلم", "url": "https://www.hisnmuslim.com/"},
    {"name": "alquran.cloud", "url": "https://alquran.cloud/"},
    {"name": "tafsir_api", "url": "https://github.com/spa5k/tafsir_api"},
]


def _write(path, obj):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")


def _shards(out, prefix, items, size):
    """items: list of dicts with "id". Writes prefix/NNN.json, returns [{"file","count"}]."""
    if not items:
        return []
    n = math.ceil(len(items) / size)
    buckets = [[] for _ in range(n)]
    for it in sorted(items, key=lambda x: x["id"]):
        buckets[shard_of(it["id"], n)].append(it)
    meta = []
    for i, rows in enumerate(buckets):
        name = f"{prefix}/{i:03d}.json"
        _write(out / name, rows)
        meta.append({"file": name, "count": len(rows)})
    return meta


def _publishable(item, authors):
    prepared_by = [{"id": a["id"], "title": a["name"], "kind": a["kind"]} for a in item["authors"]]
    if not authors.is_publishable(prepared_by):
        return None
    if item["type"] == "poster" and not any(a["ext"] in IMAGE_EXTS for a in item["attachments"]):
        return None
    return authors.main_author(prepared_by)["title"]


def publish_content(root, data_dir, out_dir, now=None):
    src = Path(data_dir) / "content"
    out = Path(out_dir) / "v1" / "content"
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    authors = Authors.load(Path(root) / "authors.json")

    hadiths = [{"id": int(k), **v} for k, v in load_json(src / "hadith" / "hadiths.json", {}).items()]
    manifest = {
        "updated": (now or datetime.now(timezone.utc)).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "hadith": {"categories": load_json(src / "hadith" / "categories.json", []),
                   "shards": _shards(out, "hadith", hadiths, HADITH_SHARD)},
        "islamhouse": {},
    }
    for kind in TYPES:
        items = []
        for k, v in load_json(src / "islamhouse" / f"{kind}.json", {}).items():
            author = _publishable(v, authors)
            if author:
                items.append({"id": int(k), **v, "author": author})
        manifest["islamhouse"][kind] = {"count": len(items),
                                        "shards": _shards(out, f"islamhouse/{kind}", items, ISLAMHOUSE_SHARD)}

    _write(out / "hisn.json", [{k: v for k, v in c.items() if k != "text_url"}
                               for c in load_json(src / "hisn.json", [])])
    _write(out / "quran.json", load_json(src / "quran" / "quran.json", []))
    surahs = []
    for n in range(1, 115):
        path = src / "tadabbur" / f"{n}.json"
        if path.exists():
            _write(out / "tadabbur" / f"{n}.json", load_json(path, []))
            surahs.append(n)
    manifest.update({
        "hisn": "hisn.json",
        "quran": "quran.json",
        "tadabbur": {"surahs": surahs},
        "tafsir": {"cdn": TAFSIR_CDN, "books": [{"slug": s, "name": n} for s, n in TAFSIR_BOOKS]},
        "sources": SOURCES,
    })
    _write(out / "manifest.json", manifest)
    return manifest
