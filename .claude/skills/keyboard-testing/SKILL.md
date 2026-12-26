---
name: keyboard-testing
description: Testing the keyboard on the Mac, in the simulator and on the phone, and which of the three proves what. Use when writing or running tests, when a UI test can't find the keyboard or passes without running, when taking pictures of the keyboard on the iPhone Duo folded or open, or before saying that something works.
---

# Testing the keyboard

## What proves what

| | Proves | Does not prove |
|---|---|---|
| Package tests on the Mac (`swift test`) | choosing keys, correcting, learning, editing text, accents | anything visible |
| The keyboard's view in a test app | drawing, layout in each size, touches, lighting | that iOS shows it in other apps |
| The installed extension in the simulator | setup, switching, real text fields | memory limits, haptics, speed, heat |
| The phone | everything else | |

Always say which one was checked. "Works" without that means nothing.

## On the Mac

- `KeyboardCore` has no UIKit, so its tests take seconds. Behavior goes there first: a test with a fake text field that can report late,
  cut its text, or change it by itself.
- Replay typing as touches with times, including overlapping fingers and a finger that slides to the next key.
- A single timing from a simulator says little: the same test gave 31 and 330 ms. Run it several times and write down the range [ours].
- One random test that types, deletes, moves the cursor, takes suggestions and folds the phone, and checks after every step that our copy
  of the text and the field agree. Print the seed.
- The measurements in the `typing-engine` skill are separate from the tests: slower, and they print numbers.
- `swift test --filter Name` that matches nothing passes with 0 tests. Check that a number of tests ran.

## In the simulator

- One simulator at a time. Only what is installed: `xcrun simctl list runtimes`.
- Turn off "Connect Hardware Keyboard", otherwise no keyboard is shown.
- A new keyboard must be added in Settings › General › Keyboard, by hand once or by a UI test. Faster, in a
  simulator of our own: `simctl spawn <id> defaults write .GlobalPreferences AppleKeyboards -array dev.savianu.keyboard.extension
  "en_US@sw=QWERTY;hw=Automatic"`, restart it, and tap the globe once.
- Settings without tapping: write `settings.json` into the app's group folder and `simctl spawn <id> notifyutil -p
  dev.savianu.keyboard.settings`. The open keyboard changes at once.
- **Count crashes in the simulator's log** (`eventMessage CONTAINS "Terminating app"`), not by the report files: those appear up to a minute
  later, and a count taken before says 0.
- Leave the keyboard and come back, a dozen times, and read the memory in the log (`SPEED ready`): a controller or view that stays alive
  shows itself only then. `heap <pid>` counts them, `leaks --traceTree=<address> <memgraph>` says who holds one.
- After a test run iOS may be back on Apple's keyboard: tap the globe. The first start after an install takes seconds; an app opened again in
  the middle of it ends in iOS's own crash (`___nsx_pingHost`).
- **Look at `uptime` before believing a time.** With Spotlight busy the same test took ten times as long.
- `Tools/test` runs the packages on the Mac, `Tools/test-views <id>` the real view in a simulator, `Tools/run <id>` builds and installs,
  (with a second simulator's id the looks are tested there at the same time: about 65 seconds instead of 110, but don't note times from it),
  `Tools/look <id> <folder>` draws pictures of every look.
- The simulator has to be upright for them (`agent-device orientation portrait`): turned, there are no action keys, and tests that tap one end the
  whole process instead of failing.
- Never wait for the keyboard by asking for `app.keyboards` in a loop: a custom keyboard may never appear there. Wait for one of our own
  keys by its accessibility identifier.
- Name the test suite and check the count: `-only-testing` with a wrong name runs nothing and passes.
- Pass `-collect-test-diagnostics never`, or one failure costs minutes.
- Never measure speed in a Debug build or in the simulator.

### iPhone Duo

- 466 × 678 points folded, 951 × 669 open. The keyboard is resized while it is on screen when the phone folds.
- `agent-device` reads the screen through accessibility, inside our process and on its main thread. With it the emoji opened in 800 ms, without
  it in 180. Take times from `Tools/test-views` or from many quick presses (`press x y --count 60 --interval-ms 80`) [ours].
- `agent-device` does one thing at a time, so to see what shows during a press, film it and look at the frames. Turn the simulator after folding,
  not before: folding turns it by itself, and taps then miss [ours].
- A UI test can fold it: `XCUIDevice.shared.hinge?.angle = .pi` opens it, `0` closes it, and closing takes a moment.
- Two screens: `simctl io <id> screenshot --display=1` for the outer one, `--display=3` for the inner one.
- `agent-device` refuses taps with "the display size could not be read" when it cannot tell which screen is lit. `fold open`, then `fold closed` in
  the same session, and they work [ours].
- Its wallpapers take 5 GB (`data/Library/Application Support/PRBPosterExtensionDataStore`). Deleted with the simulator off, they are drawn again at the
  next start, and the Mac is slow for minutes: only when it is not needed for a while [ours].
- Never switch its screens' power with `simctl`: the simulator's home screen then crashes in a loop.
- Pictures to look at after each change of layout: folded, folded and turned, open, open and turned, half open, split, each in light and
  dark, letters and numbers, English and Romanian. Look at them; a test cannot see that something is ugly.
- Nothing important on the fold. An open keyboard is for two thumbs: check that the middle is no dead zone.

## On the phone

- Ask before installing or using it, and say what for. It is somebody's only phone.
- Check once per phase: taps in every gap, fast typing, memory (`os_proc_available_memory()`), light at full speed, heat after ten
  minutes, folding while typing, switching apps while a key is held, a password field, a call, Low Power Mode.
- Apps that behave differently from Apple's own fields: WhatsApp, Telegram, Safari's address bar, Google Docs, Notes.
- Never log what is typed. Logs hold counts, times and fixed names.
- A crash shows as "the keyboard disappeared". Read the crash report before guessing.
