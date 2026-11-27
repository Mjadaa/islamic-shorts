import json
import tempfile
import unittest
from pathlib import Path

from collector.content import sync as S
from collector.content.common import BudgetSpent, Fetcher


class SyncTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        (self.root / "authors.json").write_text('{"_doc": "d", "authors": []}', encoding="utf-8")
        self.ran = []

    def src(self, name, exc=None):
        def fn(get, data_dir, authors, log):
            self.ran.append(name)
            if exc:
                raise exc
            if name == "islamhouse":
                authors.register([{"id": 1, "title": "مكتب", "kind": "author"}])
        return (name, fn)

    def test_default_order(self):
        self.assertEqual([n for n, _ in S.SOURCES], ["quran", "hisn", "hadeethenc", "islamhouse"])

    def test_failing_source_is_isolated(self):
        sources = [self.src("quran"), self.src("hisn", ValueError("not JSON")), self.src("hadeethenc"), self.src("islamhouse")]
        result = S.run(Fetcher(10, delay=0), self.root, log=lambda *_: None, sources=sources)
        self.assertEqual(result["hisn"], "error: not JSON")
        self.assertEqual(result["quran"], "ok")
        self.assertEqual(result["islamhouse"], "ok")
        self.assertEqual(self.ran, ["quran", "hisn", "hadeethenc", "islamhouse"])
        saved = json.loads((self.root / "authors.json").read_text(encoding="utf-8"))
        self.assertEqual(saved["authors"][0]["id"], 1)

    def test_wrong_shape_payload_is_isolated(self):
        sources = [self.src("quran"), self.src("hisn", AttributeError("'NoneType' object has no attribute 'get'")),
                   self.src("hadeethenc"), self.src("islamhouse")]
        result = S.run(Fetcher(10, delay=0), self.root, log=lambda *_: None, sources=sources)
        self.assertTrue(result["hisn"].startswith("error: AttributeError"))
        self.assertEqual(result["islamhouse"], "ok")

    def test_budget_stops_later_sources_and_saves_authors(self):
        sources = [self.src("quran"), self.src("hisn"), self.src("hadeethenc", BudgetSpent("x")), self.src("islamhouse")]
        result = S.run(Fetcher(10, delay=0), self.root, log=lambda *_: None, sources=sources)
        self.assertEqual(result, {"quran": "ok", "hisn": "ok", "hadeethenc": "budget", "islamhouse": "budget"})
        self.assertNotIn("islamhouse", self.ran)
        self.assertTrue((self.root / "authors.json").exists())


if __name__ == "__main__":
    unittest.main()
