# Decisions

Checked on 24 and 25 December 2026, on a Mac with Xcode 27.3. The plan in [PROMPT.md](../PROMPT.md) holds, with two changes.

## What we take

- **Engine: iikb's `KeyboardCore`** (MIT, commit `36c225d`), whole, in `Vendor/iikb`: finding the key, learning taps, correcting, undo, and
  the ledger that keeps our copy of the text right. It has no UIKit and no networking. Our changes to it are listed in
  [Vendor/iikb/CHANGES.md](../Vendor/iikb/CHANGES.md). Parts we don't use (dictation, swipe, snippets) stay, so new versions can be compared.
- **Emoji list** from iikb (MIT, Unicode License).
- **Romanian from Hex** (MIT, `cf8a0e9`): which letters each key holds, and the idea of two languages scored side by side.
- **From Lyklaborð** (MIT, `24a6b65`): no code. Its order of finding, ranking and acting, and its way of measuring each apart.

## What we write

Keys, layouts, touches, light, emoji panel, app, both word lists, Romanian accents, and the way the two languages are weighed.

## What changed from the plan

1. **iikb's next-word network stays out.** Part of what it was trained on is Reddit text that, in iikb's own words, "states no license".
   We make our own word pairs from data with a clear license.
2. **Its learning has a bug, fixed in our copy.** After "wrold" was corrected to "world", it learned that "r" is tapped where "o" is. The next
   exact "test" became "year". Swapped letters now teach nothing wrong, and a test holds it.

## What was measured

| | Result | Where |
|---|---|---|
| iikb's own tests | 691 of 691 pass | Mac |
| Its example keyboard, in a real extension: work per letter | half under 0.3 ms, 95 % under 0.6 ms, slowest 20 ms (48 letters) | simulator |
| Memory while typing, its network included | 33 MB | simulator |
| Real words changed when typed exactly, with / without its network | 1 / 3 of 2,714 | Mac, simulated taps |

The simulator says nothing certain about speed or memory on a phone. Both are measured again there.

## How ours is built

- `Packages/KeyboardModel`: layouts, touches and light as plain Swift, tested on the Mac. `Packages/KeyboardViews`: UIKit and Core Animation.
  `App` and `Keyboard` are thin.
- **One view takes every touch** and finds the key itself, so gaps belong to the nearest key.
- **Light is one small moving picture under the keys**, a few dots per key, seen through the gaps, the rims and the letters. Any effect is one
  function: key and time in, color out. The system plays it, so typing never waits for it.
- Sizes come from the width and height class the keyboard is given, never from the device's name.
- **Three materials**: solid keys, clear edges, and see-through. Each is a set of opacities in `Look`, never another way of drawing. In every theme, color
  and material, letters keep a contrast of 4.5 to 1 and the signs on colored keys 3 to 1. A test holds both.
- **Two themes**, black and white, in the colors of the NuPhy Halo65 V2 IO as seen in its product pictures.
- **Not Metal.** The light is a few hundred dots that the system moves by itself. Metal would need a frame loop in an extension with little memory.
  Not tried, since the light already looks right.

## Step 1, measured

| | Result | Where |
|---|---|---|
| 10,000 touches on letters, signs, space and return, with gaps, overlapping fingers, rolling up to 12 points and folding, four times | none lost, doubled or out of order. Folding with return held takes return back, on purpose: in a chat it would send | Mac, simulated |
| 3,000 words with capitals by a held shift, lifted in any order, with automatic capitals on and off | every capital right | Mac, simulated |
| 20,000 random presses on any key at any moment, six times | no crash, no key left down after the last finger | Mac, simulated |
| 46 taps in the gaps between keys, in the real extension | 46 letters | simulator |
| Light handed to the system before the touch returns | every effect | simulator |
| 100 letters at eight a second, frames late, three widths, six runs each | 1 of about 14,000 | simulator |
| Work per touch on letters and space, with handing the picture over | half under 0.9 ms, 95 % under 2.6 ms; heat over rain 4 ms | simulator |
| Changing to the numbers and back | about 2 ms, up to 23 ms the first time | simulator |
| Drawing the light of a press | half under 0.27 ms, heat with 40 presses the slowest | Mac |
| Memory in the real extension | 33 MB, 41 MB after scrolling through the emoji, 45 MB at most | simulator |
| Emoji opening | 60 to 310 ms the first time in a process, then 10 to 38 ms | simulator |

Not measured yet: anything on a phone. To check there first: do the settings reach the keyboard without Full Access, and do the keys click.

**Found by the review of this step**, each now held by a test: return came after letters typed later; the last capital was lost when shift
lifted first; a thumb that rolled 9 points lost its letter when the touch was cut short; a slow press typed an accent or no space; "--" was
changed in web addresses; changing to the numbers took 33 ms; and scrolling through the emoji took the keyboard to 102 MB.

**Known**: when the extension is killed by force and the app is opened again at once, iOS sometimes stops the new one in its own code
(`ExtensionFoundation`, `___nsx_pingHost`), and the next opening works. 13 of 32 times after a kill, never in 19 openings without one. No code of
ours is on the stack. To watch on the phone, where iOS itself kills keyboards that use too much memory.
