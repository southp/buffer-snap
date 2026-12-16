---
date: 2026-12-16
issue: 165
status: accepted
---

# The Snap an Idea symbol is a camera with the Doodle Bulb for a lens

**Decision:** The control draws `bufsnap.snap`: a filled camera, with the app icon's bulb cut out of it. Its source is `docs/design/snap-symbol.svg`, and `just control-symbol` generates it together with `bufsnap.dictate` (`103-generated-symbol-template.md`).

**Why:** The two controls sit next to each other in Control Center, so they have to be told apart at a glance and still look like one app's. `camera.fill` looks like the Camera app's control. Rejected: the same bulb with a camera cut out in place of its filament, as both controls would then have the same outline.

The generator now reads `data-height` from a source. A camera is wider than it's tall, and at the bulb's height it would look too big next to it, as `camera.fill` is 0.85 times as tall as `lightbulb.fill` too.
