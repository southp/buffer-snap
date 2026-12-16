---
date: 2026-12-16
issue: 160
status: accepted
---

# Always remove the location, and prove it's gone

**Decision:** Every picture and video is copied without its location before it's uploaded, with no setting to keep it. The copy is read back, and unless that shows there's no location in it, the capture fails with `locationNotRemoved`. The uploader takes a `PreparedMedia`, which only that check can make.

**Why:** Buffer keeps the location, even through its own conversions, and anyone with a file's link can open it (#158). So this is the only thing between where someone was and a public file. Rejected: a setting, which would be one more way to publish a home address by accident.

**Why check, rather than trust the API:** it reports success either way. `kCGImageMetadataShouldExcludeGPS`, with `CGImageDestinationCopyImageSource` on macOS 27:

| Format | What it did |
|---|---|
| JPEG | Removed the location, and the orientation with it, so the picture would be on its side |
| HEIC, PNG | Nothing. The copy kept its location |
| Gain map in a JPEG or HEIC | Copying keeps its metadata, location included |

**How each format goes:**

| Format | Copy | If the check still finds a location |
|---|---|---|
| JPEG, HEIC | Same encoded picture, with all metadata replaced by the orientation | Encoded again as a JPEG, at full size |
| PNG | Same pixels, encoded again as a PNG. An animated one keeps only its main frame | The same |
| WebP, AVIF | The same file, as ImageIO can't change its metadata | The same |
| GIF | Same frames and timing. Notes and XMP are left out, by our own code, as ImageIO would encode the animation again | Fails |
| Video | Same frames and sound, in a new file with no other tracks and no metadata | Fails |

All metadata goes, not just the location, as a name like a city's can be in many fields. The colors stay, as they're part of the picture.

A video isn't just filtered with `AVMetadataItemFilter.forSharing()`: an iPhone adds tracks of timed metadata, and other cameras put coordinates in subtitles. Only video and sound tracks are copied.

**What the check reads:** EXIF, XMP and IPTC of every image in the file, and a video's metadata for the file and for each track, through Apple's frameworks. Then the bytes, for what those don't show: a gain map's metadata, or a video after the end of a picture. A name that only looks like a place counts as one, as the cost is a JPEG instead of a HEIC.

**What it can't see:** a location that's in the picture itself, such as a street sign, or that a camera hid inside the encoded frames.
