# /// script
# requires-python = ">=3.12"
# ///
"""The sentences typing is measured on. They are never counted for the word lists, and never committed.

    uv run Tools/words/sentences.py      needs build/words/<language>-words.tsv; writes build/words/<ro|en>-<tune|report>.txt

Half from Mozilla Common Voice (CC0), stiff, much of it from parliament; half from Tatoeba (CC BY 2.0), short and everyday.
Each sentence falls in one half by its own spelling, so the halves stay the same when a source grows. Tune with `tune`;
open `report` only to report. Romanian sentences somebody typed without accents are left out: they would count right answers
as wrong.
"""

import bz2
import collections
import hashlib
import os
import random
import re
import unicodedata
import urllib.request

VOICE = "https://raw.githubusercontent.com/common-voice/common-voice/main/server/data/{}/sentence-collector.txt"
TATOEBA = "https://downloads.tatoeba.org/exports/per_language/{0}/{0}_sentences.tsv.bz2"
BUILD = os.path.join(os.path.dirname(__file__), "../../build/words")
COMMA = str.maketrans("şţŞŢ’", "șțȘȚ'")
BARE = str.maketrans("ăâîșț", "aaist")
ALLOWED = {
    "ro": re.compile(r"^[a-zA-ZăâîșțĂÂÎȘȚ' ,.?!-]+$"),
    "en": re.compile(r"^[a-zA-Z' ,.?!-]+$"),
}
EACH = 4000


def fetch(url, name):
    path = f"{BUILD}/{name}"
    if not os.path.exists(path):
        urllib.request.urlretrieve(url, path + ".part")
        os.rename(path + ".part", path)
    return open(path, "rb").read()


def half(sentence):
    return "tune" if hashlib.sha256(sentence.encode()).digest()[0] % 2 else "report"


def missing_accents():
    """Romanian words that are nearly always a slip for the same word with accents."""
    counts = collections.Counter()
    with open(f"{BUILD}/ro-words.tsv") as file:
        for line in file:
            word, n = line.split("\t")[:2]
            counts[word.rstrip("-")] += int(n)
    best = collections.Counter()
    for word, n in counts.items():
        bare = word.translate(BARE)
        if bare != word:
            best[bare] = max(best[bare], n)
    return {word for word, n in best.items() if counts[word] * 30 < n}


def main():
    slips = missing_accents()
    for language, code in (("ro", "ron"), ("en", "eng")):
        voice = fetch(VOICE.format(language), f"voice-{language}.txt").decode("utf-8").splitlines()
        lines = bz2.decompress(fetch(TATOEBA.format(code), f"tatoeba-{language}.bz2")).decode("utf-8").splitlines()
        everyday = [line.split("\t")[2] for line in lines]
        left_out = 0
        for part in ("tune", "report"):
            chosen = []
            for source in (voice, everyday):
                found = set()
                for line in source:
                    line = unicodedata.normalize("NFC", line.strip()).translate(COMMA)
                    if not 3 <= len(line.split()) <= 14 or not ALLOWED[language].match(line) or half(line) != part:
                        continue
                    if language == "ro" and any(word in slips for word in re.findall(r"[^\W\d_]+", line.lower())):
                        left_out += 1
                        continue
                    found.add(line)
                chosen += random.Random(7).sample(sorted(found), min(EACH, len(found)))
            random.Random(8).shuffle(chosen)
            with open(f"{BUILD}/{language}-{part}.txt", "w") as file:
                file.write("\n".join(chosen) + "\n")
            print(language, part, len(chosen), "sentences,", sum(len(s.split()) for s in chosen), "words")
        print(language, left_out, "left out for missing accents")


if __name__ == "__main__":
    main()
