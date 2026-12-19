---
date: 2026-12-19
issue: 199
status: accepted
---

# The Delete swipe action is Tomato, with iOS's white icon

**Decision:** The Delete swipe action on a capture is tinted Tomato (`.tint(Theme.tomato)`) in light and dark mode,
and keeps the white trash icon iOS draws on it. It's the one place the app puts white on Tomato, against Theme's
"`onColor` on Tomato, never white" (`docs/decisions/84-paper-and-ink.md`).

**Why:**

- **The cause:** `RootView` sets `.tint(Theme.ink)` for the whole app, and iOS fills a swipe action's circle with
  the tint. Ink is near-black in light mode, but cream (#FBF7EE) in dark mode, where the white icon on it was about
  1.1:1. An icon needs 3:1 (WCAG 1.4.11, non-text contrast).
- **Only the circle can change.** iOS always draws a swipe action's icon white, whatever `foregroundStyle` the label
  has, so `onColor` on Tomato isn't possible here.
- **White on Tomato (#FF4D2E) is about 3.3:1**, which meets 1.4.11's 3:1 for graphics. It's still too low for text,
  so the rule stands everywhere else. iOS draws the swipe action's "Delete" label under the circle, on the paper,
  not on Tomato.
- **Tomato stands out on dark paper**, about 5.6:1 on Paper and 4.8:1 on a card, and it's how iOS says "this
  deletes". Tomato is already Paper & Ink's color for Stop and for errors.
- **Rejected:** Ink in light mode and Tomato only in dark mode, which would make the same action two colors; and a
  dark circle in dark mode, which would vanish into the dark card behind it.
