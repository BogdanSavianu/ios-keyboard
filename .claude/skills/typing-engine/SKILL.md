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
- Separate models for each layout: folded, open, open and turned, split, one-handed, and for each choice of rows above the letters. A thumb lands
  elsewhere in each. A new choice of rows begins with a hint of what the others learned, worth ten taps.
- `ROWS=none|tools|numbers Tools/bench …` types under other rows. A few percent up or down in one suite of 1,000 words is chance.
- A key beside the letters needs odds of its own. The digits above the letters had none, counted as sure, and took one word in five.
  And a letter no known word goes on with needs a least one (`KeyMap.leastLetter`), or a digit wins where nobody aimed at it. `ROWS=numbers Tools/bench
  digits` counts both ways to be wrong, with codes and numbers beside them.
- A character outside the lexicon makes every word impossible, not unlikely. A digit in a word has to become a letter before anything looks for words
  (`Digits.swift`), and `Words.isCorrectable` decides which words are looked at at all. In fewer than five
  letters a digit is never one tap too many ("ap1a" is an apartment).
- Limits, so learning can never make a key unusable [Hex]: a center moves at most about a third of a key, two neighbors never swap,
  and **a tap in the middle of a key always types that key**.
- Delete and shift take the letters beside them away: an "m" on delete's edge deleted the space before it, which breaks two words. Their edges have
  odds of their own (`KeyMap.edgeOdds`). Held there, delete still has to delete, and after a delete the next tap is most likely another one.
- What the next letter is likely to be may shift the borders a little, never past that middle.
- The map for the next tap is made in the background after each letter. A touch only looks it up.

## What teaches it

Only taps whose meaning is known [iikb, Hex]: letters of a word that was kept, a letter deleted and typed again as its neighbor, a
suggestion that was picked. Never: a swipe, a paste, a word taken back, a password, code or email field, or any field on a web page.

Words are taught by keeping them, by picking them, by undoing a correction, and by **writing a word again**, right away or by going back into it:
all four are the same lesson (`Retyping.swift`, `TypingMemory.fixes`). What was refused once at a place is not put in there again.
But not every rewriting is a lesson: our correction was wrong only when what was typed is nearer to the new word than what we wrote. A word far
from both is a change of mind, and delete may only have been meant to delete. A refusal is made up for when the same correction stays later.
What is left of a word while it is being changed was never typed as a word: compare with the word as it was before (`original(of:)`). And taps
mean something only on the keys they were made on: forget them when the phone is opened, folded or turned, and move them along when the same keys
only move, as from one look to another. Taps left behind turned correct words into others.

**A word with a digit in it is never kept**, in any field: it may be a code, a card or a phone number.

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
- That guess is read word by word from the pairs, starts from what this person usually writes, and changes now and then (`WordPairs.Next`).
- A word only one language knows is never "corrected" into the other.
- Test mixed sentences from the start. They are how bilingual people write.

## Hyphens left out

"nam", "sa dus", "intrun": `Hyphens.swift` reads what was typed as two words with a hyphen, only pairs that are often seen so, and weighs them like
any other reading. "sa" and "sau" wait for the next word (`SecondLook`). Without this, "nam văzut nimic" became "am văzut nimic", the opposite.
One letter before the hyphen needs a vowel after it ("n-am", not "d-nă"), and one side is short unless it is "într". A capital inside a sentence is a
name ("tanti Nuti"). A word that may stay needs a clear margin (`hyphenLater`): with a small one, "trimis sau primit" became "trimis s-au primit".
Measure both kinds of sentences, those that need a hyphen and those with words that only could have one.

## The sentence model

Only on top of counts and word pairs that work and are measured. It must earn its place on the same tests: fewer wrong words at the same
number of broken ones. Typing is complete without it.

- `Tools/model` makes it (mmBERT-small, only the word pieces we need, whole numbers of 8 bits: 67 MB, read where it lies). `SentenceModel` runs it.
- When the next word is finished, it reads the whole sentence and weighs the engine's eight likeliest readings of the word before. It never
  makes up a word, and changes one only past a margin (`tuning["sentence"]`). When it isn't sure, the pairs look as before.
- It learns from what this keyboard gives it: `Tools/bench emit` types sentences with real people's taps and writes down the readings. After the
  engine's readings change, it has to learn again.
- In Python: `train.py`, then `export.py <name>`. Beside Swift: `reference.py <name>`, then `Tools/bench sentence-check build/model/check.json`.
- `SENTENCE=build/model/sentence.model Tools/bench …` types with it, and without the variable without it. Always show both.
- It reads ahead, on a queue of its own after each letter (`Rereading`: a space typed into a copy of the engine), so the space finds its
  answer. Only the latest is read. Keyboard health in the app counts how long a space waited, how often a word was changed, and how often that was taken back.
- It never touches a word the engine gave an apostrophe or a hyphen: "don't" became "dont" again, and "n-am" would become "am". It may put a
  hyphen in ("copiii sau dus" is "copiii s-au dus"), only since it was trained on sentences typed without them: an older step gained nothing by it.
- **A good score is no good typing.** The first run looked very good, and on the phone it changed next to nothing and made "don't" worse. Both
  times the simulated typing was to blame, not the training:
  - it typed every sentence into an empty field, and after another sentence the model looked at the wrong place in the text;
  - it typed every apostrophe, so the model learned that whoever types "dont" means it.

  So the bench types after another sentence, and the `bare` suites leave out apostrophes and hyphens, as people do. Before training on simulated
  typing, ask what else people do that it doesn't.

## Taking back

- Delete, right after a correction. The button in front of the words, also after more was typed (`Changes.swift`): it writes what follows
  again, at most 40 characters. Several corrections come back one by one, the last first.
- Going back into a word of ours by tapping it: the bar has what was typed and the next best reading, never the endings of what stands before
  the caret. Picking one is a refusal of ours and a fix, whatever kind of word ours was: it nearly always is a real one, and the rule "a real
  word replaced was a change of mind" had swallowed the clearest lesson there is.
- Every write that touches a correction's text forgets the correction. `UndoTests.allOfItComesBack` types slips at random, takes everything
  back, and wants the very letters that were tapped. Run it after any change to how the engine writes.

## Text that was not typed

What a shortcut or the clipboard wrote may be an address or a number. **Protecting the word in progress is not enough**: one word later, after a send, a
redo or a tap back into it, it looks like typed text, and was learned and logged [ours]. So `GivenText` keeps the places of all such text, counted from the
caret, and whatever is stored takes its context from `TextState.context`, never from `Words.context`. A test for "nothing is learned" has to go on typing, send, undo
and go back.

## Measuring

Nothing got better until this says so. Two halves, never mixed: one to tune with, one to report with. The second is opened at the end.

- **A simulated typist.** Sentences typed with taps drawn from a distribution: neutral thumbs, thumbs that land low or to one side, and
  a grip that changes halfway. Fast, repeatable, and optimistic: always say it is simulated.
- **Real taps**, replayed onto our keys by key and offset within the key: Google's tap typing set (16 people, 43,735 taps) and Vertanen
  and Kristensson's noisy phone typing, both CC BY 4.0. Aalto's typing set has real errors and what autocorrect did with them.
- **Report for each language, and for mixed text:** words right without corrections; words right with them; **correct words broken**
  (count them, print them all); missing accents restored; time per letter at the 50th and 95th percentile; memory.
- Always beside the baseline: nearest key plus Apple's spell checker (`NSSpellChecker` on the Mac, told the language).
- `Tools/bench [report] [sentences] [suite]`, `Tools/bench try "text"`, `Tools/bench next "text"`. `Tools/words` makes the lists and the sentences.
- `Tools/bench habits`: a simulated week, 500 words a day with 30 abbreviations said once a day. Somebody's own words show only against a
  week of others: with 27 words in memory, nothing the bench said about them was true.
- **The simulated typist has to close what it opens.** A stray tap opened the clipboard, and 97 sentences went into it: four points in one suite. Before
  trusting a gain, look for a run of sentences that are wrong from beginning to end.
- With real taps, a word counts as broken when it stood right on the screen before the space, not when its sentence had it: else slips hide it.
- **iikb's constants fit its network, ours fit the pairs.** Keep them apart (`Corrector`, "With pairs"), or iikb's tests stop meaning anything.
- After changing the lists, run the model's tests too: one that names an ambiguous word ("cat", "o să …") breaks without anything being wrong.
- Counts from web pages know shops better than messages. Pairs from sentences in which somebody says "I" or "you" are counted apart and weigh as
  much as all others.
- Print the 30 worst mistakes of every run and read them. Fix a kind of mistake, never a single word from the list.
- **A new kind of mistake goes into the counts and the tests, never into a list of exceptions.** Chat words ("vb", "thx") were changed into real
  ones, since web pages in full sentences hardly have them. So comments and forums are counted too (`Tools/words/count.py … casual`), and casual
  sentences are a suite of their own. A word that is seen far more often than slips of its neighbors explain is meant.
- `Tools/read-log file.json` reads a correction log that the user sent: which kinds of corrections were taken back, and what was typed anew. Turn
  them into a kind, then as above. The log itself never goes into the repository.
- Goals are in `PROMPT.md`. When a test sentence was read while fixing something, it moves to the tuning half.
