#!/usr/bin/env python3
"""Makes the list of emoji with the words that find them, in English and Romanian: Tools/words/emoji.py FOLDER

The order, the English words and how much each is used come from iikb's list. Romanian words, and emoji newer than that list, come from
Unicode. FOLDER has, from https://github.com/unicode-org/cldr (release-48): common/annotations/ro.xml and en.xml, and
common/annotationsDerived/ro.xml as ro-derived.xml; and https://unicode.org/Public/17.0.0/emoji/emoji-test.txt.

Words are written without accents: whoever searches for "inima" means "inimă"."""
import re
import sys
import unicodedata
import xml.etree.ElementTree as ElementTree

LIST = "Vendor/iikb/Sources/KeyboardEnglish/Resources/emoji-search.txt"
OUT = "Packages/KeyboardModel/Sources/KeyboardWords/Resources/emoji.txt"
# They find nothing on their own.
SMALL = set("a al ale ai cu de din la in pe si o un unei unui sau care ce fara pentru spre sub the of and with in on to for".split())
TONES = "\U0001f3fb\U0001f3fc\U0001f3fd\U0001f3fe\U0001f3ff"


def plain(text):
    """No accents, no variation selector."""
    text = unicodedata.normalize("NFD", text.lower().replace("’", "'"))
    return "".join(c for c in text if not unicodedata.combining(c))


def key(emoji):
    return emoji.replace("\ufe0f", "")


def words(text):
    return [w for w in re.split(r"[^\w']+", plain(text)) if w and w not in SMALL]


def names(path):
    """The words of each emoji, those of its name first."""
    named, other = {}, {}
    for note in ElementTree.parse(path).getroot().iter("annotation"):
        into = named if note.get("type") == "tts" else other
        into.setdefault(key(note.get("cp")), []).extend(words(note.text or ""))
    return {emoji: named.get(emoji, []) + other.get(emoji, []) for emoji in named.keys() | other.keys()}


def main():
    folder = sys.argv[1]
    romanian = names(f"{folder}/ro-derived.xml") | names(f"{folder}/ro.xml")
    english = names(f"{folder}/en.xml")
    lines, known, at = [], {}, {}
    for line in open(LIST, encoding="utf-8").read().splitlines():
        if line.startswith("# "):
            lines.append(line)
            continue
        fields = line.split("\t")
        variants = fields[0].split(" ")
        for one in variants:
            known[key(one)] = variants[0]
        at[key(variants[0])] = len(lines)
        lines.append([variants, fields[1] if len(fields) > 1 else "9999", words(fields[2]) if len(fields) > 2 else []])

    # New ones go after the one they follow in Unicode's order.
    before, added = None, []
    for line in open(f"{folder}/emoji-test.txt", encoding="utf-8"):
        found = re.match(r"[0-9A-F ]+; fully-qualified\s+# (\S+) E[\d.]+ ", line)
        if not found:
            continue
        emoji = found[1]
        base = "".join(c for c in emoji if c not in TONES)
        if key(emoji) in known:
            before = known[key(emoji)]
        elif emoji == base:
            added.append((emoji, before))
            known[key(emoji)] = before = emoji
        elif key(base) in {key(e) for e, _ in added} and len({c for c in emoji if c in TONES}) == 1:
            added.append((emoji, base))
    news = {}
    for emoji, after in added:
        if any(c in TONES for c in emoji):
            news[key(after)][0].append(emoji)
        else:
            news[key(emoji)] = [[emoji], "9999", english.get(key(emoji), [])]
            place = next(i for i, l in enumerate(lines) if not isinstance(l, str) and l[0][0] == after)
            lines.insert(place + 1, news[key(emoji)])

    lacking = []
    with open(OUT, "w", encoding="utf-8") as out:
        for line in lines:
            if isinstance(line, str):
                print(line, file=out)
                continue
            variants, rank, found = line
            ours = romanian.get(key(variants[0]), [])
            if not ours:
                lacking.append(variants[0])
            print(" ".join(variants), rank, "|".join(dict.fromkeys(found + ours)), sep="\t", file=out)
    print(f"{sum(not isinstance(l, str) for l in lines)} emoji, new: {' '.join(news[k][0][0] for k in news)}; without Romanian words: {len(lacking)} {' '.join(lacking[:20])}")


if __name__ == "__main__":
    main()
