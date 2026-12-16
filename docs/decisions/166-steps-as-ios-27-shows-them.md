---
date: 2026-12-16
issue: 166
status: accepted
---

# The guide's steps are the ones iOS 27.2 shows

**Decision:** Every screen the steps go through was opened on the iOS 27.2 simulator (iPhone 16), for the controls, the widget and sharing from Photos, and the steps say what's on it. `SupportPageTests` keeps the support page the same, word for word.

| Step | What iOS 27.2 shows |
|---|---|
| Lock Screen, "then Lock Screen if iOS asks" | Customize opens the Lock Screen's editor at once. The step used to say that it asks first. It may, with another wallpaper or an earlier iOS, so the step covers both |
| Lock Screen, "then tap Done" | The button is only kept after Done |
| Share sheet, More → Edit → + | Puts BufSnap under Favorites, which come first in the row |
| Share sheet, "then tap ✓" | The list of apps ends editing with a ✓, without a word |

**Why:** A step that doesn't match the screen stops someone who has no other way to find out. The simulator has hardly any apps to share to, so More shows at once there. On an iPhone the row is longer, which is why the step starts with a swipe. That part hasn't been checked on one.
