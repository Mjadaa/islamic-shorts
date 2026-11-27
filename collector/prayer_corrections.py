"""Publishes prayer_corrections.json (repo root) to site/v1/ after validating it.

Format: {"<country code>": {"Fajr": minutes, "Dhuhr": ..., "Asr": ..., "Maghrib": ..., "Isha": ...}}
Minutes are added to Aladhan's times so they match the country's official timetable.
"""
import json
from pathlib import Path

PRAYERS = {"Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"}
MAX_MINUTES = 30


def publish_corrections(root, out_dir):
    src = Path(root) / "prayer_corrections.json"
    data = json.loads(src.read_text(encoding="utf-8")) if src.exists() else {}
    clean = {}
    for country, offsets in data.items():
        if country.startswith("_"):
            continue
        for prayer, minutes in offsets.items():
            if prayer not in PRAYERS:
                raise ValueError(f"{country}: unknown prayer {prayer!r}")
            if type(minutes) is not int or abs(minutes) > MAX_MINUTES:
                raise ValueError(f"{country}.{prayer}: expected whole minutes within ±{MAX_MINUTES}, got {minutes!r}")
        clean[country] = offsets
    out = Path(out_dir) / "v1" / "prayer_corrections.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(clean, ensure_ascii=False), encoding="utf-8")
    return clean
