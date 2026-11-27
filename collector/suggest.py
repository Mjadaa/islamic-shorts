"""Suggests candidate channels for MANUAL review. Never edits the whitelist.

Searches YouTube for each scholar name (100 quota units per query) and writes
channels not already in channels.json to data/candidates.json. To accept one,
copy it into channels.json yourself with status "approved"; to silence it,
add its ID to "rejected_candidates" in channels.json.

Usage:  YT_API_KEY=... QUOTA_BUDGET=1000 python -m collector.suggest
"""
import json
import os
import sys
from datetime import date

from .collect import ROOT, load_json
from .youtube import QuotaExceeded, YouTube


def suggest(yt, config, previous, today):
    known = {c["channel_id"] for c in config["channels"]} | set(config.get("rejected_candidates", []))
    queries = list(dict.fromkeys([c["scholar"] for c in config["channels"]] + config.get("candidate_queries", [])))
    found = {c["channel_id"]: c for c in previous if c["channel_id"] not in known}
    for q in queries:
        try:
            results = yt.search_channels(q)
        except QuotaExceeded as e:
            print(f"Stopping: {e}")
            break
        for r in results:
            cid = r["channel_id"]
            if cid in known:
                continue
            entry = found.setdefault(cid, {**r, "queries": [], "first_seen": today})
            if q not in entry["queries"]:
                entry["queries"].append(q)
    return sorted(found.values(), key=lambda c: (-len(c["queries"]), c["first_seen"], c["title"]))


def main():
    key = os.environ.get("YT_API_KEY")
    if not key:
        sys.exit("YT_API_KEY is not set")
    yt = YouTube(key, int(os.environ.get("QUOTA_BUDGET", "1000")))
    config = load_json(ROOT / "channels.json", None)
    path = ROOT / "data" / "candidates.json"
    result = suggest(yt, config, load_json(path, []), date.today().isoformat())
    path.parent.mkdir(exist_ok=True)
    path.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{len(result)} candidate channels for review · used {yt.used} units")


if __name__ == "__main__":
    main()
