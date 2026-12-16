---
date: 2026-12-16
issue: 159
status: accepted
---

# Put at most 10 attachments in one idea, and split between captures

**Decision:** `CaptureBatch.maxAttachments` is 10. A capture whose pictures and videos would take an open batch past that starts the next batch instead, and whatever comes after joins that one. Nothing is refused, and one capture is never divided.

**Why:** Buffer's API doesn't enforce a limit: it took an idea with 30 pictures (#158). Its help center gives 10 per idea, though, and networks have limits of their own, so a longer idea would be one that's hard to use in Buffer Create. A picture, a GIF and a video can share an idea, so they count together.

Splitting between captures keeps what was shot or shared together in one idea. The split is worked out from the captures each time, like the rest of an open batch (`45-batch-membership.md`). Closing one half doesn't move the other, and a closed batch keeps its `batchID`, so a retry sends the same idea even if the limit changes later.

Rejected: failing the batch, which asks someone to fix what the app can; and no limit, as the API allows today, which leaves ideas that Buffer's own app wouldn't make.
