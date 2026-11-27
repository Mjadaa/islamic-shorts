import json
import tempfile
import unittest
from pathlib import Path

from collector.collect import load_json
from collector.content import hadeethenc as H
from collector.content.common import BudgetSpent, Fetcher


def fake_api(listing):
    """listing: {root_cat_id: [hadith ids]} → url→payload dict for the HadeethEnc API."""
    pages = {H.BASE + "categories/list/?language=ar": [
        {"id": str(c), "title": f"cat{c}", "hadeeths_count": str(len(ids)), "parent_id": None}
        for c, ids in listing.items()
    ] + [{"id": "85", "title": "sub", "hadeeths_count": "1", "parent_id": "1"}]}
    for c, ids in listing.items():
        pages[H.list_url(c, 1)] = {"data": [{"id": str(i), "title": f"t{i}"} for i in ids],
                                   "meta": {"current_page": "1", "last_page": 1}}
        for i in ids:
            pages[H.one_url(i)] = {
                "id": str(i), "title": f"t{i}", "hadeeth": f"نص {i}", "attribution": "متفق عليه",
                "grade": "صحيح", "explanation": "شرح", "hints": "['فائدة أ', 'فائدة ب']",
                "categories": "['85']", "words_meanings": [{"word": "ك", "meaning": "م"}],
                "reference": "مرجع",
            }
    return pages


class HadeethEncTests(unittest.TestCase):
    def setUp(self):
        self.data = Path(tempfile.mkdtemp())
        self.pages = fake_api({1: [1, 2], 3: [2, 3]})
        self.requests = []

    def fetcher(self, max_requests=1000):
        def opener(url):
            self.requests.append(url)
            return json.dumps(self.pages[url]).encode()
        return Fetcher(max_requests, delay=0, opener=opener)

    def stored(self):
        return load_json(self.data / "content" / "hadith" / "hadiths.json", {})

    def test_full_sync_dedupes_and_parses(self):
        H.sync(self.fetcher(), self.data, log=lambda *_: None)
        db = self.stored()
        self.assertEqual(sorted(db), ["1", "2", "3"])
        self.assertEqual(sum(1 for u in self.requests if "hadeeths/one" in u), 3)
        self.assertEqual(db["2"]["categories"], [1, 3, 85])
        self.assertEqual(db["1"]["hints"], ["فائدة أ", "فائدة ب"])
        self.assertEqual(db["1"]["text"], "نص 1")
        self.assertEqual(db["1"]["url"], "https://hadeethenc.com/ar/browse/hadith/1")
        cats = load_json(self.data / "content" / "hadith" / "categories.json", [])
        self.assertIn({"id": 85, "title": "sub", "parent": 1, "count": 1}, cats)

    def test_second_run_fetches_no_details(self):
        H.sync(self.fetcher(), self.data, log=lambda *_: None)
        self.requests.clear()
        H.sync(self.fetcher(), self.data, log=lambda *_: None)
        self.assertFalse([u for u in self.requests if "hadeeths/one" in u])

    def test_bad_item_is_skipped_not_stalling(self):
        bad = H.one_url(2)

        def opener(url):
            self.requests.append(url)
            if url == bad:
                return b"<!DOCTYPE html><html>404</html>"
            return json.dumps(self.pages[url]).encode()

        stats = H.sync(Fetcher(1000, delay=0, opener=opener), self.data, log=lambda *_: None)
        self.assertEqual(sorted(self.stored()), ["1", "3"])
        self.assertEqual(stats["failed"], 1)

    def test_budget_resumes_next_run(self):
        # 1 categories + 2 list pages + 1 detail
        with self.assertRaises(BudgetSpent):
            H.sync(self.fetcher(4), self.data, log=lambda *_: None)
        self.assertEqual(len(self.stored()), 1)
        H.sync(self.fetcher(), self.data, log=lambda *_: None)
        self.assertEqual(len(self.stored()), 3)


if __name__ == "__main__":
    unittest.main()
