---
date: 2026-12-16
issue: 165
status: accepted
---

# Capture from outside the app, except that Snap an Idea opens it on the camera

**Decision:** The "Snap an Idea" control opens BufSnap on a camera. Everything else stays as `77-capture-only-from-outside-the-app.md` decided: nothing in the app captures, the list has no camera button, and the app opens on the list. The camera is on screen from the press until Done or until the app leaves the screen, and opening BufSnap later shows the list.

**Why:** iOS only runs a camera on screen, so the app has to open. #77's reason still holds, as it starts outside the app, with one press (the owner's choice, 2026-12-16). It isn't a Home Screen widget yet, and shooting on a locked iPhone would take another extension (`10-unlocked-capture.md`).

**The camera has to be the first thing the app shows.** `openAppWhenRun` alone doesn't do that. From a cold start on the iOS 27.2 simulator, the app became active, drew the list and asked for the microphone, and ran the intent 0.1 seconds later, so the question came up over the camera. On iOS 26 and later, `SnapIdeaIntent` runs with `[.background, .foreground(.deferred)]` instead: the intent runs in the app's process first, and then the app comes to the screen. The same test then drew only the camera, from a cold start and from the background. The picture iOS itself shows while it starts the app is the Doodle Bulb (`165-doodle-bulb-off-screen.md`). iOS 18 to 25 still go by `openAppWhenRun`: the list can show for a moment there, and the app waits a second before it asks for the microphone, to hear whether it was opened for the camera.

**What follows from it:**

- `RootView` shows the camera or the list, never one over the other. A sheet that was open on the list closes, and its questions wait until the camera is gone.
- The camera asks for its permission when it opens. The microphone and speech recognition are asked for only when the app becomes active on the list, so someone who starts with Snap an Idea gets one question, not three.
- A refused camera is said on the camera screen, with Open Settings (`99-say-when-a-permission-is-off.md`). The list gets no row for it: nothing there needs the camera.

Rejected: a `fullScreenCover` over the list, which can't open while the list shows a sheet, and draws the list first; and a URL that opens the camera, which any other app could open too.
