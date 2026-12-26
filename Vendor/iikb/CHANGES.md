# iikb's KeyboardCore

From [AVGVSTVS96/iikb](https://github.com/AVGVSTVS96/iikb), commit `36c225dad2ec0d828a8eb7086951cc94e51fa5ed`, `Packages/KeyboardModules/Sources/KeyboardCore` and
`Tests/KeyboardCoreTests`. MIT, see [LICENSE](LICENSE).

Changed here:

- `Package.swift` is ours. `KeyboardEnglish` has only the English words and the emoji lists (their licenses:
  `Sources/KeyboardEnglish/Resources/LEXICON-LICENSE`), without the next-word network and the swipe model.
- Tests left out, because they need those two models or the rest of iikb's repository: `ArchitectureTests`, `BarBenchTests`, `FormatTests`,
  `GateTests`, `PredictionContextTests`, `RealThumbTests`, `SessionLogTests`, `SessionReplay`, `SwipeTests`, `SwipeTypingTests`,
  `WordEditingTests`, the apostrophe ones of `AutocorrectTests` and one of `MemoryCodingTests`. `Helpers.swift` keeps what the others use
  from them. All of iikb's tests passed on the untouched copy. The `AGENTS.md` files are left out too.
- `TypingEngine+Words.swift`, `PendingWord.samples`: a tap teaches a letter only when it landed near that letter's key, and two swapped letters
  teach their own keys. Test: `OurTests.swift`.

For two languages at once (all of it only where a corrector has `WordPairs`; without them it works as iikb's did, and its tests hold that):

- `Correction/WordPairs.swift` (new) and the `NextWords` protocol in `LanguageModel.swift`: what follows what, in both languages, takes the place of
  iikb's network. How much each language counts comes from the words before and from what is usually typed.
- `Correction/AccentForms.swift` (new): words on the same keys ("fata", "fată", "față") are weighed against each other. How often accents
  are left out is learned. A letter with an accent of its own, held for, is never read as another.
- `Corrector.changed`: when a correction may replace what was typed. A word that exists needs taps that fit another about as well. An unknown
  word must be within reach of the taps (`reaches`), and a short one in capitals stays.
- `Corrector.joined`: two pieces become one word, or stay two, by what fits the sentence better. `missedSpaces` also finds words whose accents
  were left out ("nustiu").
- `Lexicon.swift`: words in capitals, words that are known and never offered, and spelling a word from its place in the list.
- `Words.swift`, `TypingEngine.swift`: a hyphen ends a word, as in "într-o" and "s-a".
- `Correction/Hyphens.swift` (new): Romanian words whose hyphen was left out get it back ("nam" is "n-am", "intrun" is "într-un"), from the pairs
  seen with one. Where the word may stand as it is ("sa", "sau"), `SecondLook` decides with the next word. The whole is not learned as a word.
- `Correction/Digits.swift` (new): one digit inside a word is read as the letter under it and then corrected ("cont8nue" is "continue").
  `Words.isCorrectable` lets such a word through; iikb leaves alone every word with a digit that doesn't begin with a number.
- `Correction/SentenceModel.swift` (new): a small transformer that reads the sentence so far, run with Accelerate on its weights read in place
  from the file. When the next word is typed, `reconsider` lets it choose again among the readings of the word before (`sentenceReadings`,
  `sentenceChoice`); when it isn't sure, the pairs look as before. One delete takes it back, as any correction.
  It leaves words alone that got an apostrophe or a hyphen. `Rereading` asks it ahead on another thread, with a space typed into a copy of the
  engine, in a private field too, as the space asks the same there; it keeps its last four answers, until the field is emptied or left. What
  was packed before that is not read any more after it, or its answer is dropped.
  A word whose hyphen may be missing ("sau") is among the readings with it ("s-au"), so the sentence decides (`sentenceHyphens`).
- `Corrector.Tuning`: the slips' costs and the margins found by `Tools/bench`, in one place.
- `KeyFace`: the space key no longer says "iikb".
- `Corrector.isOwn`: words that are in the lists but that this person writes far more often than anybody ("idk", "npc") are looked for as their
  own, so a slip of one finds it. The list of them is kept until a word enters or leaves it: it was made anew after each, 38 ms with 18,000.
- `Emoji.swift`: a search does without accents, small words and endings (`nearest`).

For everybody:

- **Delete right after a correction brings back what was typed** (`undoesWithDelete`, `takeBack`), and the space stays. Not after a return.
- `TypingEngine.makeSure`, `TextState.missing`: nothing is replaced while the app shows another text than we think, and after 0.5 s that text
  counts. `checkReplacement`: when the app took the deleting and refused the correction, what was typed is put back. Both need a `clock`.
- `correctsOnlyWhenAsked`: with autocorrect off, a letter beside the space bar is not read as a space either.
- `Typing/Retyping.swift` (new): a word that is deleted and written again, right away or by going back into it, teaches what it should have been,
  and is not corrected into the same thing again. `TypingMemory.fixes` keeps it. So does picking another word from the bar for one that was
  finished before: for a word of ours the bar offers what was typed, and the likeliest other reading of its taps (`insteadOf`).
- Delete held down in the panel's search stops when the search is empty. Our repeats come as one press after another, and each had begun anew.
- `TypingMemory.habitualFix`: a word fixed by hand twice is written that way from then on, whatever the taps say, until it is taken back or left as
  it was as often.
- `TypingMemory`: words with digits are never kept (where there are `WordPairs`), and a full memory lets a tenth go at once (`makeRoom`) instead
  of going through all 20,000 words for every new one. One test in `MemoryCodingTests` follows this.
- `Corrector.mayOffer`: a few known words are never offered or written for another, unless they are used.
- `Typing/Changes.swift` (new): `undoChange` takes the last correction back after more was typed, by writing again what follows it (at most
  40 characters). `write` drops each correction whose text is replaced, so only one that still stands can be taken back.
- `TypingTally` also counts what the sentence model read, changed and had taken back, and its time.
- `Typing/Outcome.swift` (new): what the correction log keeps, only when it is on and never from a private field.
- `KeyMap`: the middle of a key always means that key, a rule that was in our `Board` before. A public `init` gives the borders at rest, without
  the next letter, for the app's picture of them.
- `TouchModel.Hits`: how many taps were on the right key as drawn, and with the borders as they were just before each was learned. `recent(on:)`
  gives the last taps to the app, and `forget(_:)` forgets those of one layout. Files saved before have no hits and are read as they are.
- `Key.swift`: `.tool`, a key of our row of actions. The engine does nothing with it.
- `KeyMap.digitOdds`: with the row of numbers on, a digit is unlikely where words are written. It had counted as sure, and took the high taps
  meant for the top letters. `leastLetter`: how unlikely a letter can be beside a digit, so that a tap under the digit is the letter.
- `TouchModel`: the same letters under other rows learn alone (`folded+tools+numbers-letters`). One that is new begins with a hint from the most
  used other one (`keys(_:)`, `hint`), and one that was forgotten with nothing.
- `TypingEngine.paste`: what is pasted doesn't end the word before it, which would correct it, and is not corrected by the space after it.
- `KeyGrid.bounds` leaves out the lower rows above the letters: what a slip costs depended on whether they were shown.
- `TypingEngine.ownDecimalMark`: the region's, whichever of the two languages is being written.
- `TypingEngine.use(_:)`: when the same keys only move, as from one look to another, the taps of the word in progress move with them
  (`KeyGrid.moved`, `WordTaps.move`). They had stayed where the keys were before, and could turn a correct word into another.
- `Typing/Shortcuts.swift` (new): a few signs become a longer text, at once when they end with a sign, else with what ends the word. One tap on delete
  brings them back, and there they stay. `InputTraits.takesShortcuts` is off for passwords, codes and cards. Suggestions have a kind of their own for
  one that waits, `.shortcut`.
- `Typing/GivenText.swift` (new): `TextState` knows which parts of the text came whole, from a shortcut or the clipboard, for as long as they stand
  there. They are not learned, logged, corrected or offered anything for, and no word is learned as coming after them (`TextState.context`).
- `checkReplacement`: a shortcut's text can be longer than all a field takes, and then an empty field is no sent message.
- `KeyMap.sign`, `KeyMap.edges`: a tap on the lower edge of a sign, right after another sign, is the space, and one on the edge of delete or shift is the
  letter beside it when that is likelier. `TypingEngine.isDeleting`: neither right after delete.
- `TypingMemory.unwanted`, `refuse(_:)`, `offerAgain(_:)`: words somebody removed from the suggestions. `Corrector.mayOffer` leaves them out, also when the
  sentence model or a missing hyphen would put them in.
- `Corrector.namedLogOdds` is 5: a capital inside a sentence is a name.
- `NetworkTests.swift`: two casts, since `expected(after:)` now gives either kind of prediction.
