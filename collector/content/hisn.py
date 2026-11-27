"""Mirror of Hisn al-Muslim (حصن المسلم) in Arabic: chapters, adhkar, repeat counts, audio."""
from pathlib import Path

from ..collect import load_json
from .common import ITEM_ERRORS, save_list

INDEX = "https://www.hisnmuslim.com/api/ar/husn_ar.json"


def _https(url):
    return "https://" + url[len("http://"):] if url and url.startswith("http://") else (url or "")


def sync(get, data_dir, log=print):
    path = Path(data_dir) / "content" / "hisn.json"
    chapters = load_json(path, [])
    if chapters and all(c["items"] for c in chapters):
        return {"fetched": 0, "chapters": len(chapters)}

    index = get(INDEX)
    rows = next(iter(index.values()), [])
    by_id = {c["id"]: c for c in chapters}
    chapters = [by_id.get(r["ID"]) or {"id": r["ID"], "title": r.get("TITLE", ""),
                                       "audio": _https(r.get("AUDIO_URL")), "text_url": _https(r.get("TEXT")),
                                       "items": []}
                for r in rows]
    fetched = 0
    try:
        for c in chapters:
            if c["items"]:
                continue
            try:
                data = get(c["text_url"])
            except ITEM_ERRORS as e:
                log(f"  hisn: skipped chapter {c['id']}: {e}")
                continue
            c["items"] = [{"id": i["ID"], "text": i.get("ARABIC_TEXT", ""), "repeat": int(i.get("REPEAT") or 1),
                           "audio": _https(i.get("AUDIO"))}
                          for i in next(iter(data.values()), [])]
            fetched += 1
    finally:
        save_list(path, chapters)  # keeps text_url so an unfinished chapter can resume
        log(f"  hisn: {fetched} chapters fetched, {sum(1 for c in chapters if c['items'])}/{len(chapters)} complete")
    return {"fetched": fetched, "chapters": len(chapters)}
