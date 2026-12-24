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
