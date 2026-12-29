# App Privacy answers

App Store Connect → the app → **App Privacy**. These match the app's privacy manifest (`App/PrivacyInfo.xcprivacy`) and
the [privacy policy](https://southp.github.io/buffer-snap/privacy/). Why each one:
[`164-privacy-manifest.md`](../decisions/164-privacy-manifest.md).

## What to change for 1.2.1

**Nothing.** Add the Traditional Chinese privacy policy URL below, and leave the data types as they are.

## What changed for 1.2

**One new data type: Photos or Videos.** Everything else stays as it is in App Store Connect.

1. **App Privacy → Data Types → Edit.** Under **User Content**, tick **Photos or Videos**. Leave **Other User Content**
   ticked, and everything else unticked, Audio Data too: a clip's sound is part of its video. Save.
2. **Set up Photos or Videos:**
   - How it's used: tick only **App Functionality**
   - Linked to the user's identity: **Yes**
   - Used for tracking: **No**
3. Check that **Other User Content** still has the same three answers.
4. **Publish.** It changes the product page at once, not when 1.2 goes live, so do it just before submitting. Until 1.2 is
   live, the page then says a little more than 1.1.1 does, which is fine.

The sections below have every answer, and why.

## Privacy Policy URL

```
https://southp.github.io/buffer-snap/privacy/
```

Traditional Chinese, from 1.2.1:

```
https://southp.github.io/buffer-snap/zh-Hant/privacy/
```

## Data collection

**"Do you or your third-party partners collect data from this app?"** → **Yes, we collect data from this app**

Why: the text, pictures and videos of each capture leave the iPhone for the user's Buffer account and stay there.

What only stays on the iPhone isn't collected, so it needs no answer here. The privacy policy lists it: each picture and
video as it was made until it's sent, a copy of it without its location, a record of each upload with Buffer's answer, and
the upload request that iOS keeps until it ends ([`161-background-uploads.md`](../decisions/161-background-uploads.md)).

Nor does the small file that BufSnap downloads from its own site after a share, so that iOS starts the app. The request
says nothing about the person or the share, and BufSnap has no access to GitHub's logs of it
([`164-wake-the-app-with-a-download.md`](../decisions/164-wake-the-app-with-a-download.md)).

## Data types

Tick only these two:

| Category | Type | Tick? | Why |
|---|---|---|---|
| Contact Info | all | No | The app never asks for a name, email or phone. Buffer's sign-in page does, on Buffer's side. The app reads the account's name and email from Buffer to show who's signed in, but they stay on the iPhone, so they aren't collected |
| Health & Fitness | all | No | None |
| Financial Info | all | No | None |
| Location | all | No | The app never asks for it. It removes the location from every picture and video, and sends none that still has one |
| Sensitive Info | | No | None |
| Contacts | | No | None |
| **User Content** | **Photos or Videos** | **Yes** | The pictures and clips taken with Snap an Idea, and the pictures and videos shared to BufSnap, sent to Buffer as part of an idea. A clip's sound, like a shared video's, is part of the video |
| **User Content** | **Other User Content** | **Yes** | The text of captures, sent to Buffer as ideas |
| User Content | Audio Data | No | A dictation's audio goes only to Apple's speech recognition and is never kept or sent anywhere else. Apple's processing isn't the app's collection. The sound of a clip recorded in Snap an Idea is the soundtrack of a video, sent as part of it, so it's under Photos or Videos, as a shared video's is (`190-record-clips-in-snap.md`) |
| User Content | Emails or Text Messages, Gameplay Content, Customer Support | No | None |
| Browsing History | | No | None |
| Search History | | No | None |
| Identifiers | User ID, Device ID | No | No IDs of the app's own. Buffer's tokens and organization ID only go back to Buffer |
| Purchases | | No | None |
| Usage Data | all | No | No analytics |
| Diagnostics | all | No | No crash reporting of the app's own. iOS's reports to Apple don't count |
| Surroundings, Body | | No | None |
| Other Data | | No | None |

## Photos or Videos, and Other User Content

The answers are the same for both:

| Question | Answer | Why |
|---|---|---|
| Purposes | **App Functionality** only | Sending the idea to Buffer is the app's one job. Not Analytics, Product Personalization, Advertising or Other |
| Is it linked to the user's identity? | **Yes** | It's stored in the user's own Buffer account |
| Is it used for tracking? | **No** | Nothing is shared with advertisers or data brokers, and there's no tracking SDK |

## The result on the product page

- **Data Linked to You:** User Content
- **Data Used to Track You:** none

## If you'd rather answer "Data Not Collected"

That's arguable too: the app has no server, and the ideas go only to a service the user signed in to themselves.
If you choose it, empty `NSPrivacyCollectedDataTypes` in `App/PrivacyInfo.xcprivacy` in the same build, so the two
agree. Declaring it, as above, is the safer side: App Review rejects for too little disclosure, never for too much.
