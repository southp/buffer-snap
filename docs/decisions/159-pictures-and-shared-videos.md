---
date: 2026-12-16
issue: 159
status: superseded
superseded_by: 190-record-clips-in-snap.md
---

# Capture pictures, and take finished videos from the share sheet

**Decision:** 1.2 captures pictures and videos besides text. Pictures come from one camera session with a thumbnail strip, or from the share sheet. Videos come only from the share sheet, already recorded. Voice recordings stay dropped. One camera session or one share is one `Capture`, with a list of media.

**Why:** Buffer's API [takes media uploads](https://buffer.com/resources/api-media-uploads/) since Dec. 15, 2026, so pictures no longer wait for a hosting decision. `10-capture-kinds.md` dropped video for a second reason, which still holds: it's hard to control while capturing on the go. Sharing a finished clip avoids that, as the recording is already done.

One capture per session, not per picture, keeps a batch, its Resend and its Delete about what someone did, and a share of ten pictures is one row in the list rather than ten.

`Capture.Kind` stays `text` and `photo`: a capture's media says which of its files are videos, and one share can hold both.
