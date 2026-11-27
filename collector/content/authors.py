"""Approved-authors registry for IslamHouse content (authors.json at the repo root).

Mirrors the channel whitelist: only `approved` authors are published. New authors
found during sync are added as `proposed` for manual review, except the approved
scholars (same list as channels.json), which are recognized by name and approved on sight.
"""
import json
from pathlib import Path

from ..collect import load_json
from .common import normalize_ar

SEED_SCHOLARS = [
    "عبد العزيز بن عبد الله بن باز",
    "محمد بن صالح العثيمين",
    "عبد الرزاق بن عبد المحسن البدر",
    "مصطفى العدوي",
    "صالح بن عبد الله العصيمي",
    "عبد العزيز بن مرزوق الطريفي",
    "وليد بن راشد السعيدان",
    "سمير مصطفى",
    "عبد السلام بن محمد الشويعر",
]
SHORT_FORMS = ["ابن باز", "ابن عثيمين"]  # common names that unambiguously mean one of the approved scholars
_TITLES = {"الشيخ", "شيخ", "العلامه", "الامام", "سماحه", "فضيله", "معالي", "الدكتور", "دكتور", "د",
           "الاستاذ", "المحدث", "الفقيه"}
_ORDER = {"approved": 0, "proposed": 1, "rejected": 2}


def _words(name):
    """Normalized name words without leading honorifics; a leading 'ال' is ignored for comparison."""
    words = normalize_ar(name).split()
    while words and words[0] in _TITLES:
        words.pop(0)
    return [w[2:] if w.startswith("ال") and len(w) > 4 else w for w in words]


def _subsequence(short, long):
    it = iter(long)
    return all(w in it for w in short)


_SEED_WORDS = [_words(s) for s in SEED_SCHOLARS]
_SHORT_WORDS = [_words(s) for s in SHORT_FORMS]


def is_seed_scholar(name):
    """True when `name` is one of the approved scholars written another way.

    Same first and last name word, and one name's words appear in order inside the
    other's: «عبد العزيز بن باز» and «صالح بن عبد الله بن حمد العصيمي» match, while
    relatives such as «عبد الرحمن بن عبد العزيز بن باز» or «عبد الله بن مصطفى العدوي» don't.
    """
    n = _words(name)
    if not n:
        return False
    if n in _SHORT_WORDS:
        return True
    def same_father(a, b):
        # «X بن Y …»: when both names give a father, it must be the same person's father
        # («صالح بن مقبل بن عبد الله العصيمي» is not «صالح بن عبد الله العصيمي»).
        if len(a) >= 4 and len(b) >= 4 and a[1] == "بن" and b[1] == "بن":
            return a[2] == b[2]
        return True

    return any(n[0] == s[0] and n[-1] == s[-1] and same_father(n, s) and (_subsequence(n, s) or _subsequence(s, n))
               for s in _SEED_WORDS)


class Authors:
    def __init__(self, doc, entries):
        self.doc = doc
        self.by_id = {e["id"]: e for e in entries}

    @classmethod
    def load(cls, path):
        data = load_json(path, {"authors": []})
        return cls(data.get("_doc", ""), data.get("authors", []))

    def save(self, path):
        entries = sorted(self.by_id.values(), key=lambda e: (_ORDER.get(e["status"], 9), -e["count"], e["id"]))
        lines = [json.dumps(e, ensure_ascii=False) for e in entries]
        body = ",\n  ".join(lines)
        Path(path).write_text(
            "{\n" + f' "_doc": {json.dumps(self.doc, ensure_ascii=False)},\n "authors": [\n  {body}\n ]\n}}\n',
            encoding="utf-8")

    @staticmethod
    def _authors(prepared_by):
        return [p for p in prepared_by or [] if p.get("kind") == "author"]

    def main_author(self, prepared_by):
        found = self._authors(prepared_by)
        return found[0] if found else None

    def register(self, prepared_by):
        for p in self._authors(prepared_by):
            entry = self.by_id.get(p["id"])
            if entry is None:
                name = p.get("title", "")
                status = "approved" if is_seed_scholar(name) else "proposed"
                entry = self.by_id[p["id"]] = {"id": p["id"], "name": name, "status": status, "count": 0}
            entry["count"] += 1

    def reset_counts(self):
        for e in self.by_id.values():
            e["count"] = 0

    def is_publishable(self, prepared_by):
        main = self.main_author(prepared_by)
        return bool(main) and self.by_id.get(main["id"], {}).get("status") == "approved"
