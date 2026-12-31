# App Store listing

What to paste into App Store Connect → the app → **App Information** and the version's **App Store** page. Each block
is ready to paste as is. Lengths are counted against Apple's limits.

## Name (App Information, ≤30)

```
BufSnap
```

> [!WARNING]
> **Decided, with a known risk:** the name is close to Buffer's trademark, so App Review could still reject it under
> guideline 5.2.1. The owner accepts that (`docs/decisions/75-bufsnap-name.md`). The subtitle's "for Buffer" describes
> compatibility, which is usually allowed.

## Subtitle (App Information, ≤30)

```
Hands-free ideas for Buffer
```

27 characters. Alternatives: `Speak an idea into Buffer` (25), `Say it, and it's in Buffer` (26).

## Promotional text (version page, ≤170, can change without a review)

```
Say it, snap it or share it, and it's on its way to Buffer. Snap pictures or short clips from a widget or a control. What you capture close together becomes one idea.
```

166 characters. It's the first thing under the screenshots, so it says what the app does. #95's "Free and open source"
line was turned down here for not saying that, and it stays in the description.

## Description (version page, ≤4000)

```
Ideas don't wait for you to sit down. They show up mid-workout, on a walk, with your hands full. BufSnap gets them into Buffer before they're gone: say it, snap it or share it.

SAY IT
Press "Dictate an Idea" and start talking. The app stays closed: your words show up live on the Lock Screen and in the Dynamic Island. Press again, tap Stop or pause for 3 seconds, and it's saved.

SNAP IT
Press "Snap an Idea" and BufSnap opens on its camera. Tap the shutter for a picture, or hold it to record a clip with sound, up to a minute. Take up to 10 and tap Done. They go to Buffer and aren't saved to your Photos.

SHARE IT
Already have the picture or the video? Select it in Photos or another app, tap Share, then BufSnap.

PICTURES AND WORDS, ONE IDEA
Snap a picture, then say what it's about. What you capture within 5 minutes of each other becomes one idea in your Buffer account, ready to turn into a post. You choose how long that time is, or turn it off.

ONE PRESS AWAY
Add Dictate an Idea and Snap an Idea to Control Center, the Action button, the Lock Screen's bottom buttons or the Home Screen. Snap an Idea also fits under the Lock Screen's clock. BufSnap shows you how, step by step.

WORKS OFFLINE
No signal? Captures are kept on your iPhone and sent once you're back online. iOS decides when BufSnap may send in the background, so it can take a while. To send at once, open the app and tap Send now.

ONE LIST
Open the app to see everything you've captured and whether it has reached Buffer yet. If something couldn't be sent, it says what would help.

PRIVATE BY DESIGN
No account of ours, no servers of ours, no analytics, no ads, no tracking. BufSnap removes the location from every picture and video before sending it. Apple's speech recognition turns what you dictate into text, and no recording of it is kept. Your ideas go only to your Buffer account.

FREE AND OPEN SOURCE
BufSnap is free, with no in-app purchases, and its code is open (MIT). Take a look, report a problem or suggest an idea: github.com/southp/buffer-snap

Capturing works without an account, and sending ideas to Buffer needs a Buffer account. BufSnap isn't made by Buffer.
```

2,162 characters. Written for 1.2: until then it spoke only of dictating. #192 added clips and the Snap an Idea widgets. A
description belongs to a version, so it goes live with 1.2. Not promised, because the app can't: recording more than a minute,
editing, and sending at a set time with the app closed.

## What's New in This Version (version page, ≤4000, from 1.1)

Write a new one for each version, about what users will notice, not how it's built. Paste the newest one.

### 1.2.1

```
BufSnap now speaks Traditional Chinese: the app, the controls, the widgets, the share sheet, and the support and privacy pages. It follows your iPhone's language.
```

For 1.2.1 (#202), from #100 and #104.

### 1.2

```
Now there are three ways to capture an idea: say it, snap it or share it.

• Snap it: the new Snap an Idea opens BufSnap on its camera with one press. Tap for a picture, or hold to record a clip with sound, up to a minute. Take up to 10, then tap Done.
• Put Snap an Idea in Control Center, on the Action button or the Lock Screen, or add it as a widget on the Home Screen or under the Lock Screen's clock.
• Share it: send pictures and videos to BufSnap from Photos and other apps.
• Pictures and words become one idea when you capture them within 5 minutes of each other. Snap a picture, then say what it's about.
• BufSnap removes the location from every picture and video before sending it.
• The list shows your pictures and videos, how sending them is going, and what would help if one can't be sent. An idea made of several captures shows one status.
• How to Capture, in the account menu, shows all three ways step by step.

ALREADY SIGNED IN? BufSnap asks you to sign in to Buffer again the first time you send a picture or video, because Buffer needs your OK for those. Ideas with only text keep sending as before.

Ideas are sent by themselves, but iOS decides when, so it can take a while. To send at once, open BufSnap and tap Send now.
```

1,249 characters. For 1.2 (#167), from the Snap milestone's issues that users can notice: #160, #161, #162, #163, #164,
#165 and #166, then the feedback round's #187, #189, #190 and #191 (#192).

### 1.1.1

```
• See which Buffer account you're signed in to: the account button shows its profile picture, or its initials, and the account menu starts with its name and email.
• "Send N ideas" now names the account they'll go to.
• Appearance, in the account menu: keep BufSnap light or dark, or let it follow your iPhone.
• When Buffer emails you a link to confirm it's you, the sign-in row says to open it, then come back to BufSnap to finish.
• The sketches in How to Add Dictate an Idea now act out each tap, hold and swipe. With Reduce Motion on, they stay still.
• A problem shown in the list no longer disappears when something unrelated works, and if BufSnap couldn't read your sign-in at launch, it finds it when you come back to the app.
```

735 characters. For 1.1.1 (#134), from the Smoother milestone's closed issues that users can notice: #92, #108, #144, #56,
#109 and #106. Already submitted, like 1.1 below: kept as examples.

### 1.1

```
• Show Me How: a guide to adding Dictate an Idea to Control Center, the Action button, the Lock Screen or a widget, with a sketch of each step. It's on the empty list and in the account menu.
• If the microphone or speech recognition is off, the list says which one, with a button to Settings.
• When Buffer asks BufSnap to wait, the list says so and when it will try again, instead of showing a failure.
• A new bulb on the control and the widget. The widget is now just the bulb, so nothing gets cut off.
• The account menu adds Report a Problem, a link to the source code, and the app's version.
• Handwritten titles are no longer clipped, and the empty list no longer overlaps the notices above it.
```

702 characters. For 1.1 (#107), from the Polishing milestone's closed issues.

## Keywords (version page, ≤100, comma-separated, no spaces after commas)

```
dictate,voice,photo,video,camera,share,capture,note,social media,content,creator,inspiration,memo
```

97 characters. Words in the name and subtitle are already indexed, so "Buffer" and "ideas" aren't repeated here, and Apple
discourages other companies' names in keywords. 1.2 adds photo, video, camera and share, in place of idea (now only in the
subtitle), speech and action button.

## Category (App Information)

| | Suggestion | Why |
|---|---|---|
| Primary | **Productivity** | It's a capture tool, next to note and voice-memo apps |
| Secondary (optional) | Social Networking | Where Buffer's own app is, and where creators look. Leave it empty if unsure |

## URLs

| Field | Value |
|---|---|
| Privacy Policy URL (App Information) | `https://southp.github.io/buffer-snap/privacy/` |
| Support URL (version page) | `https://southp.github.io/buffer-snap/support/` |
| Privacy Policy URL, Traditional Chinese | `https://southp.github.io/buffer-snap/zh-Hant/privacy/` |
| Support URL, Traditional Chinese | `https://southp.github.io/buffer-snap/zh-Hant/support/` |
| Marketing URL (version page, optional) | `https://github.com/southp/buffer-snap` |

## Other fields

| Field | Value |
|---|---|
| Copyright | `2026 <your name>` |
| Version | The version the build carries (`MARKETING_VERSION`): `1.0` for the first version, `1.2.2` now |
| What's New | Not shown for a first version. From 1.1, see "What's New in This Version" above |
| Content Rights | No third-party content |
| Primary language | English (U.S.) |

## Traditional Chinese (繁體中文)

From 1.2.1. In App Store Connect, add **Chinese (Traditional)** in the language menu of App Information and of the version
page, then paste these. The name stays `BufSnap`, the URLs are above, and everything else is shared with English. The pages
must be live before the version is submitted. Names of BufSnap's own controls and buttons follow
`Shared/Localizable.xcstrings`: when one changes there, change it here.

### Subtitle (≤30)

```
動動口、動動手，捕捉靈感，直達 Buffer
```

### Promotional text (≤170)

```
用說的、用拍的，或用分享的，靈感就會傳送到 Buffer。按一下小工具或控制項目，就能拍照或錄製短片。時間相近的內容會合併成一則靈感。
```

### Description (≤4000)

```
靈感不會等你坐下來才出現。運動到一半、散步途中、兩手都沒空的時候，它就來了。用 BufSnap，趁靈感溜走前把它存進 Buffer：用說的、用拍的，或用分享的。

用說的
按下「說出靈感」就能開始說，不必打開 App。你說的話會即時顯示在鎖定畫面和動態島上。再按一次、點一下「停止」，或停頓 3 秒，就會儲存。

用拍的
按下「拍下靈感」，BufSnap 的相機就會打開。點一下快門拍照，或按住快門錄製有聲音的短片，最長一分鐘。最多拍 10 個，然後點一下「完成」。它們會傳送到 Buffer，不會存到你的「照片」。

用分享的
已經有圖片或影片了嗎？在「照片」或其他 App 中選取，點一下「分享」，再點一下 BufSnap。

圖片和文字，合併成一則靈感
先拍張照片，再說說它的內容。間隔在 5 分鐘內的記錄，會在 Buffer 帳號中合併成一則靈感，隨時可以寫成貼文。這段時間的長短由你決定，也可以關閉。

按一下就好
把「說出靈感」和「拍下靈感」加到控制中心、動作按鈕、鎖定畫面底部的按鈕或主畫面。「拍下靈感」也能放在鎖定畫面的時鐘下方。BufSnap 會一步一步教你怎麼做。

離線也能用
沒有訊號？記錄會留在 iPhone 上，恢復連線後就會傳送。何時能在背景傳送由 iOS 決定，因此可能需要一些時間。若要立即傳送，請打開 App，點一下「立即傳送」。

一份列表，一目瞭然
打開 App，就能看到所有記錄，以及是否已傳送到 Buffer。如果有內容無法傳送，也會說明該怎麼處理。

重視隱私
不需要註冊我們的帳號，沒有我們的伺服器，沒有分析、廣告或追蹤。BufSnap 會先移除每張圖片和每部影片的位置資訊，再進行傳送。Apple 的語音辨識會將你說的話轉成文字，錄音不會保留。你的靈感只會傳送到你的 Buffer 帳號。

免費且開放原始碼
BufSnap 完全免費，沒有 App 內購買，程式碼也是公開的（MIT）。歡迎閱讀原始碼、回報問題或提出建議：github.com/southp/buffer-snap

不需要帳號也能記錄；要將靈感傳送到 Buffer，則需要 Buffer 帳號。BufSnap 並非由 Buffer 製作。
```

### What's New in This Version: 1.2.1

```
BufSnap 現在支援繁體中文，包括 App、控制項目、小工具、分享畫面，以及支援和隱私權頁面。BufSnap 會跟隨 iPhone 的語言。
```

### Keywords (≤100)

```
語音,聽寫,口述,筆記,備忘,點子,拍照,影片,短片,相機,分享,社群,貼文,創作者,小編,內容,排程,小工具,錄音
```

### Screenshots

`just store-screenshots zh-Hant` makes them, in `build/store-screenshots/zh-Hant/` ([screenshots.md](screenshots.md)). Upload
them on the version page with **Chinese (Traditional)** selected.
