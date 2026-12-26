---
name: key-lighting
description: Building the RGB key lighting - the pressed key's glow, the ring of color that spreads over its neighbors, idle effects - without slowing typing or draining the battery. Use when adding or changing a light effect, a key's look or press animation, when typing stutters or the phone gets warm, or when comparing ours with the reference video.
---

# Key lighting

## The effect

A press lights its key at once. A ring of color then runs outward over the neighbors, its hue changing on the way, and fades.
First numbers, read from a screen recording of a keyboard with this effect (measure again before building, frame by frame):

- the pressed key is lit in the first frame after the touch, and keeps a whitish glow slightly longer than the ring lasts;
- the ring is gone after about 0.4 to 0.5 s;
- light falls on the edges and the gaps between keys more than on the caps, which stay dark enough to read;
- presses overlap: each has its own ring, and rings add up instead of cutting each other off;
- space lights over its whole width.

Two of our effects do this. "Ripple" is wider and softer, 0.064 s from key to key, and leaves a tail. "Ring" follows the reference, measured
on every key of eight presses in a 60 fps recording, timed from its first visible frame. With d in keys of 47 points:

- **the color runs through every key.** While the band is over it, a key goes through about 200° of hue in 0.1 to 0.15 s, in the same order at
  any distance. This is what reads as fluid. Ours once kept one color per key (under 35° of change) and only got brighter and darker: with the
  same timing and all frames there, the user still saw boxes switching on;
- **the light is in the gaps**, twice as bright there as on the rims (ours was the other way around), so the band is one shape;
- **it fades all the way out**: by half in about one key, 100 % next to the press, 50 at two keys, 30 at three, 8 at four and a half. No edge
  where it ends. `lively` in the shader crushes light under 10 %, so the ring goes around it (`even`);
- **its colors are pure, most of all at the start.** Light laid thinly over the keys' gray sides looks washed out, so in the dark the ring covers
  the gray (`taken.a` in the shader). Measure it as the strongest color on the screen (largest minus smallest of red, green and blue): about 150
  when the ring reaches the first keys. Letters take as much color as the contrast test lets them: 0.7, on keys as dark as these;
- **the keys are nearly black** (dark top `#26252A` to `#1D1C21`, base `#1B1A1F`, a thin darker lip at the foot, no bright edge, letters
  `#E2E1E6`), and their tops stay dark in any light. Gray keys made the same light look dull;
- a key is brightest at 0.0175 + 0.0707 d + 0.004 d² s, rises in 0.034 + 0.016 d s and falls in 0.063 + 0.0125 d s, and is dark after;
- the pressed key is white in the first frame, goes through its colors in four, then is white and fades slowly.

Timings taken from the reference's pictures start at its first lit picture, not at the touch. So `LightLoop` notes when a press was first on the
screen (`Press.seen`) and the ring is timed from there. A fixed delay (47 ms, from the simulator) was wrong on any other device and speed.

It is inspiration, not a template: our own colors, key shape, icons and name. Never use another app's name, logo or images.

## How it is built

**Typing runs on the main thread, and light must never make a letter late.** So the main thread only says "this key, now".

1. `LightField` is one plain function: key and time in, color out. Every effect is a few lines there, and the keyboard, the preview and the
   tests all use it.
2. `LightPlayer` hands presses to `LightLoop`, which has its own thread and a `CAMetalDisplayLink`. Each frame it asks the field for every key's
   color (under 0.01 ms) and draws. 120 frames a second in the first second after a press (asked for before the first picture, at least 80), 60 while a background moves,
   none at rest.
3. `LightDrawing` and `Light.metal` draw into one clear layer **over** the keys: first the glow in the gaps, then away with it under the keys,
   then the light on each key's sides, top and letter. Key edges are distances to a round box, so they are sharp at any size. Letters come from
   a small atlas, each with a soft copy of itself for the glow around it.
4. The keys below are pictures drawn once (`Caps`). Without Metal they still work, without light.
5. Presses add up in the field. Nothing is ever restarted, so nothing jumps.
6. The background goes on for ten seconds after the last key, then slows down and stops where it is.

Memory: iOS keeps three pictures of the layer, each width × height × 4 bytes. `scale(of:on:)` holds each under 4 MB, so open the light has five
dots for every six of the screen.

The first way was one small picture, four dots per key, stretched and moved by the system. Cheap, and never late, but on the phone it was blurry
and moved in steps. **Judge light at full size and full speed**, on the phone, next to the reference, before building on it.

Things that go wrong:

- `.shadow` or blur on something that moves is drawn again each frame. Bake the glow once.
- A layer mask per key forces drawing offscreen. Prefer plain images and corner radii.
- **A pressed key sinks by points, never by a share of its size.** 3.5 % of the space bar is 5 points on each side, and light came through
  there as a white rim. The shadow under the keys goes on a little way beneath them for the same reason. `aHeldSpaceBarHasNoRim` holds it.
- Light that only makes darker colors brighter turns muddy (yellow becomes olive) on black. `lively` in the shader lifts weak light in dark mode.
- iOS cuts off all that is outside our view. A glow that reaches the edge ends in a straight line: the shader fades it out before.
- White light in a gap looks like fog. The pressed key turns white, its glow in the gaps keeps the color.
- The light ends at the plate behind the keys (`Case.plate`). Without that it bled into the suggestions above; `noLightAboveThePlate`
  checks it. It may end there at once, without fading, but its corners are round (`rounding` in the shader).
- **Light in the holes of a case is drawn apart from the keys' light**, by `holeFragment`: one color for each hole, taken between the lamps of a coarse net
  (`Holes.lamps`, about 260, worked out like keys by `LightField.beside`). Where the holes are is decided once, in `Holes.isHole`, for the picture of the
  dark holes, and the shader follows the same net and edges. Change both together, and look at the plate's round corners, where they came apart first.
- What flows in the holes lasts longer than the light on the keys (five seconds, `pressDuration`), so the display link runs longer after the last key too.
- A colored letter on a colored key can fall under the contrast limit. `printLift` moves it toward white (or black).
- SwiftUI steps its animations on the main thread. The keys and their light are UIKit and Core Animation; the app's settings can be
  SwiftUI.
- iPhones draw at 60 Hz unless the Info.plist has `CADisableMinimumFrameDurationOnPhone` and `preferredFrameRateRange` asks for more. It is in
  the app's and the extension's. Whether the extension then gets 120 has to be checked on the phone.

## Idle and battery

- The background is quiet even at full strength, under 40 % of the light. At 72 % the user found it too much.
- **At rest nothing moves.** A breathing or wave effect is a choice in Settings, off at first, and stops some time after the last
  key.
- Low Power Mode: no idle effect. `accessibilityReduceMotion`: the key lights and fades in place, no ring. Increase Contrast: not built
  yet (step 5).
- Letters stay readable at the brightest moment of any color: at least 4.5 to 1 against the cap, and 3 to 1 for the signs on colored keys. In a
  look with colors of its own it is 4.25, and 2.5 where white is printed on a color, as real keys have it (a
  test tries every look and palette, and `aLitLetterIsReadable` measures it in drawn pictures). `Look.shine` gives each key less of a light that
  would hide its letter: the same light that is fine on black is unreadable on a colored key.
- Artisan keys (`Artisan`) are pictures larger than their key, with a shape of their own. The light is drawn over all keys, so the shader needs that shape too:
  it hides the light behind it, then lets a little lie on it, most where the picture is bright and near the foot, resin more than the others. Nothing is written on it. Each has a
  texture of its own, as long as the key: in one shared size the space bar's was a blur.
- Light and dark appearance both need a look. The light belongs to the keyboard, never to meaning: nothing is told by color alone.

## Measuring

- `Tools/look <simulator id> <folder>` draws every look at chosen moments. Look at them after each change.
- Goal: touch to light in the next frame, and under 4 ms of main-thread work at the 95th percentile, on the phone, in a Release build.
- `fastTypingStaysSmooth` types eight letters a second and prints the main thread's late frames and the light's. **The simulator shows only about
  40 Metal pictures a second, also empty ones**, about two frames after they were drawn, so its numbers for the light say nothing about ours.
- Builds with `MEASURE` write the same numbers to the phone's log every 50 touches (`SPEED light`).
- **When something looks less fluid, count frames first, then look at color.** Frames: what share of the recording's frames differ from the one
  before (a screen recording stops at 60 a second). The phone's own number, up to 120, is in the app under Keyboard health. Then for each key,
  over time: how bright, when brightest, for how long, and how far its hue runs. Compare those as tables with the reference's.
- `Tools/film <simulator id> <folder> [colors] [pictures a second]` draws every picture of one press exactly as timed, so it can be laid beside a
  60 fps recording. Better than recording the simulator, which leaves out frames.
- Compare with the reference on **every frame** at 60 fps, not a few: a contact sheet of one frame in four hides how the light moves. Lay
  ours and the reference side by side, aligned on the first frame where each shows light (not on the touch), and slow both 5×. Simulator
  recordings are 30 fps: a difference under 33 ms can't be seen in them. agent-device's blue touch circle comes before our light.
