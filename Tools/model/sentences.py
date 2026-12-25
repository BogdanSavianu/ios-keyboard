# /// script
# requires-python = ">=3.12"
# dependencies = ["pyarrow", "fsspec", "aiohttp", "requests"]
# ///
"""Sentences for teaching the sentence model, read over the network from web text. Never committed.

    uv run Tools/model/sentences.py ro|en [sentences] [first row group]    writes build/model/<language>-sentences.txt

Romanian: FineWeb-2 `ron_Latn`, its second file, so none of it is the text the word lists were counted on. English: FineWeb's
10-billion-token sample. Both ODC-By. Only Romanian pages written with accents, as count.py. Sentences the bench measures on
are left out, as is anything with digits, links or letters of other alphabets. One sentence in 50, by its own spelling, goes
to -valid.txt instead, to check the model on text it never saw.
"""

import hashlib
import os
import re
import sys
import unicodedata
from concurrent.futures import ProcessPoolExecutor

HOST = "https://huggingface.co/datasets/HuggingFaceFW"
SOURCES = {
    "ro": f"{HOST}/fineweb-2/resolve/main/data/ron_Latn/train/000_00001.parquet",
    "en": f"{HOST}/fineweb/resolve/main/sample/10BT/001_00000.parquet",
}
ROOT = os.path.join(os.path.dirname(__file__), "../..")
COMMA = str.maketrans("şţŞŢ’‘`´", "șțȘȚ''''")
ACCENTS = set("ăâîșț")
ALLOWED = {
    "ro": re.compile(r"^[A-ZĂÂÎȘȚ][a-zA-ZăâîșțĂÂÎȘȚ' ,.?!:;-]+[.?!]$"),
    "en": re.compile(r"^[A-Z][a-zA-Z' ,.?!:;-]+[.?!]$"),
}
SPLIT = re.compile(r"(?<=[.!?])\s+")


def clean(text):
    return unicodedata.normalize("NFC", text).translate(COMMA)


def is_written(text, language):
    letters = sum(map(str.isalpha, text))
    return letters >= 200 and (language != "ro" or sum(text.lower().count(c) for c in ACCENTS) >= 0.045 * letters)


def good(sentence, language):
    if not ALLOWED[language].match(sentence) or "  " in sentence:
        return False
    words = sentence.split()
    if not 4 <= len(words) <= 30 or any(len(w.strip(",.?!:;'-")) > 20 for w in words):
        return False
    # Lists of names, titles and shouting are not how anybody types.
    capitals = sum(w[0].isupper() for w in words[1:])
    return capitals <= len(words) // 4 and not any(len(w) > 1 and w.isupper() for w in words)


def read(job):
    language, group = job
    import fsspec
    import pyarrow.parquet as pq

    file = pq.ParquetFile(fsspec.open(SOURCES[language], block_size=2**22).open())
    out = []
    for text in file.read_row_group(group, columns=["text"]).column(0).to_pylist():
        text = clean(text)
        if not is_written(text, language):
            continue
        for line in text.split("\n"):
            for sentence in SPLIT.split(line.strip()):
                if good(sentence, language):
                    out.append(sentence)
    return out


def main():
    language = sys.argv[1]
    wanted = int(sys.argv[2]) if len(sys.argv) > 2 else 1_000_000
    group = int(sys.argv[3]) if len(sys.argv) > 3 else 0
    bench = set()
    for half in ("tune", "report"):
        for name in (f"{language}-{half}.txt", f"{language}-casual-{half}.txt"):
            path = f"{ROOT}/build/words/{name}"
            if os.path.exists(path):
                bench.update(line.strip() for line in open(path))
    seen = set()
    kept = 0
    os.makedirs(f"{ROOT}/build/model", exist_ok=True)
    train = open(f"{ROOT}/build/model/{language}-sentences.txt", "a")
    valid = open(f"{ROOT}/build/model/{language}-valid.txt", "a")
    with ProcessPoolExecutor(6) as pool:
        while kept < wanted:
            for sentences in pool.map(read, [(language, g) for g in range(group, group + 6)]):
                for sentence in sentences:
                    digest = hashlib.sha256(sentence.encode()).digest()
                    if sentence in bench or digest[:8] in seen:
                        continue
                    seen.add(digest[:8])
                    if digest[8] % 50 == 0:
                        valid.write(sentence + "\n")
                    else:
                        train.write(sentence + "\n")
                        kept += 1
            group += 6
            print(language, "row groups to", group, "sentences", kept, flush=True)
    train.close()
    valid.close()


if __name__ == "__main__":
    main()
