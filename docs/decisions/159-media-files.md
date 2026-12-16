---
date: 2026-12-16
issue: 159
status: accepted
---

# Keep media in the app's own container, with one clean-up

**Decision:** `FileMediaStore` copies each picture and video into `CaptureMedia/` in the app's own Application Support, under a name of its own, with a small thumbnail next to it. A capture names its files. `MediaCleaningCaptureStore` deletes every file that no capture needs, after each delete, clear and send, and at launch. An unsent capture needs everything, and a sent one only its thumbnails. Nothing is saved to Photos.

**Why:**

- **Application Support, not the App Group:** only the app reads these. What the share extension writes goes through an inbox first (#171).
- **In backups:** `captures-v2.json` is backed up, so leaving the files out would restore captures whose pictures are gone. Losing an idea is the one thing this app mustn't do. It costs little, as full-size files go once they're sent. The account's picture is left out (`108-avatar-from-buffers-s3.md`) because it can be downloaded again.
- **Readable after first unlock:** a background refresh sends on a locked phone.
- **One clean-up, not a delete per place:** captures go in four ways (Delete, Clear Submitted, the limit of 500, and a send, which needs only part of the files). Comparing files with captures covers them all, and a crash between the two writes.
- **Copied, not moved:** whoever made the file deletes it once the capture is saved, so a crash in between leaves the original. On the same volume a copy is a clone, which takes no time or space.
- **Not saved to Photos** (the owner, 2026-12-16): it takes another permission prompt. Once an idea is sent, Buffer has the only full-size copy.

**What keeps the clean-up from deleting too much:**

- A file that was just added has no capture yet, so it's out of reach until `claim(_:)`. That's kept in memory: after a relaunch, such a file belongs to a capture that was never saved.
- It lists the files before it reads the captures. The other way round, a capture saved in between would look like it had none.
- If the captures can't be read, it deletes nothing. If the app can't open the App Group and keeps captures in memory (`46-in-memory-fallback-stays-silent.md`), the media is in memory too, so an empty list never meets a full folder.

**Privacy manifest:** the store asks for a file's size through `URLResourceValues.fileSize`, which isn't on Apple's required-reason list, and reads no timestamps. `nm` on the Release binaries shows none of the symbols `47-privacy-manifest.md` checks for, so the manifests don't change.

Rejected: deleting files where each capture is removed, which a new way of removing one would forget; and keeping full-size files after sending, which would fill an iPhone with copies of what's in Buffer.
