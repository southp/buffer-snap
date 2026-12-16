---
date: 2026-12-16
issue: 165
status: accepted
---

# The camera screen is a viewfinder, a strip and one row of buttons

**Decision:** Paper & Ink around a plain viewfinder in the shape of the pictures it takes (3:4), so what's in it is what's in the picture. Under it: one line of text, the strip of pictures, and a row with the flash, the side, the shutter and Done, all within reach of one thumb.

- **Tapping a picture asks before removing it.** The strip sits right above the shutter and there's no undo, so a slip of the thumb would lose a picture for good.
- **The flash is Auto, On or Off,** as in the Camera app, and starts on Auto. There's no zoom, timer or other mode.
- **The back camera is the one that combines the most lenses,** so iOS changes to the ultra wide one for a close-up. Those start on their widest lens, so the app zooms to 1×, where the Camera app starts.
- **Pictures are HEIC,** half the size of a JPEG and so quicker to upload. Buffer takes them (#158), and `FileMediaPreparer` makes a JPEG of one that's too large.
- **They have no location,** as the app never asks for it, and they aren't saved to Photos, which would take another permission (the owner's choice, 2026-12-16).
- **Text grows with Dynamic Type and the viewfinder gives up the room.** The row of buttons stops growing at xxxLarge, like a toolbar, or it wouldn't fit next to each other.

**On the simulator the camera is drawn.** `Camera` is a protocol in Core, `AppleCamera` is the iPhone's, and `MockCamera` stands in for it in tests and, in Debug, on the simulator, which has no camera. `-snapIdea YES` opens it at launch, and `-mockCamera refused` shows it refused. Only an iPhone can show that `AppleCamera` works.

Rejected: `UIImagePickerController` and the system's camera screen, which take one picture and ask "Use Photo?" each time; and a viewfinder that fills the screen, which shows more than the picture gets.
