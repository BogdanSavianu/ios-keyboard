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
- **Keys as far apart as Apple's**, measured beside it, with a wider margin beside them. Two sliders in each look, for the margin and for the gaps, start at
  nearly none. The usual margin, tried on the phone, is the middle of its slider. They change how large a key looks. The rows never move, and a
  tap beside a key still counts for it.
- **The app's preview is the keyboard at its real size, made smaller.** Laid out as narrow as the app's page, keys and margins looked wrong.
- **Two themes**, black and white, and the colored keys of the NuPhy Halo65 V2 IO as a choice. Both became [looks](#looks), and a key's color is now
  chosen key by key.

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

**Killed by iOS while somebody typed.** After typing in several apps the keyboard had grown from 45 to 119 MB (phone), had 32,985 low memory
warnings, and Apple's took its place. iOS keeps one keyboard for each app in the same process, and each kept its pictures and its light. Now
only the one that is seen does, the others draw themselves again when they come back (26 ms on the Mac, measured in the simulator). Going back and forth
between two apps stays at 34 MB there; the phone has to show it too.

**And again**, with 24,968 warnings: 16 to 149 MB over 22 openings on the phone, 59 of them for graphics, ended two seconds after it came up. The
simulator stays at 39 to 42 MB whatever is done there, so the cause isn't proven. Closed off since: nobody emptied the pool of the light's thread, two pieces
of memory were made anew for each of 120 pictures a second, each warning was answered in full, and a keyboard that iOS didn't say had gone kept its
pictures. The light also made something new to draw on after each pause of three seconds, and what iOS keeps of those is only seen on a phone: now it is thirty.
Near the limit the light goes first, as nothing else gives back as much at once. And the health page now says what the memory was used for, at each
opening and when it ran short. Pictures only the graphics chip sees are in no list of iOS's: they show as "Not listed".

## Step 2: words

- **One list of words for both languages, and one of pairs for each** (`Tools/words`). Counted in 735 million words of Romanian web pages
  and an English sample, with clear licenses. Which Romanian words are spelled right comes from Android's list, since slips like "dupa" are
  among the two thousand most common words. 33 MB in the app, read where they lie, so they cost nearly no memory.
- **Every correction is a sum of three things**: how well the taps fit a word, how likely it is after the words before it, and what this person
  does. A word that exists is only replaced when the taps fit another about as well. An unknown one may only be bent so far.
- **Accents are weighed the same way.** How often this person leaves them out is learned. "as" waits for "vrea" before it becomes "aș".
- **Casual text is counted apart.** With the pages alone, "vb" became "BVB" and "thx" became "the". The first idea was a list of such words. The
  better one: also count sentences written as messages are, and take in what is far more common than slips explain ("vb" 337 times more).
- **Learned from use**: words, what follows what, how much of each language, whether accents are typed, where the thumbs land, corrections that
  were taken back, and words written anew. Undoing with delete and rewriting later teach the same.
- **Nobody waits for the ranking.** It runs beside the keys after each letter, so the space bar finds it done.
- **Haptics need Full Access**, as iOS only plays them for keyboards that have it. So does seeing what was learned in the app. All else works without.
- **iOS opening its own keyboard was our process ending while it started.** Two causes found and removed: a closure of iOS's that ran on another
  thread, and a view asked for something after it was gone. The app's health screen counts openings that do not finish.

### Measured on sentences never tuned on

On the Mac, 25 December 2026, 4,000 sentences of each kind, about 30,000 words. Thumbs that land to one side are **simulated**; the last two
rows are real taps of other people, moved onto our keys. "Learning" is after typing for a while: the keyboard learns as it goes.

| Words right | Ours | Nearest key + Apple's spell checker | Goal |
|---|---|---|---|
| English, crooked thumbs | 97.5 % | 82.8 % | 97 % |
| Romanian, the same thumbs, accents held | 97.9 % | 82.8 % | within a point of English |
| Romanian, the same thumbs, no accents typed | 96.3 % | | |
| Mixed, the same thumbs | 96.5 % | | |
| Romanian typed exactly, without accents | 98.9 % | 82.6 % | 98.5 % |
| Google's 16 people | 96.2 % | 80.1 % | 95 % |
| Vertanen and Kristensson's | 96.0 % | 88.2 % | 95 % |

| Right words broken, in 1,000 | Ours | Apple | Goal |
|---|---|---|---|
| English | 0.7 | 6.2 | 1 |
| Romanian, accents held | **1.6** | 2.6 | 1 |
| Mixed | **1.4** | | 1 |
| Romanian, no accents typed: a word that is also one without them gets some | 4.7 | 2.9 | |

- **The goal of 1 is missed in Romanian as it is counted**, but the sentences have slips of their own. On the tuning half, 35 of the 58 broken
  words were slips that the keyboard put right ("Iti promit, ca", "trebuie sa muncească"). Without them it is 0.85 in 1,000 there. Proposal:
  keep the goal, and count on sentences somebody has corrected.
- **Without accents typed, 4.7 in 1,000 get one too many** ("turca" for "turcă" and the like). The word before does not decide these. It is what
  the small model of step 4 would have to win.
- In casual sentences (37,000 Romanian words, 40,000 English ones) 3.8 and 1.6 in 1,000 words become another word. Nobody marked what is right in
  them. In the tuning half, fewer than 10 of 50 such changes were wrong; the others put slips right.
- Suggestions save 45 % of the letters in English and 46 % in Romanian, if every one is taken as soon as it is right.
- 61 of 26,000 Romanian sentences were left out for missing accents, a handful of them wrongly.

| | Result | Where |
|---|---|---|
| Work per touch while typing, with words | half under 0.5 ms, 95 % under 1.9 ms, slowest 3.5 ms | simulator |
| Main thread frames late, the same letters | 0 of 775 | simulator |
| Memory in the real extension, words loaded, after typing | 29 MB | simulator |
| Saving 18,000 learned words / a full log, not on the main thread | about 150 / 60 ms | Mac |

On the phone: not measured yet.

**Measured again on 26 December 2026**, before and after the edges of delete, the space after a sign, and more care with names. The report half, sentences
typed with other people's real taps, moved onto our keys (**simulated** typing):

| | Words | Right before | Right after | Broken before | Broken after |
|---|---|---|---|---|---|
| English | 7,649 | 92.1 % | 92.7 % | 5.4 | 2.2 |
| Romanian | 6,852 | 89.6 % | 90.1 % | 13.5 | 10.6 |
| Mixed | 7,727 | 90.4 % | 90.8 % | 10.3 | 8.5 |
| English, with the sentence model | 4,557 | 94.1 % | 94.7 % | 6.1 | 3.1 |
| Romanian, with it | 4,138 | 90.8 % | 91.3 % | 15.8 | 12.0 |
| Mixed, with it | 4,627 | 91.3 % | 91.6 % | 13.1 | 10.1 |

- "Broken" is in 1,000 words, and counts what stood right on the screen and did not stay: a wrong correction, or a delete nobody meant. Nearly all of the gain
  is the latter. In Romanian it also counts words that got accents they should not have. English typed exactly stays at 0.8.
- **A capital inside a sentence needs 5 instead of 3** to become another word ("Layla" had become "Kayla"). 8 broke fewer still, but put fewer slips right.
- **The bench had a fault that made margins look better than they are.** One stray tap opened the clipboard, and the simulated typist wrote its next 97
  sentences into it, which moved Romanian by 4 points. The typist closes what it opens now.
- What is still broken in English: endings of known words ("shakings"), names, and a Romanian word that fits an English slip ("crate", "crește").

**A word can be removed from the suggestions**, on request: hold it, and the bar asks. It is neither offered nor put in again, but whoever types it
keeps it. The app lists these words under Learned, and deleting one there brings it back. So does typing it and tapping it in quotes, which also works
without Full Access. Not in private fields and on web pages, since nothing is kept from them.
The question takes no answer for half a second: the next tap may still be meant for a word.

**Found by the reviews of this step**, each now held by a test: codes from number pads were learned; a full field that refuses letters lost
the word before them; delete after sending a message could send it again; what the app deleted came back from the keyboard's own folder; a tap a
little above the top row picked a suggestion; changing one's mind taught that a right correction was wrong; every new word took 6 ms once 20,000
were learned.

### The sentence model, and why its first numbers were wrong

A small network (mmBERT-small, 67 MB, trained further for this) reads the sentence once the next word is finished and may choose again among the
engine's own readings of the word before. The first one was measured at 1 to 2 points more words right. On the phone it changed next to nothing,
and it turned "don't" into "dont".

Both faults were in our simulated typing, so no measurement could show them:

- Every sentence was typed into an **empty field**. After another sentence, the model looked at the wrong place in the text.
- Every **apostrophe was typed**. So the model learned that somebody who types "dont" means it. In sentences with contractions typed as people
  type them, it made English worse: 83.8 % of words right, 87.9 % without it.

Now the bench types after another sentence, and has suites with apostrophes and hyphens left out. The model leaves alone what got an apostrophe or
a hyphen, and was trained further on sentences typed without apostrophes and hyphens. Keyboard health counts what it changes on the phone and how often that is
taken back, which is the measurement that counts.

With the last step of the training, on the reporting half, simulated typing with real people's taps, after another sentence:

| Words right | Without the model | With it | Words |
|---|---|---|---|
| Romanian | 89.6 % | 91.3 % | 6,852 |
| Romanian, casual | 90.5 % | 92.2 % | 9,447 |
| English | 92.2 % | 93.9 % | 7,649 |
| Mixed | 90.5 % | 91.4 % | 7,727 |
| Romanian sentences with hyphens, typed without them | 82.0 % | 85.2 % | 1,006 |
| English sentences with contractions, typed without apostrophes | 87.2 % | 89.5 % | 1,959 |
| Mixed, the same | 83.6 % | 85.6 % | 1,593 |

| Right words broken, in 1,000 | Without | With it | Words |
|---|---|---|---|
| Romanian, accents held | 4.4 | 4.7 | 6,852 |
| English | 0.8 | **1.7** | 7,649 |

- **The model costs right words in English**, more than the goal of 1 in 1,000: 13 instead of 6 here, 36 instead of 31 of 24,396 on the tuning half.
  There, six were real words typed exactly and changed to others ("snare" to "share"). Asking for more certainty the better the taps fit
  prevented three of the six and cost 17 useful corrections in 10,500 words, so it stayed as it is. One delete takes each back.

- **It reads ahead**, beside the ranking after each letter, so that the space finds its answer: at eight letters a second a space waited 0.07 ms
  for it (simulator), where the work itself takes about 11 ms (Mac).
- **Hyphens left out come back**: "nam vazut" is "n-am văzut", "intrun" is "într-un", "oamenii sau adunat" is "oamenii s-au adunat". Before, "nam" became
  "am", which says the opposite. In sentences with such words, never tuned on, simulated typing with real people's taps: Romanian 74.5 % to 83.3 % of
  words right (1,185 words), mixed 81.7 % to 83.4 %. It costs 3 more changed words in 5,500 typed right (3.6 to 4.2 in 1,000), and none in
  English.
  Where the pairs of words can't tell, the sentence model does since it was trained on such sentences: "copiii sau dus" is "copiii s-au dus", "cafea
  sau dus" is "cafea sau duș". On the tuning half, exactly typed sentences without their hyphens went from 95.2 % to 96.3 % right (1,531 words). The
  step before, without that training done, gained nothing by it.
- **The model comes only with the installs**, decided by the user: it is neither in this repository nor a download. `Tools/model` builds one, and
  without it the keyboard corrects as before.
- **A button takes back a correction** also after more was typed, one at a time, the last first.

### Learning from what is changed by hand

- **A word fixed by hand twice is fixed from then on.** Going back over two later words and writing it again was noted, but often without effect:
  the surer the keyboard is of the taps, the less a slip looks like one, and a word far from the keys that were hit was not reached however often
  it was taught ("acaswe" after three times). Now the second time makes it a rule of its own. Once is not enough, as it may have been meant. Taking
  it back, or leaving it as typed, counts against it, and a word that is one is never replaced this way.
- **A word of ours that is gone back into and changed teaches at once**, also when another is picked from the bar. That case had taught nothing: a
  real word replaced by another counted as a change of mind, and what we write is nearly always a real word. The bar now offers there what was
  typed, and the next best reading of its taps.
- **Somebody's own words, after a simulated week** (`Tools/bench habits`: 500 words a day, 30 abbreviations said once a day, taps on the middle of
  the keys): 30 of 30 are left alone (29 before), 22 are offered from their first letters (12), 40 of 87 slips of them are fixed (37). Those that
  stay are mostly of two letters, where nearly every other pair is a word too. The sentences are from the tuning half. Of 6,455 other words
  typed without accents, 74 came out wrong before the week and 80 after it, the same 80 without the rule that finds one's own words sooner.
- A full word never becomes an abbreviation: that would replace a correct word.

### Emoji

- **The keys search, and none of them moves**: the bar above them holds what was written and what was found. A sheet that grows for it would push
  the keys away from the thumbs.
- **One list for both languages**, without accents, from CLDR: 1,914 emoji. Half of the letters typed in a search are answered in under 0.9 ms,
  the slowest in 1.8 ms (Mac). The letter shows first, in 0.5 ms (the first one 4.6), and what it found is drawn after it, in up to 31 ms while the
  font is new, then under 2 (simulator). Before, a letter waited for the drawing: 51 ms for the first.
- **Stickers are Apple's to put in.** Only a text field takes one (`UITextInput.insertAdaptiveImageGlyph`), a keyboard's proxy does not, and StickerKit
  gives nothing to read the user's from. So a button beside the search opens the list of keyboards, where Apple's emoji is one tap away: no keyboard
  can be chosen by name, and the next one may be another. It is there only while Apple's emoji is among the user's. In the simulator its ABC came
  back to ours, or went to Apple's English when that was on too.

### The look, meanwhile

- **Two rings**: "Ripple", slower now, and "Ring", a narrow band whose colors run through each key and which fades out as it goes.
- **A pressed key sinks by three quarters of a point**, not by a share of its size: light came through around the space bar when it was held.
- **A few letters of one's own on the space bar**, which the light passes under.
- **The light ends at the plate**, at once, with round corners where it meets the edge. It once shone into the suggestions.
- **Two pictures of the light at a time, not three**, 4 MB less: on the phone 16 of 63,487 came late with two, 10 of 35,471 with three, at 120 a
  second.
- **One knock for each press.** Two, a few hundredths of a second apart, are what a real switch does, and feel like two haptics on glass. Tactile is
  round, clicky as sharp as the phone can.

## Step 3: taps

- **The borders between the keys go to where somebody taps**, apart for each way the phone is held. The keys drawn never move, and the middle of a
  key always types that key. This is iikb's and was in use all along. Now it is measured by itself: the same sentences typed twice, with and without
  learning the borders. Words are learned both times. Simulated thumbs type the tuning half.

| Words right | Without | With | Taps |
|---|---|---|---|
| Google's people, their first 100 words (627 words, 6 people) | 91.1 % | 96.0 % | real, in their order |
| the same people, words 100 to 500 (1,941) | 90.5 % | 94.8 % | real |
| Vertanen and Kristensson's (36 people) | 96.6 % | 96.6 % | real |
| Thumbs that miss each key in a way of its own, their second thousand words | 89.5 % | 90.8 % | simulated, 8 people |
| Thumbs that land to one side, the same | 96.3 % | 97.6 % | simulated |
| Thumbs that land in the middle, the same (in the first thousand 98.0 % and 97.9 %) | 98.2 % | 98.6 % | simulated |

- With their own borders, Google's people hit the right key with 97.9 % of their taps. Without learning it is 96.2 %, and by the drawn keys 92.9 %.
- **The goal was changed**, agreed with the user: more words right with learning than without, on real people's taps. The plan wanted clearly more
  in the second thousand than in the first, but most is learned within the first hundred words, so the two hardly differ. Met on Google's taps,
  no difference on Vertanen and Kristensson's.
- **A new grip costs about 50 words.** After 3,000 words in one grip (a longer run: `Tools/bench taps` now changes it after 1,000 and stops at 1,500), its mirror image had 90.6 % right in its first 20 words, against 98.0 %
  without learning (simulated, 149 words). By word 50 both were equal, after 100 the learned borders were ahead. Not tried: a shift that all
  keys share, so that a few taps move the rare keys too.
- **The edge of delete and shift is the letter beside it, when that is what comes next.** An "m" that landed a little too far right took the space
  before it away: "of migratory" became "ofigratory". Now a tap there is weighed: delete is 4 % of the keys, shift hardly any, and a letter as likely as
  the word makes it. Not while deleting, nor when delete would take a correction back. Held there, delete deletes. On the tuning half 0.07 % of
  the taps meant for delete would become a letter, beside 1 % that miss delete anyway.
- **After a comma or another sign comes a space**, so a tap on the lower quarter of the signs over the space bar is one ("heart,!Kimberly"). Never the same
  sign again, and not after delete.
- **The app shows where the taps land and where the borders went**, on a white empty keyboard, with how many taps hit the right key as drawn and with
  the borders. The heat shows the last 48 taps of each key, so a rare key shows as well as a frequent one. Each layout's taps can be forgotten.
- **Web pages teach nothing.** Asked for was that private windows teach nothing, but in Safari a private window and a normal one give a keyboard
  the same (checked field by field, dark and light), so no page does. Correcting works there with what was learned elsewhere: with the first 20
  of 100 sentences typed in an app and the rest on a page, 93.1 % of the words in mixed sentences came out right, beside 93.0 % with all of them in an app
  (3,081 words). In Romanian without hyphens it was 85.0 % beside 86.1 % (360 words). Simulated typing with real people's taps, tuning half.
  It costs what could be learned from writing in a browser and in apps that write in a web view.
- Known: on a split keyboard, G, V and space are there twice, and learn as one key. The app shows their taps on the first of the two.

## More above the keys

- **The row of actions stands under the suggestions, the numbers under it, the letters where they were.** Both can be hidden, and the actions are
  hidden on the folded phone turned on its side, where the letters need the height.
- **Small numbers are typed by pulling the key down** or by holding it. With the row of numbers they go.
- **A hotkey is the first choice in the pop-up of its key**, before the accents: an action, or a text of one's own.
- **Digits need odds.** The row of numbers cost a fifth of the words at first (Romanian 87.5 % right without it, 65.2 % with it): a digit counted as
  sure and took the high taps for the top letters. Now it has odds of its own.
- **A digit inside a word is a letter that was missed.** "cont8nue" stayed as it was, because no word with a digit was corrected, to spare codes. Now the
  digit is read as the letter under it, as far to the side as the tap was, and that is corrected as usual (`Digits.swift`). Only one digit with letters
  on both sides, in four letters or more, and only into a common word: "2026", "mp3", "covid19", "b2b", "web3js" and "l8ter" stay. It teaches no border.
  Or the digit was one tap too many, but not in fewer than five letters: "ap1a" is an apartment, not "apă".
- **A low tap on a digit is the letter below.** Of the letters that came out as digits, 79 % were taps in the gap under the digit, where 3 % of the
  digits that were meant land. They lost because the word so far allowed no such letter ("poziti", which is "poziți"), so any digit was more likely. Now
  no letter is less likely than 0.0001 beside a digit. On the half not used for tuning, with real people's taps played again: 58 → 17 of 122,900 letters
  came out as digits, 556 → 556 of 800 codes and 569 → 572 of 800 numbers right. Ten times as much (0.001) saved two more letters and cost four codes.
- **While somebody types, the lower quarter of an action belongs to the letters under it**, otherwise a tenth. With no such edge, three stray taps in
  21,000 opened something in the middle of a sentence, and 1.8 points of the words went with them.
- **What the rows cost now**, on the half not used for tuning:

| Words right | No rows | Actions | Actions and numbers | Taps |
|---|---|---|---|---|
| Google's people (4,280 words) | 95.9 % | 95.9 % | 95.8 % | real, in their order |
| Vertanen and Kristensson's (3,115) | 96.0 % | 96.0 % | 95.9 % | real |
| Sentences in Romanian, English and both (5,022) | 87.6 % | 87.4 % | 87.3 % | simulated, with real people's misses |

  Pulling a key down for its small number is not measured: nobody in these sets does it.
- **Each choice of rows learns its own taps**, since the letters are reached for from another place. A new one begins with a hint of what the most
  used other one knows, worth ten taps for each key.
- **The calculator writes where the suggestions were** and its result is tapped to put it in. No unit, no history.
- **The clipboard history asks as little as iOS lets it.** iOS asks before each reading until pasting is allowed in Settings, and doesn't say whether
  it is. So it is read only when somebody opens it, until a reading comes back at once. Then it looks every second while the keyboard is up.
- **What it leaves out:** codes, card numbers, and single words that mix letters with digits or signs. A password of plain words looks like any other
  text, and is kept. What is copied while a private field is open is never read. A day later all is gone but what was pinned; switched off, all is.
- **The halves of the split keyboard can be drawn back to the edges** with a knob, down to about the width of the closed phone's keys. The whole keyboard
  can't go further out: iOS gives it 801 of the open, turned phone's 951 points. From 40 % on the taps are learned apart, with a hint from the wide halves.
- **A pasted word is not corrected** by the space after it, nor does pasting correct the word before it.

## Looks

- **A look is a whole keyboard**: the case, the shape of the keys, what is printed on them, their colors, and the light. Day & Night is what was
  there before, and lies on what iOS draws. Taffy, Gelato and Confetti are built after photos of real keyboards: the colors and shapes, with names of
  our own. Typewriter is ours.
- **The touch areas are the same in every look.** Round keys and keys that nearly touch are only drawn so.
- **A case makes the keyboard higher**, on the folded phone by 10 points with the usual margin and up to 21 with the widest, because it needs an edge
  under the last row, and the same above the first one where there are no suggestions. That edge is as wide as the one beside the keys, with any margin
  (`aCaseIsEvenAroundTheKeys`). At first it was always the same, and with a narrow margin the case had a foot and no sides. Now even the narrowest one
  leaves most of it.
- **Day & Night is one look with a light and a dark side.** They were two, and whoever used both made every change twice. The shape, the case, the knob, the
  artisans, the light and the colors of single keys are now the same in both. The plain colors come in a light and a dark version, and a color somebody
  chooses counts for both, but a print only where it can be read (3 to 1). Colors can also hold it to one side. What was changed on the two before is
  joined by itself: Night's choice wins where both had one (`joinNightAndDay`). White in the dark together with black in light mode can't be had anymore.
- **Gelato's case is dark while the phone is.** A white one shines at night. A color somebody chooses for it is the same by day and by night.
- **Pastel plastic turns deeper in the shade, not darker.** With black in it, the sides of pastel keys looked brown (`Tint.inShade`).
- **Taffy's case is a stack of boards**, and each looks out from behind the one before it along a wave. They go around the keyboard. Only
  with the narrowest margin on the turned phone there is no room for that at the sides, and they are cut straight there: waves above and below alone
  looked lost.
  Over the keys the waves lie close together and end well above the words, which are in the middle of what is left.
- **Margin and gaps belong to the look**, since they decide how much of a case is seen. So another look can have its keys a little elsewhere. What was
  learned stays: it is kept from the middle of each key. If the look changes in the middle of a word, each tap moves with its key. When the taps stayed
  behind, 11 of 770 correct words were changed by the space after them (simulated); now each is read as if nothing had moved.
- **A changed look keeps only what was changed.** The rest follows when we change that look, while one's own copy is kept whole.
- **The letters are small, and capitals with shift, in every look.** Real keys have capitals only, and four looks began that way until somebody typed on
  them. Always capitals can be switched on.
- **The light keeps off the letters.** Each key takes only as much of a color as leaves its letter readable: 4.25 to 1, or 2.5 to 1 where it is
  printed in white on a color, as real keys are. `everyKeyStaysReadableInEveryLight` tries every look, palette and key.
- **The smile on the space bar is there beside one's own word.** It is cut in dark, or filled with white on a dark key, where nobody saw it.
- **Day & Night can lie on a board of its own**, metal with the suggestions on it, as Taffy's are. Off at first, in Customize › Case. By day the white
  plate stays behind the keys, raised above a silver board.
- **Small holes in the board let the light through**, also optional, for the matte and metal cases. The ring goes on through them beside and above the
  keys, and leaves some color that flows on for five seconds. No hole is cut in two by an edge, and there are none under a word or the knob, where they would
  be behind letters (`Holes`, `Case.cover`). Each hole is lit as a whole, by one color, so they stay round. The holes can also stay without the light.
- **A volume knob beside the suggestions**, for any look, off at first. A finger goes around it, and a tap mutes. All of it stays in the row of the
  suggestions, far enough from the edge for a thumb on its right side: the first one hung over the keys and was too close. While it turns, the holes
  above the keys show how loud it is.
- **Held, the knob grows and moves away from the edge, and the keyboard goes out of focus** (`KnobStage`). In its row a finger hardly got past 70 % on the
  phone: that takes it over the edge. Now it lands on the upper right of the large one, and has room all the way around. A tap is over before.
- **It counts how far a finger went around its own circle, not around the knob** (`Round`). Nobody sees the middle under a thumb, and a circle beside it went
  to and fro: louder for half a turn, quieter for the other. The first one also took a small first movement for a line, for good, and on the phone never got
  past 40 %. Of 400 crooked circles 284 went the wrong way for more than 15 % then, and none now (simulated). Lines turn only the knobs in the app; on the
  keyboard they were too often the first piece of a circle.
- **It does change the volume** on the phone, by moving the slider inside Apple's own `MPVolumeView`, and iOS shows its own sign beside it. The knob doesn't
  follow the buttons at the phone's side, it catches up when touched. Apple's view takes 50 ms to make, so it is made when typing pauses.
- **Circus shows another look each time the keyboard opens**, another than the last one, as long as iOS keeps the
  extension running. Day & Night opens in 9 ms, the looks with a case in 17 to 32 ms, one with holes and a knob in 27
  (simulator, before anything is seen). All 1500 holes in one path took 42 ms, one at a time they take 8.
- **The app icons are artisan keys among lit ones**, drawn from the same models (`Tools/draw-icons`), without what is too small at 60 points. The firefly is the
  app's own, six others can be chosen on the page Settings, where all is that isn't about the keyboard. iOS reports an error when only its message was
  interrupted, and on the phone it changed the icon and still named the old one, so the page shows what was chosen.
- **Artisan keys are pictures, everything else is drawn.** They are modeled from nothing in Blender (`Tools/Artisans`, `Tools/draw-artisans`). The photos
  of real ones say what kind of thing it is, a reef in resin or a river in wood; the shapes are our own, and where a photo showed somebody's
  character or sculpture there is another one, the firefly and the dragon. Twelve are food.
- **An artisan key stands on the foot of one key and is about a tenth higher**, as real ones are. The first ones were flat, and looked like a skin on a
  usual key; the next were twice as high, and hid the letters behind them. What makes it 3D is that one sees its front, that its outline is its own, and
  that only small things reach over the edge. It stands in front of the keys around it and hides the light behind it (`figureVertex` in `Light.metal`).
- **All are lit by the same three suns**, set with a gray key: what is white in a picture stays under white. The first light was as large as the key was
  long, and on wide keys up to 40 % of a river was burnt out; now it is 1 %. At most 9 % of any is, in the firefly's own glow (`Tools/Artisans/common.py`).
- **Food is strewn, not set.** Seeds, berries, butter and holes in the bread lie irregularly: in even rows they looked printed.
- **Its cap is plain and round.** The first ones in clear resin had their corners cut, as two of the photos have. On a narrow key the cuts met.
- **The Typewriter takes none**, nor any look with round keys: there is no cap to take the place of. What was chosen before is kept for another shape.
- **A longer key has more in it, and nothing is stretched.** At first the picture of a letter's key was pulled over delete and return, and the space bar
  had none. Now each scene is modeled in ten to twenty lengths, from a narrow letter to a space bar eleven times as wide as it is high: more of the reef
  with fish over it, mountains with a cabin, a second river, a forest around the firefly, and the dragon's body and tail behind its head.
- **Between two of those lengths, some of the longer one is cut out.** There are keys of every width, by look, margin, gaps and fold. The cut runs from top
  to bottom where both sides look most alike, by a step to the side in each row (`ArtisanPicture`). Nothing can be cut out of a dragon or a cake, so there
  are more pictures of those, twenty, and only the dragon's body is pulled by the rest, by a fifth at most. Out of some river keys the river itself was
  cut, so there are more of those too. On an action key alone in its row, longer than any picture, part of the scene comes twice. No picture as a whole
  is stretched by more than 8.5 %, at any width from 0.57 to 24 times the height (`anArtisanIsStretchedLittle`).
- PNG with 256 colors, 19 MB in all, which the app and the keyboard each carry (1 MB when there were three widths). HEIC took half as much, but one
  opened in 4 ms instead of 1.1 (Mac), and was less like the drawing.
- **Nothing is written on an artisan key**, no letter, no number and no word on the space bar. A small letter in the corner was tried and looked like a
  mistake in the picture. The Typing page still shows there what each key does.
- **A picture is opened and cut once**, for the key, and the light takes its shape from what was drawn. Taffy opens in 32 ms, with 17 artisans, the space
  bar among them, in 60 (simulator). Before, without the space bar, 16 took 57.

## Shortcuts

- **"@@" becomes the text at once, "vb" with the space after it.** Letters may go on as a word, two signs hardly ever do. One sign alone waits too:
  "@" may begin a name. When one shortcut begins like another, the shorter one waits as well.
- **One tap on delete brings the signs back**, and they are not replaced again in that place. So does a field that has no room for the text.
- **Nothing of the text is learned, corrected or logged**, since it is often an address or a number. The first version forgot this after one more word,
  because only the word in progress was known to be given. Now the engine knows it for each part of the text, as long as it stands there. The same goes for
  what is pasted.
- **Only whole words.** Not the "s" of "it's", not the "n" of "n-am". In search fields and where one signs in, only the space and return end one, since a
  period goes on in an address there.
- **Passwords, codes and cards take no shortcuts.** A password that an app shows openly, and says nothing about, can't be told from a name.
- **The text replacements of iOS work the same way.** iOS gives them to any keyboard, without Full Access. Before, they were only read as words, so one
  made of signs did nothing. One's own come first when both have the same signs.
- Looking for one of 300 after each letter takes 3 to 12 µs (Mac).

## The app

- **Three tabs, after three questions:** how it looks, how it types, what it learned. Each has its own picture: the keyboards side by side,
  the keyboard with the rows that are switched on, the map of the taps.
- **On the open phone the keyboard is on the left and the settings on the right.** It is the keyboard of the closed phone: the open one, wide and low, was
  too small there. On the closed phone it is the first thing in the list and scrolls away.
- **The settings are keys and knobs of our own**, not the lists and switches of iOS. A switch is a key that stays down and lets the look's light out around
  it; of a few choices one key is down, as on an old radio; an amount is the knob of the keyboard, larger; what was learned is on dark displays. A key
  that can do nothing now is pale and keeps its place. Lists stay where rows are deleted or moved: the words, the log and the action keys. `App/Panel`
  has all the parts. The heat map is as it was, on request.
- **In Typing every key says what it does besides a tap**: the action when held, the letters it holds, the shortcuts that begin with it, two taps on space.
  Tap one and a card below lists all of it, each line to change. The settings are under the keyboard on the same page. What the keys say and what
  they do come from the same place (`KeyUses`, `Key.held`), and a test compares the two.
- **A look is changed on the keyboard itself.** Tap a key, then a color or an artisan. Nothing is kept until Done, and the keyboard one types with
  stays as it was until then. A look of ours can be changed and put back; one's own begins as a copy.
- **Each section resets only itself**, and its button can only be pressed once something in it was changed. A look resets part by part too. Resetting the
  clipboard's choices doesn't switch it off, because that deletes what was kept.
- **Where you tap shows the keys as they are drawn, the borders as they were learned, and in blue where a border runs over a key.** Tap a key to see
  its whole area. It asks the same `KeyMap` that finds the key for a real tap, point by point, also for the lower edge of the action keys, which belongs to the
  letters. What moves for a moment is left out: in the middle of a word the letters that are likely next get a little more room. Only the map that
  is looked at is drawn, because each takes up to a third of a second.
- **Swiping through the looks changes nothing else.** Each is worn by day and by night, and what somebody
  chose for light mode stays, whichever look they pass.
- **Forget everything** is one button, and the keyboard's own copy goes with it.
