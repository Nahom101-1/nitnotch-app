# NitNotch design guide: the notch as a physical object

How NitNotch measures up against the "Dynamic Island teardown" and "macOS notch that feels like
hardware" write-ups, what we take from them, what we deliberately don't, and the work that follows.
Read this before changing how the notch opens, closes, peeks or asks for attention.

## The idea in one paragraph

The notch is one small black object attached to the camera. It rests quietly, grows when you reach
for it, and settles back. Nothing appears or disappears: the same object changes shape and reveals
more of what it already showed. It asks for attention only in proportion to how much something
matters, and it never takes focus from what you are doing. Music is its identity; everything else
uses the same motion and the same rules.

## Scorecard: what we already do, what's missing

| Principle (from the write-ups) | NitNotch today | Verdict |
|---|---|---|
| **Hardware anchoring**: top centre fixed to the camera; grows down and sideways | Window is centred on the screen's notch (`sizing/matters.swift` reads `safeAreaInsets` and `auxiliaryTopLeftArea`); the shape grows from the top edge | ✅ Done |
| **One continuous black surface**: no border, no shadow while closed | Closed notch is pure black; shadow only when open (Phase 2) | ✅ Done |
| **AppKit owns the window, SwiftUI the content** | `NotchWindow` is a borderless, non-activating `NSPanel` at a custom level; SwiftUI draws everything | ✅ Done |
| **Don't animate the window frame and the content on separate clocks** | The panel has a fixed 640×240 frame; only the SwiftUI shape animates inside it, so there is one clock | ✅ Done, and better than resizing the panel |
| **Never steal focus to show information** | `.nonactivatingPanel`; glyphs and peeks never activate the app | ✅ Done |
| **Spaces and full-screen policy** | `.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle`; hide-in-full-screen option | ✅ Done, still needs a test pass (see M4) |
| **Clipping to the evolving shape** | `.clipShape(currentNotchShape)` on the whole notch (`ContentView.swift:120`) | ✅ Done |
| **Spring physics, asymmetric open/close** | `NitMotion.open` (response 0.38, damping 0.82), `close` (0.32, 1.0, no overshoot), `morph`, `quick` | ✅ Done; matches the suggested 280–380 ms open and 220–300 ms close |
| **Interruptible, velocity-preserving motion** | SwiftUI springs retarget the shape with its current velocity. Content inside is swapped with `if`/`switch`, so it can't reverse mid-flight | ⚠️ The shape is interruptible; the content is not |
| **Shape morph from one progress variable** | Width, height and corner radius all change in the same `withAnimation(NitMotion.open)` transaction | ✅ Done in effect |
| **Object permanence**: the thing you saw closed is the thing that grows | Open = the shape springs while the content **crossfades** (`NitMotion.contentTransition`). The closed mini record doesn't travel into the open sleeve; `albumArtNamespace` is passed down but nothing matches the closed glyph to the open art | ❌ The biggest gap ("Animation A" in the write-up) |
| **Choreography**: container → persistent content → text → controls | Every piece of content enters at once with one transition | ❌ Missing |
| **Three levels: rest, peek, expanded** | Two levels. Hovering waits `minimumHoverDuration` (0.3 s), then opens fully; `isHovering` changes nothing visible | ❌ No peek |
| **Attention proportional to importance** | `GlyphResolver` has a clear priority (HUD > feedback > AirDrop > ping > buds > charging > track change > timer > music), the flash goes quiet during calls, pings are rate-limited | ⚠️ The priority exists, but there is no "attention" presentation, and a song change and a finished timer are equally loud |
| **Quiet when nothing's happening**: little ambient motion | While music plays, the closed notch spins a record, runs pulse bars and pulses the aura. Motion setting Full / Subtle / Minimal, and Reduce Motion is respected | ⚠️ Busier than the write-ups recommend by default |
| **Derived progress, not per-second state updates** | `WaveformScrubber` draws from a `TimelineView` using the playback timestamp, paused when not playing | ✅ Done |
| **Responsive before smooth**: acknowledge input instantly | Play/pause and skip update state at once; `MusicFeedback` confirms gestures | ✅ Done |
| **Compact view answers one question** | The music glyph is record + bars (or title); the other glyphs each carry one fact | ✅ Done |
| **Escape to collapse, keyboard access** | ⌘⇧I opens and closes; there's no Escape | ⚠️ Add Escape |
| **Concentric radii, optical balance** | The open notch has a 24 pt bottom radius and the sleeve 6–10 pt, chosen by eye | ⚠️ Needs an audit (M3) |
| **Performance budget** | About 1.4 % CPU closed and playing (Release); ambient motion is gated by `allowsAmbientMotion` | ✅ Done |
| **Reduced motion** | System setting and Minimal both turn motion into fades and stop continuous motion | ✅ Done |

**Summary.** The engineering foundation the write-ups ask for (panel architecture, anchoring, focus,
clipping, springs, derived progress, performance) is already in place. What's missing is the
*choreography*: object permanence on open, staggered content, a peek level, and an attention
model. Those are what make it feel like one physical object rather than a window that fades in.

## What we take, and what we don't

**Take**
- Object permanence: whatever is visible closed must travel to its open position.
- Staggered reveal ordered by importance: art first, then the title, then controls, then the
  decorative layer.
- Peek as an in-between level, with the system and its rules shared across every activity.
- Presentation state kept separate from activity state.
- An explicit attention ladder: a song change is never as loud as a meeting starting.
- Restraint as the default: little continuous motion while closed.

**Don't take**
- **Click-to-expand instead of hover.** The write-ups use *hover = peek, click = expand*. Our users
  aren't technical; "move your mouse up and it opens" is the magic and is how the website sells it.
  We keep hover-to-open and put peek in front of it: hover peeks at once, and staying there opens it.
  Click opens immediately. This is better for us than copying the iPhone.
- **Long press as a main gesture.** It's hard to discover on a Mac. It stays a hidden extra
  (long-press to love a song), never the only way to do something.
- **iOS ActivityKit and WidgetKit structure.** That doesn't apply on macOS; we own the window.
- **"AI agent approvals" as a headline feature.** That's not our audience. Our ping URL already
  covers it for people who want it.
- **More modules as the selling point.** The write-up warns against competing on widget count. New
  modules (clipboard, screenshots) only ship if they follow the presentation and attention rules
  below.
- **Exact Apple timings.** Apple doesn't publish them. We tune our own springs by eye on hardware and
  record them in `NitMotion`.

## The model

```
Activity (what's happening)      Presentation (how much the notch shows)
music · timer · meeting ·        rest → peek → open
shelf · clips · HUD · ping       attention (temporary, then back to where it was)
```

- **rest**: the closed notch plus at most one glyph (today's `GlyphResolver`).
- **peek** (new): the closed shape grows by about 16 pt in height and about 60 pt in width. It shows
  the glyph's next fact (music: the title and a thin progress line; timer: time and pause; meeting:
  title and Join). No controls apart from one primary action.
- **open**: today's open notch and tabs.
- **attention** (new): a short, larger peek for events that matter (timer done, meeting in a minute,
  failed share). It stays for a fixed time or until hovered, then returns to the previous level.

`NotchViewModel.notchState` (`.closed` / `.open`) becomes `presentation: NotchPresentation`
(`.rest`, `.peek`, `.open`, `.attention(AttentionEvent)`), and `GlyphResolver` keeps choosing the
activity. Both shape and content read the presentation, so there's still one clock.

## The attention ladder

| Event | Response |
|---|---|
| Music starts or resumes | Glyph fades in; no size change beyond the existing morph |
| Song changes | Cover colour cross-fades; the title flash only in record style, at most once every 10 s |
| Volume or brightness key | HUD glyph at once (input feedback, so it jumps the queue) |
| Hover | Peek |
| Hover held for 0.3 s, or a click | Open |
| Timer finished | Attention for 4 s, plus a soft sound |
| Meeting in 1 minute (with a link) | Attention with Join until hovered or the meeting starts |
| Share or AirDrop failed | Attention for 4 s in coral |
| Ping from a script | Attention for `ok`/`fail`, glyph only for `info` |
| Nothing for 30 s with music paused | Rest, and ambient motion stops |

Rules: at most one attention event at a time, queued. Never during full-screen video. Quieter
during calls (reuse `CallDetector`).

## Motion choreography for open (Full motion)

All timings are offsets inside the `NitMotion.open` transaction; collapse runs the same steps in
reverse, about 30 % faster.

| Time | Layer | What moves |
|---|---|---|
| 0 ms | Shape | Width, height and radius spring outward from the top centre |
| 0 ms | Persistent content | The closed mini record or cover travels to the open sleeve (`matchedGeometryEffect`, a namespace shared by the closed glyph and `VinylSleeveView`) |
| 80 ms | Title and artist | Fade in plus 6 pt of upward travel |
| 140 ms | Controls and scrubber | Fade in |
| 200 ms | Decorative layer | Cover wash, pulse and lyrics fade in |
| 260 ms | Settled | Nothing else moves; ambient motion only |

With Subtle motion: the same order, no travel, just fades. With Minimal or Reduce Motion: one
0.15 s crossfade, as today.

## Work plan

Do these in order, before the clipboard and screenshot features. Each step is a commit with the
checks listed.

### M1: motion foundation
1. Replace `notchState` with a `NotchPresentation` enum. Keep `.open`/`.closed` checks compiling
   through computed helpers so the change stays small.
2. **Peek**: hovering a closed notch sets `.peek` at once; staying past `minimumHoverDuration`
   opens it, and leaving goes back to `.rest`. A setting under General, "When you hover":
   Peek, then open (default) / Open right away / Only peek.
3. **Object permanence**: give the closed music glyph's record or cover and the open sleeve a shared
   `matchedGeometryEffect` id, with the namespace owned by `ContentView` (it already exists as
   `albumArtNamespace`).
4. **Staggered content**: one `openProgress` value animated with `NitMotion.open`; each layer's
   opacity and offset is a function of it (the time windows above). This replaces the single
   `contentTransition`, so content can reverse mid-flight with the shape.
5. Escape closes the open notch (local key monitor while it's open). Use `NitMotion` everywhere and
   drop the leftover `NitTheme.openSpring` in `ContentView`.
6. Check: open and close fast ten times in a row (no jump or pop), interrupt at 50 %, record a
   screen video and step through it frame by frame, and confirm CPU stays under 2 % closed.

### M2: attention model
1. Add `AttentionEvent` and a small queue in `NotchCoordinator`, and route timer done, failed share
   and pings into it.
2. Calm defaults: aura breathing off unless Full motion is picked on purpose; pulse bars at lower
   amplitude; ambient motion stops 30 s after pausing.
3. Rate-limit the title flash (10 s), skip it during calls (exists) and in full screen.
4. Count peeks and opens in metrics (`UsageCounter.peeks`) to learn whether people go past a peek.

### M3: geometry and craft audit
1. Concentric radii: inner radius = outer radius − padding for the sleeve, cards and tab capsule
   inside the open notch (bottom radius 24 with 12 padding gives inner 12). Put the numbers in
   `NitTheme.Radius`.
2. Optical balance: screenshot each open tab and peek, blur it heavily, and check that the visual
   mass sits under the camera. Fix spacing, not just maths.
3. One fact per glyph: audit every `GlyphKind` against the "answers one question" rule.

### M4: resilience pass
Long titles; missing or non-square art; paused, buffering and no-player states; two displays
(the notch stays on the display that has one); no-notch displays; full-screen video; Mission Control;
switching Spaces; Stage Manager; menu bar items near the notch; Reduce Motion; larger text. Record
each result in the QA checklist.

### Then the features
Clipboard history, screenshot holder, calendar meeting links and the rest (from the earlier plan)
are built on top of the M1 and M2 presentation and attention system, each choosing its own rest,
peek and attention content.

## Rules of thumb for any new notch feature
1. What does it say at **rest** in one glance? If it needs two lines, it belongs in peek.
2. What is the **one action** in peek?
3. Which **attention** events does it have, and are they really worth interrupting someone?
4. Does anything **pop** instead of travel when it opens? Fix that before shipping.
5. Does it work with **Minimal motion**, **no notch**, **two displays** and in **full screen**?
