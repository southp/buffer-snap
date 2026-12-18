---
date: 2026-12-18
issue: 189
status: accepted
---

# Show one status for an idea made of several captures

**Decision:** A batch of several captures shows one status pill, Pending, Submitted or Failed, in its header, and its rows show none. It comes from `CaptureBatch.status`, which follows the batch's state: pending while it's open or closed, then submitted or failed, and no pill when there's nothing to send. A single capture keeps the pill on its row, and its header is unchanged. VoiceOver reads the status once, with the header's text. This adds to `163-say-one-idea-before-its-sent.md` and doesn't replace it.

**Why:** A batch reaches Buffer as one idea, so it succeeds or fails as a whole, and a pill on each row only repeated that: one idea showed three statuses. The state already gives a batch one status even if its captures ever disagree (pending wins, then failed), so the header can't show something the batch isn't doing.

Rejected: one row for the whole batch, for 163's reason: Delete works on one capture (`45-resend-and-delete.md`), so the rows stay. Rejected too: changing what the header says, such as "One idea" for "Sent as one idea". The words already say what became of the idea, and the pill only adds its color.
