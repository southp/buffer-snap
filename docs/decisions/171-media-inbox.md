---
date: 2026-12-16
issue: 171
status: accepted
---

# New pictures and videos wait in an inbox until the app takes them in

**Decision:** The share extension and the camera write to `MediaInbox/` in the App Group container, one folder per share or camera session. Only the app makes captures of what's there (`MediaIntake`): it copies the files to the media store, saves the captures in one write, and then deletes the folder. It does this when the app comes to the foreground, which includes launch, on a background refresh, before each pass of the queue, and before captures are held for a sign-in.

**Why:** Two processes are involved, either can die at any moment, and losing an idea is the one thing this app mustn't do. `46-no-file-coordination.md` stands because the extension never writes the captures file. With one way in, the camera gets the same guarantees.

**How every whole file becomes part of a capture exactly once:**

| What could go wrong | What prevents it |
|---|---|
| A half-written file is taken in | Each file is written as `1.jpg.partial`, and renamed once it's whole |
| The app reads a folder while the extension adds to it | The app renames the folder to `<ID>.closed` before it reads it. From then on the writer gets an error, so the extension can say that it didn't save |
| The app closes the folder in the middle of a writer's rename, and lists the files just before it's done | The writer looks for the file once it's renamed. If the folder has moved by then, that's an error too |
| A crash before the captures are saved | The folder is still there. The copies are nobody's, so #159's clean-up takes them |
| A crash after the captures are saved | A capture's ID comes from the folder's, so the next try finds it in the store |
| A crash while the folder is being deleted | It's renamed to `<ID>.done` first, so what's left never looks like a smaller share |
| Two calls at once | One `MediaIntake`, one pass at a time. A call waits for a pass of its own, as the one under way may have missed what just came in |
| The folder can't be deleted, and someone deletes the capture | The intake remembers it until the app ends. After a relaunch the capture would come back once, which is better than losing one |

**When an unfinished folder is taken in:** a camera session as soon as the app that started it is gone, and a share an hour after it started. The time is in `entry.json`, because reading a file's timestamps takes a required-reason declaration (`47-privacy-manifest.md`). The capture then has the time it started, as that's the only one known. If the clock says that a share starts more than an hour from now, the clock was changed, and the share is taken in too.

**Before a sign-in:** what was shared before it may be someone else's, like a dictation (`68-ideas-at-sign-in.md`), so it has to be in the store before everything pending is held.

**The writer isn't `async`:** an extension gets a shared file only until a callback returns, so the copy has to be done by then.

**Privacy manifest:** no new required-reason API. `nm` on the Release binaries shows none of the symbols `47-privacy-manifest.md` checks for, besides `UserDefaults`.

Rejected: the extension adding captures itself, which takes a lock between processes around every write; moving files to the media store rather than copying them, which a crash could leave in neither place that counts; and a file that records which captures were made, when the IDs already say so.
