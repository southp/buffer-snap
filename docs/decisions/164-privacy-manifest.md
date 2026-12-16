---
date: 2026-12-16
issue: 164
status: accepted
---

# Photos or Videos covers what's shared too, and the share extension declares nothing

**Decision:** The share extension has a privacy manifest of its own, with nothing to declare in it. The app's manifest stays as `165-privacy-manifest.md` left it, as **Photos or Videos** already covers videos and what comes from other apps:

| Entry | App | Widget | Share extension |
|---|---|---|---|
| `NSPrivacyTracking` | `false`, no tracking domains | `false`, no tracking domains | `false`, no tracking domains |
| Required-reason APIs | `UserDefaults`, reason `CA92.1` | `UserDefaults`, reason `CA92.1` | None |
| Collected data | Other User Content, Photos or Videos | None | None |

The App Privacy answers and the privacy policy now name videos, and pictures and videos from other apps. Why pictures and text are declared, and what isn't because it stays on the iPhone, is still as in `165-privacy-manifest.md` and `47-privacy-manifest.md`.

**Why the extension declares no collected data:** it keeps what's shared on the iPhone, in the inbox. It's the app that sends it, so it's the app that declares it.

**Required-reason APIs:** `nm -u` on the Release binaries for iPhone shows only `NSUserDefaults` of the symbols that #47 checks for, in the app and the widget. The share extension has none of them, as it links only the inbox (`164-the-extension-links-only-the-inbox.md`). Run the check again whenever a new framework or dependency comes in:

```sh
nm -u <BufferSnap.app>/BufferSnap
nm -u <BufferSnap.app>/PlugIns/BufferSnapWidget.appex/BufferSnapWidget
nm -u <BufferSnap.app>/PlugIns/BufferSnapShare.appex/BufferSnapShare
```

Rejected: leaving out the share extension's manifest, since it has nothing to declare. An empty one says that someone checked, and is where an entry goes if that changes.
