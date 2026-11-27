"""Quran text (Uthmani script) and the «تدبر وعمل» reflections, mirrored once.
Full tafsir books are not mirrored: the app reads them from the pinned CDN."""
from pathlib import Path

from .common import ITEM_ERRORS, save_list

QURAN_URL = "https://api.alquran.cloud/v1/quran/quran-uthmani"
TAFSIR_CDN = "https://cdn.jsdelivr.net/gh/spa5k/tafsir_api@311a038bf532fa84566ca1bb2cdbeb210da3d5ed/tafsir/"
TAFSIR_BOOKS = [
    ("ar-tafsir-as-saadi", "تفسير السعدي"),
    ("tafsir-ibn-uthaymeen", "تفسير ابن عثيمين"),
    ("ar-tafsir-ibn-kathir", "تفسير ابن كثير"),
    ("ar-tafsir-muyassar", "التفسير الميسر"),
    ("adwa-al-bayan", "أضواء البيان"),
]


def tadabbur_url(surah):
    return f"{TAFSIR_CDN}tadabbur-wa-amal/{surah}.json"


def sync(get, data_dir, log=print):
    content = Path(data_dir) / "content"
    qpath = content / "quran" / "quran.json"
    fetched = 0
    if not qpath.exists():
        data = get(QURAN_URL)
        save_list(qpath, [{"surah": s["number"], "name": s["name"], "ayahs": [a["text"] for a in s["ayahs"]]}
                          for s in data["data"]["surahs"]])
        fetched += 1
    tdir = content / "tadabbur"
    for n in range(1, 115):
        path = tdir / f"{n}.json"
        if path.exists():
            continue
        try:
            rows = get(tadabbur_url(n))
        except ITEM_ERRORS as e:
            log(f"  tadabbur: skipped surah {n}: {e}")
            continue
        save_list(path, [{"ayah": int(r["ayah"]), "text": r.get("text", "")} for r in rows])
        fetched += 1
    log(f"  quran: {fetched} files fetched")
    return {"fetched": fetched}
