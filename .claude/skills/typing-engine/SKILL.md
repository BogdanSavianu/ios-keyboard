---
name: typing-engine
description: How the keyboard decides what was meant - finding the key under a tap, learning where the thumbs land, autocorrect, suggestions, two languages at once, learning words, and how to measure all of it. Use when touching anything in KeyboardCore, when a correction is wrong or missing, when adding words, a language or a model, or before claiming that typing got better.
---

# Typing engine

Romanian has its own page: [romanian.md](romanian.md). What other open keyboards do, with links: `docs/research.md`.

## The idea

Every word is a guess from three kinds of evidence, added up as log probabilities:

1. **Taps:** how likely this tap is, if that key was meant (the touch model).
2. **Language:** how likely this word is here (word counts, the word before, later a small model).
3. **The person:** words they use, corrections they took back.

Keep three stages apart, in code and when looking for a bug [Lyklabord]:

- **Finding:** is the meant word among the candidates at all?
- **Ranking:** does it win?
- **Acting:** is the evidence strong enough to replace what was typed without being asked?

Most bad fixes come from changing one stage to repair another. Say which stage failed before changing anything.

## Finding the key

- The keys never move and never change size on screen. Only the invisible borders between them do.
- Per key, a 2D normal distribution of where its taps land, measured in key widths and heights, starting at the key's center and a
  spread everybody shares. Few taps: stay near the start. Many: trust them. iikb does this with a Normal-Inverse-Wishart prior and
  three memories (all taps, about the last 30, about the last 3), so a new grip is learned within a few taps.
- Separate models for each layout: folded, open, open and turned, split, one-handed. A thumb lands elsewhere in each.
- Limits, so learning can never make a key unusable [Hex]: a center moves at most about a third of a key, two neighbors never swap,
  and **a tap in the middle of a key always types that key**.
- What the next letter is likely to be may shift the borders a little, never past that middle.
- The map for the next tap is made in the background after each letter. A touch only looks it up.

## What teaches it

Only taps whose meaning is known [iikb, Hex]: letters of a word that was kept, a letter deleted and typed again as its neighbor, a
suggestion that was picked. Never: a swipe, a paste, a word taken back, a password, code, email or web field.

Keep counts, averages and spreads. For the heat map keep each key's last taps as offsets only, with no order across keys, so nobody
can rebuild what was typed. Everything stays on the phone and can be deleted in the app.

## Correcting

- **Correct too little rather than too much.** A wrong change costs more than a missed one.
- A word that exists in either language, typed with well-placed taps, is never replaced. A real word is replaced only when the taps
  themselves fit another word clearly better, and by a larger margin than a non-word.
- What was typed is always the first suggestion, in quotes. Tapping it keeps the word, forever if it happens twice.
- Delete right after a correction brings back what was typed. That word is then left alone.
- Also cover: a missed space ("bunaziua"), space hit instead of a letter beside it, doubled and swapped letters, missing apostrophes.
- Search: a beam over a memory-mapped word list, following the taps. Distances in keys, not in letters: "a" for "s" is cheap, "a" for
  "p" is not. SymSpell's delete trick is good for misspellings that are not slips.
- No work twice: rank a word once per letter, cache it until the word, the memory or the layout changes.

## Suggestions

Three places: what was typed, the best reading, the next best. After a space: likely next words, from the person's own word pairs
first. Never offer a word they deleted from their dictionary, nor an offensive one they have not typed themselves.

## Two languages at once

- One keyboard, both word lists, no switching. Each language scores a word on its own scale, calibrated, and a running guess of which
  language is being written weighs the two [Lyklabord].
- That guess moves slowly: one English word in a Romanian sentence does not flip it, three in a row do. A new sentence relaxes it.
- A word only one language knows is never "corrected" into the other.
- Test mixed sentences from the start. They are how bilingual people write.

## A small model, last

Only after counts and word pairs work and are measured. It must earn its place on the same tests: fewer wrong words at the same number
of broken ones. It runs in the background after each word, never while a letter waits, and typing is complete without it. Hex
mixes its model with the word counts, and lets it change a real word only past a clear margin. Expect tens of megabytes of memory.

## Measuring

Nothing got better until this says so. Two halves, never mixed: one to tune with, one to report with. The second is opened at the end.

- **A simulated typist.** Sentences typed with taps drawn from a distribution: neutral thumbs, thumbs that land low or to one side, and
  a grip that changes halfway. Fast, repeatable, and optimistic: always say it is simulated.
- **Real taps**, replayed onto our keys by key and offset within the key: Google's tap typing set (16 people, 43,735 taps) and Vertanen
  and Kristensson's noisy phone typing, both CC BY 4.0. Aalto's typing set has real errors and what autocorrect did with them.
- **Report for each language, and for mixed text:** words right without corrections; words right with them; **correct words broken**
  (count them, print them all); missing accents restored; time per letter at the 50th and 95th percentile; memory.
- Always beside the baseline: nearest key plus Apple's `UITextChecker`.
- Print the 30 worst mistakes of every run and read them. Fix a kind of mistake, never a single word from the list.
- Goals are in `PROMPT.md`. When a test sentence was read while fixing something, it moves to the tuning half.
