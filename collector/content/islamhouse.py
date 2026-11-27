"""Incremental mirror of IslamHouse (دار الإسلام) Arabic content: posters, fatwas,
articles, sermons and audios. Everything is stored; publishing filters by the
approved-authors registry. First sync walks every listing page (resumable via
_state.json); later runs read from page 1 until a page brings nothing new."""
from pathlib import Path

from ..collect import load_json
from .common import save_lines

BASE = "https://api3.islamhouse.com/v3/paV29H2gm56kvLPy/main/"
TYPES = ("poster", "fatwa", "articles", "khotab", "audios")
PAGE_SIZE = 50


def list_url(kind, page):
    return f"{BASE}{kind}/ar/ar/{page}/{PAGE_SIZE}/json"


def _record(kind, r):
    return {
        "type": kind,
        "title": r.get("title") or "",
        "description": r.get("description") or "",
        "html": r.get("full_description") or "",
        "authors": [{"id": p["id"], "name": p.get("title", ""), "kind": p.get("kind", "")}
                    for p in r.get("prepared_by") or []],
        "attachments": [{"url": a.get("url", ""), "ext": (a.get("extension_type") or "").upper(),
                         "size": a.get("size", ""), "description": a.get("description") or ""}
                        for a in r.get("attachments") or []],
        "added": int(r.get("add_date") or 0),
        "url": f"https://islamhouse.com/ar/{kind}/{r['id']}/",
    }


def _store_rows(get, kind, rows, db):
    new = 0
    for r in rows:
        key = str(r["id"])
        if key in db:
            continue
        if "attachments" not in r and r.get("api_url"):
            r = {**r, **get(r["api_url"])}
        db[key] = _record(kind, r)
        new += 1
    return new


def _sync_type(get, kind, db, st):
    if not st["complete"]:
        page = st["next_page"]
        while True:
            data = get(list_url(kind, page))
            _store_rows(get, kind, data.get("data", []), db)
            last = int(data.get("links", {}).get("pages_number") or page)
            if page >= last or not data.get("data"):
                st.update(next_page=1, complete=True)
                return
            page += 1
            st["next_page"] = page
    page = 1
    while True:
        data = get(list_url(kind, page))
        if not _store_rows(get, kind, data.get("data", []), db):
            return
        if page >= int(data.get("links", {}).get("pages_number") or page):
            return
        page += 1


def sync(get, data_dir, authors, log=print, types=TYPES):
    out = Path(data_dir) / "content" / "islamhouse"
    state_path = out / "_state.json"
    state = load_json(state_path, {})
    dbs = {k: load_json(out / f"{k}.json", {}) for k in TYPES}
    stats = {}
    try:
        for kind in types:
            st = state.setdefault(kind, {"next_page": 1, "complete": False})
            before = len(dbs[kind])
            try:
                _sync_type(get, kind, dbs[kind], st)
            finally:
                stats[kind] = len(dbs[kind]) - before
                save_lines(out / f"{kind}.json", dbs[kind])
                save_lines(state_path, state)
    finally:
        # author counts reflect everything stored, so reviewers see how much each author has
        authors.reset_counts()
        for db in dbs.values():
            for item in db.values():
                authors.register([{"id": a["id"], "title": a["name"], "kind": a["kind"]} for a in item["authors"]])
        log("  islamhouse: " + ", ".join(f"{k} +{n}" for k, n in stats.items()))
    return stats
