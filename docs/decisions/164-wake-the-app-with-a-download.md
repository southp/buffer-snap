---
date: 2026-12-16
issue: 164
status: accepted
---

# Start the app after a share with a tiny download

**Decision:** Once a share is saved, the extension hands iOS a background download of a small text file on BufSnap's own site, `https://southp.github.io/buffer-snap/wake.txt`, to start 20 seconds later. By then the extension is suspended, so iOS starts the app in the background to tell it that the download ended. The app takes the share in and asks for a background refresh at the end of the batching window, as after a dictation. What was downloaded, and whether it worked, doesn't matter.

This supersedes `164-the-extension-never-sends.md`, which left a share waiting until something else started the app. The rest of it stands: the extension only saves, and the app sends. It never signs in, reads the tokens, touches the captures or talks to Buffer.

**Why a download:** on an iPhone 16 Pro with iOS 27.2.1 (#170), iOS refused a `BGAppRefreshTaskRequest` from the extension. A background `URLSession` that the extension starts is the way Apple documents: if the extension isn't running when it ends, iOS starts the app.

**Why 20 seconds later:** the extension runs for a second or two after its sheet closes, and the file takes no longer than that. If it ended in that time, iOS told the extension, and the app wasn't started. When it ended later, as it did after Airplane Mode, iOS started the app at once. `earliestBeginDate` waits without ending the extension by `exit(0)`, which also worked, but ends a process that is iOS's to manage.

**How it's kept apart and tidy:**

- **Each download has a session of its own.** Two processes must never use one at once. The identifiers share a prefix that the uploads' session (`161-background-uploads.md`) doesn't have, and the app goes by that.
- **Several shares in a row start one,** as the app takes in everything that's there. Only if the one that's waiting would start within 10 seconds is there another, because the extension may still be busy with this share by then. The extension only remembers it, so once iOS has ended its process, the next share starts another. That costs one short start of the app, which isn't worth a file to prevent.
- **It's asked for again when the sheet closes.** "Not all saved" stays until someone closes it, and the first download can end in that time.
- **The app connects to the session, hears the end of it and invalidates it,** for at most 5 seconds and without holding up the share.
- **Nothing waits for it and nothing can go wrong with it.** The share is in the inbox before it starts, and the sheet says the same either way.

**What the site learns:** that some iPhone running BufSnap asked for a file, when, and from which network address. GitHub hosts the site, and may keep such logs. There's no query, no cookie and no identifier in the request, and it's the same for everyone: the default headers would also have given away iOS's version and the languages someone reads, so `User-Agent` and `Accept-Language` are fixed. It's a file of our own rather than some page elsewhere, so nobody else learns even that. The privacy policy says all this.

**Not declared as collected:** BufSnap has no access to those logs, and nothing in them says who shared or what. The share extension now links `URLSession`, which isn't on Apple's required-reason list, so its privacy manifest stays as `164-privacy-manifest.md` set it.

**What this can't promise:** iOS decides.

| Case | What to expect |
|---|---|
| Offline | The download waits for a connection, for up to a day, and the app is started then. Seen on an iPhone |
| The refresh at the end of the window | Two on an iPhone were 2.5 and 3 minutes late. Nothing promises that |
| Low Power Mode, or after a force-quit | Not known. The share may wait until BufSnap is opened |
| The delay itself | Only seen to work on a simulator so far. TestFlight has to show it on an iPhone |

Rejected: starting the download at the end of the batching window, so that one wake-up does everything, as a share would then depend on one late event instead of being taken in early; and opening the app after each share, which takes someone out of the app they're in.
