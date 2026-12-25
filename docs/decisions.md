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

- `Packages/KeyboardModel`: layouts, touches and light as plain Swift, tested on the Mac. `Packages/KeyboardViews`: UIKit and Metal.
  `App` and `Keyboard` are thin.
- **One view takes every touch** and finds the key itself, so gaps belong to the nearest key.
- **The keys are still pictures, and the light is drawn over them with Metal**, for every dot of the screen and every frame, on a thread of its
  own. Any effect is one function: key and time in, color out. Typing only says which key was pressed.
- **The first light was one small picture under the keys**, a few dots per key, moved by the system. On the phone it looked blurry and moved in
  steps, next to a keyboard that draws every frame. So Metal, which we had left out for its memory: at most 12 MB here.
- **No background of our own.** iOS lays its gray panel around every keyboard and cuts off all that we draw outside our view (tested with a red
  layer). A dark box in it looked like a box in a box. Now the keys lie on iOS's gray itself, dark or light.
- **No empty strip above the keys** until there are suggestions to show in it.
- Sizes come from the width and height class the keyboard is given, never from the device's name.
- **Three materials**: solid keys, clear edges, and see-through. Each is a few numbers in `Look`, never another way of drawing. In every theme, color
  and material, letters keep a contrast of 4.5 to 1 and the signs on colored keys 3 to 1. A test holds both. See-through keys get a ground of
  their own when the keyboard is set darker or lighter than the phone.
- **Keys as far apart as Apple's**, measured beside it, with a wider margin beside them. Two sliders, for the margin and for the gaps, start at
  nearly none. The usual margin, tried on the phone, is the middle of its slider. They change how large a key looks. The rows never move, and a
  tap beside a key still counts for it.
- **The app's preview is the keyboard at its real size, made smaller.** Laid out as narrow as the app's page, keys and margins looked wrong.
- **Two themes**, black and white, and the colored keys of the NuPhy Halo65 V2 IO as a choice.

## Step 1, measured

| | Result | Where |
|---|---|---|
| 10,000 touches on letters, signs, space and return, with gaps, overlapping fingers, rolling up to 12 points and folding, four times | none lost, doubled or out of order. Two things are taken back on purpose when the phone folds or iOS takes the touch: return, since in a chat it would send, and a key of the bottom row that rolled more than 8 points up, since that is the swipe home | Mac, simulated |
| 3,000 words with capitals by a held shift, lifted in any order, with automatic capitals on and off | every capital right | Mac, simulated |
| 20,000 random presses on any key at any moment, six times | no crash, no key left down after the last finger | Mac, simulated |
| 30 taps in the gaps between keys, in the real extension, on the clear background | 30 letters | simulator |
| Changing to the numbers and back | under 1.5 ms, about 30 ms the first time | simulator |
| Emoji opening | 175 to 196 ms the first time in a process, then 29 to 62 ms | simulator |

With the light drawn by Metal (the first light in brackets):

| | Result | Where |
|---|---|---|
| Work per touch, 100 letters at eight a second, three widths | half under 0.4 ms, 95 % under 0.7 ms (0.9 and 2.6). With the Mac busy, 95 % under 0.7 to 3.2 ms | simulator |
| The same in the real extension, 120 letters | half under 0.26 ms, 95 % under 0.48 ms. The first touch after a pause 12 to 90 ms, in iOS | simulator |
| Main thread frames late, the same letters | 0 of 2,318, with the Mac busy up to 5 of 777 | simulator |
| The colors of one moment, all keys | under 0.01 ms | Mac |
| Drawing one picture, without the graphics chip's part | half under 0.5 ms, 95 % under 0.8 ms | simulator |
| Memory in the real extension | 26 MB at first, 37 MB after typing, the same after coming up five times (3 MB more each time before) | simulator |
| Contrast of a letter while it is lit, measured in the drawn picture | 4.5 to 1 or more | simulator |

This simulator shows only about 40 Metal pictures a second, also empty ones, so it says nothing about how even the light moves.

On the phone (25 December 2026, seen and heard, not measured): the light moves as smoothly as in the keyboard we compare with, a change in the
app reaches the keyboard, the keys click, and what lies behind the keyboard is evenly blurred. Not known yet: the memory with the light's three
pictures, which the simulator may not count (12 MB at most).

Seen once, not again in 15 pictures of the same steps: what lies behind the keyboard was sharp under our keys and blurred around them.

**Found by the review of this step**, each now held by a test: return came after letters typed later; the last capital was lost when shift
lifted first; a thumb that rolled 9 points lost its letter when the touch was cut short; a slow press typed an accent or no space; "--" was
changed in web addresses; changing to the numbers took 33 ms; and scrolling through the emoji took the keyboard to 102 MB.

**Known**: when the extension is killed by force and the app is opened again at once, iOS sometimes stops the new one in its own code
(`ExtensionFoundation`, `___nsx_pingHost`), and the next opening works. 13 of 32 times after a kill, never in 19 openings without one, and
again when the app was closed while the keyboard was still starting on a busy Mac. No code of
ours is on the stack. To watch on the phone, where iOS itself kills keyboards that use too much memory.
