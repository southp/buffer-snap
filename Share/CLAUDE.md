# Share (the share extension)

Notes for working on the `BufferSnapShare` extension, which saves pictures and videos from other apps' share sheets.
Repo-wide rules are in the root `CLAUDE.md`; the data flow is in [`docs/architecture.md`](../docs/architecture.md).

## What goes where

| File | What it does |
|---|---|
| `ShareViewController` | Starts the session, keeps the sheet up while it saves, and closes it |
| `ShareView` | Draws a `ShareSession.Phase`. Every text someone reads is here |
| `ShareWakeUp` | Has iOS start the app after a share, through `WakeUpDownloads` |
| `BufferSnapInbox`, in `Packages/BufferSnapCore` | Everything else: which format to ask for, copying, the order, what counts as saved |

Keep it that way: what's in `BufferSnapInbox` is tested on macOS in seconds, and nothing here can be.

## Rules

- **Never link the `BufferSnapCore` product, or compile all of `Shared/`.** Only `BufferSnapInbox`, the theme and
  the String Catalog, so that
  nothing which signs in, talks to Buffer or writes the captures is even in the binary
  (`docs/decisions/164-the-extension-links-only-the-inbox.md`, `164-wake-the-app-with-a-download.md`).
- **Never say "Saved" unless every file is whole in the inbox and its entry is complete**
  (`docs/decisions/164-what-a-share-says.md`).
- **The one thing it asks the internet for is `WakeUpDownload.address`,** a file of our own, so that iOS starts the app.
  Never put anything about the person or the share in that request. If it changes, so does what
  `site/privacy/index.html` says about it.
- **Nothing may wait for that download, or depend on it.** Ask for it only once the share is saved.
- **Never load a video into memory or decode a picture.** iOS ends an extension that takes too much, without a word. The
  one exception is a picture that was never a file, which comes as a `UIImage`.
- **Never log a file's name,** nor an error as it is: log its domain and code (`Logger.share(_:_:)`).
- **After a change, check what a Release build links** (`docs/decisions/164-privacy-manifest.md`), as this bundle has a
  privacy manifest of its own.

## Gotchas

- **The sheet's size is iOS's.** It ignores the detents that are set here.
- **A file only exists until its callback returns,** so it's copied in there, and the inbox's writer isn't `async`.
- **iOS notices a changed activation rule late.** After installing, give it a few seconds before judging one.
- **`just deploy` signs each extension with its entitlements** and stops at one it doesn't know. Without the App Group
  there's no inbox, and every share says "Not saved".

## Seeing it run

`AppTests/ShareViewTests.swift` snapshots every state. For the real thing, `just run`, then share from Photos. AXe doesn't
see what's in a share sheet or in this extension, so take a screenshot and tap by position:
`axe touch -x 153 -y 636 --down --up --delay 0.1 --udid "$UDID"`. `xcrun simctl addmedia "$UDID" <files>` adds pictures,
videos, and a Live Photo if its two files are named together.

Photos' own sheet is the normal case. For the others (an item that never loads, one that fails, a `UIImage`, a link
along with a picture), write a small throwaway app that puts them in a `UIActivityViewController`.

**The wake-up** can be seen on the simulator too, with one difference: it never suspends an extension, which then hears
the end of the download itself. So end its process once the sheet has closed. About 20 seconds after the share, iOS
starts the app:

```sh
UDID="$(just _sim-udid)"
pkill -9 -f "$UDID.*BufferSnapShare.appex"
xcrun simctl spawn "$UDID" log stream --level info --predicate 'subsystem == "me.southp.buffersnap"'
```

When iOS really starts the app, and how late, only an iPhone shows.

What ends up in the inbox:

```sh
UDID="$(just _sim-udid)"
ls -R "$(xcrun simctl get_app_container "$UDID" me.southp.buffersnap group.me.southp.buffersnap)/MediaInbox"
```
