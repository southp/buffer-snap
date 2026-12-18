---
date: 2026-12-18
issue: 190
status: accepted
---

# Hold Snap an Idea's shutter to record a short clip

**Decision:** In Snap an Idea, a tap on the shutter takes a picture and holding it records a clip, with sound, until
it's let go or a minute has passed. A clip joins the session's pictures as one of its 10 attachments and becomes part
of the same idea. This supersedes `159-pictures-and-shared-videos.md` for Snap an Idea: videos no longer come only
from the share sheet. Shared videos stay as they were.

**Why:** The owner wants to take short clips sometimes (#185, 2026-12-18). A clip that stops at a minute is the answer
to 159's reason, that video is hard to control on the go: there's nothing to set up, and it can't run long.

| Rule | Why |
|---|---|
| **A tap is a picture the moment the finger comes up**, as a button was. Holding 0.3 s starts recording | A picture takes no longer than before there were clips. 0.3 s is longer than a tap, and short enough to feel at once |
| **A clip under 0.5 s becomes a picture**, and its file is deleted | The camera can take a moment to start, so a short hold can make a clip of nearly nothing. If the touch was taken away, by a call or an alert, nothing is kept |
| **The shutter is red only while it records**, with a ring filling toward a minute and the time on the viewfinder (`188-photo-shutter.md`) | Red means recording, as in the Camera app |
| **At most 60 s and 95 MB**: `maxRecordedDuration` and `maxRecordedFileSize` of the movie output | At 1080p HEVC a minute is well under 100 MB, and the size limit holds whatever bitrate the format gives, so a clip is never compressed (`160-hundred-megabytes-per-video.md`) |
| **A clip that stops early is kept**: at the limit, on leaving the app, locking the iPhone, a call, or Done | The movie output writes a fragment every 10 s by default, so a file that's cut off still plays up to the last one. A file that doesn't play is deleted and the screen says so |
| **The microphone is asked for the first time someone holds the shutter**, and that hold only asks. Never when the camera opens | One question at a time (`165-camera-from-the-control.md`). Usually it's decided already, for dictating |
| **Refused, a clip has no sound**, and the screen says so once a session | A clip without sound is still worth keeping |
| **The microphone is in the capture session only while a clip with sound records** | Taking pictures never turns it on, or shows the microphone indicator |
| **Dictation and clips share one audio session** (`AppAudioSession`), set up the same way, and only the last one to finish turns it off. The capture session doesn't set up its own | Its own would end a dictation that's running in the background, and turning the session off after a clip would cut a dictation off |
| **Not saved to Photos, and no location**, as for pictures | `165-camera-screen.md` |
| **VoiceOver: Record a Clip** is an action on the shutter, which stops the clip once it's recording | Holding is hard to find, and to do, with VoiceOver |

**The logic is in Core.** `SnapIdeaSession` tells a tap from a hold and keeps or drops each clip, with `Camera`'s
`record(withSound:)` and `stopRecording()` behind it, so Core's tests cover every way a clip ends. `MockCamera`
records a real movie of its drawn scene on the simulator. Only an iPhone can show `AppleCamera`'s movie output at
work: `ClipRecorder` adds it to the session that takes pictures.

**Privacy:** the microphone's purpose string says it records a clip's sound, and the camera's that it takes short
videos. The App Privacy answers stay as they are: a clip's sound is the soundtrack of a video, sent as part of it, as a
shared video's always was, so it's under Photos or Videos, not Audio Data.

Rejected: recording from the moment the finger comes down and turning a short clip into a picture, which would turn the
microphone on, and wait for the clip to end, for every picture; tap to start and tap to stop, which the Camera app
keeps for its Video mode, so a hold reads as the quicker gesture; adding the microphone when the camera opens, which
would show the microphone indicator while taking pictures and need the question there; and a limit longer than a
minute, which would need compressing past 100 MB.
