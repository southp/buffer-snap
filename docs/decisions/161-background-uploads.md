---
date: 2026-12-16
issue: 161
status: accepted
---

# Let iOS upload pictures and videos, also without the app

**Decision:** Every picture and video goes through one background `URLSession` (`BackgroundUploadTransport`). iOS sends the file by itself, with the app suspended or gone, and wakes the app for the answer. Ideas, tokens and everything else still go in ordinary requests, in the app's own process. This supersedes `44-background-sending.md`, whose other choices stand and are repeated below.

**Why:** A long video can't finish in the time iOS gives an app that left the screen. On an iPhone 16 Pro with iOS 27.2.1 (#170), iOS finished a 95 MB upload after the app had quit 2 seconds into it, and started the app again with the `201` and its body. It didn't hold back an upload that started in the background, and a 5 MB picture took as long as in an ordinary request. So one way is enough for every size.

`44-background-sending.md` turned this down because a token could expire before iOS sends. It can, but uploading a file twice does no harm, unlike creating an idea twice. Buffer answers `401`, and the file goes again with a new token.

**What survives a relaunch:**

| | Kept by | Until |
|---|---|---|
| The request, **with its token**, and the upload's ID | iOS | The upload ends |
| A record of each upload, and the whole answer once there is one | BufSnap, in `Uploads/` in Application Support | The answer is dealt with |
| The copy that's sent | BufSnap, in `PreparedMedia/` | The file is in |

- **BufSnap never writes the token down itself.** iOS has to keep it, which can't be avoided with a background session. It's an access token that works for an hour, never the refresh token.
- **The records stay out of backups** and are readable after the first unlock, like the copies. An answer has an asset ID and links to the picture.
- **The record comes before the upload starts, and goes before it's cancelled.** Whenever the app dies, an upload without a record is stopped at the next launch, and a record whose upload iOS doesn't know gets 10 seconds to turn up. Then the file goes again.

**When iOS wakes the app for an upload:** `BufferSnapApp.init` connects to the session, as every launch does. Then, in this order: every answer is saved, the queue runs, the ideas that were waiting go, and only then iOS is told that the app is done. There must never be two sessions on the identifier, so there's one transport, made in `init`.

**Before a sign-in and on sign-out,** uploads that an earlier run started stop too, as iOS knows them by ID.

**How long the app stays awake for uploads:** 18 seconds, after leaving the screen and in each wake. iOS gave about 26. That's enough for a picture to get in and its idea to go, and leaves room to finish an idea that's on its way: one that's cut off can end up in Buffer twice (`44-duplicate-ideas.md`). A long video doesn't need the app.

**Ten files go at once,** not the three of `161-uploads-apart-from-the-queue.md`: iOS can only carry on with what it has, so a whole idea has to be handed over before the app is frozen.

**Offline,** an upload that has started no longer fails. iOS waits for a connection and sends it then. After 24 hours it gives up, and the file starts over.

**Redirects:** a background session follows them without asking, with the file but without the token (seen on a simulator). `uploads.buffer.com` would have to send one, but the picture could then end up elsewhere before the app knows. All the app can do is check where the answer came from. If that isn't the address it asked, that's a refusal, and the idea fails.

**What stands from `44-background-sending.md`:**

- A background refresh (`.backgroundTask(.appRefresh(…))`) runs the same `SubmissionQueue`, on the one `AuthService`. A second process that refreshes tokens would revoke the session, so no extension sends.
- The app asks for that wake-up each time it leaves the screen and each time it wakes, 15 minutes later at the earliest, or when the open batch is due (`45-background-wake-at-window-end.md`).
- Cancelling a background task only stops the waiting, never a request that Buffer may have acted on.
- `BGProcessingTask` stays rejected: it only runs when iOS likes.

**What this can't promise:** iOS decides when to send and when to wake the app. Force-quitting stops uploads, and nothing runs until the next launch, when they start over. Compressing a video still needs the app to run, so a video over 100 MB may wait until someone opens it.

**Privacy manifest:** nothing new to declare. `nm -u` on the Release binaries shows none of the symbols that `47-privacy-manifest.md` checks for, besides `UserDefaults`.

Rejected: an ordinary request for small pictures and a background one for the rest, which is two ways to be wrong for no gain in speed; and keeping answers in memory until they're used, as iOS tells only once.
