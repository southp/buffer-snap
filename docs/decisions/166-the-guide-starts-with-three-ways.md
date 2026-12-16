---
date: 2026-12-16
issue: 166
status: accepted
---

# The guide starts with the three ways to capture, and each opens its own page

**Decision:** The account menu's How to Capture and the empty list's Show Me How open a first page with three rows: Say It, Snap It and Share It (`CaptureMethod`). Above them is what makes the three worth having together: pictures and words captured close together become one idea. Each row opens a page with only its own steps.

**Why:** Two controls in up to four places, plus sharing, are 34 steps. Someone who has just installed BufSnap first needs to know that there are three ways, which fits on one screen without scrolling. The steps only matter once they've picked one, and then there are four to look at.

- **Both controls share one page, its steps and its sketches** (`ControlPlacement.steps(for:)`), as iOS adds them the same way. Only the name and the symbol differ. Snap an Idea's page has no Home Screen, as it has no widget (`165-camera-from-the-control.md`).
- **Sharing has two parts:** sharing, which needs no setup, and putting BufSnap at the front of the share sheet's apps. No app can do that itself, and it's also the way to BufSnap for someone who doesn't see it there.
- **"How to Capture"** names the menu item, since sharing isn't something you add. The steps that #98 wrote stay (`98-show-how-to-add-the-control.md`).

Rejected: one page with a second picker for the way to capture above the one for the place, as two rows of buttons are hard to tell apart and the first thing to see would be steps; and one long page, which hides sharing at the bottom.
