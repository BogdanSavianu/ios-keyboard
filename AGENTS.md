# Firefly Keyboard

A custom keyboard for iPhone, first of all the iPhone Duo: Romanian and English together, lit keys, autocorrect, and touch areas that learn
where the thumbs land. The task is in [PROMPT.md](PROMPT.md), what others do in [docs/research.md](docs/research.md).

`CLAUDE.local.md`, when it exists, has the notes for this Mac and phone. It is not in git.

## Rules

- **Text is sacred.** No letter lost, doubled or out of order. No correct word replaced. One tap on delete undoes a correction.
- **Private.** No networking code in the extension. Never log or store what is typed, beyond the words and tap offsets it learns and the
  correction log and the clipboard history (both off until switched on), which can be seen and deleted in the app. Nothing at all from password,
  code, email and web fields.
- **It works without Full Access.** What needs it is extra, and says so.
- **Keys never move.** Only the invisible borders between them learn.
- **Nothing is better until it is measured**, on sentences not used for tuning, beside the baseline. Say if taps are simulated.
- Behavior in the package without UIKit. Keys and light in UIKit and Core Animation. The app in SwiftUI.
- Sizes come from the view, never from `UIScreen` or the device's name. The Duo folds while the keyboard is open.
- Romanian ș and ț have a comma below, never a cedilla.
- Identifiers begin with `dev.savianu.keyboard`.
- **This repository is public.** No personal details, device identifiers, signing files, private recordings, or real typing. Copied code or data
  gets a line in [THIRD_PARTY.md](THIRD_PARTY.md), and only from licenses that go with MIT.
- Text in the app: short, plain, US spelling. A label explains itself. A hint only when needed, one short sentence.
- Commit messages: a short title, at most a sentence or two more.

## Skills

| For | Skill |
|---|---|
| What iOS allows, and what breaks a keyboard | `keyboard-extension` |
| Keys, correction, learning, measuring, Romanian | `typing-engine` |
| The light | `key-lighting`, `apple-design` |
| Tests, simulator, Duo, phone | `keyboard-testing`, `swift-testing-pro` |
| Swift and UIKit | `write-swift`, `uikit-expert` |
| The app's screens | `swiftui-pro`, `swiftui-iphone-duo`, `swiftui-liquid-glass`, `ios-accessibility` |

`keyboard-extension`, `typing-engine`, `key-lighting` and `keyboard-testing` are ours: when one turns out wrong, or a bug teaches something,
correct it in the same commit. The others come from elsewhere; leave them as they are.

Agent: `keyboard-reviewer`, after each finished piece of work.
