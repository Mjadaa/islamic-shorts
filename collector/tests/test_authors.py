import json
import tempfile
import unittest
from pathlib import Path

from collector.content.authors import SEED_SCHOLARS, Authors


def pb(*people):
    """prepared_by list: (id, name, kind)"""
    return [{"id": i, "title": n, "kind": k, "type": "author"} for i, n, k in people]


class AuthorsTests(unittest.TestCase):
    def setUp(self):
        self.path = Path(tempfile.mkdtemp()) / "authors.json"
        self.path.write_text('{"_doc": "x", "authors": []}', encoding="utf-8")
        self.a = Authors.load(self.path)

    def status(self, id_):
        return self.a.by_id[id_]["status"]

    def test_nine_seed_scholars(self):
        self.assertEqual(len(SEED_SCHOLARS), 9)

    def test_seed_scholars_approved_with_name_variants(self):
        self.a.register(pb((1, "محمد بن صالح العثيمين", "author")))
        self.a.register(pb((2, "عبدالعزيز بن عبدالله بن باز", "author")))
        self.a.register(pb((3, "الشيخ عبد السلام بن محمد الشويعر", "author")))
        for i in (1, 2, 3):
            self.assertEqual(self.status(i), "approved")

    def test_fawzan_no_longer_approved(self):
        self.a.register(pb((30, "صالح بن فوزان الفوزان", "author")))
        self.assertEqual(self.status(30), "proposed")

    def test_similar_names_and_organizations_are_proposed(self):
        self.a.register(pb((4, "عبد الله بن صالح الفوزان", "author")))
        self.a.register(pb((5, "وزارة الصحة السعودية", "author")))
        self.assertEqual(self.status(4), "proposed")
        self.assertEqual(self.status(5), "proposed")

    def test_real_islamhouse_names_and_short_forms_approved(self):
        names = ["عبد العزيز بن باز", "صالح بن عبد الله بن حمد العصيمي", "الشيخ ابن باز",
                 "ابن عثيمين", "محمد بن صالح بن عثيمين", "سماحة الشيخ عبد العزيز بن عبد الله بن باز",
                 "د. مصطفى العدوي"]
        for i, n in enumerate(names, start=100):
            self.a.register(pb((i, n, "author")))
            self.assertEqual(self.status(i), "approved", n)

    def test_relatives_with_scholar_name_inside_are_proposed(self):
        names = ["عبد الرحمن بن عبد العزيز بن عبد الله بن باز", "عبد الله بن مصطفى العدوي",
                 "أحمد سمير مصطفى", "عبد الله بن صالح الفوزان", "محمد بن عبد الرزاق البدر",
                 "صالح بن مقبل العصيمي", "صالح بن مقبل بن عبد الله العصيمي"]
        for i, n in enumerate(names, start=200):
            self.a.register(pb((i, n, "author")))
            self.assertEqual(self.status(i), "proposed", n)

    def test_only_main_author_counts(self):
        self.a.register(pb((1, "محمد بن صالح العثيمين", "author")))
        approved_after_translator = pb((9, "مترجم", "translator"), (1, "محمد بن صالح العثيمين", "author"))
        self.assertTrue(self.a.is_publishable(approved_after_translator))
        self.assertNotIn(9, self.a.by_id)  # non-authors are not registered
        self.a.register(approved_after_translator)
        self.assertNotIn(9, self.a.by_id)
        proposed_main = pb((5, "وزارة الصحة السعودية", "author"), (1, "محمد بن صالح العثيمين", "author"))
        self.a.register(proposed_main)
        self.assertFalse(self.a.is_publishable(proposed_main))
        self.assertFalse(self.a.is_publishable([]))

    def test_rejected_stays_rejected_and_counts(self):
        self.a.register(pb((7, "س", "author")))
        self.a.by_id[7]["status"] = "rejected"
        self.a.register(pb((7, "س", "author")))
        self.assertEqual(self.status(7), "rejected")
        self.assertEqual(self.a.by_id[7]["count"], 2)
        self.a.reset_counts()
        self.assertEqual(self.a.by_id[7]["count"], 0)

    def test_save_load_roundtrip_sorted(self):
        self.a.register(pb((5, "وزارة الصحة السعودية", "author")))
        self.a.register(pb((5, "وزارة الصحة السعودية", "author")))
        self.a.register(pb((1, "محمد بن صالح العثيمين", "author")))
        self.a.save(self.path)
        data = json.loads(self.path.read_text(encoding="utf-8"))
        self.assertEqual(data["_doc"], "x")
        self.assertEqual([e["id"] for e in data["authors"]], [1, 5])  # approved first
        again = Authors.load(self.path)
        self.assertEqual(again.by_id[5]["count"], 2)
        self.assertEqual(again.main_author(pb((5, "x", "author")))["id"], 5)


if __name__ == "__main__":
    unittest.main()
