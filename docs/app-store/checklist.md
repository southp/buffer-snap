# Submitting to the App Store

What's left for the owner, in order. Everything to paste is in the files linked from each step.

**Deadlines:** submit by **Nov 10**, so a rejection still leaves time. Live by **Nov 13, 11:59 PM PT** for Buffer
Commit. Review usually takes a day or two.

## Before App Store Connect

1. **Check the newest `1.0` build on TestFlight.** Each merge to `main` uploads one.
2. **Retake the screenshots** after any change to what they show: `just store-screenshots`
   ([screenshots.md](screenshots.md)).
3. **Check the pages are live:** <https://southp.github.io/buffer-snap/privacy/> and
   <https://southp.github.io/buffer-snap/support/>.
4. **Make the demo Buffer account:** password sign-in, no two-factor, one organization, a plan with Ideas. Sign in to it
   once from the TestFlight build and dictate one idea from the control.
5. **Link the privacy policy from Buffer's app client** settings, if it isn't already.

## In App Store Connect

6. **App Information:** name, subtitle, category, privacy policy URL ([listing.md](listing.md)). The warning there
   records the risk the name carries.
7. **Age Rating** → Edit: [age-rating.md](age-rating.md). Expect 4+.
8. **Pricing and Availability:** Free, all countries or the ones you want.
9. **App Privacy:** [app-privacy.md](app-privacy.md), then **Publish**.
10. **The 1.0 version page:**
    - Screenshots: `6.3-inch/` and `6.9-inch/`, in file-name order.
    - Promotional text, description, keywords, support URL, marketing URL, copyright: [listing.md](listing.md).
    - **Build:** pick the newest `1.0` build. Export compliance is already answered
      ([export-compliance.md](export-compliance.md)).
    - **App Review Information:** sign-in, contact and notes: [app-review-notes.md](app-review-notes.md).
    - **Version release:** "Automatically release this version", so it goes live as soon as it's approved.
11. **Add for Review**, then **Submit to App Review**.

## After approval

12. Check it's live, and copy the public link (`https://apps.apple.com/app/id<app ID>`) into the Buffer Commit entry.
13. Raise `MARKETING_VERSION` in `project.yml` before the next merge: App Store Connect refuses more 1.0 builds once
    1.0 is approved ([47-version-1-0.md](../decisions/47-version-1-0.md)).

## If it's rejected

Read the reason in App Store Connect → **App Review**, fix, merge, and pick the new build. Answers to the usual
questions about the `audio` background mode and the demo account are in [app-review-notes.md](app-review-notes.md).

## Submitting an update

From 1.1 on, only these steps apply. Age rating, pricing and export compliance carry over, and so does App Information,
unless [listing.md](listing.md) has a new subtitle.

1. **Smoke-test the newest build on TestFlight** on a real iPhone: dictate from the control with the app closed, sign
   in, snap a picture, hold the shutter for a clip, share a picture, and check that each reaches Buffer. Also open the
   camera from both Snap an Idea widgets: on the Home Screen, and under the clock of a locked iPhone. **For 1.2.1,** use it
   in Traditional Chinese too: read the wording, the permission prompts and the names in Control Center and the widget
   gallery, and dictate in Mandarin.
2. **Retake the screenshots** if what they show changed: `just store-screenshots`, and `just store-screenshots zh-Hant`
   for the Chinese ones ([screenshots.md](screenshots.md)).
3. **Sign in to the demo Buffer account** once from that build, and send a picture
   ([app-review-notes.md](app-review-notes.md)). Then check that the pages in step 3 at the top are up to date.
4. **App Store Connect → BufSnap → + (next to iOS App) → the new version number.** It must match `MARKETING_VERSION`.
5. **On the new version page:**
   - **What's New in This Version**, and the description, keywords and promotional text if they changed:
     [listing.md](listing.md).
   - **Traditional Chinese:** **1.2.1 adds it.** Choose Chinese (Traditional) in the language menu, here and in App
     Information, and paste everything under "Traditional Chinese" in [listing.md](listing.md), with its own screenshots.
     From then on, What's New is needed in both languages.
   - **Screenshots:** replace them only if step 2 retook them.
   - **Build:** pick the newest build of that version.
   - **App Review Information → Notes:** paste [app-review-notes.md](app-review-notes.md)'s, in case they changed.
     The demo account's sign-in carries over.
   - **Version release:** "Automatically release this version".
6. **App Privacy:** change and **Publish** only if [app-privacy.md](app-privacy.md) changed. **1.2.1 only adds
   the Traditional Chinese privacy policy URL,** and no answers change. Publishing takes effect at once, so do it right
   before step 7.
7. **Add for Review**, then **Submit to App Review**.
8. **Once it's live,** raise `MARKETING_VERSION` in `project.yml` before the next merge: App Store Connect refuses more
   builds of a version once it's approved.
