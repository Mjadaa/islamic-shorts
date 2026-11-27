"""Approved-authors registry for IslamHouse content (authors.json at the repo root).

Mirrors the channel whitelist: only `approved` authors are published. New authors
found during sync are added as `proposed` for manual review, except the nine
approved scholars, which are recognized by name and approved on sight.
"""
import json
from pathlib import Path

from ..collect import load_json
from .common import normalize_ar

SEED_SCHOLARS = [
    "عبد العزيز بن عبد الله بن باز",
    "محمد بن صالح العثيمين",
    "صالح بن فوزان الفوزان",
    "عبد الرزاق بن عبد المحسن البدر",
    "مصطفى العدوي",
    "صالح بن عبد الله العصيمي",
    "عبد العزيز بن مرزوق الطريفي",
    "وليد بن راشد السعيدان",
    "سمير مصطفى",
]
_SEEDS = [normalize_ar(s) for s in SEED_SCHOLARS]
_ORDER = {"approved": 0, "proposed": 1, "rejected": 2}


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
                norm = normalize_ar(name)
                status = "approved" if any(seed in norm for seed in _SEEDS) else "proposed"
                entry = self.by_id[p["id"]] = {"id": p["id"], "name": name, "status": status, "count": 0}
            entry["count"] += 1

    def reset_counts(self):
        for e in self.by_id.values():
            e["count"] = 0

    def is_publishable(self, prepared_by):
        main = self.main_author(prepared_by)
        return bool(main) and self.by_id.get(main["id"], {}).get("status") == "approved"
