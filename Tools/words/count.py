# /// script
# requires-python = ">=3.12"
# dependencies = ["pyarrow", "fsspec", "aiohttp", "requests"]
# ///
"""Counts words and pairs of words in a sample of web text, read over the network and never stored.

    uv run Tools/words/count.py ro|en [groups] [words]     writes build/words/<language>-words.tsv and -pairs.tsv, or only the first
    uv run Tools/words/count.py ro|en [groups] talk        after that: -talk.tsv, pairs from sentences in which somebody speaks
    uv run Tools/words/count.py ro|en [groups] casual      -casual.tsv, words from sentences written as messages are

Romanian: FineWeb-2 `ron_Latn`. English: FineWeb's 100-billion-token sample. Both ODC-By.

- A third of the Romanian pages have no accents. Only pages where at least 4.5 % of the letters have one are counted; there
  the usual share is 5 to 8 %.
- Cedillas become commas below. A word is counted at most five times a page, or pages that repeat themselves decide.
- Words are kept in lowercase beside how often they came in the middle of a sentence, and there with a capital or all in
  capitals. A hyphen separates words,
  as it does for the engine, and stays with the first: "s-a" is "s-" and "a".
- `^` stands for the start of a sentence.
- Pages written with care have no "vb" and no "nush". Those are in comments, where Romanian has no accents. So `casual` counts sentences in
  which somebody speaks and, in Romanian, no letter has an accent, wherever they are.
"""

import collections
import os
import re
import sys
import unicodedata
from concurrent.futures import ProcessPoolExecutor

HOST = "https://huggingface.co/datasets/HuggingFaceFW"
SOURCES = {
    "ro": f"{HOST}/fineweb-2/resolve/main/data/ron_Latn/train/000_00000.parquet",
    "en": f"{HOST}/fineweb/resolve/main/sample/100BT/000_00000.parquet",
}
BUILD = os.path.join(os.path.dirname(__file__), "../../build/words")
PER_PAGE = 5
WORD = re.compile(r"[^\W\d_]+(?:'[^\W\d_]+)*-?")
STOP = re.compile(r"[.!?…:;\n\"«»“”„()\[\]|•*]|\d")
COMMA = str.maketrans("şţŞŢ’‘`´", "șțȘȚ''''")
ACCENTS = set("ăâîșț")
# Web pages describe and sell. A message says I and you. "Vă" and "noi" are left out: shops use them, as they do "you" and "we".
TALK = {
    "ro": set(
        """eu tu mă te mie ție mine tine îmi îți mi- ți- m- te- îmi- mi ți ești aș ai vrei vreau crezi cred știi știu faci fac poți pot
        hai haide salut mersi noroc tata mama iubi iubesc simt zici zic spui vii vin pleci plec stai stau tău mea meu tale mele"""
        .split()
    ),
    "en": set("i i'm i've i'll i'd me my mine myself yeah hey hi okay lol gonna wanna".split()),
}


BARE = str.maketrans("ăâîșț", "aaist")
CASUAL = {language: some | {word.translate(BARE) for word in some} for language, some in TALK.items()}


def clean(text):
    return unicodedata.normalize("NFC", text).translate(COMMA)


def is_written(text, language):
    letters = sum(map(str.isalpha, text))
    if letters < 200:
        return False
    return language != "ro" or sum(text.lower().count(c) for c in ACCENTS) >= 0.045 * letters


def words(text):
    """Each word with whether it begins a sentence."""
    last, first = 0, True
    for match in WORD.finditer(text):
        first = first or STOP.search(text, last, match.start()) is not None
        yield match.group(), first
        last, first = match.end(), False


def casual(text, language):
    """Sentences as in messages, each a list of its words."""

    def is_casual(sentence):
        lower = [word.lower() for word in sentence]
        return (
            len(lower) > 2
            and not CASUAL[language].isdisjoint(lower)
            and (language != "ro" or all(ACCENTS.isdisjoint(word) for word in lower))
        )

    sentence = []
    for word, first in words(text):
        if first:
            if is_casual(sentence):
                yield sentence
            sentence = []
        sentence.append(word)
    if is_casual(sentence):
        yield sentence


def count(job):
    language, groups, kept, mode = job
    import fsspec
    import pyarrow.parquet as pq

    file = pq.ParquetFile(fsspec.open(SOURCES[language], block_size=2**22).open())
    every, capital, shouted, middle, pairs = (collections.Counter() for _ in range(5))
    pages = 0
    for group in groups:
        for text in file.read_row_group(group, columns=["text"]).column(0).to_pylist():
            text = clean(text)
            if mode == "casual":
                page = collections.Counter()
                for sentence in casual(text, language):
                    for place, word in enumerate(sentence):
                        lower = word.lower()
                        page[lower] += 1
                        if place:
                            middle[lower] += 1
                            capital[lower] += word[0].isupper()
                            shouted[lower] += len(word) > 1 and word.isupper()
                every.update({word: min(n, PER_PAGE) for word, n in page.items()})
                pages += bool(page)
                continue
            if not is_written(text, language):
                continue
            pages += 1
            page, page_pairs = collections.Counter(), collections.Counter()
            before, sentence, speaks = "^", [], False
            for word, first in words(text):
                lower = word.lower()
                if kept is None:
                    page[lower] += 1
                    if not first:
                        middle[lower] += 1
                        capital[lower] += word[0].isupper()
                        shouted[lower] += len(word) > 1 and word.isupper()
                    continue
                if first:
                    if speaks or mode != "talk":
                        page_pairs.update(sentence)
                    before, sentence, speaks = "^", [], False
                speaks = speaks or lower in TALK[language]
                if before in kept and lower in kept:
                    sentence.append((before, lower))
                before = lower
            if speaks or mode != "talk":
                page_pairs.update(sentence)
            every.update({word: min(n, PER_PAGE) for word, n in page.items()})
            pairs.update({pair: min(n, PER_PAGE) for pair, n in page_pairs.items()})
    return pages, every, capital, shouted, middle, pairs


def run(language, count_of_groups, kept=None, mode="words"):
    import fsspec
    import pyarrow.parquet as pq

    total = pq.ParquetFile(fsspec.open(SOURCES[language]).open()).metadata.num_row_groups
    chosen = list(range(0, total, max(total // count_of_groups, 1)))[:count_of_groups]
    jobs = [(language, chosen[i : i + 5], kept, mode) for i in range(0, len(chosen), 5)]
    pages, sums = 0, [collections.Counter() for _ in range(5)]
    with ProcessPoolExecutor(5) as pool:
        for done, (seen, *found) in enumerate(pool.map(count, jobs), 1):
            pages += seen
            for sum_, part in zip(sums, found):
                sum_.update(part)
            # Pairs seen once are most of them, and tell nothing.
            if done % 12 == 0 and len(sums[4]) > 12_000_000:
                sums[4] = collections.Counter({pair: n for pair, n in sums[4].items() if n > 1})
    return pages, sums


def main():
    language = sys.argv[1]
    groups = int(sys.argv[2]) if len(sys.argv) > 2 else 300
    os.makedirs(BUILD, exist_ok=True)
    if sys.argv[3:] == ["talk"]:
        with open(f"{BUILD}/{language}-words.tsv") as file:
            kept = {line.split("\t", 1)[0] for line, _ in zip(file, range(60_000))} | {"^"}
        _, (*_, pairs) = run(language, groups, kept, "talk")
        with open(f"{BUILD}/{language}-talk.tsv", "w") as file:
            for (before, word), n in pairs.most_common():
                if n >= 2:
                    file.write(f"{before}\t{word}\t{n}\n")
        print(f"{language}: {sum(pairs.values())} pairs where somebody speaks", flush=True)
        return
    mode = "casual" if sys.argv[3:] == ["casual"] else "words"
    pages, (every, capital, shouted, middle, _) = run(language, groups, mode=mode)
    with open(f"{BUILD}/{language}-{mode}.tsv", "w") as file:
        for word, n in every.most_common():
            if n >= 3:
                file.write(f"{word}\t{n}\t{middle[word]}\t{capital[word]}\t{shouted[word]}\n")
    print(f"{language}: {pages} pages, {sum(every.values())} words, {len(every)} different", flush=True)
    if sys.argv[3:] in (["words"], ["casual"]):
        return
    kept = {word for word, _ in every.most_common(60_000)} | {"^"}
    _, (*_, pairs) = run(language, groups, kept)
    with open(f"{BUILD}/{language}-pairs.tsv", "w") as file:
        for (before, word), n in pairs.most_common():
            if n >= 3:
                file.write(f"{before}\t{word}\t{n}\n")
    print(f"{language}: {sum(1 for n in pairs.values() if n >= 3)} pairs seen three times or more", flush=True)


if __name__ == "__main__":
    main()
