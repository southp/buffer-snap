---
date: 2026-12-18
issue: 187
status: accepted
---

# Snap an Idea is a Home Screen widget too

**Decision:** The widget extension adds `SnapWidget`, a `systemSmall` "Snap an Idea" widget next to "Dictate an Idea",
with the same face (`CaptureWidgetFace`) and the `bufsnap.snap` symbol. Its face is a `Button(intent: SnapIdeaIntent())`,
so it opens BufSnap on its camera exactly as the control does. The How to Capture guide and the support page give
Snap an Idea the Home Screen steps that Dictate an Idea has.

This supersedes the part of `165-camera-from-the-control.md` that says "It isn't a Home Screen widget yet", and the
part of `166-the-guide-starts-with-three-ways.md` that leaves the Home Screen out of Snap an Idea's page. The rest of
both stands: nothing in the app captures, and opening the app shows the list.

**Why:** The owner's feedback while testing 1.2 (#185): Dictate had a control and a widget while Snap had only the
control, so the two ways to capture started from different places. `81-only-the-dictate-widget.md` dropped a widget
because tapping it only opened the app, which is useless for a dictation. Snap has to open the app anyway, so that
reason doesn't apply.

- **The intent, not a URL**, as `165-camera-from-the-control.md` decided for the control: any other app could open a
  URL. A widget's `Button(intent:)` runs `SnapIdeaIntent` the same way as the control's press, so it shows the same
  thing first:
  - **iOS 26 and later:** the camera is the first thing shown. The intent's `.foreground(.deferred)` mode runs it in
    the app's process before the app comes to the screen.
  - **iOS 18 to 25:** iOS goes by `openAppWhenRun`, so it opens the app first and runs the intent after. The list can
    show for a moment before the camera, as it does for the control there.
- **Its face is apart from its configuration** (`SnapWidgetView` and `SnapWidget`), so a Lock Screen face (#191) is
  another view and another family, not a change to this one.

Rejected: a `systemMedium` widget with both buttons, which the gallery would show as a third near-identical widget, as
`81-only-the-dictate-widget.md` found for `SnapperWidget`.
