"""Daily content sync: runs every source within one request budget.

A failing source is logged and skipped; the others still run. When the budget is
spent the remaining sources wait for the next run. Always exits 0.

Usage:  CONTENT_MAX_REQUESTS=3000 python -m collector.content.sync
"""
import os

from ..collect import ROOT
from ..youtube import NetworkError
from . import hadeethenc, hisn, islamhouse, quran
from .authors import Authors
from .common import BudgetSpent, Fetcher

SOURCES = [
    ("quran", lambda get, data_dir, authors, log: quran.sync(get, data_dir, log)),
    ("hisn", lambda get, data_dir, authors, log: hisn.sync(get, data_dir, log)),
    ("hadeethenc", lambda get, data_dir, authors, log: hadeethenc.sync(get, data_dir, log)),
    ("islamhouse", lambda get, data_dir, authors, log: islamhouse.sync(get, data_dir, authors, log)),
]


def run(get, root, log=print, sources=None):
    authors_path = root / "authors.json"
    authors = Authors.load(authors_path)
    result = {}
    try:
        for name, fn in sources or SOURCES:
            if result and "budget" in result.values():
                result[name] = "budget"
                continue
            try:
                fn(get, root / "data", authors, log)
                result[name] = "ok"
            except BudgetSpent:
                result[name] = "budget"
            except (NetworkError, ValueError) as e:
                result[name] = f"error: {e}"
            except Exception as e:  # any other surprise in one source must not stop the rest
                result[name] = f"error: {type(e).__name__}: {e}"
    finally:
        authors.save(authors_path)
    log("content sync: " + ", ".join(f"{k}={v}" for k, v in result.items()) + f" · {get.used} requests")
    return result


def main():
    budget = int(os.environ.get("CONTENT_MAX_REQUESTS", "3000"))
    run(Fetcher(budget), ROOT)


if __name__ == "__main__":
    main()
