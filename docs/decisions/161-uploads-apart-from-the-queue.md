---
date: 2026-12-16
issue: 161
status: accepted
---

# Upload apart from the queue, and keep the bytes behind a narrow transport

**Decision:** `SubmissionQueue` closes a batch that's due and hands it to a `MediaUploader`, then goes on to the next batch. Once the last file is in, the uploader asks the queue to run again. The uploader moves no bytes itself: an `UploadTransport` takes a request and a file, and gives back the answer. For now that's an ordinary `URLSession`, whose uploads end with the app. #170 decides whether a background one replaces it.

**Why:**

- **Text never waits for a video.** There's still one `createIdea` at a time, as two could make a duplicate (`44-duplicate-ideas.md`). Uploading a file twice does no harm, so uploads don't need that rule: three go at once, so that a few pictures also get past a long video.
- **The store is the only record.** Each look compares the stored captures with what the transport knows and what's under way. New files, a retry, a deleted capture and a relaunch all go the same way.
- **The transport can outlive the app.** It has to say which uploads it knows, and keep an answer until it's discarded. One that ends with the app knows none, and those files start over.

**What each answer leads to:**

| Answer | What happens |
|---|---|
| No connection, or no token for now | Everything waits and backs off |
| `408`, `5xx`, a success that can't be read | That file backs off. The fifth such answer to one file fails its batch, as `serverTrouble` |
| `401` | A new token, then again. Twice in a row backs off |
| `403` naming the scope | Nothing is uploaded until a new sign-in (#162). It's not a failure |
| `413`, `415`, `422` | Failed, as `refusedMedia` |
| `400`, any other `403` or `4xx` | Failed, as `refused` |
| `429` | Uploads wait for `Retry-After`. Text has a limit of its own, so it goes on |

A new request, such as Sync now or the connection coming back, ends a back-off but never a rate limit. If iOS interrupted the preparing, it doesn't end that wait either: running out of memory looks the same, and trying at each chance could do it again and again. Those waits grow to 15 minutes, and the capture stays pending.

**Five answers from a server in trouble, per file:** it's the rule text has (`44-what-gets-retried.md`), for another reason. Sending a file twice does no harm, but a 100 MB video every 15 minutes is 400 MB an hour of someone's mobile data. Only an answer from Buffer counts. No connection, a rate limit, a rejected token or an interrupted preparing doesn't, so days offline fail nothing. The count is in memory, and Resend starts it again.

**Interrupted preparing has no such limit.** It costs no data, and the error can't tell a file that always runs out of memory from someone leaving the app while a video compresses. One visit to another app can interrupt it several times, so a limit would fail good videos.

**Prepared copies are kept in Application Support, out of backups,** not in Caches: iOS may empty that while the app isn't running, when a transport may still be reading one. Each stays until its file is in, so a lost connection doesn't mean compressing a video again. If one is gone, it's made again.

Rejected: uploading inside the queue's pass, where a video holds up every note; and uploading before the window ends, as someone may still delete the capture.
