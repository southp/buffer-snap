---
date: 2026-12-16
issue: 163
status: accepted
---

# Name the file that can't be sent, and how to get it out of the way

**Decision:** A batch that failed because of a picture or video says so, and what to do. This adds to `46-say-why-a-batch-failed.md`, whose other reasons stay as they are.

| Reason | Header, if only one file can be it | What would help |
|---|---|---|
| `unreadableMedia` | This picture can't be read | The file may be damaged. Share it again, or use another one |
| `locationNotRemoved` | This picture still has its location | BufSnap never sends a location. Share it again from Photos, with Location off under Options |
| `mediaTooLarge` | This GIF is too large for Buffer | Buffer takes GIFs up to 15 MB. Share a smaller one |
| `videoTooLong` | This video is too long for Buffer | Trim it in Photos, then share it again. About 10 minutes fits |
| `refusedMedia` (#161) | Buffer can't use this picture | It may be too large, damaged, or a kind of file Buffer doesn't take. Share another version of it |

Then it says how to get the file out of the way:

| In the batch | What it adds |
|---|---|
| Nothing else | Then delete this one |
| Other captures, such as dictated words | Then delete its capture here, and resend the rest |
| Only other files of the same capture | Then delete this capture. That deletes its other files too, so share those again |

The row on top of the list says "Tap Resend below to try again" only when that's enough for every failed batch. Otherwise, also for an idea that Buffer refused, it says "See below for what to do".

**Why:**

- **Resend can't help here.** The file would fail again, so the header leads to the one thing that works. Resend stays, as in #46.
- **Only a file that can be it is named.** The reason is kept for the batch, not for a file. "Too long" can only be a video and "too large" only a GIF, so a batch with one of those says "this video". With more, it says "a video here", rather than guess.
- **Once that file is deleted, the batch just says "Not sent".** What's left still has the reason, but nothing is in the way of Resend any more, and "this video is too long" over a note would make no sense.
- **10 minutes, when about 12 fit** (`160-hundred-megabytes-per-video.md`): it's easy to remember, and leaves room for a video that compresses badly.

**What it can't do:** take one file out of a capture. Ten pictures shared at once are one capture, so one bad file costs the other nine, and pictures from the camera aren't in Photos to share again. That's why the header says what goes along.

Rejected: keeping the file's name with the reason, to mark its tile. That needs a new field in the captures file, and most shares are one file.
