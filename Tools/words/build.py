# /// script
# requires-python = ">=3.12"
# ///
"""Makes the keyboard's words: one list for Romanian and English together, and what usually follows what in each.

    uv run Tools/words/build.py [least]      least: how much a pair must be worth in 100 million words. Needs count.py's files; writes words.lexicon and words.pairs into KeyboardWords

`words.lexicon` is iikb's format (`Lexicon.swift`), a word's likelihood there half from each language. `words.pairs` is ours
(`WordPairs.swift`). Both are read where they lie, mapped into memory.

A Romanian word comes in when Android's list has it, or when it is a name or a common new word. Counts alone would let slips in:
"dupa" is among the first two thousand. An English word comes in from iikb's list, and names and new words from the counts.
"vb" and "thx" are in neither: they come from casual sentences, where a word is meant when it is far more common than slips on the
words around it would make it. How often each kind of slip happens is read from the same sentences.
"""

import collections
import functools
import gzip
import math
import os
import re
import struct
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = f"{HERE}/../../build/words"
OUT = os.environ.get("OUT", f"{HERE}/../../Packages/KeyboardModel/Sources/KeyboardWords/Resources")
ENGLISH = f"{HERE}/../../Vendor/iikb/Sources/KeyboardEnglish/Resources/en.lexicon"
ANDROID = (
    "https://android.googlesource.com/platform/packages/inputmethods/LatinIME/+/refs/heads/main/dictionaries/"
    "ro_wordlist.combined.gz?format=TEXT"
)
BARE = str.maketrans("ăâîșț", "aaist")
COMMA = str.maketrans("şţŞŢ", "șțȘȚ")
SPELLED = re.compile(r"[a-zăâîșț]+(?:'[a-zăâîșț]+)*")
DISCOUNT = 0.75
# Even careful pages leave out some accents: 2.7 in 100 of those in words that are nothing without them, more in casual ones.
LEFT_OUT = 0.035
# How much sentences in which somebody speaks weigh beside all others: pages describe and sell, messages say "I" and "you".
TALK = 1
# A listed Romanian word comes in from this many in a hundred million words: it is spelled right, only rare.
LISTED = 0.2
# How much casual sentences count beside all others.
CASUAL = 0.3
ROWS = ("qwertyuiop", "asdfghjkl", "zxcvbnm")
KEYS = {letter: (x + (0, 0.5, 1.5)[y], y) for y, row in enumerate(ROWS) for x, letter in enumerate(row)}
CAPITAL, SHOUTED, QUIET, JOINED, NAME = 2, 4, 8, 16, 32


@functools.cache
def talk(language):
    """Pairs from sentences in which somebody speaks, each worth so many that together they weigh TALK times the rest."""
    found, rest = {}, 0
    with open(f"{BUILD}/{language}-pairs.tsv") as file:
        rest = sum(int(line.rsplit("\t", 1)[1]) for line in file)
    with open(f"{BUILD}/{language}-talk.tsv") as file:
        for line in file:
            before, word, n = line.rstrip("\n").split("\t")
            found[before, word] = int(n)
    worth = TALK * rest / sum(found.values())
    return {pair: n * worth for pair, n in found.items()}


@functools.cache
def spoken(language):
    words = collections.Counter()
    for (_, word), n in talk(language).items():
        words[word] += n
    return words


def counted(language):
    words = {}
    with open(f"{BUILD}/{language}-words.tsv") as file:
        for line in file:
            word, n, middle, capital, shouted = line.rstrip("\n").split("\t")
            words[word] = int(n) + spoken(language)[word], int(middle), int(capital), int(shouted)
    return words


def merged(words):
    """A word with and without its hyphen as one: "s-" and "s"."""
    sums = {}
    for word, counts in words.items():
        word = word.rstrip("-")
        sums[word] = tuple(map(sum, zip(sums.get(word, (0, 0, 0, 0)), counts)))
    return sums


def android():
    path = f"{BUILD}/ro_wordlist.combined.gz"
    if not os.path.exists(path):
        import base64

        with urllib.request.urlopen(ANDROID) as page, open(path, "wb") as file:
            file.write(base64.b64decode(page.read()))
    forms = collections.defaultdict(set)
    with gzip.open(path, "rt") as file:
        for line in file:
            if match := re.match(r" word=([^,]+),", line):
                word = match[1].translate(COMMA)
                forms[word.lower()].add(word)
    return forms


def lexicon(path):
    """Words, likelihoods and capitals of a file in iikb's format."""
    data = open(path, "rb").read()
    _, length = struct.unpack_from("<II", data, 4)
    letters, start = data[12 : 12 + length].decode().split("\n"), (12 + length + 7) // 8 * 8
    found, stack = {}, [(0, "")]
    while stack:
        index, before = stack.pop()
        while True:
            letter, q, _, flags, child = struct.unpack_from("<BBBBI", data, start + index * 8)
            word = before + letters[letter] if index else ""
            if q:
                found[word] = math.exp(-q / 10), flags & CAPITAL
            if child:
                stack.append((child, word))
            if flags & 1 or index == 0:
                break
            index += 1
    return found


def style(counts):
    """How a word is written in the middle of a sentence: with a capital, all in capitals, or neither."""
    _, middle, capital, shouted = counts
    return SHOUTED if shouted > 0.9 * middle else CAPITAL if capital > 0.95 * middle else 0


def cleaned(counts, bare):
    """Counts without those that were a word with accents whose writer left them out: "as vrea" is "aș vrea"."""
    slips = collections.Counter()
    for key, n in counts.items():
        for plain in bare(key):
            slips[plain] += LEFT_OUT * n
    for key, n in slips.items():
        if key in counts:
            counts[key] = max(counts[key] - n, 0)
    return counts


def misspelled(word, n, listed, counts):
    """Common on the web and one letter away from a listed word a hundred times as common: "definately"."""
    letters = "abcdefghijklmnopqrstuvwxyzăâîșț"
    cuts = [(word[:i], word[i:]) for i in range(len(word) + 1)]
    near = {a + b[1:] for a, b in cuts if b} | {a + c + b for a, b in cuts for c in letters}
    near |= {a + c + b[1:] for a, b in cuts if b for c in letters} | {a + b[1] + b[0] + b[2:] for a, b in cuts if len(b) > 1}
    return any(other in listed and counts.get(other, (0,))[0] > 100 * n for other in near)


def romanian(english):
    counts, listed = merged(counted("ro")), android()
    kept = cleaned({word: c[0] for word, c in counts.items()}, lambda word: {word.translate(BARE)} - {word})
    counts = {word: (kept[word], *c[1:]) for word, c in counts.items()}
    total = sum(c[0] for c in counts.values())
    best = collections.Counter()
    for word, c in counts.items():
        if (bare := word.translate(BARE)) != word:
            best[bare] = max(best[bare], c[0])
    # Of a hundred million words.
    share = total / 1e8
    words = {}
    for word, c in counts.items():
        if not SPELLED.fullmatch(word):
            continue
        n, look = c[0], style(c)
        if word in listed:
            if n >= LISTED * share:
                # A page's headings make capitals of common words: the list knows better.
                words[word] = n, look if word not in listed[word] else 0
        elif best[word] * 3 > n:
            continue
        elif look and n >= 16 * share and len(word) > 1 or n >= 120 * share and len(word) > 2 and n / total > 0.05 * english.get(word, 0):
            if look or not misspelled(word, n, listed, counts):
                words[word] = n, look
    return words


def english():
    counts, listed = merged(counted("en")), lexicon(ENGLISH)
    total = sum(c[0] for c in counts.values())
    words = {}
    for word, (p, capital) in listed.items():
        # Three words in a hundred from the list's own counts: books have words the web has not.
        words[word] = counts.get(word, (0,))[0] + 0.03 * total * p, capital
    for word, c in counts.items():
        if word in listed or not re.fullmatch(r"[a-z]+(?:'[a-z]+)*", word):
            continue
        look = style(c)
        if len(word) > 1 and c[0] * 1e8 / total >= (90 if look else 300) and (look or not misspelled(word, c[0], listed, counts)):
            words[word] = c[0], look
    return words


def slips(word):
    """The words this one could be a slip on, each with the kind of slip."""
    letters, found, size = "abcdefghijklmnopqrstuvwxyz", {}, len(word)

    def near(a, b):
        return b in KEYS and abs(KEYS[a][0] - KEYS[b][0]) <= 1 and abs(KEYS[a][1] - KEYS[b][1]) <= 1

    for i in range(size - 1):
        if word[i] != word[i + 1]:
            found.setdefault(word[:i] + word[i + 1] + word[i] + word[i + 2 :], "swapped")
    for i in range(size - 1):
        if word[i] == word[i + 1]:
            found.setdefault(word[:i] + word[i + 1 :], "doubled")
    for i in range(size):
        for c in letters:
            found.setdefault(word[:i] + c + word[i + 1 :], "beside" if near(c, word[i]) else "other")
    for i in range(size + 1):
        for c in letters:
            found.setdefault(word[:i] + c + word[i:], "missing")
    for i in range(size):
        found.setdefault(word[:i] + word[i + 1 :], "extra")
    found.pop(word, None)
    return found


def with_casual(language, words, known):
    """Adds how often casual sentences have each word, and the words that only they have."""
    counts, looks, low = collections.Counter(), {}, set()
    with open(f"{BUILD}/{language}-casual.tsv") as file:
        for line in file:
            word, n, middle, capital, shouted = line.rstrip("\n").split("\t")
            word = word.rstrip("-")
            counts[word.translate(BARE)] += int(n)
            looks.setdefault(word, style((int(n), int(middle), int(capital), int(shouted))))
            if int(middle) >= 10 and int(capital) < 0.5 * int(middle):
                low.add(word)
    # "wasnt" is known too: as a slip.
    known = {word.translate(BARE).replace("'", "") for word in known}
    # Two words with the space missed are a slip like any other: "atleast".
    apart, spoke = collections.Counter(), talk(language)
    for (before, word), n in spoke.items():
        if not before.endswith("-") and before != "^":
            apart[(before + word).rstrip("-").translate(BARE)] += n
    share = sum(counts.values()) / sum(spoke.values())
    new = {}
    for word, n in counts.items():
        if n >= 10 and len(word) > 1 and word not in known and re.fullmatch("[a-z]+", word):
            new[word] = {other: (counts[other], kind) for other, kind in slips(word).items() if other in known}
            if apart[word]:
                new[word]["two words"] = apart[word] * share, "missing"
    # How often each kind of slip happens to a letter: from long words, which are seldom one letter from another by chance.
    rate, ways = collections.Counter(), {"swapped": 1, "doubled": 1, "beside": 5, "other": 20, "missing": 1, "extra": 26}
    for word, others in new.items():
        if len(word) >= 7 and others:
            rate[max(others.values())[1]] += counts[word]
    letters = sum(n * len(word) for word, n in counts.items() if len(word) >= 7 and word in known)
    rate = {kind: rate[kind] / letters / ways[kind] for kind in ways}

    def is_meant(word):
        n, others = counts[word], new[word].values()
        by_chance = n / (0.3 + sum(rate[kind] * other for other, kind in others))
        if len(word) < 6:
            return by_chance > 15
        # Many people spell a long word wrong the same way: "nevoide".
        return by_chance > 50 and all(other < 5 * n for other, _ in others)

    total = sum(n for n, _ in words.values())
    worth, forms = CASUAL * total / sum(counts.values()), collections.Counter()
    for word, (n, _) in words.items():
        forms[word.translate(BARE)] += n
    # "TY" and "Ty" are in careful pages, "ty" is what people write.
    result = {
        word: (n + worth * counts[bare] * n / forms[bare] if forms[bare := word.translate(BARE)] else n, 0 if bare in low else look)
        for word, (n, look) in words.items()
    }
    meant = [word for word in new if is_meant(word)]
    print(f"{language}: {len(meant)} casual words, like", ", ".join(sorted(meant, key=counts.__getitem__, reverse=True)[:40]))
    return result | {word: (worth * counts[word], looks.get(word, 0)) for word in meant}


def shared(words):
    total = sum(n for n, _ in words.values())
    return {word: n / total for word, (n, _) in words.items()}


def pairs(language, words, order, contexts, p, least):
    """For each word before: what follows it more or less often than elsewhere, and the share left to everything else."""
    after, sums, seen = collections.defaultdict(collections.Counter), collections.Counter(), collections.Counter()
    with open(f"{BUILD}/{language}-pairs.tsv") as file:
        for line in file:
            before, word, n = line.rstrip("\n").split("\t")
            seen[before, word.rstrip("-")] += int(n)
    for (before, word), n in talk(language).items():
        seen[before, word.rstrip("-")] += n
    if language == "ro":

        def bare(pair):
            (a, b), (c, d) = pair, (word.translate(BARE) for word in pair)
            return {(c, b), (a, d), (c, d)} - {pair}

        cleaned(seen, bare)
    for (before, word), n in seen.items():
        if before in contexts and n >= 1:
            sums[before] += n
            if word in words:
                after[before][word] += n
    counts = {word: c[0] for word, c in counted(language).items()}
    least *= sum(counts.values()) / 1e8
    found, kept = {}, 0
    for before, follows in after.items():
        whole = max(sums[before], counts.get(before, 0))
        left = (whole - sums[before] + DISCOUNT * len(follows)) / whole
        chosen = {}
        for word, n in follows.items():
            alone = max(n - DISCOUNT, 0) / whole
            there, elsewhere = alone + left * p[word], left * p[word]
            # Worth its four bytes when leaving it out would misjudge many words.
            if n * math.log(there / elsewhere) >= least:
                chosen[word] = alone
        if not chosen:
            continue
        found[before] = 1 - sum(chosen.values()), sorted((order[word], alone) for word, alone in chosen.items())
        kept += len(chosen)
    print(f"{language}: {len(found)} words before, {kept} pairs")
    return found


def spelled(words, letters):
    """How likely each letter is after the two before it, in the words of both languages: what an unknown word looks like.
    A name does, a slip mostly doesn't. The place after the letters stands for a word's start and its end."""
    place, size = {letter: i for i, letter in enumerate(letters)}, len(letters) + 1
    one, two, three = collections.Counter(), collections.Counter(), collections.Counter()
    for word in words:
        line = [size - 1, size - 1, *(place[letter] for letter in word), size - 1]
        for a, b, c in zip(line, line[1:], line[2:]):
            one[c] += 1
            two[b, c] += 1
            three[a, b, c] += 1
    total, pairs, triples = sum(one.values()), collections.Counter(), collections.Counter()
    for (b, _), n in two.items():
        pairs[b] += n
    for (a, b, _), n in three.items():
        triples[a, b] += n
    table = bytearray()
    for a in range(size):
        for b in range(size):
            for c in range(size):
                p = (one[c] + 1) / (total + size)
                p = (two[b, c] + 20 * p) / (pairs[b] + 20)
                table.append(tenths((three[a, b, c] + 20 * p) / (triples[a, b] + 20)))
    return table


def linked(shares):
    """How often each word has a hyphen after it. "o" nearly never, "i" nearly always: that tells a slip on one from the other."""
    share, weight = collections.Counter(), collections.Counter()
    for language, p in shares.items():
        counts = counted(language)
        for word in p:
            n, m = counts.get(word, (0,))[0], counts.get(word + "-", (0,))[0]
            share[word] += p[word] * m / (n + m + 5)
            weight[word] += p[word]
    return lambda word: share[word] / weight[word] if weight[word] else 0


def joined():
    """Romanian words that hardly ever stand without a hyphen before them: "croissant-ului"."""
    after, all_ = collections.Counter(), collections.Counter()
    with open(f"{BUILD}/ro-pairs.tsv") as file:
        for line in file:
            before, word, n = line.rstrip("\n").split("\t")
            all_[word.rstrip("-")] += int(n)
            if before.endswith("-"):
                after[word.rstrip("-")] += int(n)
    return {word for word, n in after.items() if n > 0.8 * all_[word]}


def tenths(p):
    return 0 if p <= 0 else min(max(round(-math.log(p) * 10), 1), 255)


def write_lexicon(words, letters):
    """Level by level, the children of a node side by side. Returns each word's node."""
    place = {letter: i for i, letter in enumerate(letters)}
    root = [{}, 0.0, 0.0, 0]
    for word, (p, flags) in words.items():
        node = root
        node[2] += p
        for letter in word:
            node = node[0].setdefault(place[letter], [{}, 0.0, 0.0, 0])
            node[2] += p
        node[1], node[3] = p, flags
    order, first, at = [(root, 0, True)], [], 0
    while at < len(order):
        children = sorted(order[at][0][0].items())
        first.append(len(order) if children else 0)
        order += [(child, letter, i == len(children) - 1) for i, (letter, child) in enumerate(children)]
        at += 1
    spelled = "\n".join(letters).encode()
    data = bytearray(b"HXL2" + struct.pack("<II", len(order), len(spelled)) + spelled)
    data += bytes(-len(data) % 8)
    for (node, letter, last), child in zip(order, first):
        data += struct.pack("<BBBBI", letter, tenths(node[1]), tenths(min(node[2], 1)), last | node[3], child)
    with open(f"{OUT}/words.lexicon", "wb") as file:
        file.write(data)
    return len(order), [i for i, (node, _, _) in enumerate(order) if node[1]], {id(n): i for i, (n, _, _) in enumerate(order)}, root


def is_name(counts):
    """Counts: how often in all, inside a sentence, with a capital there."""
    return counts[1] >= 5 and counts[2] > 0.8 * counts[1]


def quiet():
    with open(f"{HERE}/quiet.txt") as file:
        stems = [line.strip() for line in file if line.strip() and not line.startswith("#")]
    return re.compile("|".join(f"(?:{stem})" for stem in stems))


def main():
    least = float(sys.argv[1]) if len(sys.argv) > 1 else 10
    os.makedirs(OUT, exist_ok=True)
    en = english()
    ro = romanian(shared(en))
    known = {*ro, *en}
    # "boston" is written small often enough that nobody is corrected, and is a name all the same.
    names = {word for language, words in (("ro", ro), ("en", en)) for word, c in counted(language).items() if word in words and is_name(c)}
    ro, en = with_casual("ro", ro, known), with_casual("en", en, known)
    p_ro, p_en = shared(ro), shared(en)
    rude, letters = quiet(), sorted(set("".join(ro) + "".join(en)))
    endings = joined() - {*en}
    every = {}
    for word in {*ro, *en}:
        looks = [words[word][1] for words in (ro, en) if word in words]
        look = looks[0] if len(set(looks)) == 1 else 0
        every[word] = (p_ro.get(word, 0) + p_en.get(word, 0)) / 2, look | (QUIET if rude.fullmatch(word) else 0) | (JOINED if word in endings else 0) | (NAME if word in names else 0)
    place = {letter: i for i, letter in enumerate(letters)}
    ordered = sorted(every, key=lambda word: [place[c] for c in word])
    order = {word: i for i, word in enumerate(ordered)}
    nodes, ends, index, root = write_lexicon(every, letters)
    print(f"{len(ro)} Romanian and {len(en)} English words, {len(every)} together, {nodes} nodes, letters {''.join(letters)}")

    # Each word's node, by walking the finished tree.
    node_of = {}
    for word in every:
        node = root
        for letter in word:
            node = node[0][place[letter]]
        node_of[word] = index[id(node)]
    word_at = {node: word for word, node in node_of.items()}
    ends = [node for node in ends if node in word_at]

    # A word with its hyphen is a word before of its own: "s-" is followed by "a", "s" by nothing much.
    before = {*every, "^"} | {word + "-" for word in every}
    tables = [pairs("ro", ro, order, before, p_ro, least), pairs("en", en, order, before, p_en, least)]
    hyphened = sorted({order[word[:-1]] for table in tables for word in table if word.endswith("-")})
    lines = [*ordered, *(ordered[i] + "-" for i in hyphened), "^"]
    ranks, seen = [], 0
    for start in range(0, nodes, 64):
        ranks.append(seen)
        while seen < len(ends) and ends[seen] < start + 64:
            seen += 1
    data = bytearray(b"KWP2" + struct.pack("<IIII", len(ordered), nodes, len(hyphened), len(tables)))
    data += struct.pack(f"<{len(ranks)}I", *ranks)
    data += struct.pack(f"<{len(ends)}I", *(order[word_at[node]] for node in ends))
    data += struct.pack(f"<{len(ordered)}I", *(node_of[word] for word in ordered))
    data += struct.pack(f"<{len(hyphened)}I", *hyphened)
    for table, p in zip(tables, (p_ro, p_en)):
        starts, rests, flat = [0], bytearray(), []
        for name in lines:
            rest, follows = table.get(name, (1, []))
            flat += [word << 8 | tenths(alone) for word, alone in follows]
            starts.append(len(flat))
            rests.append(min(round(-math.log(max(rest, 1e-9)) * 50), 255))
        data += struct.pack(f"<{len(starts)}I", *starts)
        data += struct.pack(f"<{len(flat)}I", *flat)
        data += bytes(tenths(p.get(word, 0)) for word in ordered)
        data += rests
        data += bytes(-len(data) % 4)
    share = linked({"ro": p_ro, "en": p_en})
    data += bytes(round(255 * share(word)) for word in ordered)
    data += spelled(every, letters)
    data += bytes(-len(data) % 4)
    with open(f"{OUT}/words.pairs", "wb") as file:
        file.write(data)
    for name in ("words.lexicon", "words.pairs"):
        print(name, round(os.path.getsize(f"{OUT}/{name}") / 1e6, 1), "MB")


if __name__ == "__main__":
    main()
