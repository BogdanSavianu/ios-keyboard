# /// script
# requires-python = ">=3.12"
# dependencies = ["pyarrow", "fsspec", "aiohttp", "requests"]
# ///
"""Casual sentences to measure on: how people write when nobody corrects them, with "vb" and "thx". Never counted, never committed.

    uv run Tools/words/casual.py      writes build/words/<ro|en>-casual-<tune|report>.txt

Romanian from FineWeb-2's test file, English from the second file of FineWeb's sample (ODC-By); `count.py` reads the first of others.
The words are as somebody wrote them, slips too, without punctuation. So nobody knows what is right, only what we change.
"""

import random
import re

import count
from sentences import BUILD, EACH, half

SOURCES = {
    "ro": f"{count.HOST}/fineweb-2/resolve/main/data/ron_Latn/test/000_00000.parquet",
    "en": f"{count.HOST}/fineweb/resolve/main/sample/100BT/000_00001.parquet",
}
GROUPS = 60


def main():
    import fsspec
    import pyarrow.parquet as pq

    for language, source in SOURCES.items():
        file = pq.ParquetFile(fsspec.open(source, block_size=2**22).open())
        found = {"tune": set(), "report": set()}
        for group in range(min(GROUPS, file.metadata.num_row_groups)):
            for text in file.read_row_group(group, columns=["text"]).column(0).to_pylist():
                # One from each page, or a few long pages decide.
                some = [
                    " ".join(sentence).replace("- ", "-")
                    for sentence in count.casual(count.clean(text), language)
                    if 4 <= len(sentence) <= 16
                ]
                some = [sentence for sentence in some if re.fullmatch(r"[a-zA-Z' -]+", sentence) and not sentence.isupper()]
                if some:
                    sentence = random.Random(len(text)).choice(some)
                    found[half(sentence)].add(sentence)
        for part, sentences in found.items():
            chosen = random.Random(7).sample(sorted(sentences), min(EACH, len(sentences)))
            with open(f"{BUILD}/{language}-casual-{part}.txt", "w") as out:
                out.write("\n".join(chosen) + "\n")
            print(language, part, len(chosen), "sentences,", sum(len(s.split()) for s in chosen), "words")


if __name__ == "__main__":
    main()
