# /// script
# requires-python = ">=3.12"
# ///
"""Real people's taps on phone keyboards, written once as one small file: build/words/taps.txt. Never committed.

    uv run Tools/words/taps.py

- Google's tap typing set: 16 people on a Pixel 6 Pro. https://github.com/google-research-datasets/tap-typing-with-touch-sensing-images
- Vertanen and Kristensson's noisy phone typing: a Nexus 4 and an iPhone 4. https://zenodo.org/records/24225302

Both CC BY 4.0. Each line: source, half, person, the words they meant, and their taps, each as key widths and rows from the middle
of q; after a slash the tap on space, from the middle of the bar, in halves of its width and in rows. Reading both sets this way
is from iikb's scripts/realtyping.py (MIT). People are in one half each: tune with `tune`, open `report` only to report.
"""

import collections
import csv
import hashlib
import json
import os
import re
import urllib.request
import zipfile

BUILD = os.path.join(os.path.dirname(__file__), "../../build/words")
GOOGLE = "https://raw.githubusercontent.com/google-research-datasets/tap-typing-with-touch-sensing-images/main/"
VERTANEN = "https://zenodo.org/records/24225302/files/vertanen_noisy_typing_iui2023.zip"


def fetch(name, url):
    path = f"{BUILD}/{name}"
    if not os.path.exists(path):
        urllib.request.urlretrieve(url, path + ".part")
        os.rename(path + ".part", path)
    return path


def half(person):
    return "report" if int(hashlib.sha256(person.encode()).hexdigest(), 16) % 2 else "tune"


def place(x, y, q, w, a):
    return f"{(x - q[0]) / (w[0] - q[0]):.3f},{(y - q[1]) / (a[1] - q[1]):.3f}"


def google():
    keys = json.load(open(fetch("google-keyboard.json", GOOGLE + "keyboard_data.json")))["keys_info"]
    center = {k.lower(): (v["key_center_x"], v["key_center_y"]) for k, v in keys.items()}
    q, w, a, bar = center["q"], center["w"], center["a"], keys["SPACE"]
    prompts = {}
    for row in csv.DictReader(open(fetch("google-prompts.csv", GOOGLE + "prompt_data.csv"))):
        if row["prompt_type"] == "phrase":
            prompts[row["participant_id"], row["task_id"], row["trial_id"]] = row["prompt"]
    first = collections.defaultdict(dict)
    for row in csv.DictReader(open(fetch("google-touches.csv", GOOGLE + "touch_data.csv"))):
        trial = row["participant_id"], row["task_id"], row["trial_id"]
        if trial not in prompts:
            continue
        index, time = int(row["ref_char_index_in_prompt"]), int(row["timestamp_ms"])
        if index not in first[trial] or time < first[trial][index][0]:
            first[trial][index] = time, (float(row["first_frame_touch_x"]), float(row["first_frame_touch_y"]))
    for trial, prompt in sorted(prompts.items()):
        text = prompt.lower().rstrip(".")
        if not re.fullmatch(r"[a-z ]+", text):
            continue
        taps, current = [], []
        for index, character in enumerate(text):
            tap = first[trial].get(index)
            if character == " ":
                space = ""
                if tap:
                    x = (tap[1][0] - bar["key_center_x"]) / (bar["key_width"] / 2)
                    space = f"/{x:.3f},{(tap[1][1] - bar['key_center_y']) / (a[1] - q[1]):.3f}"
                taps.append(" ".join(current) + space)
                current = []
            elif tap:
                current.append(place(*tap[1], q, w, a))
        taps.append(" ".join(current))
        yield "google", half("tsi/" + trial[0]), trial[0], " ".join(text.split()), "|".join(taps)


def vertanen():
    archive = zipfile.ZipFile(fetch("vertanen.zip", VERTANEN))
    names = archive.namelist()
    wanted = r"phone/(vt_exp2/test_word/.*_space|vt_exp1/test_word/.*_feed|eyesfree_exp1/test_word/.*)\.log$"
    for name in sorted(n for n in names if re.search(wanted, n)):
        experiment = name.split("/")[-3]
        board = next(n for n in names if f"phone/{experiment}/keyboard_" in n)
        center = {}
        for line in archive.read(board).decode().splitlines():
            parts = line.split(";")
            if len(parts) == 5 and not line.startswith("#"):
                center[parts[0]] = float(parts[1]), float(parts[2])
        person = experiment + "/" + name.split("/")[-1].split("_")[0]
        for block in archive.read(name).decode().split("\n\n"):
            meant = re.search(r"^REF: (.*)$", block, re.M)
            inputs = re.findall(r"^IN: (.*)$", block, re.M)
            if not meant or not inputs:
                continue
            words = meant.group(1).split()
            if len(words) != len(inputs) or not all(re.fullmatch(r"[a-z]+", w) for w in words):
                continue
            taps = []
            for line in inputs:
                points = [tap.split(";")[0].split(",") for tap in line.split("|") if tap]
                taps.append(" ".join(place(float(x), float(y), center["q"], center["w"], center["a"]) for x, y, *_ in points))
            yield "vertanen", half("vertanen/" + person), person, " ".join(words), "|".join(taps)


def main():
    lines = [*google(), *vertanen()]
    with open(f"{BUILD}/taps.txt", "w") as file:
        file.writelines("\t".join(line) + "\n" for line in lines)
    for key, n in sorted(collections.Counter(line[:2] for line in lines).items()):
        people = len({line[2] for line in lines if line[:2] == key})
        print(*key, n, "sentences by", people, "people")


if __name__ == "__main__":
    main()
