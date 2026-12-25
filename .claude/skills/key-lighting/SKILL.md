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

It is inspiration, not a template: our own colors, key shape, icons and name. Never use another app's name, logo or images.

## How it is built

**Typing runs on the main thread, and light must never make a letter late.** So the main thread only says "this key, now".

1. `LightField` is one plain function: key and time in, color out. Every effect is a few lines there, and the keyboard, the preview and the
   tests all use it.
2. `LightPlayer` hands presses to `LightLoop`, which has its own thread and a `CAMetalDisplayLink`. Each frame it asks the field for every key's
   color (under 0.01 ms) and draws. 120 frames a second in the first second after a press, 60 while a background moves, none at rest.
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
- Light that only makes darker colors brighter turns muddy (yellow becomes olive) on black. `lively` in the shader lifts weak light in dark mode.
- iOS cuts off all that is outside our view. A glow that reaches the edge ends in a straight line: the shader fades it out before.
- White light in a gap looks like fog. The pressed key turns white, its glow in the gaps keeps the color.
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
- Letters stay readable at the brightest moment of any color: at least 4.5 to 1 against the cap, and 3 to 1 for the signs on colored keys (a
  test tries every palette, theme and material, and `aLitLetterIsReadable` measures it in drawn pictures).
- Light and dark appearance both need a look. The light belongs to the keyboard, never to meaning: nothing is told by color alone.

## Measuring

- `Tools/look <simulator id> <folder>` draws every look at chosen moments. Look at them after each change.
- Goal: touch to light in the next frame, and under 4 ms of main-thread work at the 95th percentile, on the phone, in a Release build.
- `fastTypingStaysSmooth` types eight letters a second and prints the main thread's late frames and the light's. **The simulator shows only about
  40 Metal pictures a second, also empty ones**, about two frames after they were drawn, so its numbers for the light say nothing about ours.
- Builds with `MEASURE` write the same numbers to the phone's log every 50 touches (`SPEED light`).
- Compare with the reference by laying frames side by side at the same moment after the press: 0, 50, 100, 200, 300, 450 ms.
