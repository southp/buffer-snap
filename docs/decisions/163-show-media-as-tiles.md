---
date: 2026-12-16
issue: 163
status: accepted
---

# Show pictures and videos as a grid of small tiles that don't open

**Decision:** A capture's row shows every picture and video as a square tile under its text: four across for up to four, and five across for more, so the ten that one idea holds are two full rows. A video has a play symbol and its length, and a GIF says "GIF". Without text, the row's title says what's in it: "3 pictures, 1 video". VoiceOver reads that and skips the tiles. Tapping a tile does nothing.

**Why:**

- **A grid, not a strip that scrolls sideways:** dragging sideways on a row is how it's deleted, and pictures off the edge can't be checked at a glance.
- **All of them, not "+6":** the list is the only place to check what was captured before it reaches Buffer.
- **The number across is fixed, not the tiles' size:** ten make the same two rows on every iPhone and at every text size.
- **The status goes below at the accessibility text sizes.** Beside it, the text had room for a few letters a line.
