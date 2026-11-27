"""Shared helpers for the content sources: a polite JSON fetcher with a per-run
request budget, git-friendly storage, and Arabic text normalization."""
import hashlib
import json
import re
import time
import unicodedata
import urllib.request
from pathlib import Path

from ..youtube import TRANSIENT, NetworkError

UA = "Mozilla/5.0 (compatible; islamic-shorts-collector; +https://github.com/Mjadaa/islamic-shorts)"


class BudgetSpent(Exception):
    """This run's request budget is used up; the next run continues."""


# Errors that should skip one item (bad page, odd payload) without stopping a source
ITEM_ERRORS = (NetworkError, ValueError, KeyError, TypeError, AttributeError)


def _urlopen(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return resp.read()


class Fetcher:
    """Callable that GETs a URL and returns parsed JSON, counting requests against a budget."""

    def __init__(self, max_requests, delay=0.3, opener=None, backoff=1.0):
        self.max_requests = max_requests
        self.delay = delay
        self.opener = opener or _urlopen
        self.backoff = backoff
        self.used = 0

    def __call__(self, url):
        if self.used >= self.max_requests:
            raise BudgetSpent(f"request budget of {self.max_requests} reached")
        self.used += 1
        for attempt in range(4):
            if self.delay:
                time.sleep(self.delay)
            try:
                body = self.opener(url)
                break
            except TRANSIENT as e:
                if attempt == 3:
                    raise NetworkError(f"{type(e).__name__}: {e} ({url})") from None
                time.sleep(self.backoff * 2 ** attempt)
        try:
            return json.loads(body.decode("utf-8-sig"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            raise ValueError(f"not JSON from {url}: {body[:60]!r}") from None


def save_lines(path, mapping):
    """Write a dict as JSON with one entry per line, sorted by key (small git diffs)."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    lines = [f"{json.dumps(str(k))}:{json.dumps(mapping[k], ensure_ascii=False)}"
             for k in sorted(mapping, key=str)]
    path.write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")


def save_list(path, items):
    """Write a JSON array with one item per line."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    body = ",\n".join(json.dumps(i, ensure_ascii=False) for i in items)
    path.write_text("[\n" + body + "\n]\n", encoding="utf-8")


# Arabic diacritics (harakat, Quranic marks) and tatweel
_ARABIC_DIACRITICS = re.compile("[ؐ-ًؚ-ٰٟۖ-ۭـ]")
_NON_WORD = re.compile(r"[^\w]+")
_HASHTAG = re.compile(r"#\S+")


def normalize_ar(text):
    """Loose Arabic matching key: no diacritics/tatweel/hashtags/punctuation, unified
    alef/ya/ta-marbuta, 'عبد X' joined, 'ابن' as 'بن'."""
    t = unicodedata.normalize("NFKC", text or "")
    t = _HASHTAG.sub(" ", t)
    t = _ARABIC_DIACRITICS.sub("", t)
    t = t.translate(str.maketrans("أإآٱىة", "اااايه"))
    t = _NON_WORD.sub(" ", t.lower())
    t = re.sub(r"(^|\s)عبد\s+", r"\1عبد", t)
    t = re.sub(r"(^|\s)ابن(?=\s)", r"\1بن", t)
    return " ".join(t.split())


def shard_of(key, n):
    """Stable shard index for an id, spreading items evenly and randomly."""
    return int(hashlib.sha1(str(key).encode()).hexdigest()[:8], 16) % n
