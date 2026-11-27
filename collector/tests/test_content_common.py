import json
import tempfile
import unittest
from pathlib import Path

from collector.collect import load_json
from collector.content.common import BudgetSpent, Fetcher, normalize_ar, save_lines
from collector.youtube import NetworkError


class FetcherTests(unittest.TestCase):
    def test_budget_is_enforced(self):
        f = Fetcher(2, delay=0, opener=lambda u: b'{"a":1}')
        self.assertEqual(f("x"), {"a": 1})
        f("y")
        with self.assertRaises(BudgetSpent):
            f("z")
        self.assertEqual(f.used, 2)

    def test_transient_errors_retried_then_succeed(self):
        calls = []

        def opener(url):
            calls.append(url)
            if len(calls) <= 3:
                raise TimeoutError("timed out")
            return b"[1]"

        f = Fetcher(5, delay=0, opener=opener, backoff=0)
        self.assertEqual(f("u"), [1])
        self.assertEqual(len(calls), 4)
        self.assertEqual(f.used, 1)  # one logical request

    def test_persistent_transient_error_raises_network_error(self):
        def opener(url):
            raise ConnectionResetError("reset")

        with self.assertRaises(NetworkError):
            Fetcher(5, delay=0, opener=opener, backoff=0)("u")

    def test_html_body_raises_value_error(self):
        f = Fetcher(5, delay=0, opener=lambda u: b"<!DOCTYPE html><html></html>")
        with self.assertRaises(ValueError):
            f("u")


class StorageTests(unittest.TestCase):
    def test_save_lines_roundtrip(self):
        path = Path(tempfile.mkdtemp()) / "nested" / "x.json"
        mapping = {"b": {"t": "ب"}, "a": [1, 2]}
        save_lines(path, mapping)
        self.assertEqual(load_json(path, None), mapping)
        lines = path.read_text(encoding="utf-8").splitlines()
        self.assertEqual(lines[0], "{")
        self.assertTrue(lines[1].startswith('"a":'))
        self.assertTrue(lines[2].startswith('"b":'))
        self.assertIn("ب", lines[2])  # not \u-escaped


class NormalizeTests(unittest.TestCase):
    def test_normalize_ar_variants(self):
        self.assertEqual(normalize_ar("عبدالعزيز"), normalize_ar("عبد العزيز"))
        self.assertEqual(normalize_ar("حُكمُ الصّلاةِ #shorts"), normalize_ar("حكم الصلاة"))
        self.assertEqual(normalize_ar("ابن باز"), normalize_ar("بن باز"))

    def test_build_site_alias_kept(self):
        from collector.build_site import normalize_title
        self.assertIs(normalize_title, normalize_ar)


if __name__ == "__main__":
    unittest.main()
