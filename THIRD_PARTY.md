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
| Emoji and the words that find them, `emoji.txt` | iikb's list, as above; Romanian words from [CLDR 48](https://github.com/unicode-org/cldr/tree/release-48/common), emoji newer than the list from [Unicode 17](https://unicode.org/Public/17.0.0/emoji/emoji-test.txt) | as above, `release-48` | as above; Unicode License v3 | put together without accents by `Tools/words/emoji.py` |
| Which letters some keys hold, in `Accents.swift` | Hex, see [docs/research.md](docs/research.md) | `cf8a0e9` | MIT, © Christopher Langton | rewritten in our order, more signs |
| Drawing emoji with a copy of the font that is let go, in `EmojiPictures.swift` | Hex, as above | `cf8a0e9` | MIT, © Christopher Langton | the idea; written anew |
| How the cursor is moved over emoji, in `ProxyDocument.swift` | iikb, as above | `36c225d` | MIT | shortened |
| Romanian words, counts and pairs, in `words.lexicon` and `words.pairs` | [FineWeb-2](https://huggingface.co/datasets/HuggingFaceFW/fineweb-2) `ron_Latn`, first file | December 2026 | ODC-By 1.0, © Hugging Face; web pages from [Common Crawl](https://commoncrawl.org/terms-of-use) | counted by `Tools/words`; only words and how often, no text |
| English pairs and new words in them | [FineWeb](https://huggingface.co/datasets/HuggingFaceFW/fineweb) `100BT` sample, part of its first file | December 2026 | as above | as above |
| Which Romanian words are spelled right, in `words.lexicon` | [Android's Romanian word list](https://android.googlesource.com/platform/packages/inputmethods/LatinIME/+/refs/heads/main/dictionaries/) | December 2026 | Apache 2.0, © The Android Open Source Project | the words only, cedillas made commas; the counts are ours |
| English words in `words.lexicon` | `en.lexicon`, as above | as in iikb | as above | counted anew together with Romanian |
| How haptics are played, in `KeyHaptics.swift` | iikb, as above | `36c225d` | MIT | on its own queue; the kinds of clicks are ours |
| The sentence model, `sentence.model`, built by `Tools/model` | [mmBERT-small](https://huggingface.co/jhu-clsp/mmBERT-small) | December 2026 | MIT, © Johns Hopkins University CLSP | its vocabulary cut to 48,025 pieces, trained further to choose among a word's readings, weights rounded to 8 bits |
| What the sentence model was trained on | FineWeb-2 `ron_Latn` and FineWeb's `10BT` sample, one file each, typed by the engine with people's taps (below) | December 2026 | ODC-By 1.0, as above | only the model's weights come out of it, no text |
| How people's taps are read, in `Tools/words/taps.py` | iikb's `scripts/realtyping.py` | `36c225d` | MIT | rewritten, both sets in one file |

All of these notices are in the app, under Licenses ([Licenses.txt](App/Licenses.txt)): a new line here needs one there. The words' are also in [WORDS-LICENSE](Packages/KeyboardModel/Sources/KeyboardWords/Resources/WORDS-LICENSE).

Only for measuring, downloaded by `Tools/words` and never in this repository or the app: sentences from
[Common Voice](https://github.com/common-voice/common-voice) (CC0) and [Tatoeba](https://tatoeba.org) (CC BY 2.0), casual ones from
FineWeb-2's test file and the second file of FineWeb's sample (ODC-By 1.0, as above), and people's taps from
[Google's tap typing set](https://github.com/google-research-datasets/tap-typing-with-touch-sensing-images) (CC BY 4.0) and
[Vertanen and Kristensson's noisy typing](https://zenodo.org/records/24225302) (CC BY 4.0), and sentences people typed on phones from
[Aalto University's typing set](https://zenodo.org/records/12528163) (CC BY 4.0).

Read but not copied: see [docs/research.md](docs/research.md).
