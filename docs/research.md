# What other open keyboards do

Read on 24 December 2026, from their source and notes. Nothing here is copied. "They say" means their own measurement, not checked by us.

## In short

| | License | Good for us | Missing for us |
|---|---|---|---|
| [iikb](https://github.com/AVGVSTVS96/iikb) `36c225d` | MIT | typing engine in plain Swift, learns taps, heat map, Duo layouts | Romanian, two languages at once, this lighting |
| [Hex](https://github.com/anomalyco/hex) `cf8a0e9` (`ios/`) | MIT | **has a Romanian layout**, two languages at once, small neural model | good Romanian correction; the keyboard is tied into a large dictation app |
| [Lyklaborð](https://github.com/jokull/LyklabordApp) `24a6b65` | MIT, data separate | a small language next to English, accents, how to test an engine | thumbs' heat map; its language data is Icelandic |

Also there, not studied: [azooKey](https://github.com/azooKey/azooKey) (MIT, Japanese), [giellakbd-ios](https://github.com/divvun/giellakbd-ios)
(Apache 2.0), [GlassType](https://github.com/alexlark920-web/GlassType) (MIT), [KeyFlow](https://github.com/Tide-Trends/KeyFlow) (MIT),
[jex](https://github.com/joelhooks/jex) (MIT, a fork of Hex), [SymSpell](https://github.com/wolfgarbe/SymSpell) (MIT).
KeyboardKit is closed since version 10. LightKey, Scribe-iOS and HeliBoard are GPL: read, never copy into this MIT project.

## iikb

- `Packages/KeyboardModules/Sources/KeyboardCore`: layouts, touch model, corrector, learning. No UIKit and no Foundation. We built it by
  itself on a Mac with Swift 6.4 in 8 seconds. `docs/build-a-keyboard.md` there shows how to put your own keys on it, with an example in
  one file.
- **Touch model** (`Correction/TouchModel.swift`): per key a 2D normal distribution in key units with a prior (one tap for the center, ten
  for the spread), and three memories: all taps, about the last 30, about the last 3, weighed by how well each predicted so far. A new grip
  is picked up in two or three taps. Separate for each layout, also the Duo folded and open.
- **Heat map:** keeps each key's last 48 offsets for display, without any order across keys.
- **Correction:** a beam search over taps and a memory-mapped word list, with a small next-word network for English (8 MB).
- They say: 97.7 % of words right with simulated crooked thumbs, against 85.2 % for nearest key plus Apple's spell checker. With real
  people's taps 95.4 % and 93.7 % on two public sets. Memory 27 to 28 MB in the simulator.
- **Adding a language** (`scripts/language.py`): which words exist from Android's lists, how common they are from FineWeb-2, checked against
  Leipzig news, test sentences from Common Voice. Romanian is in at least the first two and the last. A spelling without accents is left
  out of the list when the one with accents is ten times as common, so typing it gives the accented word.
- Found the hard way: touches on transparent pixels never arrive; the proxy crashes after `viewWillDisappear`; haptics need Full Access;
  the finger landing second must finish the first key.
- `KeyboardCore` and `KeyboardUI` use no private API. `FullKeyboard` does, so leave that one out.

## Hex

- `ios/docs/keyboard.md` is a long, honest log of what they tried. Read the parts on spatial autocorrect, adaptive touch and languages.
- **Romanian:** QWERTY, ă and â held on A, î on I, ș and ț with the comma below. Its corrections come from Apple's dictionary only. The
  better decoder has models for eight languages (de, en, es, fr, it, nb, pl, pt), not for Romanian.
- **Two languages at once:** a word either language knows is never changed; a slip only one can fix gets that fix; when both can, the
  language of the words before wins. They say: the English keyboard alone changed 34 of 77 common French words, with both languages none.
- **Accents after the fact:** a word left without accents gets them once the next word shows which language it is.
- **Adaptive touch:** limits on how far a key's center may move (about a third across, 0.4 down), neighbors keep their distance, used only
  after 150 known taps and only while it predicts better than the plain centers.
- **Neural model:** 38 million parameters, 70 MB, runs after each word in the background, mixed with word counts. They say it lowers wrong
  words from 83 to 73 of 2,131 in English. That is a small gain for its size, so words and pairs come first.
- They say a keyboard's memory limit is 131 to 177 MB on phones they used.

## Lyklaborð

- The clearest description of such an engine: `Packages/TypeEngine/README.md`. Finding, ranking and acting are kept apart.
- **One layout for Icelandic and English.** Each language scores a word on its own calibrated scale. A slow running guess of the language
  weighs the two, so one foreign word does not flip it.
- **A ledger of our own edits**, so the app's changes to the text are told apart from ours. azooKey does the same. Their note on
  unexplained double spaces is worth reading before writing any code that inserts one.
- What was typed is always offered in quotes. A valid word in either language is never replaced.
- `research/typing-datasets.md` lists the public sets of real taps, with licenses.
- Their list of what people dislike in SwiftKey is a good list of what not to do: disappearing, overcorrecting, forgetting learned words,
  lag, switching language by itself.

## Looked for and not found

An open source keyboard called "Function". The closest matches were unrelated.
