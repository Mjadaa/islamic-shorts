import json
import tempfile
import unittest
from pathlib import Path

from collector.content.common import save_lines, save_list
from collector.content.publish import publish_content

APPROVED = {"id": 10, "name": "محمد بن صالح العثيمين", "kind": "author"}
PROPOSED = {"id": 20, "name": "مكتب", "kind": "author"}


def ih(i, kind, author, ext="JPG", html=""):
    return {"type": kind, "title": f"t{i}", "description": "d", "html": html, "authors": [author],
            "attachments": [{"url": f"https://x/{i}", "ext": ext, "size": "1 KB", "description": ""}],
            "added": i, "url": f"https://islamhouse.com/ar/{kind}/{i}/"}


class PublishTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.data = self.root / "data"
        c = self.data / "content"
        self.write_authors("approved")
        save_list(c / "hadith" / "categories.json", [{"id": 1, "title": "عقيدة", "parent": None, "count": 2}])
        save_lines(c / "hadith" / "hadiths.json", {str(i): {"title": f"h{i}", "text": "نص", "categories": [1]} for i in range(1, 1001)})
        save_lines(c / "islamhouse" / "poster.json", {
            "1": ih(1, "poster", APPROVED, "JPG"), "2": ih(2, "poster", APPROVED, "PDF"), "3": ih(3, "poster", PROPOSED)})
        save_lines(c / "islamhouse" / "fatwa.json", {"4": ih(4, "fatwa", APPROVED, "PDF", html="<p>ج</p>")})
        save_list(c / "hisn.json", [{"id": 1, "title": "أذكار", "audio": "", "text_url": "https://x", "items": [{"id": 1}]}])
        save_list(c / "quran" / "quran.json", [{"surah": 1, "name": "الفاتحة", "ayahs": ["a"]}])
        save_list(c / "tadabbur" / "1.json", [{"ayah": 1, "text": "وقفة"}])

    def write_authors(self, status_10):
        (self.root / "authors.json").write_text(json.dumps({"authors": [
            {"id": 10, "name": APPROVED["name"], "status": status_10, "count": 3},
            {"id": 20, "name": "مكتب", "status": "proposed", "count": 1}]}, ensure_ascii=False), encoding="utf-8")

    def publish(self):
        manifest = publish_content(self.root, self.data, self.root / "site")
        self.out = self.root / "site" / "v1" / "content"
        return manifest

    def rows(self, shards):
        out = []
        for s in shards:
            out += json.loads((self.out / s["file"]).read_text(encoding="utf-8"))
        return out

    def test_islamhouse_filters_and_author(self):
        m = self.publish()
        posters = self.rows(m["islamhouse"]["poster"]["shards"])
        self.assertEqual([p["id"] for p in posters], [1])  # PDF poster and proposed author excluded
        self.assertEqual(posters[0]["author"], APPROVED["name"])
        fatwas = self.rows(m["islamhouse"]["fatwa"]["shards"])
        self.assertEqual(fatwas[0]["html"], "<p>ج</p>")  # non-posters keep PDF-only items too
        self.assertEqual(m["islamhouse"]["poster"]["count"], 1)

    def test_rejecting_author_removes_items(self):
        self.publish()
        self.write_authors("rejected")
        m = self.publish()
        self.assertEqual(m["islamhouse"]["poster"]["count"], 0)
        self.assertEqual(m["islamhouse"]["fatwa"]["count"], 0)

    def test_hadith_shards_and_counts(self):
        m = self.publish()
        self.assertEqual(len(m["hadith"]["shards"]), 3)  # 1000 / 400
        rows = self.rows(m["hadith"]["shards"])
        self.assertEqual(len(rows), 1000)
        self.assertEqual(sum(s["count"] for s in m["hadith"]["shards"]), 1000)
        self.assertEqual(m["hadith"]["categories"][0]["title"], "عقيدة")

    def test_static_files_and_manifest(self):
        m = self.publish()
        hisn = json.loads((self.out / m["hisn"]).read_text(encoding="utf-8"))
        self.assertNotIn("text_url", hisn[0])
        self.assertTrue((self.out / m["quran"]).exists())
        self.assertEqual(m["tadabbur"]["surahs"], [1])
        self.assertTrue((self.out / "tadabbur" / "1.json").exists())
        self.assertIn("311a038", m["tafsir"]["cdn"])
        self.assertEqual(len(m["tafsir"]["books"]), 5)
        self.assertTrue(any(s["name"] == "HadeethEnc" for s in m["sources"]))
        self.assertEqual(json.loads((self.out / "manifest.json").read_text(encoding="utf-8")), m)


if __name__ == "__main__":
    unittest.main()
