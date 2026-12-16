---
date: 2026-12-16
issue: 162
status: accepted
---

# Ask for a new sign-in only while a picture waits for one

**Decision:** The list shows a row with "Sign in again" while Buffer has refused an upload for lack of the permission and a picture or video still waits. Nothing asks before that, at launch or after an update.

**Why:** Text needs nothing new, so most people who update never have to sign in again. Buffer's `403` is the only source (`161-uploads-apart-from-the-queue.md`). It's in memory, so after a relaunch the next upload finds out again.

- **Deleting the picture takes the row away,** even though the permission is still missing.
- **The words in a picture's batch wait with it,** so the row says that ideas with only text still send.
- **What's held at a sign-in counts as waiting for this,** or the row would go away while Buffer's page is open and come back after a cancel.
- **Nothing promises those captures go by themselves.** The sync status counts only what does, and says "Sends once you sign in again" with Sync now off if that's all there is. The batch's header shows no time and no Send now.
- **Someone who turns the permission down** is signed in without it. The row goes, and comes back once Buffer refuses a picture again.

Rejected: an alert, which interrupts someone for what can wait; and a row as soon as the app updates, which asks people who may never send a picture.
