---
date: 2026-12-16
issue: 171
status: accepted
---

# A share of more files than one idea holds becomes several captures

**Decision:** An inbox entry becomes one capture for each 10 files (`CaptureBatch.maxAttachments`), in the order they were added. The first capture has the entry's ID, and the others an ID worked out from that and their number. They're made a millisecond apart, and saved in one write.

**Why:** The owner's choice on 2026-12-16, over refusing the share or dropping files. `159-ten-attachments-per-idea.md` never divides a capture, so it has to happen before there is one.

- **IDs that can be worked out:** after a crash, the app has to recognize every capture that's already saved, not only the first.
- **A millisecond apart:** with the same time, their order would be left to sorting. It's too little for a dictation to fall in between.
- **Nothing marks them as belonging together:** every part but the last is full, so the batching rules can't join two of them. The last one can still take the words dictated just after.
- **One write:** `CaptureStore.add(_:)` takes a list, so a crash can't leave half a share in the store.

Rejected: closing each part into a batch of its own, which would keep a picture and the words about it apart.
