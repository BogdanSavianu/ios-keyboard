# From others

## In this repository

Skills for coding agents, each with its license file in its folder.

| Skill | From | Version | License |
|---|---|---|---|
| `apple-design` (adapted to SwiftUI), `write-swift` | [emilkowalski/skills](https://github.com/emilkowalski/skills) | copied from the author's other projects | MIT, © Emil Kowalski |
| `swiftui-iphone-duo`, `swiftui-liquid-glass` | [FloWritesCode/fwc-swiftui-skills](https://github.com/FloWritesCode/fwc-swiftui-skills) | copied from the author's other projects | MIT, © FloWritesCode |
| `swiftui-pro` | [twostraws/SwiftUI-Agent-Skill](https://github.com/twostraws/SwiftUI-Agent-Skill) | copied from the author's other projects | MIT, © Paul Hudson |
| `swift-testing-pro` | [twostraws/Swift-Testing-Agent-Skill](https://github.com/twostraws/Swift-Testing-Agent-Skill) | `2d6bba1`, without its icons | MIT, © Paul Hudson |
| `uikit-expert` | [ivan-magda/uikit-expert-skill](https://github.com/ivan-magda/uikit-expert-skill) | `deec756` | MIT, © Ivan Magda |
| `ios-accessibility` | [dadederk/iOS-Accessibility-Agent-Skill](https://github.com/dadederk/iOS-Accessibility-Agent-Skill) | `dcc3a36` | MIT, © Daniel Devesa Derksen-Staats |

`keyboard-extension`, `typing-engine`, `key-lighting`, `keyboard-testing` and the `keyboard-reviewer` agent were written for this project.

## Code and data

Every piece that comes in gets a line here: what, from where, which commit or date, license, and what was changed.

| What | From | Version | License | Changed |
|---|---|---|---|---|
| The typing engine, `Vendor/iikb` | [AVGVSTVS96/iikb](https://github.com/AVGVSTVS96/iikb) | `36c225d` | MIT, © Bassim Shahidy | [CHANGES.md](Vendor/iikb/CHANGES.md) |
| English words and counts, `en.lexicon` in it | [SCOWL](http://wordlist.aspell.net/) 2020.12.07, [Google Books Ngrams](https://storage.googleapis.com/books/ngrams/books/datasetsv3.html) 20200217 | as in iikb | SCOWL's own, © Kevin Atkinson; CC BY 3.0 | by iikb: see [LEXICON-LICENSE](Vendor/iikb/Sources/KeyboardEnglish/Resources/LEXICON-LICENSE) |
| Emoji lists in it | Unicode 16 and CLDR 46, [emojilib](https://github.com/muan/emojilib) 4.0.3, [gemoji](https://github.com/github/gemoji) `fadaeaf` | as in iikb | Unicode License v3; MIT, © Mu-An Chiou; MIT, © GitHub, Inc. | by iikb, same file |
| Which letters some keys hold, in `Accents.swift` | Hex, see [docs/research.md](docs/research.md) | `cf8a0e9` | MIT, © Christopher Langton | rewritten in our order, more signs |
| Drawing emoji with a copy of the font that is let go, in `EmojiPictures.swift` | Hex, as above | `cf8a0e9` | MIT, © Christopher Langton | the idea; written anew |
| How the cursor is moved over emoji, in `ProxyDocument.swift` | iikb, as above | `36c225d` | MIT | shortened |

Read but not copied: see [docs/research.md](docs/research.md).
