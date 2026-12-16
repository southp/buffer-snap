---
date: 2026-12-16
issue: 163
status: accepted
---

# Load thumbnails a row at a time, and keep the last 120

**Decision:** `ThumbnailLoader`, next to the list's model, reads and decodes a row's thumbnails off the main thread when the row comes on screen, and shows them together. It keeps the 120 asked for last, decoded. A row that leaves the screen first stops loading. A tile's size depends only on the width of the row, so nothing moves when its picture arrives.

**Why:**

- **The list can hold 500 captures with ten pictures each.** A decoded thumbnail is up to about 400 KB, so keeping all of them could take 2 GB. 120 is at most about 50 MB, and a few times what fits on one screen. Scrolling back further reads a few small files again.
- **Decoded in Core, not by the view:** SwiftUI decodes an image made from data when it first draws it, on the main thread, which is what makes a list stutter.
- **A row at a time:** each change redraws every strip on screen, so ten pictures are one change instead of ten. It also looks calmer.
- **A missing one is looked for again** the next time its row shows. Until the first unlock after a restart the file is there but can't be read.

**When there's no thumbnail,** the tile keeps its place, with a picture symbol, or the play symbol if it's a video. While it loads, the tile is empty, so that symbol doesn't flash in a list that's fine.

Rejected: `AsyncImage`, which goes through `URLSession`, keeps nothing we can limit, and needs the files' URLs in a view; and loading every thumbnail with the captures, which costs the most in the longest list.
