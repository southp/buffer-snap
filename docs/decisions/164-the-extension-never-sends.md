---
date: 2026-12-16
issue: 164
status: superseded
superseded_by: 164-wake-the-app-with-a-download.md
---

# The share extension only saves, and the app sends

**Decision:** The extension writes to the inbox and closes. The app takes the share in, batches it and sends it, as it does with everything else. The extension doesn't sign in, read the tokens, touch the captures or go online.

**Why:**

- **One refresher:** Buffer's refresh tokens work once, and using one twice ends the session (`43-single-use-refresh-tokens.md`). An extension is a second process, with a token that may be due.
- **One writer:** the captures file has no lock, because only the app writes it (`46-no-file-coordination.md`).
- **Batches:** a picture and the words dictated just after it are one idea, so nothing can go before the window has ended. The extension is long gone by then.
- **Quick, and the same everywhere:** saving takes a moment, and works signed out and in Airplane Mode. Removing the location and compressing a video take far longer, and more memory than an extension gets.

**What it costs: someone has to start the app.** A share goes the next time the app runs: when it's opened, at a background refresh that the app had asked for before, or when a dictation wakes it. An extension can't start its app, and on an iPhone, iOS refuses a `BGAppRefreshTaskRequest` from a share extension (`BGTaskSchedulerErrorDomain` 3, #170), so there's none in it. `ShareWakeUp` is the one place for whatever #170 finds to work, and does nothing until then.

Rejected: sending from the extension with a token of its own, which is another sign-in for the same account; and opening the app after each share, which takes someone out of the app they're in.
