"""Topic tagging for clip titles from topics.json.

Titles and keywords go through the same transform (normalize_ar, then strip common
attached prefixes like ال/و/ب from each word), and a keyword matches only whole
words, so a short keyword such as «ايه» never matches inside «روايه».
"""
from .collect import load_json
from .content.common import normalize_ar

_PREFIXES = ("وال", "بال", "فال", "كال", "لل", "ال", "و", "ب", "ف", "ل")


def _stem_words(text):
    words = []
    for w in normalize_ar(text).split():
        for p in _PREFIXES:
            if w.startswith(p) and len(w) - len(p) >= 3:
                w = w[len(p):]
                break
        words.append(w)
    return " ".join(words)


def load_topics(path):
    """[(name, [keywords])] in file order; the list index is the topic id."""
    data = load_json(path, {"topics": []})
    return [(t["name"], [k for k in (_stem_words(k) for k in t.get("keywords", [])) if k])
            for t in data.get("topics", [])]


def classify(title, topics):
    padded = f" {_stem_words(title)} "
    return [i for i, (_, keywords) in enumerate(topics)
            if any(f" {_stem_words(k)} " in padded for k in keywords)]
