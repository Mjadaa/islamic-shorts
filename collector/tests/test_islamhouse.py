import json
import tempfile
import unittest
from pathlib import Path

from collector.collect import load_json
from collector.content import islamhouse as IH
from collector.content.authors import Authors
from collector.content.common import BudgetSpent, Fetcher

AUTH = [{"id": 10, "title": "محمد بن صالح العثيمين", "kind": "author", "type": "author"}]
ORG = [{"id": 20, "title": "مكتب دعوي", "kind": "author", "type": "author"}]


def row(i, with_attachments=True, prepared_by=AUTH):
    r = {"id": i, "title": f"بوستر {i}", "type": "poster", "add_date": 1700000000 + i,
         "description": "وصف", "full_description": None, "prepared_by": prepared_by,
         "api_url": f"{IH.BASE}get-item/{i}/ar/json"}
    if with_attachments:
        r["attachments"] = [{"url": f"https://x/{i}.jpg", "extension_type": "JPG", "size": "1 KB", "description": "d"}]
    return r


class IslamHouseTests(unittest.TestCase):
    def setUp(self):
        self.data = Path(tempfile.mkdtemp())
        self.authors_path = self.data / "authors.json"
        self.authors_path.write_text('{"authors": []}', encoding="utf-8")
        self.listing = [[row(1), row(2, with_attachments=False)], [row(3, prepared_by=ORG)]]
        self.requests = []

    def pages(self):
        n = len(self.listing)
        out = {}
        for p, rows in enumerate(self.listing, start=1):
            out[IH.list_url("poster", p)] = {"data": rows, "links": {"pages_number": n, "current_page": p}}
        out[f"{IH.BASE}get-item/2/ar/json"] = {**row(2), "attachments": [
            {"url": "https://x/2.png", "extension_type": "PNG", "size": "2 KB", "description": "d"}]}
        return out

    def run_sync(self, max_requests=1000):
        pages = self.pages()

        def opener(url):
            self.requests.append(url)
            return json.dumps(pages[url]).encode()

        authors = Authors.load(self.authors_path)
        try:
            return IH.sync(Fetcher(max_requests, delay=0, opener=opener), self.data, authors,
                           log=lambda *_: None, types=("poster",))
        finally:
            authors.save(self.authors_path)

    def stored(self):
        return load_json(self.data / "content" / "islamhouse" / "poster.json", {})

    def test_full_listing_with_item_fallback(self):
        self.run_sync()
        db = self.stored()
        self.assertEqual(sorted(db), ["1", "2", "3"])
        self.assertEqual(db["2"]["attachments"][0]["ext"], "PNG")
        self.assertEqual(db["1"]["authors"], [{"id": 10, "name": "محمد بن صالح العثيمين", "kind": "author"}])
        self.assertEqual(db["1"]["url"], "https://islamhouse.com/ar/poster/1/")
        authors = Authors.load(self.authors_path).by_id
        self.assertEqual(authors[10]["status"], "approved")
        self.assertEqual(authors[10]["count"], 2)
        self.assertEqual(authors[20]["status"], "proposed")

    def test_budget_resumes_from_saved_page(self):
        with self.assertRaises(BudgetSpent):
            self.run_sync(max_requests=2)  # page 1 + get-item
        self.assertEqual(len(self.stored()), 2)
        state = load_json(self.data / "content" / "islamhouse" / "_state.json", {})
        self.assertEqual(state["poster"], {"next_page": 2, "complete": False})
        self.requests.clear()
        self.run_sync()
        self.assertEqual(self.requests, [IH.list_url("poster", 2)])
        self.assertEqual(len(self.stored()), 3)

    def test_error_page_does_not_end_first_sync(self):
        pages = self.pages()
        pages[IH.list_url("poster", 2)] = {"error": "Error: There is no Data"}

        def opener(url):
            return json.dumps(pages[url]).encode()

        authors = Authors.load(self.authors_path)
        with self.assertRaises(ValueError):
            IH.sync(Fetcher(100, delay=0, opener=opener), self.data, authors, log=lambda *_: None, types=("poster",))
        state = load_json(self.data / "content" / "islamhouse" / "_state.json", {})
        self.assertEqual(state["poster"]["complete"], False)
        self.assertEqual(state["poster"]["next_page"], 2)

    def test_failing_item_is_skipped(self):
        pages = self.pages()
        del pages[f"{IH.BASE}get-item/2/ar/json"]  # opener raises KeyError → simulate with HTML below

        def opener(url):
            if url not in pages:
                return b"<!DOCTYPE html>"
            return json.dumps(pages[url]).encode()

        authors = Authors.load(self.authors_path)
        IH.sync(Fetcher(100, delay=0, opener=opener), self.data, authors, log=lambda *_: None, types=("poster",))
        self.assertEqual(sorted(self.stored()), ["1", "3"])

    def test_weekly_full_relist(self):
        import datetime as dt
        day0 = dt.date(2026, 11, 27)
        self.run_sync_on(day0)
        self.requests.clear()
        self.run_sync_on(day0 + dt.timedelta(days=3))
        self.assertEqual(self.requests, [IH.list_url("poster", 1)])  # quick check only
        self.requests.clear()
        self.run_sync_on(day0 + dt.timedelta(days=8))
        self.assertEqual(self.requests, [IH.list_url("poster", 1), IH.list_url("poster", 2)])  # full re-list

    def run_sync_on(self, today):
        pages = self.pages()

        def opener(url):
            self.requests.append(url)
            return json.dumps(pages[url]).encode()

        authors = Authors.load(self.authors_path)
        IH.sync(Fetcher(100, delay=0, opener=opener), self.data, authors, log=lambda *_: None,
                types=("poster",), today=today)

    def test_after_complete_reads_until_page_without_new_ids(self):
        self.run_sync()
        self.listing = [[row(4), row(1), row(2)], [row(3, prepared_by=ORG)]]
        self.requests.clear()
        self.run_sync()
        self.assertIn("4", self.stored())
        self.assertEqual(self.requests, [IH.list_url("poster", 1), IH.list_url("poster", 2)])
        self.requests.clear()
        self.run_sync()
        self.assertEqual(self.requests, [IH.list_url("poster", 1)])


if __name__ == "__main__":
    unittest.main()
