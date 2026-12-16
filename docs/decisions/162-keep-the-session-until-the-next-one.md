---
date: 2026-12-16
issue: 162
status: accepted
---

# Signing in again keeps the session there is until the next one is saved

**Decision:** `AppModel.signInAgain()` runs the same sign-in as `signIn()` while someone is signed in. The old session stays in use until the new one is in the Keychain. Meanwhile the queue is paused (`SubmissionQueue.pauseSending()`), and what waits is held as at any sign-in.

**How it can end:**

| Buffer's page ends with | Session | What was held |
|---|---|---|
| A new session | The new one, for whichever account that is | Asked about: "Send N ideas to *name*?" |
| Cancelled, refused, or any failure up to the Keychain write | The old one, untouched | Waits again, and goes |
| The old session ended meanwhile, and no new one | None, and the list says Buffer ended it | Waits for a sign-in |
| A sign-out, while Buffer was still answering | None. The answer is dropped | Waits for a sign-in |

**Why:**

- **Signing out first would be simpler, but a cancel would then cost the session.** The only copy of a working refresh token would be gone because someone changed their mind.
- **`OAuthAuthService.signIn()` reads nothing of the old session and writes only at its end.** So a refresh that's under way finishes as usual, and its new refresh token stays if the sign-in fails. If the sign-in works, the refresh's result is dropped (`43-single-use-refresh-tokens.md`).
- **The hold alone isn't enough here.** Signed out, there's no token to send with. Signed in, something dictated with Buffer's page open would go with the old session. So the queue itself starts nothing until the sign-in is over. A request that was already on its way isn't called back.
- **Only what this sign-in held is released if it fails.** Releasing everything, as `68-ideas-at-sign-in.md` does when nobody is signed in, would send what someone said "Not Now" about, as there's a session to send it with.
- **It's a sign-in like any other once it works.** The page doesn't say whose account it was, so the account is forgotten, uploads start over and everything that waited is asked about, also for the same account.

**What it costs:** if iOS ends the app while Buffer's page is open, such as when someone is in Mail for Buffer's link, what was held stays held, with Resend. The app can't know whether the new session was saved just before, and so whose it is.

Rejected: comparing accounts to skip the question, as the name is only a label and Buffer may not answer; and asking only for the missing permission, which Buffer's sign-in doesn't offer.
