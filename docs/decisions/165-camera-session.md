---
date: 2026-12-16
issue: 165
status: accepted
---

# A camera session writes each picture at once, and ends when the app leaves the screen

**Decision:** Each picture goes into the app's one inbox (`171-media-inbox.md`) as soon as the camera gives it, through one writer per session. The session is complete, as one capture, on Done or when the app goes to the background. `SnapIdeaSession` has the rules for one session, and `SnapIdeaModel` starts and ends them.

**Why:** The inbox already makes sure that a whole file becomes part of a capture exactly once. The session only has to get each picture there, and not say "saved" before it is.

| What happens | What becomes of the pictures |
|---|---|
| Done | It waits for the picture under way and until the capture is in the store, then shows the list, which would look empty before that. With no pictures, nothing is saved, as the inbox entry is only started by the first one |
| Leaving the app, locking the iPhone, answering a call | The same, with a background task asked for at once, so iOS doesn't freeze the app halfway |
| Control Center, a notification, a call that's still ringing | The app is only inactive, so the session goes on |
| The app is killed | What's saved is taken in at the next launch. A picture that was still being saved is lost, and it never looked saved |
| Another press of the control during a session | Nothing: the pictures stay together |
| A press while the last session ends | A new session, which gets the camera once the last one is done with it |
| The iPhone is full | The thumbnail goes, and the screen says so. Done stays on the camera if the last picture fails, or if the session can't be marked complete |
| The last picture fails after leaving | An alert says so when the app is back, as nobody was there to see it |
| A sign-in | What earlier sessions still have is handed over first, so it's held and asked about like everything else that waits (`68-ideas-at-sign-in.md`). It can't go to another account by itself |
| A press while Buffer's sign-in page is open | The page stays on top, with the camera ready under it. What's taken belongs to whoever is signed in at Done |
| The session can't be marked complete after leaving | Tried again each time the app comes to the foreground. The inbox leaves a session alone while the app that started it runs |

**The thumbnail is made from the file in the inbox**, so it can't show a picture that isn't there. Until then there's a spinner.

**A session holds 10 pictures**, as one idea does (`159-ten-attachments-per-idea.md`). The shutter turns off there, rather than making a second idea that nobody asked for.

**The capture has the time of Done**, so a dictation within the window after that joins it, however long the session was. One from before may go out on its own if its window ends meanwhile: holding it back isn't worth more state.

Rejected: keeping the session open in the background, as nobody knows whether the person comes back, and opening BufSnap later should show the list; and keeping an unsaved picture in memory to try again, which looks safe and isn't.
