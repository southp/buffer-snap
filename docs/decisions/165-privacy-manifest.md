---
date: 2026-12-16
issue: 165
status: superseded
superseded_by: 164-privacy-manifest.md
---

# Declare pictures as collected too, next to the captures' text

**Decision:** The app's privacy manifest and the App Privacy answers add **Photos or Videos**: linked to the user, not used for tracking, for App Functionality only. Everything else stays as `47-privacy-manifest.md` set it:

| Entry | App | Widget |
|---|---|---|
| `NSPrivacyTracking` | `false`, no tracking domains | `false`, no tracking domains |
| Required-reason APIs | `UserDefaults`, reason `CA92.1` | `UserDefaults`, reason `CA92.1` |
| Collected data | Other User Content, **Photos or Videos** | None |

**Why:** Snap an Idea is the first thing that sends pictures to Buffer. #47's reasoning for the text applies to them as it is: Buffer is an outside service that keeps them in the user's account, so declaring them is the safe side.

**Not declared: location.** The app never asks for it, and `PreparedMedia` proves that a picture has none before it's uploaded (`160-always-remove-location.md`).

**Required-reason APIs:** the camera adds none. `nm -u` on the Release binaries for iPhone still shows only `NSUserDefaults` of the symbols #47 checks for. Run that check again whenever a new framework or dependency comes in, and for the share extension (#164), which needs a manifest of its own.

**What stays on the iPhone isn't declared,** as it isn't collected: the copy of a picture without its location, the record of its upload, and the request iOS keeps, with its token, until the upload ends (`161-background-uploads.md`). The privacy policy says so.

**The privacy policy** also says that Buffer stores each picture at an address that anyone who has it can open (#158), as that's not what people expect of an idea in their account.
