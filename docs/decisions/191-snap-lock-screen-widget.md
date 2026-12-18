---
date: 2026-12-18
issue: 191
status: accepted
---

# Snap an Idea is a Lock Screen widget too

**Decision:** `SnapWidget` adds the `accessoryCircular` family, so "Snap an Idea" can sit in the Lock Screen's row
under the clock. Its face, `SnapLockScreenView`, is the `bufsnap.snap` symbol on the system's round backdrop
(`AccessoryWidgetBackground`), and a `Button(intent: SnapIdeaIntent())`. A tap reaches the camera in one of two ways,
and the app takes either:

- **The intent runs**, as for the control and the Home Screen widget.
- **iOS only opens the app**, with an `NSUserActivity` whose type is the widget's kind, `SnapWidget`, and whose
  `WidgetCenter.UserInfoKey.kind` says so too. `SnapWidgetActivity` opens the camera from that, only for that kind.

This supersedes the part of `81-only-the-dictate-widget.md` that leaves BufSnap without a Lock Screen widget. Dictate
an Idea still has none: a dictation is pointless if the tap only opens the app.

**Why:** The owner's feedback while testing 1.2: Snap an Idea should also be one tap from the row under the clock, beside
its control in the bottom buttons. Decision 81 dropped the Lock Screen widget because on an iPhone a tap only opened the
app. Snap opens the app anyway, so that's no reason here, as long as the app opens on the camera, with no list first
(`165-camera-from-the-control.md`).

- **The activity, not a URL.** `165-camera-from-the-control.md` rejected a URL, which any other app could open too.
  Only iOS puts a widget's kind in the activity of a widget tap. `41-lock-screen-widget-url.md` rejected the activity
  because Apple doesn't document its type; on the iOS 27.2 simulator it's the widget's kind, so the app listens for
  that, and checks the kind in it too.
- **Both paths log which one fired** (subsystem `me.southp.buffersnap`, category `snapIdea`), so one test on an
  iPhone shows which one runs there.

**What the simulator showed (iOS 27.2):** a tap on the Lock Screen face never ran the intent. The app opened with the
activity, and the camera was the first thing shown after the launch screen's Doodle Bulb, from a cold start and from
the background, with no microphone prompt over it. The simulator can't lock, so that was its Lock Screen while unlocked.

**Not verified on an iPhone yet:** whether a tap on a locked iPhone opens the app, with the activity, once it's
unlocked, from a cold start and from the background. If neither path reaches the camera there, the widget goes
(#191 says to stop and report first).

Rejected: `widgetURL` with a `buffersnap://` link (any app could open it), and a face without a button, which would
leave the activity as the only path, before an iPhone has shown which one works.
