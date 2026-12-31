# Release notes

What each version of BufSnap brought, newest first, and what's next. Every version has a
[milestone](https://github.com/southp/buffer-snap/milestones) holding all of its issues.

| Version | Milestone | Status |
|---|---|---|
| 1.2.1 | [1.2.1](https://github.com/southp/buffer-snap/milestone/7) | ✅ Live on Dec. 31, 2026 |
| 1.2 | [Snap](https://github.com/southp/buffer-snap/milestone/6) | ✅ Live on Dec. 23, 2026 |
| 1.1.1 | [Smoother](https://github.com/southp/buffer-snap/milestone/5) | ✅ Live on Nov. 18, 2026 |
| 1.1 | [Polishing](https://github.com/southp/buffer-snap/milestone/4) | ✅ Live on Nov. 17, 2026 |
| 1.0 | [v1](https://github.com/southp/buffer-snap/milestone/3) | ✅ Live on Nov. 11, 2026, and entered in Buffer Commit the same day |

## What's next

The [open issues](https://github.com/southp/buffer-snap/issues).

## 1.2.1

BufSnap in Traditional Chinese.

- **The whole app,** its controls, widgets, permission prompts and share sheet, following the iPhone's language
  ([#100](https://github.com/southp/buffer-snap/issues/100)).
- **The support and privacy pages,** and the App Store listing
  ([#104](https://github.com/southp/buffer-snap/issues/104)).
- **Evenly spaced icons** on the empty list ([#209](https://github.com/southp/buffer-snap/issues/209)).
- **Tried, and not built:** Done in Snap an Idea can't take you back to where you pressed it, as iOS has no way to do that
  ([#186](https://github.com/southp/buffer-snap/issues/186), [the spike](spikes/capture-return.md)).

## 1.2, Snap

Ideas from pictures and videos too, now that
[Buffer's API takes media uploads](https://buffer.com/resources/api-media-uploads/). There are three ways to capture: say
it, snap it or share it.

- **Snap an Idea:** a control that opens BufSnap on its camera, for up to 10 pictures and clips at a time
  ([#165](https://github.com/southp/buffer-snap/issues/165)). Tap its white shutter for a picture
  ([#188](https://github.com/southp/buffer-snap/issues/188)), or hold it to record a clip with sound, up to a minute
  ([#190](https://github.com/southp/buffer-snap/issues/190)).
- **Snap an Idea widgets** on the Home Screen ([#187](https://github.com/southp/buffer-snap/issues/187)) and under the Lock
  Screen's clock ([#191](https://github.com/southp/buffer-snap/issues/191)).
- **Share pictures and videos to BufSnap** from Photos and other apps
  ([#164](https://github.com/southp/buffer-snap/issues/164)). iOS starts BufSnap to send them
  ([#170](https://github.com/southp/buffer-snap/issues/170)).
- **Pictures and words captured close together become one idea,** with its pictures and videos
  ([#159](https://github.com/southp/buffer-snap/issues/159), [#161](https://github.com/southp/buffer-snap/issues/161)).
- **The location is removed** from every picture and video before it's sent, and large ones are made to fit Buffer's
  limits ([#160](https://github.com/southp/buffer-snap/issues/160)).
- **Pictures and videos in the list,** with how sending them is going and what would help if one can't be sent
  ([#163](https://github.com/southp/buffer-snap/issues/163)), and one status for an idea made of several captures
  ([#189](https://github.com/southp/buffer-snap/issues/189)).
- **Signing in to Buffer again,** once, the first time a picture or video is sent: sign-ins from before 1.2 can't upload
  ([#162](https://github.com/southp/buffer-snap/issues/162)).
- **How to Capture:** a guide to all three ways, in place of the one to adding Dictate an Idea
  ([#166](https://github.com/southp/buffer-snap/issues/166)).

## 1.1.1, Smoother

Smoother signing in, and knowing who you're signed in as.

- **Smoother signing in** when Buffer emails a magic link instead of asking for a password
  ([#56](https://github.com/southp/buffer-snap/issues/56)).
- **See which Buffer account is signed in:** its name and initials ([#92](https://github.com/southp/buffer-snap/issues/92)),
  then its profile picture on the toolbar chip ([#108](https://github.com/southp/buffer-snap/issues/108)).
- **Light, Dark or System appearance,** chosen from the account menu ([#144](https://github.com/southp/buffer-snap/issues/144)).
- **Animated sketches** in the guide to adding Dictate an Idea ([#109](https://github.com/southp/buffer-snap/issues/109)).
- Small fixes: stale problems, going offline at launch, and the account chip's shadow
  ([#106](https://github.com/southp/buffer-snap/issues/106), [#150](https://github.com/southp/buffer-snap/issues/150)).

## 1.1, Polishing

Fixes and guides from the first users' reports, submitted before Buffer Commit's judging (Nov. 16-20).

- **A guide to adding Dictate an Idea** to Control Center, the Action button and the Lock Screen
  ([#98](https://github.com/southp/buffer-snap/issues/98)).
- **Say when the microphone is off** when you press Dictate an Idea ([#99](https://github.com/southp/buffer-snap/issues/99)).
- **Say when Buffer asks BufSnap to wait,** instead of flickering "Syncing" ([#105](https://github.com/southp/buffer-snap/issues/105)).
- **A BufSnap icon on the control,** based on the Doodle Bulb ([#103](https://github.com/southp/buffer-snap/issues/103)).
- **A link back to this repo** to report a problem, and to say it's open source ([#95](https://github.com/southp/buffer-snap/issues/95)).
- Restyled support and privacy pages ([#101](https://github.com/southp/buffer-snap/issues/101)), and layout fixes
  ([#97](https://github.com/southp/buffer-snap/issues/97), [#127](https://github.com/southp/buffer-snap/issues/127),
  [#129](https://github.com/southp/buffer-snap/issues/129)).

## 1.0

The first public release, made for [Buffer Commit](https://buffer.com/api/commit), whose entries were due by Nov. 13,
11:59 PM PT.

- Dictate an idea without opening the app, from the Action button, Control Center, the Lock Screen or the Home Screen
  widget.
- Sign in with Buffer, or capture offline until you do.
- Captures close together are batched into one Buffer Create idea, and sent in the background with retries.

### How it got there

The plan before 1.0, with the dates it aimed for:

1. ✅ [Scaffolding](https://github.com/southp/buffer-snap/milestone/1) (~ Nov. 1): the dev workflow is established,
   every component of the app is connected together, and the app runs on an iPhone through TestFlight. Everything
   could be mocked: what mattered was that the whole app flow ran end to end and the code base's architecture was
   settled.
2. ✅ [MVP](https://github.com/southp/buffer-snap/milestone/2) (~ Nov. 9): authentication, capturing by dictated text,
   batching, offline storage and the submission job all work.
3. ✅ [v1](https://github.com/southp/buffer-snap/milestone/3) (~ Nov. 10): submitted to the App Store early enough
   that a rejection still left time, then to Buffer Commit no matter what by Nov. 13. Everything to paste into App
   Store Connect, and the steps in order: [`docs/app-store/`](app-store/checklist.md).
