# /// script
# requires-python = ">=3.12"
# dependencies = ["remotezip"]
# ///
"""Real mistakes for the bench: sentences people typed on their own phones with autocorrect and suggestions off, as they left them.

    uv run Tools/words/aalto.py        writes build/words/aalto-<tune|report>.txt: what was meant, a tab, what was typed

From the ITE typing dataset of Aalto University (CC BY 4.0, zenodo.org/records/12528163): 46,755 people typed English sentences
on their phones in 2019 and 2020. Only the sentence table is read out of the 7 GB archive. Kept: phones, no autocorrect or
suggestion used, the same number of words as meant, no digits. Most sentences came out right, as they do; those count too, for
words we must leave alone. Each sentence meant falls in one half by its own spelling, so nothing tuned on is reported.
"""

import csv
import hashlib
import io
import os
import random
import re

BUILD = os.path.join(os.path.dirname(__file__), "../../build/words")
CACHE = os.path.join(os.path.dirname(__file__), "../../build/real/ite/processed2020/english")
URL = "https://zenodo.org/records/12528163/files/ite_typing_dataset.zip?download=1"
ALLOWED = re.compile(r"^[A-Za-z' ,.?!:;-]+$")
EACH = 4000


def table(name):
    path = f"{CACHE}/{name}"
    if not os.path.exists(path):
        from remotezip import RemoteZip

        with RemoteZip(URL) as archive:
            archive.extract(f"processed2020/english/{name}", os.path.join(CACHE, "../.."))
    return csv.DictReader(open(path, encoding="utf-8", errors="replace"))


def main():
    meant = {row["SENTENCE_ID"]: row["SENTENCE"].strip() for row in table("sentences.csv")}
    phones = {row["PARTICIPANT_ID"].split(".")[0] for row in table("participants_labeled.csv") if row["DEVICE"] == "mobile"}
    halves = {"tune": [], "report": []}
    for row in table("test_sections_labeled.csv"):
        if row["PARTICIPANT_ID"].split(".")[0] not in phones or row["AC"] != "0" or row["PREDICTION"] != "0":
            continue
        want, typed = meant.get(row["SENTENCE_ID"], ""), " ".join(row["USER_INPUT"].split())
        if not want or not ALLOWED.match(want) or not ALLOWED.match(typed) or len(want.split()) != len(typed.split()):
            continue
        half = "tune" if hashlib.sha256(want.encode()).digest()[0] % 2 else "report"
        halves[half].append(f"{want}\t{typed}")
    for half, lines in halves.items():
        random.Random(7).shuffle(lines)
        with open(f"{BUILD}/aalto-{half}.txt", "w", encoding="utf-8") as file:
            file.write("\n".join(lines[:EACH]) + "\n")
        wrong = sum(a.split("\t")[0] != a.split("\t")[1] for a in lines[:EACH])
        print(half, len(lines), "kept", min(EACH, len(lines)), "with a slip", wrong)


if __name__ == "__main__":
    main()
