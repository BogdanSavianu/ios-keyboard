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
- Without `CFBundleVersion` and `CFBundleShortVersionString` in the extension's own Info.plist, installing fails with "Invalid placeholder
  attributes" [ours, simulator].
- Entering a new attribute on a keyboard that is already added may need removing and adding it again in Settings [iikb].

## Where ours is not shown

- Password fields, and `phonePad` and `namePhonePad` fields, always show the system keyboard [Apple].
- An app can refuse all custom keyboards (`shouldAllowExtensionPointIdentifier`) [Apple].
- **When our process ends while it starts, iOS shows its own keyboard, also when the user never added it** [ours, simulator]. The user sees "the
  wrong keyboard opened". Treat every crash as severe. The app's health screen counts openings that did not finish.
- Count crashes by "Terminating app" in the simulator's log; the report files come up to a minute late. A crash in `ExtensionFoundation`
  (`___nsx_pingHost`) right after the extension was killed by force is iOS's own; see [docs/decisions.md](../../../docs/decisions.md) [ours].

## Touches

- **iOS does not deliver touches that land on fully transparent pixels** [iikb]. About a fifth of ours is gaps. Give the view
  under the keys a fill of at least 1 in 255 (`UIColor(white: 0, alpha: 0.004)`; 0.001 rounds to nothing), and test a tap in every gap [ours].
- Use one touch surface that finds the key itself, not a button per key. The nearest key gets the tap; no tap is lost.
- A second finger landing finishes the key still held (rollover), before the new key is chosen. Otherwise fast typing comes out
  in the wrong order [iikb].
- Letters are typed when the finger lifts; shift, delete and the layer keys act when it lands [iikb, as Apple's do].
- Handle `touchesCancelled`: it must not leave a key lit. A touch still on its key was a tap cut short, by the phone folding or an app coming
  up, and is typed, also when the thumb rolled a little. One that went far, or up from the bottom row, was a system gesture and types nothing
  [ours].
- **Every key that waits for its finger to lift is a letter in this sense**: return pressed before "o" comes before "o". And letters that landed
  while shift was down are capitals, whichever finger lifts first [ours: both were wrong].
- A slow press is not a hold. What a hold types first is the plain letter, except on a, i, s and t; and space that did not move the cursor is a
  space [ours].
- **What a key does can end every finger before the call returns**: emoji close the keys, a layer key changes them. End a finger first, then
  act, and look it up by its id afterwards, never by its place in the list. A key pressed at random in the middle of anything is the test
  (`anyKeyAtAnyMoment`) [ours: the emoji key crashed the keyboard].
- **A touch that no subview takes comes to us**, also between the buttons of a panel that covers the keys. Beside the emoji's delete it pressed
  the hidden return [ours].
- System gesture recognizers delay touches near the bottom and side edges [check on the Duo in each posture].

## The text field

- All we get is `textDocumentProxy`: insert, delete backward, move the cursor, and some text before and after it. Apple gives no
  maximum length for that text, and `textDidChange` receives nil [Apple].
- The host may report late, cut the text at a sentence, or repeat our own edit. Keep our own copy of the text around the cursor
  and a **ledger of the edits we made** (text before and after each). A report that matches the ledger is ours; anything else is
  the user or the app, and then the word in progress is dropped, never guessed [Lyklabord, azooKey].
- Double spaces and eaten letters come from exactly this. Write those tests first.
- **Nothing may keep the controller alive.** iOS makes a new controller each time the keyboard comes back, in the same process. One kept by its
  own view (a stored `target`) made iOS talk to freed objects, and the next opening crashed in `viewWillAppear` [ours, simulator].
- **iOS keeps the input view of every controller it has shown**, on 27.3 through its own cached traits, with all that is in it: 3 MB each time
  the keyboard came up, 27 to 60 MB after twelve. So the controller takes everything out of its input view in `deinit` [ours, simulator].
- **Volume**: `AVAudioSession.outputVolume` can only be read, and there is no call to set it [Apple]. What apps do is move the `UISlider` inside an
  `MPVolumeView`, which Apple does not support. Whether it works from a keyboard, and without Full Access: [check on the phone]. The simulator's has no
  slider. MediaPlayer is opened only once the knob is there, so others don't pay for it (`SystemVolume`) [ours].
- What a process shows for the first time is slow: ten SF Symbols took 125 ms, the first page of emoji 66 ms. Ask for them once off the main
  thread when typing pauses [ours, simulator].
- Read the proxy never after `viewWillDisappear`: it is torn down while the controller lives on, and reading it crashes [iikb].
- Respect the field: `keyboardType`, `returnKeyType`, `autocorrectionType`, `autocapitalizationType`, `textContentType`,
  `isSecureTextEntry`. No autocorrect in email, URL, number, one-time-code and no-autocorrect fields, and
  nothing learned, logged or counted there (`FieldTraits`).
- **An app can refuse letters or take them away** (a full field, a sent message). A correction made then deletes what was there before. The proxy
  shows our own edits at once, whether or not the app takes them, and `textDidChange` is not called for them. If the app made something else of
  them, the truth comes with a `textDidChange` 20 to 35 ms later [ours, measured, simulator 27.3].
  So nothing is replaced while the proxy shows another text than we think (`TypingEngine.makeSure`), and 0.3 s after a correction we look whether
  the app took it (`checkReplacement`). Delete after a return never brings a correction back: in a chat it would send [ours, tests].
- Delete removes a whole visible character (emoji, letters with marks), not one code point.
- iOS has no API for underlines in the host's text or for corrections beside the cursor [Apple 2017].
- `UILexicon` (`requestSupplementaryLexicon`) gives the user's text replacements and names from Contacts, without Full Access [Apple]. A name has
  the same letters on both sides, all others are replacements, and those can be made of signs ("@@") that no list of words finds [ours]. Its closure
  comes on another queue: where the main actor is the default, write `{ @Sendable lexicon in … }` and pass only strings on, or the keyboard
  crashes while it starts [ours].
- iOS may let the controller go while its view or the text's proxy is still asked for something. Never `unowned` [ours].

**Web pages teach nothing, since a private window can't be told from a normal one** [ours, iOS 27.3, Safari in the simulator: every trait the
same, in both, dark and light]. WebKit's "don't learn from this" is not public, and is only set for fields that once held a password. What tells a
page from an app, the same in Safari and in an app's `WKWebView`:

| | `autocorrectionType` | `keyboardAppearance` |
|---|---|---|
| Field on a page | always `.yes` or `.no` | always `.default` |
| UIKit, SwiftUI, Messages | mostly `.default` | always `.light` or `.dark` |

`FieldTraits` needs both, so an app that asks for autocorrection still teaches. Between two fields of a page iOS says `.default` to both for a moment, so
after a private field that counts as private still. Mail and other apps that write in a web view count as pages too. Look at both again on every new iOS: were pages to say light or dark, they would
teach, and no test of ours would see it.

## Globe key

- Show it when `needsInputModeSwitchKey` is true. It can change; read it on every layout pass [Apple].
- It must be a UIKit control that passes the real event to `handleInputModeList(from:with:)` for `.allTouchEvents`. A SwiftUI
  gesture that calls `advanceToNextInputMode()` loses the list on a long press [Apple].
- On the open, turned Duo, where Apple's keyboard may be split, iOS 27.2's switch to the next keyboard can end the app being typed in [iikb,
  Hex]. There we don't pass on the lift, so a tap opens the list, and never call `advanceToNextInputMode()`.
- `UITextInputMode.activeInputModes` can be read in the extension: `primaryLanguage == "emoji"` is Apple's emoji keyboard. No keyboard can be chosen by
  name, a tap goes to the next in the user's list: a button meant for one of them must not pass on the lift either, so that the list opens. From
  Apple's emoji, ABC goes to Apple's letters when some are on, else back to ours [ours, simulator].
- Stickers and Genmoji cannot be put in by a keyboard: `UITextDocumentProxy` is a `UIKeyInput`, and `insertAdaptiveImageGlyph` belongs to `UITextInput`
  [SDK 27.3].

## Size

- On iOS 27 the system draws a round gray panel around our view, 7 points wider on each side when folded (452 of 466). **Nothing we draw outside
  our view shows**, not even with `clipsToBounds` off on every view above it, so the panel keeps its color. Leave our background clear and lay
  the keys on it [ours, simulator].
- The height comes from the Auto Layout constraints of what is inside the input view. Do not set a frame. iikb found a plain
  height constraint on the input view ignored; Apple's documentation says to use one. [check]
- Nothing can be drawn above the keyboard's top edge [Apple 2017]. Without a suggestion bar the top row's pop-up opens beside the key, or the
  thumb hides it.
- Width is the system's. On the Duo it changes while the keyboard is on screen, when the phone folds. Never read `UIScreen`.

## Memory

- Apple gives no number and says it varies by model [Apple]. Projects report kills at 48 to 66 MB, and Hex 131 to 177 MB on newer
  phones. **Read `os_proc_available_memory()` on the phone at launch and write it down**, instead of trusting any of these.
- Our budget: 40 MB in normal use, whatever the phone allows. The iPhone Duo allows 176 MB [ours, phone].
- **One process holds a keyboard for each app somebody typed in, and none of them goes when its app does.** With pictures and a light each, a few apps
  took us from 45 to 119 MB, then the process ended while somebody typed, with no crash report [ours, phone; the second keyboard counted in the
  simulator with `heap`]. Only the keyboard that is seen keeps its pictures (`KeyboardView.rest`), and draws them again when its app is back. In
  one app nothing grows, however often it opens: look for this with two.
- A keyboard can change the phone's volume by moving the slider inside `MPVolumeView`. iOS shows its own sign too [ours, phone, with Full Access; without
  it not tried].
- What connects to a part of the phone (haptics engine, `MPVolumeView`, Metal's queue and pipelines) is made once for the process and handed on, never by
  the controller. The simulator has no haptics and doesn't count graphics. The health page has the memory at the first and the last opening, and how
  many keyboards there are: read it after each install.
- iOS can warn a hundred times a second. Write nothing to a file for each, and answer once a second at most: what is dropped and drawn again
  each time takes more memory than it gives.
- **iOS writes no report when it ends a keyboard for its memory.** So the keyboard writes a note at the first warning (`Health.Shortage`): how much, for
  what (`vm_region_recurse_64`, by kind), what was open. Ask for the health page first, not for the phone's logs.
- **Never end the process ourselves, not even hidden.** When it ended twice within seconds while nobody saw it, iOS showed Apple's keyboard from then
  on [ours, simulator, iOS 27.3]. An own process that is killed while hidden may be why Apple's keyboard sometimes comes up instead.
- A thread with a run loop of its own needs an `autoreleasepool` around each turn and each callback, or what Metal leaves there can stay.
- With less than 36 MB left the light doesn't start, and a warning with less than 28 takes it away: a pressed key brightens instead.
- **Emoji drawn as text stay in memory**, 112 KB each, with a font nobody can empty: scrolling through them took us to 102 MB. Draw them with a
  copy of the font and let it go after a few [Hex, ours, simulator].
- Word lists are memory-mapped files, never parsed into dictionaries. No large images. Core ML with `.cpuAndNeuralEngine`; a model's
  first load in a process costs more than the ones after it [Hex].
- Read the words after the keys are shown, off the main thread, once per process [ours].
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

- **Clipboard**: `UIPasteboard` gives a keyboard nothing without Full Access. With it, iOS asks the person before each reading, until "Paste from
  Other Apps" in the app's page in Settings is on Allow. The answer is noted under the app, not the extension. The number of changes, the types and
  `hasStrings` can be read without a question. Nothing says which of the two it is, so we tell by the time: what comes back in half a second was
  not asked. `string` stops the keyboard for as long as the question is up: load from `itemProviders` instead [ours, simulator 27.3; there the
  question can't be shown and counts as no].
- To see it in the simulator: `simctl pbcopy` leaves the clipboard empty, `agent-device clipboard write` works [ours].
- `RequestsOpenAccess` is true since haptics, and since the app shows what was learned.
- What the keyboard keeps is written to the shared container when it can be, to its own when not (`KeptFile`). The copy that was saved most often
  by the keyboard is the one that counts, never the one with the newest date: the app may have changed an old one.
- The app can't reach the keyboard's own container, nor what the keyboard has in its hands. To delete everything it counts up in the settings,
  and every copy from before counts as gone. To delete one word it notes that in the shared copy, and the keyboard does the same to its own.
- Both containers go into backups by default [Apple]. What was typed must not leave the phone, so `KeptFile` marks its files
  `isExcludedFromBackup`, after each write, since an atomic write makes a new file.
- **Everything important must work without it.** Check `hasFullAccess` each time the keyboard appears; it can change.
- The container of an App Group can be nil (wrong signing). Every read on the way to showing keys has a fallback.
- The extension has no networking code at all. That is a promise to the user that anybody can check in the source.

## Microphone

Apple's guide says keyboards have none [Apple 2017], and iOS refuses to record from one directly. Hex does it on iOS 26 and later: a hidden
`WKWebView` records with `getUserMedia` under the app's own microphone permission, and Apple's speech recognition turns it into text on the phone
(`ios/HEXKeyboard/KeyboardWebCapture.swift`, `KeyboardLocalDictation.swift`, `ios/docs/dictation.md`). It needs 32 MB free to begin, and Lockdown
Mode turns it off. On macOS 27 `DictationTranscriber` has `ro-RO`, `SpeechTranscriber` only English of our two [ours]. Not tried here. Out of scope
until the typing is good.
