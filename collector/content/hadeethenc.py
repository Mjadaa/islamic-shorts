"""Incremental mirror of HadeethEnc (موسوعة الأحاديث النبوية): Arabic hadiths with
grading, explanation and benefits (فوائد الحديث). Every run re-lists the root
categories (cheap) and fetches details only for hadiths not stored yet."""
import ast
from pathlib import Path

from ..collect import load_json
from .common import ITEM_ERRORS, save_lines, save_list

BASE = "https://hadeethenc.com/api/v1/"
PER_PAGE = 100


def list_url(category_id, page):
    return f"{BASE}hadeeths/list/?language=ar&category_id={category_id}&page={page}&per_page={PER_PAGE}"


def one_url(hadith_id):
    return f"{BASE}hadeeths/one/?language=ar&id={hadith_id}"


def _as_list(value):
    """The API returns some lists as Python-repr strings ("['a', 'b']")."""
    if isinstance(value, list):
        return value
    if not value:
        return []
    try:
        parsed = ast.literal_eval(value)
        return parsed if isinstance(parsed, list) else [parsed]
    except (ValueError, SyntaxError):
        return [value]


def _record(d, roots):
    cats = {int(c) for c in _as_list(d.get("categories")) if str(c).isdigit()} | roots
    return {
        "title": d.get("title", ""),
        "text": d.get("hadeeth", ""),
        "attribution": d.get("attribution", ""),
        "grade": d.get("grade", ""),
        "explanation": d.get("explanation", ""),
        "hints": [str(h) for h in _as_list(d.get("hints"))],
        "words": [w for w in _as_list(d.get("words_meanings")) if isinstance(w, dict)],
        "categories": sorted(cats),
        "reference": d.get("reference", ""),
        "url": f"https://hadeethenc.com/ar/browse/hadith/{d['id']}",
    }


def sync(get, data_dir, log=print):
    out = Path(data_dir) / "content" / "hadith"
    db_path = out / "hadiths.json"
    db = load_json(db_path, {})
    stats = {"listed": 0, "fetched": 0, "failed": 0, "stored": len(db)}

    cats = [
        {"id": int(c["id"]), "title": c["title"],
         "parent": int(c["parent_id"]) if c.get("parent_id") else None,
         "count": int(c.get("hadeeths_count") or 0)}
        for c in get(BASE + "categories/list/?language=ar")
    ]
    save_list(out / "categories.json", cats)

    roots_of = {}  # hadith id -> root category ids it was listed under
    for cat in (c for c in cats if c["parent"] is None):
        page, last = 1, 1
        while page <= last:
            data = get(list_url(cat["id"], page))
            last = int(data.get("meta", {}).get("last_page") or 1)
            for row in data.get("data", []):
                roots_of.setdefault(str(row["id"]), set()).add(cat["id"])
            page += 1
    stats["listed"] = len(roots_of)

    try:
        for hid, roots in roots_of.items():
            if hid in db:
                merged = sorted(set(db[hid]["categories"]) | roots)
                db[hid]["categories"] = merged
                continue
            try:
                db[hid] = _record(get(one_url(hid)), roots)
                stats["fetched"] += 1
            except ITEM_ERRORS as e:  # one broken hadith page must not block the rest
                stats["failed"] += 1
                log(f"  hadeethenc: skipped {hid}: {e}")
    finally:
        save_lines(db_path, db)
        stats["stored"] = len(db)
        log(f"  hadeethenc: {stats['listed']} listed, {stats['fetched']} fetched, {stats['failed']} failed, {stats['stored']} stored")
    return stats

