import json
import tempfile
import unittest
from pathlib import Path

from collector.collect import load_json
from collector.content import hisn, quran
from collector.content.common import BudgetSpent, Fetcher


class Base(unittest.TestCase):
    def setUp(self):
        self.data = Path(tempfile.mkdtemp())
        self.requests = []

    def fetcher(self, pages, max_requests=1000):
        def opener(url):
            self.requests.append(url)
            return json.dumps(pages[url]).encode()
        return Fetcher(max_requests, delay=0, opener=opener)


class HisnTests(Base):
    PAGES = {
        hisn.INDEX: {"العربية": [
            {"ID": 1, "TITLE": "أذكار الصباح والمساء", "AUDIO_URL": "http://a/1.mp3", "TEXT": "http://www.hisnmuslim.com/api/ar/1.json"},
            {"ID": 2, "TITLE": "أذكار النوم", "AUDIO_URL": "http://a/2.mp3", "TEXT": "http://www.hisnmuslim.com/api/ar/2.json"},
        ]},
        "https://www.hisnmuslim.com/api/ar/1.json": {"أذكار الصباح والمساء": [
            {"ID": 75, "ARABIC_TEXT": "ذكر", "REPEAT": 3, "AUDIO": "http://a/75.mp3"}]},
        "https://www.hisnmuslim.com/api/ar/2.json": {"أذكار النوم": [
            {"ID": 90, "ARABIC_TEXT": "ذكر النوم", "REPEAT": 1, "AUDIO": "http://a/90.mp3"}]},
    }

    def stored(self):
        return load_json(self.data / "content" / "hisn.json", [])

    def test_chapters_resume_and_https(self):
        with self.assertRaises(BudgetSpent):
            hisn.sync(self.fetcher(self.PAGES, 2), self.data, log=lambda *_: None)
        chapters = self.stored()
        self.assertEqual([len(c["items"]) for c in chapters], [1, 0])
        self.assertTrue(all(u.startswith("https://") for u in self.requests))
        hisn.sync(self.fetcher(self.PAGES), self.data, log=lambda *_: None)
        chapters = self.stored()
        self.assertEqual(chapters[1]["items"], [{"id": 90, "text": "ذكر النوم", "repeat": 1, "audio": "https://a/90.mp3"}])
        self.requests.clear()
        hisn.sync(self.fetcher(self.PAGES), self.data, log=lambda *_: None)
        self.assertEqual(self.requests, [])  # complete: nothing to fetch


class HisnBadChapterTests(Base):
    def test_bad_chapter_skipped(self):
        pages = dict(HisnTests.PAGES)
        del pages["https://www.hisnmuslim.com/api/ar/1.json"]

        def opener(url):
            self.requests.append(url)
            return json.dumps(pages[url]).encode() if url in pages else b"<html>"

        hisn.sync(Fetcher(100, delay=0, opener=opener), self.data, log=lambda *_: None)
        chapters = load_json(self.data / "content" / "hisn.json", [])
        self.assertEqual([len(c["items"]) for c in chapters], [0, 1])


class QuranTests(Base):
    def pages(self):
        p = {quran.QURAN_URL: {"data": {"surahs": [
            {"number": n, "name": f"سورة {n}", "ayahs": [{"text": f"آية {n}:{a}"} for a in (1, 2)]}
            for n in range(1, 115)]}}}
        for n in range(1, 115):
            p[quran.tadabbur_url(n)] = [{"text": f"وقفة {n}", "ayah": 1, "surah": n}]
        return p

    def test_quran_once_and_missing_tadabbur_only(self):
        pages = self.pages()
        quran.sync(self.fetcher(pages), self.data, log=lambda *_: None)
        q = load_json(self.data / "content" / "quran" / "quran.json", [])
        self.assertEqual(len(q), 114)
        self.assertEqual(q[111], {"surah": 112, "name": "سورة 112", "ayahs": ["آية 112:1", "آية 112:2"]})
        self.assertEqual(load_json(self.data / "content" / "tadabbur" / "112.json", []), [{"ayah": 1, "text": "وقفة 112"}])
        (self.data / "content" / "tadabbur" / "5.json").unlink()
        self.requests.clear()
        quran.sync(self.fetcher(pages), self.data, log=lambda *_: None)
        self.assertEqual(self.requests, [quran.tadabbur_url(5)])

    def test_pinned_tafsir_cdn(self):
        self.assertIn("311a038bf532fa84566ca1bb2cdbeb210da3d5ed", quran.TAFSIR_CDN)
        self.assertEqual([s for s, _ in quran.TAFSIR_BOOKS],
                         ["ar-tafsir-as-saadi", "tafsir-ibn-uthaymeen", "ar-tafsir-ibn-kathir", "ar-tafsir-muyassar", "adwa-al-bayan"])


if __name__ == "__main__":
    unittest.main()
