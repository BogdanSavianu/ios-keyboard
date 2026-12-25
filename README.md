# Firefly Keyboard

An open source iPhone keyboard for people who write Romanian and English in the same sentence.

- **Lit keys.** A press sends a ring of color over the keys around it. More effects, colors, dark and light, solid or see-through keys.
- **Romanian and English at once.** No switching, and accents put in for you.
- **Learns your thumbs.** The keys stay where they are, their invisible borders move to where you really tap.
- **Private.** The keyboard has no networking code. What you type stays on the phone.
- **Learns nothing on web pages.** iOS doesn't tell a keyboard that a window is private, so none of them teach it.

**Where it is:** it types, lights up, corrects and suggests in both languages, learns your words and taps, has emoji with a search, and layouts for the
iPhone Duo folded, open and turned.

## Build it

You need Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
Tools/test                    # the engine and the keyboard's behavior, on the Mac
Tools/run <simulator id>      # builds and installs on a simulator that is on
Tools/test-views <simulator id>
```

For a phone, set your signing, and an App Group of yours as `APP_GROUP` in `Config/Signing.local.xcconfig`. Then switch the keyboard on in
Settings › General › Keyboard › Keyboards.

The model that reads the sentence is not in this repository. Without it the keyboard still corrects and suggests. `Tools/model` trains one.

| | |
|---|---|
| `Packages/KeyboardModel` | Layouts, touches, light, themes, settings: plain Swift |
| `Packages/KeyboardViews` | What is seen and touched: UIKit and Core Animation |
| `Keyboard`, `App` | The extension, and the app with its settings |
| `Vendor/iikb` | The typing engine, by [iikb](https://github.com/AVGVSTVS96/iikb) |

## Read more

| | |
|---|---|
| [PROMPT.md](PROMPT.md) | The first task for an agent, with steps and goals |
| [AGENTS.md](AGENTS.md) | The project's rules |
| [docs/decisions.md](docs/decisions.md) | What was taken, what was written, and why |
| [docs/research.md](docs/research.md) | How other open keyboards correct, learn taps and handle two languages |
| [Romanian](.claude/skills/typing-engine/romanian.md) | Letters, accents, how hard they are, and where open word data comes from |
| [THIRD_PARTY.md](THIRD_PARTY.md) | What comes from others, with licenses |

Made first for the iPhone Duo, folded and open.

MIT license, see [LICENSE](LICENSE).
