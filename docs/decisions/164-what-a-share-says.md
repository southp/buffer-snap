---
date: 2026-12-16
issue: 164
status: accepted
---

# A share says "Saved" only when every file is whole and its entry is complete

**Decision:** `ShareSession` copies one file after another into the inbox, in the order they were selected. It says "Saved" once all of them are whole and the entry is complete, and closes by itself. If anything is missing, it says how many are in BufSnap and why the rest isn't, and stays until it's closed.

**Why:** Sharing happens in someone else's app. Nobody opens BufSnap to check, so what this sheet says is all there is to go by.

| What happens | What it does |
|---|---|
| Some can't be saved | The others are kept, and it says "4 of 5 are in BufSnap. Missing: #3" and what would help. Sharing that one within the batching window puts it in the same idea |
| The iPhone is full | It stops there: the next one may have to download first, only to find no room either |
| The entry can't be marked complete, twice | Everything is taken back, and it says that nothing was saved. The app would take the files in an hour later, after someone has shared them again |
| They can't be taken back either | It says it isn't sure, and to look in BufSnap first |
| A file is only in iCloud | The app it's in downloads it. After 3 seconds the sheet says why it's waiting. There's no time limit, as a long video can take minutes, but there is Cancel |
| Cancel | Everything is taken back, so no half of a share turns up later. It doesn't wait for the other app |
| The sheet is swiped down | Not while it's saving, as that looks like closing something that's done. Cancel is there for that. Afterwards it works |
| The other app is closed, or iOS stops the extension | The whole files are taken in an hour later (`171-media-inbox.md`). It never said "Saved" |
| A link or text comes along | The pictures are saved, and "Saved" says that the rest isn't |
| More than 30 | All of them are saved. Buffer's limit of 30 uploads a minute only makes the last ones wait |

**When iOS offers BufSnap:** as soon as there's a picture or a video, but not for a link or text alone. That's version 1 of the activation rule. The default is stricter: it hides BufSnap when an app adds a link to its picture, as many do, and nobody could tell why. It also hides it for more than 30, which version 1 doesn't, going by the iOS 27.2 simulator. A predicate can't count them either, as iOS only shows it one item of each kind.

**Which format:** an app can offer the same picture in several. The first that it lists is the most faithful, so that one is taken, and the next if it can't be had. A GIF comes before anything else, which would only have its first frame, and a raw picture after its JPEG, as Buffer doesn't take it. **A Live Photo is its picture**, as that's what it looks like in Photos. Its video would be a surprise in an idea.

**A picture that was never a file,** such as a screenshot that's shared while it's being edited, comes as an image in memory. That one has to be encoded, as a PNG. Everything else is copied without being decoded, and a picture's name is corrected if its first bytes say something else.

Rejected: all or nothing for a share of many, where one picture that won't download loses the other 29; and a time limit for downloads, which would fail just the videos that take the longest to share again.
