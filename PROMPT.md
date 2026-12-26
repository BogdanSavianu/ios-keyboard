# First prompt

Paste everything below the line to an agent opened in this folder.

---

Build an iOS keyboard for my iPhone Duo: Romanian and English on one keyboard, keys that light up like a gaming keyboard, autocorrect I
can trust, and touch areas that learn where my thumbs really land.

I now use a keyboard with this lighting that has no Romanian. That is why I want my own.

## Read first

`AGENTS.md`, then `docs/research.md`, then the skills `keyboard-extension`, `typing-engine` (with `romanian.md`), `key-lighting` and
`keyboard-testing`. If `CLAUDE.local.md` exists, read it too: it has the notes for this Mac and my phone. If the folder `reference/` has a
video and a picture, look at them frame by frame before building the lighting. They are private: never commit or describe them outside.

## What I want

1. **Light.** A key lights the moment I touch it. A ring of changing color runs outward over its neighbors and fades within about half a
   second. Fast typing gives overlapping rings. Dark, slightly raised keys with rounded corners. Choices for color and strength, and off.
   Your own design: do not use the other app's name, logo or images.
2. **Romanian and English together**, without switching. ă â î ș ț by holding a, i, s, t. I usually type without accents: put them in for me
   where it is clear, and leave English words alone.
3. **Autocorrect and suggestions** as good as Apple's in English, and better than Apple's in Romanian. Three suggestions, what I typed first,
   in quotes. One tap on delete brings back what I typed. Rather too few corrections than wrong ones. Asked for later: a word from a few
   words ago is corrected too, once the sentence makes clear what it was, and a button above the keys undoes the last correction.
4. **It learns my words:** names, slang, word pairs, and what I took back. I can see and delete them in the app.
5. **It learns my taps.** The keys stay where they are; their invisible borders move to where I really tap, separately for the phone folded,
   open and turned. The app shows a heat map of my taps and the keys I miss most.
6. **It feels like a normal keyboard:** numbers and symbols, emoji, shift and caps lock, delete that repeats, double space for a period, the
   space bar as a cursor, the right return key for each field, light and dark. On the open Duo it has a layout for two thumbs.
7. **Private.** No networking code in the keyboard. What I type never leaves the phone and is never logged, apart from number 8. It works
   without Full Access; haptics may need it, and the app says so in one sentence.
8. **A correction log**, to make it better from what really happened (asked for later). Off until I switch it on. For each word that was
   corrected, taken back, picked from the bar or fixed by hand: the taps, what was typed, what came out, what it became, and the word
   before. Beside that only counts. Never whole sentences, nothing from private fields. I can read and delete it in the app, and only I
   send it anywhere.

9. **Asked for later: more above the keys.** A row of actions of my choice (calculator, clipboard history, closing the keyboard, and others), a row
   of numbers if I want one, or the numbers small in the corner of the top letters. Clipboard history is off until I switch it on, stays on the
   phone, and I can delete it. **Hotkeys:** when I hold a key that has one, the first choice in its little pop-up is what the hotkey does.
10. **Asked for later: looks rebuilt from real keyboards** I like: the case behind the keys, the shape of the keys, and the colors change together,
    down to single keys, and I keep my own. **Artisan keys** (a reef in resin, moss, mountains, creatures) can go on any key of any look.

The name is Firefly Keyboard.

Not now: swiping over letters, dictation, GIFs, other languages, iPad, the App Store.

## Decide this first

Do not write an engine from nothing before checking the ones that exist. My starting point, unless you find a reason against it:

- **Engine: iikb's `KeyboardCore`** (MIT, plain Swift, learns taps, knows the Duo's layouts). Copy it at a fixed commit into `Vendor/`, with its
  license, and list our changes to it.
- **Romanian layout and both languages at once: Hex's approach** (MIT). **How the engine is organized and tested: Lyklaborð's** (MIT).
- **Keys, light and app: our own.**

Spend the first hour proving or refuting this: read the code you want to take, build it, run its tests, put its minimal example into an
extension, and measure memory and time per letter. Then write `docs/decisions.md`, one page: what we take, what we write, what you found.
If the evidence says something else is better, do that and tell me why. No need to wait for my answer if it confirms the plan.

## Steps

Each step ends with something I can install and try. Finish, measure and commit one before starting the next.

**1. A keyboard that types, and lights up.** App and extension (`dev.savianu.keyboard`, `dev.savianu.keyboard.extension`), XcodeGen project,
letters, numbers, symbols, holding for accents, globe key, all of number 6 but emoji search, folded and open, the lighting. The app: how to
switch the keyboard on, a field to try it, the light settings.
*Done when* no tap is lost in a test of 10,000 touches, including gaps, overlapping fingers and folding while typing; the key lights in the
next frame; typing stays smooth at eight letters a second.

**2. Words.** Romanian and English lists, built by scripts in `Tools/` from open data with the right license. Correction, suggestions, accents
from the word itself and the words around it, both languages at once, undo. The correction log, and a script here that reads one. Then the look
back over the last few words, slips in short words ("c faci"), and the undo button.
*Done when* the goals below are met on the reporting half of the tests.

**3. Learning.** My words and pairs, my taps per layout, the heat map, seeing and deleting everything in the app.
*Done when* more words come out right with learning the taps than without, on real people's taps, a new grip is learned within a few words, and a
key tapped in its middle always types itself.

**4. A small network for accents and context.** Only if it beats step 2 on the same tests. Train it here, on text we may use. It chooses between
readings that already exist and never invents words. Under 10 MB, on the Neural Engine or the processor, in the background.
*Done when* it is measured, and kept or thrown away for that reason.

**5. Finish.** More light effects, themes, emoji search, haptics, accessibility, and what I found while using it. Asked for later: a mode in the
app where I color each key on its own, see the keyboard change as I do it, and save the result as a profile. Also a settings page designed anew:
simple, with the keyboard in view while I customize it.

## Goals

| | Goal |
|---|---|
| Taps answered, gaps included | all |
| Touch to lit key | next frame |
| Work on the main thread per letter, on the phone | under 4 ms, 95th percentile |
| Memory | 40 MB in normal use |
| English, simulated crooked thumbs | 97 % of words right (iikb says 97.7 %) |
| English, real people's taps | 95 % (iikb says 95.4 %) |
| Romanian, the same simulated thumbs | within one point of English |
| Romanian typed without accents | 98.5 % of all words right (most common form: 96.1 %; with the word before: 97.1 %) |
| Correct words broken, in each language and in mixed text | at most 1 in 1,000 |

If a goal turns out to be wrong or impossible, show me the numbers and propose another. Never tune on the sentences you report with. Always give
the baseline beside it: nearest key plus Apple's spell checker.

## How to work

- Find the cause in a test or a measurement before fixing. Fix a kind of mistake, not one word: a list of exceptions is not autocorrect.
- Behavior goes into the package without UIKit, tested on the Mac in seconds. One simulator at a time. Check free disk space before downloads, and
  never load a whole data set when a part will do.
- Say what is measured, what is simulated and what is a guess. "Works" needs to say where: Mac, simulator or phone.
- Text in the app: short, plain, no jargon. A label should explain itself; a hint under it only when needed, one short sentence.
- Commit often, with a short title. This repository is public: no names, addresses, device details, or anything I typed.
- Let the `keyboard-reviewer` agent look at each finished step.

## Ask me

- Before you install or use anything on my phone, and tell me what for.
- Before paying for anything, using private iOS functions, or adding data whose license is unclear.

Otherwise decide yourself and tell me what you chose. Start with the hour of checking, then step 1.
