---
date: 2026-12-16
issue: 160
status: accepted
---

# Compress a video only past 100 MB, and never cut it

**Decision:** A video up to 100 MB (100,000,000 bytes) goes as it was filmed. A larger one is compressed to just under that, with the best of these that its length allows. Past the last one, the capture fails with `videoTooLong`, and its file is kept.

| Size | Needs at least | So it's for videos up to about |
|---|---|---|
| 1080p, HEVC | 9 Mbit/s | 1 min 20 s |
| 720p | 2 Mbit/s | 6 min |
| 540p | 1 Mbit/s | 12 min |

**Why:**

- **100 MB:** Buffer takes 1 GB per video, but only 100 MB in one request. More needs uploads in parts, which 1.2 leaves out. Its guide counts file sizes in binary units but doesn't say so for this limit, so this is the smaller reading.
- **Aiming for a size:** the presets on their own use 5 to 9 Mbit/s, so anything past 3 minutes would fail. `AVAssetExportSession.fileLengthLimit` lowers the quality instead. As nothing promises it won't stop early, a result that's shorter than the original is refused.
- **Deciding by length first:** compressing takes minutes, and a video that can't fit fails at once.

**If iOS stops it,** as it can in the background, the error is `interrupted` and not a failure. Nothing half-done is kept, and the capture stays pending, so the next run starts again.

**Pictures over 10 MB** become a JPEG at full size, and only get smaller if that's still too much. **A GIF over 15 MB** fails with `mediaTooLarge`, as fitting one means dropping frames or colors.
