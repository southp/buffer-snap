---
date: 2026-12-29
issue: 186
status: accepted
---

# Keep Snap an Idea's camera in the app, so Done shows the list

**Decision:** Snap an Idea keeps opening BufSnap on its camera, as `165-camera-from-the-control.md` decided, and Done leaves you in the list. We don't add a Locked Camera Capture extension.

**Why:** Done should have returned you to where you pressed the control, and the extension was the only candidate left. [The spike](../spikes/capture-return.md) on a real iPhone ruled it out: from another app on an unlocked iPhone, Control Center and the Action button open the app anyway, and where the extension does open, it can't close itself. Being stuck on the camera is worse than landing in the list. Rejected earlier, in #186: the private `suspend` call, which App Review may reject, and `exit(0)` in the app, which looks like a crash.

Shooting on a locked iPhone is a separate question, and `10-unlocked-capture.md` still answers it. Look at this again if Apple adds a way for the extension to close itself, and opens it from an unlocked iPhone too.
