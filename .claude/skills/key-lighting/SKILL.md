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

**The system plays the light.** Typing runs on the main thread, and light must never make a letter late.

1. `LightField` is one plain function: key and time in, color out. Every effect is a few lines there, and the keyboard, the preview and the
   tests all use it.
2. On a press, `LightSheet` draws all pictures of the next half second ahead, about four dots per key, one under the other in a single small
   image (some 40 × 800 dots, under 0.3 ms on a Mac).
3. `LightPlayer` puts it in one layer under the keys and moves `contentsRect` down the image, one step per frame, with a discrete keyframe
   animation. No timer, no display link. The dots are stretched softly, so four per key are enough.
4. A new press draws the presses still going on again, from now. Rings add up, and nothing jumps.
5. The background is the same: one whole turn as an image, repeated by the system. It goes on for ten seconds after the last
   key and then to the end of its turn, which for the slowest one makes 38 seconds.
6. The caps are pictures drawn once, partly clear (`Look`): the light comes through the gaps, the sides, and the letters cut into them.

Each picture needs a copy of its first and last line around it, or stretching mixes in the next one.

Metal only if this cannot look right. Its buffers count against the keyboard's memory: width × height × 4 bytes × 2 or 3 (by calculation 11 MB
folded, 17 MB open), and it would draw every frame in our own process, beside the typing.

Things that go wrong:

- `.shadow` or blur on something that moves is drawn again each frame. Bake the glow once.
- A layer mask per key forces drawing offscreen. Prefer plain images and corner radii.
- SwiftUI steps its animations on the main thread. The keys and their light are UIKit and Core Animation; the app's settings can be
  SwiftUI.
- iPhones run Core Animation at 60 Hz unless the Info.plist has `CADisableMinimumFrameDurationOnPhone` and the animation asks for
  more with `preferredFrameRateRange`. Whether an extension's own plist is enough has to be checked on the phone.

## Idle and battery

- The background is quiet even at full strength, under 40 % of the light. At 72 % the user found it too much.
- **At rest nothing moves.** A breathing or wave effect is a choice in Settings, off at first, and stops some time after the last
  key.
- Low Power Mode: no idle effect. `accessibilityReduceMotion`: the key lights and fades in place, no ring. Increase Contrast: not built
  yet (step 5).
- Letters stay readable at the brightest moment of any color: at least 4.5 to 1 against the cap, and 3 to 1 for the signs on colored keys (a
  test tries every palette, theme and material). For see-through keys that means letting at most half the light through, and dimming the light to 65 %.
- Light and dark appearance both need a look. The light belongs to the keyboard, never to meaning: nothing is told by color alone.

## Measuring

- Touch to light: `touchesBegan` to the commit that lights the key, signposted. Goal: the next frame, and under 4 ms of
  main-thread work at the 95th percentile, on the phone, in a Release build.
- A fast test: eight presses a second for 20 seconds, with autocorrect on. No missed frame on the main thread, no letter lost.
- A frame counter in our process cannot see the render server. Judge smoothness from a 120 fps screen recording or Instruments.
- Compare with the reference by laying frames side by side at the same moment after the press: 0, 50, 100, 200, 300, 450 ms.
