# App Review information

App Store Connect → the version page → **App Review Information**.

## Sign-in information

Tick **Sign-in required** and fill in the demo Buffer account. Never commit its real values here.

| Field | Value |
|---|---|
| User name | `<demo account email>` |
| Password | `<demo account password>` |

Before submitting, check the account on a phone that has never signed in to it:

- It signs in with the password: no two-factor authentication. Checked on 2026-11-10 (#67): the password alone signed in, both in a browser and in the app. Buffer can still email a link to confirm a sign-in it doesn't recognize, such as from a new device or location: a reviewer got one on 2026-11-12 (#56). Step 3 of the notes says what to do then.
- **From 1.2, sign in to it again from the new build,** and send a picture: a sign-in from an older version can't upload any.
- It has one organization, where the ideas land.
- It's on a Buffer plan that has Ideas and API access.

## Contact information

Your name, phone and email, which only Apple sees.

## Notes

Paste this into **Notes**. It's 3,931 characters, under the 4,000-character limit.

```
BufSnap sends ideas to a Buffer account. Capturing works without one, but sending needs one, so please use the demo account above.

NEW IN 1.2: taking pictures (step 7) and sharing pictures and videos (step 8).

The app opens on its list of captures. Every capture starts outside the app, with a control, a widget or the share sheet, so the list has no button for it.

FIRST LAUNCH
1. Open BufSnap. iOS asks for the microphone and then for speech recognition: please allow both. If either is refused, the list says which, with Open Settings.

SIGNING IN
2. In the first row of the list, tap "Authenticate using your Buffer account". Buffer's sign-in page opens.
3. Sign in there with the demo account's email and password. Buffer may email the account a link to confirm the sign-in. If it does, open the link, then come back to BufSnap: Buffer's page is still waiting there.
4. Approve BufSnap's access. The app returns to the list, and the round account button at the top right shows the account's picture or initials. If ideas were waiting from before you signed in, it asks "Send N ideas to <account name>?": tap Send.

DICTATING WITHOUT OPENING THE APP
5. Add the "Dictate an Idea" control, in any of these places:
   - Control Center: swipe down from the top-right corner, tap + at the top left, tap "Add a Control", and search for "Dictate an Idea".
   - Action button (iPhone 15 Pro and later): Settings → Action Button → Controls → Choose a Control → "Dictate an Idea".
   - Lock Screen: touch and hold the Lock Screen → Customize, remove a bottom button, tap +, choose "Dictate an Idea", and tap Done.
   Or add a widget: touch and hold the Home Screen → Edit → Add Widget → BufSnap → "Dictate an Idea".
   The app shows these steps too: "Show Me How" on the empty list, or account menu → "How to Capture".
6. Press the control or the widget and speak. The app stays closed: a Live Activity shows the words. It stops when you press again, tap Stop, pause for 3 seconds, or after 60 seconds, then shows "Saved".

TAKING PICTURES
7. Add the "Snap an Idea" control the same way (it has no widget), and press it. BufSnap opens on its camera and asks for it the first time. Take up to 10 pictures (tap one to remove it), then tap Done: they become one capture. Nothing is saved to Photos, and the app never asks for a location.

SHARING PICTURES AND VIDEOS
8. In Photos, select pictures or videos, tap Share, then BufSnap (or More → BufSnap). It says "Saved" and closes. They become one idea, or several for more than 10.

SEEING IT REACH BUFFER
9. Open BufSnap to see the idea in the list. Captures made within 5 minutes of each other are combined into one Buffer idea and sent once 5 minutes have passed since the last one. Tap "Send now" to send at once.
10. Sign in to https://buffer.com with the same account to see the ideas under Create → Ideas.

ACCOUNT MENU
The signed-in account, Batching, Appearance, How to Capture, Report a Problem, Source Code on GitHub, Sign Out and the app's version.

BACKGROUND MODES
- audio: used only while dictating an idea. Dictation starts only when the user presses the "Dictate an Idea" control or widget, shows a Live Activity with the words and a Stop button while it listens, and stops after 3 seconds of silence or 60 seconds at most. No audio is kept: it goes straight to Apple's speech recognition, and only the text is saved.
- fetch: used only to send ideas to Buffer when a batch's 5-minute window ends while the app is closed.

PRIVACY
BufSnap removes the location from every picture and video before sending it. It has no server, analytics or third-party SDKs. It talks to Buffer: its API (OAuth with PKCE; tokens in the Keychain) and its storage for the account's picture (buffer-account-avatars-bucket.s3.amazonaws.com). After a share it downloads a small static file from the project's site (southp.github.io), so that iOS starts the app to send it. Speech goes to Apple.
```

## Attachment

None needed. If Review asks to see dictation from the control, record a screen video on an iPhone (Control Center →
Screen Recording, with the microphone on) and attach it to the reply.
