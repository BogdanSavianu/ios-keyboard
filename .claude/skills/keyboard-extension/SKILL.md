---
name: keyboard-extension
description: What iOS allows a custom keyboard and what breaks one - the text proxy, the globe key, height, touches on transparent pixels, memory, Full Access, App Groups, haptics, where the system keyboard replaces ours. Use when touching the keyboard extension, its Info.plist, its touch handling, its storage, or when a keyboard disappears, loses taps, types twice or is not offered in an app.
---

# Custom keyboard extension: what iOS allows

Each fact carries its source, so you know how far to trust it:
**[Apple]** current documentation, **[Apple 2017]** the archived guide, **[iikb]**, **[Hex]**, **[Lyklabord]** measured by an
open keyboard (links in `docs/research.md`), **[check]** nobody has proved it on a phone yet. When you prove or disprove one on a
phone, change its mark and add the date.

## Shape

- An app plus an extension (`UIInputViewController`). The app does setup, settings, statistics and anything that needs the network.
- Keep all behavior in a package without UIKit (`KeyboardCore`): it can then be tested on the Mac in seconds.
- `APPLICATION_EXTENSION_API_ONLY = YES` on everything the extension links.
- Info.plist, `NSExtensionAttributes` [Apple]: `PrimaryLanguage` (one value; change `primaryLanguage` at runtime when the language
  changes), `IsASCIICapable` true, `PrefersRightToLeft` false, `RequestsOpenAccess`.
- Entering a new attribute on a keyboard that is already added may need removing and adding it again in Settings [iikb].

## Where ours is not shown

- Password fields, and `phonePad` and `namePhonePad` fields, always show the system keyboard [Apple].
- An app can refuse all custom keyboards (`shouldAllowExtensionPointIdentifier`) [Apple].
- iOS can fall back to its own keyboard when ours crashes or is killed. The user sees "it disappeared". Treat every crash as severe.

## Touches

- **iOS does not deliver touches that land on fully transparent pixels** [iikb]. A third of a keyboard is gaps. Give the view
  under the keys a fill, such as `UIColor(white: 0, alpha: 0.001)`, and test a tap in every gap.
- Use one touch surface that finds the key itself, not a button per key. The nearest key gets the tap; no tap is lost.
- A second finger landing finishes the key still held (rollover), before the new key is chosen. Otherwise fast typing comes out
  in the wrong order [iikb].
- Letters are typed when the finger lifts; shift, delete and the layer keys act when it lands [iikb, as Apple's do].
- Handle `touchesCancelled`: a cancelled touch types nothing and must not leave a key lit.
- System gesture recognizers delay touches near the bottom and side edges [check on the Duo in each posture].

## The text field

- All we get is `textDocumentProxy`: insert, delete backward, move the cursor, and some text before and after it. Apple gives no
  maximum length for that text, and `textDidChange` receives nil [Apple].
- The host may report late, cut the text at a sentence, or repeat our own edit. Keep our own copy of the text around the cursor
  and a **ledger of the edits we made** (text before and after each). A report that matches the ledger is ours; anything else is
  the user or the app, and then the word in progress is dropped, never guessed [Lyklabord, azooKey].
- Double spaces and eaten letters come from exactly this. Write those tests first.
- Read the proxy never after `viewWillDisappear`: it is torn down while the controller lives on, and reading it crashes [iikb].
- Respect the field: `keyboardType`, `returnKeyType`, `autocorrectionType`, `autocapitalizationType`, `textContentType`,
  `isSecureTextEntry`. No autocorrect and no learning in email, URL, one-time-code and no-autocorrect fields.
- Delete removes a whole visible character (emoji, letters with marks), not one code point.
- iOS has no API for underlines in the host's text or for corrections beside the cursor [Apple 2017].
- `UILexicon` (`requestSupplementaryLexicon`) gives the user's text replacements and names from Contacts, without Full Access [Apple].

## Globe key

- Show it when `needsInputModeSwitchKey` is true. It can change; read it on every layout pass [Apple].
- It must be a UIKit control that passes the real event to `handleInputModeList(from:with:)` for `.allTouchEvents`. A SwiftUI
  gesture that calls `advanceToNextInputMode()` loses the list on a long press [Apple].

## Size

- The height comes from the Auto Layout constraints of what is inside the input view. Do not set a frame. iikb found a plain
  height constraint on the input view ignored; Apple's documentation says to use one. [check]
- Nothing can be drawn above the keyboard's top edge [Apple 2017], so the top row's pop-up needs room inside: the suggestion bar.
- Width is the system's. On the Duo it changes while the keyboard is on screen, when the phone folds. Never read `UIScreen`.

## Memory

- Apple gives no number and says it varies by model [Apple]. Projects report kills at 48 to 66 MB, and Hex 131 to 177 MB on newer
  phones. **Read `os_proc_available_memory()` on the phone at launch and write it down**, instead of trusting any of these.
- Our budget: 40 MB in normal use, whatever the phone allows.
- Word lists are memory-mapped files, never parsed into dictionaries. No large images. Core ML with `.cpuAndNeuralEngine`; a model's
  first load in a process costs more than the ones after it [Hex].
- On `didReceiveMemoryWarning` drop caches and the model first. Typing must go on without them.
- The process outlives the keyboard: hiding it does not end it [Apple]. Stop display links and timers in `viewWillDisappear`.

## Full Access (`RequestsOpenAccess`)

| | Without | With |
|---|---|---|
| Typing, suggestions, learning in the extension's own container | yes | yes |
| Reading the App Group | yes [Apple] | yes |
| Writing to the App Group (statistics and heat map shown in the app) | no [Apple] | yes |
| Haptics | no [iikb] | yes |
| Network | no [Apple] | yes, and we still do not use it |
| Key clicks (`playInputClick`) | [check]: Apple's 2017 guide says no | yes |

- **Everything important must work without it.** Check `hasFullAccess` each time the keyboard appears; it can change.
- The container of an App Group can be nil (wrong signing). Every read on the way to showing keys has a fallback.
- The extension has no networking code at all. That is a promise to the user that anybody can check in the source.

## Microphone

Apple's guide says keyboards have none [Apple 2017]. Hex reports dictating inside its keyboard on iOS 26 and later. Out of scope
until the typing is good.
