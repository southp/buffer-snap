# Screenshots

```sh
just store-screenshots          # English
just store-screenshots zh-Hant  # Traditional Chinese
```

Each builds the app, then saves that language's screenshots, at both sizes, in `build/store-screenshots/<language>/`.
Upload them in App Store Connect → the version page → that language → **Previews and Screenshots** → iPhone, in the order
of their file names. Run one at a time: both use the same simulators.

## Sizes

Checked against Apple's
[screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
on November 8, 2026:

| Folder | App Store Connect's slot | Simulator | Pixels | Needed? |
|---|---|---|---|---|
| `6.3-inch/` | iPhone with Dynamic Island (medium display) | iPhone 17 Pro | 1206×2622 | **Required** |
| `6.9-inch/` | iPhone with Dynamic Island (large display) | iPhone 17 Pro Max | 1320×2868 | Recommended. Without it, App Store Connect scales the 6.5" slot's |

The 6.5" slot (iPhone with Face ID, large display) is required only when no 6.9" screenshots are given, so uploading
the 6.9" ones covers it. App Store Connect scales these down for every smaller iPhone. iPhone Duo screenshots become
required for builds on the iOS 27.1 SDK or later from April 2027, not yet.

## What each one shows

| File | Shows | Taken from |
|---|---|---|
| `1-captures.png` | The capture list: three pictures and the words about them, waiting to go as one idea, then a video and words that were sent as one. The account's picture is on the chip | The app on the simulator, with sample captures |
| `2-guide.png` | "How to Capture": say it, snap it or share it, and that pictures and words become one idea | The app on the simulator |
| `3-dictate.png` | "Press. Speak. Done.": the Live Activity listening, then saved | Snapshot-test renders on a plain background |
| `4-widget.png` | "One press away": the Dictate an Idea and Snap an Idea widgets | Snapshot-test renders on a plain background |
| `5-batching.png` | The batching setting | The app on the simulator |

- **The simulator can't show a Live Activity or a widget with real content,** so 3 and 4 put the snapshot tests'
  renders (`AppTests/__Snapshots__/DictationActivityViewTests/`, `WidgetViewTests/`) under a caption. They're
  the same SwiftUI views the iPhone draws. A real Lock Screen photo from an iPhone would be better if there's time.
- **There's no screenshot of the camera.** The simulator has none, so a Debug build draws a flat sun over a hill, which
  doesn't look like a camera. `2-guide.png` shows Snap It instead. A screenshot of the camera from a real iPhone would be
  a good one to add by hand.
- **The pictures in the list are drawings,** made for this: `docs/app-store/sample-pictures/`. They're nobody's photos, so
  there are no rights to clear. To change one, edit its SVG, or add one and name it in the recipe's `seed`.
- **The frame is Paper & Ink,** like the app: a caption on paper, in Caveat, or in bold PingFang TC for Chinese, with each
  render outlined in ink and given an ink offset shadow. Caveat and Inter are the app's own font files from
  `Shared/Fonts/`.
- **The app runs its Debug build** with `-mockAuth signedIn`, so it's past sign-in without a Buffer account, and with
  the mocked Buffer that goes with it, so nothing is sent anywhere. Sample captures are written into the App Group
  file before launch, dated from the moment it runs.
- **The account is made up too:** the chip shows the mocked account's picture, a sun over a hill drawn on the device
  (`MockAvatarPicture`). The recipe finds the chip by its label, "Account: Ada Lovelace" (its `chip`; the
  name is from `BufferAccount.mock`): if the mocked name changes, change `chip` too.
- **Each size has its own simulator** (`iPhone 17 Pro Max (worktree: …)` in a worktree), in light mode, in the language
  asked for, with full bars and the status bar showing the real time, so it agrees with the list's "Sends at".
- PNGs have no alpha channel, which App Store Connect rejects.

## Retaking them

Run the command again after any change to what these screens show, such as #46's list and empty state. Captions and the
sample captures' words are at the top of the `store-screenshots` recipe in `justfile`, per language, and the captures
themselves in its `seed` function. The buttons it taps are looked up in `Shared/Localizable.xcstrings`.

The recipe needs Google Chrome and ffmpeg, as `just app-icon` does, and AXe to tap through the app: the one
XcodeBuildMCP bundles (`App/CLAUDE.md`), or `brew install cameroncooke/axe/axe`. Right after a simulator's first boot,
AXe can time out: the recipe retries, and running it again works once the machine settles.

The README shows the 6.3" ones too, scaled down in `docs/screenshots/`. Refresh them after a retake:

```sh
for f in build/store-screenshots/en/6.3-inch/*.png; do sips -Z 1200 "$f" --out docs/screenshots/; done
```
