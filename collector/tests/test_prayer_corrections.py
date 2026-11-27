import json
import tempfile
import unittest
from pathlib import Path

from collector.prayer_corrections import publish_corrections


class CorrectionsTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())

    def write(self, obj):
        (self.root / "prayer_corrections.json").write_text(json.dumps(obj), encoding="utf-8")

    def test_valid_file_is_published(self):
        self.write({"_doc": "x", "PS": {"Fajr": 2, "Isha": -1}})
        out = publish_corrections(self.root, self.root / "site")
        self.assertEqual(out, {"PS": {"Fajr": 2, "Isha": -1}})
        self.assertEqual(json.loads((self.root / "site" / "v1" / "prayer_corrections.json").read_text(encoding="utf-8")), out)

    def test_bad_values_rejected(self):
        for bad in ({"PS": {"Fajr": 2.5}}, {"PS": {"Fajr": "2"}}, {"PS": {"Lunch": 1}}, {"PS": {"Fajr": 90}}):
            self.write(bad)
            with self.assertRaises(ValueError, msg=str(bad)):
                publish_corrections(self.root, self.root / "site")

    def test_missing_file_publishes_empty(self):
        self.assertEqual(publish_corrections(self.root, self.root / "site"), {})


if __name__ == "__main__":
    unittest.main()
