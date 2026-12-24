# Romanian

## Letters

- `ă â î ș ț`, with the **comma below**: ș U+0219, ț U+021B, Ș U+0218, Ț U+021A. Never the cedilla ş ţ (U+015F, U+0163), which many
  texts and word lists still have. Convert at the door, in every data script, and have a test that no cedilla can be typed.
- Layout: QWERTY with 26 letters, as Apple's Romanian keyboard on iPhone. Held: `a` → ă â, `i` → î, `s` → ș, `t` → ț, the Romanian
  letter first. Optional, in Settings: a layout with keys of their own for the five letters.
- Quotes „ ”, inside them « ». Decimal comma. Currency on the key: the region's, with `lei` as a suggestion after a number.
- Hyphens belong to words: `într-un`, `s-a`, `mi-l`, `dă-mi`. The engine treats the parts as words and knows the common pairs.
- `â` inside a word, `î` at its start and end, also after a prefix (`neînțeles`). `sunt`, not `sînt`. Offer the modern spelling, never
  force it.

## Accents are the main problem

Most people type without them. Measured on dialogue from 40 films, 177,109 words, with the counts taken from 233 other films:

| How accents are chosen | Words right |
|---|---|
| Left as typed, without accents | 71.8 % |
| The most common form of that word | 96.1 % |
| The same, looking at the word before | 97.1 % |

So 28 % of the words need an accent, and about 18 % have more than one possible form. The mistakes left are few and frequent: `că`/`ca`,
`va`/`vă`, `asta`/`ăsta`, `da`/`dă`, `să`/`sa`, `aceasta`/`această`, and nouns with and without the article, `casa`/`casă`,
`fata`/`fată`/`față`, `mama`/`mamă`, `viața`/`viață`.

What follows from it:

- A missing accent is no typing mistake. It costs nearly nothing as a tap, and any number of them in a word counts once.
- **Where only one form exists, or one is overwhelmingly common, put the accents in without asking:** `asteapta` → `așteaptă`,
  `intalnim` → `întâlnim`.
- **Where two forms are both common, the word before decides, and when it cannot, leave the word as typed** and offer the other form.
  Look again when the next word is known: `sa` followed by `mergem` becomes `să`, in `casa sa` it stays.
- Somebody who types an accent on purpose (held the key) means it. Never change that.
- A setting for people who want to write without accents. Learn it too: accents taken back several times turn themselves off.
- This is what a small model is for. It has to beat 97.1 %, on text it has never seen, with English words in between left alone.

Apple's own Romanian spelling checker is not enough: of ten typical slips it fixed about half (`intalnim`, `asteapta`, `frumso`, `stiu`)
and missed `buna`, `maine`, `vrau`, `multumsc`.

## Word forms

Romanian nouns, adjectives and verbs have many forms, so a list that is fine for English is too short. Android's list has 1.12 million
forms and covers 97 % of the words in the films. Its own frequencies are too coarse to rank with: its top 50,000 words cover 84 %, its
top 300,000 93 %. Take **which words exist** from there and **how common they are** from real text.

## Data

Check each license yourself before using it, and write it in `THIRD_PARTY.md`.

| Source | For | License | Notes |
|---|---|---|---|
| [Android's Romanian word list](https://android.googlesource.com/platform/packages/inputmethods/LatinIME/+/refs/heads/main/dictionaries/) (`ro_wordlist.combined.gz`) | which words exist | Apache 2.0 | 1,125,204 entries, already comma below but for 34 |
| [FineWeb-2](https://huggingface.co/datasets/HuggingFaceFW/fineweb-2) `ron_Latn` | counts, word pairs, training | ODC-By | 20 files of 4.8 GB. Begin with the 75 MB test file. Many pages lack accents: skip those |
| [Common Voice sentences](https://github.com/common-voice/common-voice/tree/main/server/data/ro) | test sentences | CC0 | 13,690, partly with cedillas |
| [Leipzig news](https://wortschatz.uni-leipzig.de/en/download/Romanian) | checking counts against edited text | CC BY | not yet checked for Romanian |
| [Tatoeba](https://tatoeba.org/en/downloads) | short everyday sentences | CC BY 2.0 | |
| [FrequencyWords](https://github.com/hermitdave/FrequencyWords) `content/2018/ro` | spoken word counts | content CC BY-SA 4.0 | share-alike: do not mix into our own files, compare only |
| LibreOffice's Romanian dictionary | second opinion on which words exist | GPL, LGPL, MPL | do not bundle without reading its license |

Film subtitles are good for measuring everyday language, but their text belongs to others: never put it, or a model trained on it, in
this repository or the app.

There is no Romanian set of real taps. Take the taps of the English sets, by key and offset, and put them on Romanian sentences. Say so
when reporting. The user's own typing is the real test, and it stays on the phone.
