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

## How to build it

**Let the render server do the work.** Typing runs on the main thread, and light must never make a letter late.

1. Under the caps, one glow layer per key (a soft shape drawn once into a small image and tinted), `opacity` 0 at rest.
2. On a press, for every key within reach, add one short animation group (opacity up and down, color along the hue path) with
   `beginTime = now + distance / speed`. That is the ring. No timer, no display link, no per-frame code.
3. Remove animations when they end. Set the model value first, so an interrupted animation cannot leave a key lit.
4. Distances between keys are worked out once per layout, not per press.
5. Cap it: only neighbors within about three keys, and at most a few rings at once. When more come, the oldest goes.

Use Metal only if this cannot look right. A Metal layer's buffers count against the keyboard's memory: width × height × 4 bytes ×
2 or 3, on the open Duo several times the closed one. If it comes to that: half resolution, two buffers, paused when nothing moves.

Things that go wrong:

- `.shadow` or blur on something that moves is drawn again each frame. Bake the glow once.
- A layer mask per key forces drawing offscreen. Prefer plain images and corner radii.
- SwiftUI steps its animations on the main thread. The keys and their light are UIKit and Core Animation; the app's settings can be
  SwiftUI.
- iPhones run Core Animation at 60 Hz unless the Info.plist has `CADisableMinimumFrameDurationOnPhone` and the animation asks for
  more with `preferredFrameRateRange`. Whether an extension's own plist is enough has to be checked on the phone.

## Idle and battery

- **At rest nothing moves.** A breathing or wave effect is a choice in Settings, off at first, and stops a few seconds after the
  last key.
- Low Power Mode: no idle effect, shorter ring. `accessibilityReduceMotion`: the key lights and fades in place, no ring.
  Increase Contrast: brighter caps and letters, light only at the edges.
- Letters stay readable at the brightest moment of any color: at least 4.5 to 1 against the cap.
- Light and dark appearance both need a look. The light belongs to the keyboard, never to meaning: nothing is told by color alone.

## Measuring

- Touch to light: `touchesBegan` to the commit that lights the key, signposted. Goal: the next frame, and under 4 ms of
  main-thread work at the 95th percentile, on the phone, in a Release build.
- A fast test: eight presses a second for 20 seconds, with autocorrect on. No missed frame on the main thread, no letter lost.
- A frame counter in our process cannot see the render server. Judge smoothness from a 120 fps screen recording or Instruments.
- Compare with the reference by laying frames side by side at the same moment after the press: 0, 50, 100, 200, 300, 450 ms.
