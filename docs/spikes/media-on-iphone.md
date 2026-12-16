# Spike: what does iOS let BufSnap do with the app closed?

Tested for [#170](https://github.com/southp/buffer-snap/issues/170) on 2026-12-16, on an iPhone 16 Pro with iOS 27.2.1,
with a throwaway app that signs like BufSnap. What Buffer itself accepts is in [`media-in-ideas.md`](media-in-ideas.md).

## Bottom line

- **iOS finishes an upload after the app is gone, and starts the app again with the answer.** So every picture and video
  goes through a background `URLSession`, whatever its size (#161).
- **A share extension can't ask for the app's background refresh.** iOS refuses it at once.
- **A small download that the extension starts does start the app,** but only if it ends once the extension is
  suspended. So it has to start a little later than the share (#164). That delay itself is still to be tested.

## Answers

| Question | Answer |
|---|---|
| Can a share extension schedule the app's background refresh? | 🔴 **No.** `BGTaskSchedulerErrorDomain` 3 (`notPermitted`), with and without the task's identifier in the extension's `Info.plist` |
| With the app closed, how long after a share does it wake? | ✅ **1.7 s**, or right after the connection is back, if the download ends with the extension suspended or gone. Otherwise it may not wake at all: see below |
| Does a background upload finish with the app gone, and does the app get the response? | ✅ **Yes.** The app quit 2 s after handing over a 95 MB video. iOS sent it in 11.1 s, and started the app in the background 15 s after it had quit, with the `201` and the asset ID |
| Does iOS delay an upload that starts in the background? | Not much on Wi-Fi: 6 s after the app left the screen, it waited 0.1 s and took 0.8 s. Over cellular, from a background refresh, one waited 98 s, and the others 0.1 s |
| Is an ordinary request quicker for small pictures? | No real difference: 3.3 s either way for 5.2 MB |
| Does the extension stay within its memory limit with 10 large pictures? | ✅ Copied in 0.1 s, with 224 MB free throughout |
| How much time does iOS give an app that leaves the screen? | About 26 s |
| How late is a background refresh? | 155 and 180 s after the time it was asked for |

## Starting the app after a share

One photo per test, after quitting the app. The extension started a small download right away.

| # | Test | Extension quits itself | What happened |
|---|---|---|---|
| 1 | Wi-Fi | No | 🔴 The download ended 1.4 s after the share, with the extension still running, so iOS told the extension |
| 2 | Wi-Fi | Yes | ✅ App started 1.7 s after the share, and took it in. Its own request for a refresh was accepted |
| 3 | Airplane Mode, then back online | No | ✅ App started 143.7 s after the share, right after the connection was back |
| 4 | Cellular | No | 🔴 Ended after 1.6 s. A refresh that the app had asked for earlier took the share in after 2 min |
| 5 | Force-quit | No | 🔴 Not within 10 min |
| 6 | Low Power Mode | No | 🔴 Not within 10 min |
| 7 | Everything normal | No | 🔴 Not within 80 min. This app didn't keep asking for refreshes, as BufSnap does |

**The extension only has to be suspended, not gone.** In test 3 nothing ended it: the same process answered the next
share, 8 minutes later. Where the app wasn't started, the download had ended within 2 s.

## What changed because of it

- **#161:** one background `URLSession` for every upload
  ([`161-background-uploads.md`](../decisions/161-background-uploads.md)).
- **#164:** the extension's download starts 20 s after the share, with `earliestBeginDate`
  ([`164-wake-the-app-with-a-download.md`](../decisions/164-wake-the-app-with-a-download.md)).

## Not tested

- **A download that starts later.** Only test 3 had one that ended late, because it had no connection before.
- **Low Power Mode and a force-quit with a later download.** In tests 5 and 6 it ended too early to say anything.
- **A long video in the share extension.** A 1.5 GB file took no more memory than a picture, but on a simulator.
- **How long compressing a video over 100 MB takes,** and whether it finishes in the background.
- **How long it takes from pressing a control to a live camera.** It's on the TestFlight checklist, now that BufSnap has
  its camera (#165).

## How this was tested

The throwaway app is on the branch `spike/media-on-iphone`: an app and a share extension with BufSnap's identifiers and
its App Group, so it replaced BufSnap on the iPhone for the time. Both wrote what happened, with times, to one log in the
App Group, which the app could share afterwards. The log said which of the two processes heard that a transfer had ended.
For the uploads, the app went to the background or ended itself while one was under way. For the wake-up, the app was
quit, a photo was shared from Photos, and the app was left alone until it wrote something or the time was up.
