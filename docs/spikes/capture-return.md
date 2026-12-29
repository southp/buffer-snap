# Spike: can Done return to where Snap an Idea started?

Tested for [#186](https://github.com/southp/buffer-snap/issues/186) on 2026-12-29, on an iPhone 16 Pro with iOS 27.2.1. The throwaway app, "Snap Spike", is on the `spike/capture-extension-return` branch, which was never pushed.

## Bottom line

**No, not with a Locked Camera Capture extension.** It fails both things #186 needs:

- **It doesn't open where it's needed.** From another app on an unlocked iPhone, Control Center and the Action button open the app, not the extension.
- **It can't close itself.** Its Done button either does nothing, or quits the extension and iOS starts it again.

The camera stays in the app. See [the decision](../decisions/186-keep-the-camera-in-the-app.md).

## Matrix

The app and the extension each showed their name in large letters. Every surface ran the same `CameraCaptureIntent`.

| # | iPhone | Pressed | Opened | Done with `dismiss()` | Done with `exit(0)` |
|---|---|---|---|---|---|
| 1 | Unlocked, in Safari | Control Center | App | | |
| 2 | Unlocked, in Safari | Action button | App | | |
| 3 | Unlocked, Home Screen | Widget | Extension | Nothing | A black flash, then the extension again |
| 4 | Face ID done, not swiped up | Lock Screen button | Extension | Nothing | Same |
| 5 | Locked | Lock Screen button | Extension | Nothing | Same |
| 6 | Locked | Control Center | Extension | Nothing | Same |
| 7 | Locked | Action button | Extension | Nothing | Same |

`LockedCameraCapture` has no call that closes the extension. It has one that opens the app, which is what #186 wants to avoid.

## What the evidence is

The matrix is what the tester saw. The log the test app kept agrees with it, but doesn't cover all of it:

- **Done** was logged once each way, in one launch on an unlocked iPhone. The other rows are the tester's notes.
- **Locked:** of six extension launches in the log, two read `LOCKED` and four `UNLOCKED`, where three locked presses were expected. The check notices a lock only after about 10 seconds, so one press may have come too early. The log can't say which.
- **The surface** isn't logged, so the log can't tie a launch to a press.

## Also learned

- **The camera runs** in the extension, locked and unlocked, with camera and microphone access carried over from the app.
- **Memory:** about 1,690 MB was free, before and after the camera started. No photo was being taken.

## Not tested

- **Photo and video in this extension.** No capture reached the log or the app. [The earlier spike](locked-capture.md) did take a photo in one. Whether a clip gets sound is still open, and is the first thing to test if shooting on a locked iPhone comes back.
- **The App Group.** The earlier spike found that the extension can't use it, so this one didn't try again.
- **iOS 18 to 26.**
