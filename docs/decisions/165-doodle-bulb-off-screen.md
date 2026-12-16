---
date: 2026-12-16
issue: 165
status: accepted
---

# Off screen, the app is the Doodle Bulb on paper

**Decision:** While the app is in the background, the icon's bulb on paper covers all of it. The launch screen is the same picture. The cover goes before the app is on screen again.

**Why a cover at all:** iOS takes a picture of an app as it leaves the screen, and shows it while the app starts. That was the list, so a press of Snap an Idea from a cold start showed the list for about half a second on the simulator, and then the camera. It was also out of date: it had an account that wasn't signed in any more. Nothing tells iOS which picture to use for which start, so the one it has needs to be right for both.

**Why the bulb** (the owner's choice, 2026-12-16): the same picture is BufSnap's card in the app switcher. The bulb looks intended there, where plain paper could look broken.

**What it costs:** there's no glance at the list in the app switcher. That also keeps ideas private there.

**How:**

- **The top view of the app's window,** not a SwiftUI overlay. A sheet is drawn above all that SwiftUI could put over the list, so it would still be in the picture.
- **In UIKit,** which has it drawn by the time iOS takes the picture. A text in a SwiftUI overlay was missing from it.
- **The launch screen** has the same color and image, in the same place, so nothing moves from one to the other. A first launch, with no picture yet, looks like any other. It follows the iPhone's appearance, also if BufSnap is set to Light or Dark, as iOS draws it before the app runs.
- **One drawing:** `just splash-bulb` copies the bulb out of `docs/design/app-icon.svg`, with the icon's own change of color for dark.

Rejected: plain paper, for the reason above; a window of its own, which wasn't in iOS's picture on the simulator; no cover, which brings the list back in front of the camera; and `ignoreSnapshotOnNextApplicationLaunch()`. On the iOS 27.2 simulator that kept iOS from taking a new picture, and then the one from before was shown.
