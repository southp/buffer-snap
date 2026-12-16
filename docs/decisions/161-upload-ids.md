---
date: 2026-12-16
issue: 161
status: accepted
---

# Every upload has an ID, and only the answer a file waits for is saved

**Decision:** Just before a file is sent, its capture gets the upload's ID (`CaptureMedia.uploadID`). An answer is saved only if a pending capture still has that ID, checked and written in one step by `CaptureStore.record(_:)`. A capture that changes status forgets its upload and asset IDs in the same write.

**Why:** An asset belongs to the Buffer account that uploaded it. Held at a sign-in, or resent, a capture must start over, or its pictures would fail for good in the next account (#161). Cancelling the uploads isn't enough, as one can finish just before it's cancelled, and its answer then arrives for a capture that's pending again.

| What could go wrong | What prevents it |
|---|---|
| An answer comes after the hold | The capture isn't pending, so it's dropped |
| It comes after "Send N ideas?" made the capture pending again | The hold removed the ID, so it's dropped |
| It comes after a relaunch, from an upload that went on without the app | The ID is in the captures file, so the app can tell |
| The app dies between the hold and forgetting the IDs | It's one write |
| An answer is lost, and the file goes again | The new upload has a new ID, and only that one counts |
| A failure belongs to an old upload | It's checked the same way, so it fails nothing |

The kind a file was prepared as is saved with the ID, as a file's name can be wrong about it, and Buffer refuses an idea that calls a video an image.

**What it costs:** one more write of the captures file per upload, and a file sent again after a Resend. Buffer deletes what's never attached after 7 days.

Rejected: a counter in memory that each hold raises, which a relaunch resets and which can't be checked in the same step as the write; and remembering each asset's account, which needs an account ID that nothing else does.
