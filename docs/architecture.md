# Architecture

BufferSnap keeps its logic in **BufferSnapCore** (`Packages/BufferSnapCore`), a pure-Swift package with no UI
frameworks, so `just test-core` tests it on macOS in seconds without a simulator. The app, the widget and the share
extension are thin SwiftUI shells over it. The inbox for new pictures and videos, and the rules of a share, are in
**BufferSnapInbox**, a smaller module that BufferSnapCore builds on and exports, so that the share extension can link it
alone: [`164-the-extension-links-only-the-inbox.md`](decisions/164-the-extension-links-only-the-inbox.md).

- **Features** are `@Observable @MainActor` view models (`AppModel`, `CaptureListModel`, `BatchingSettingsModel`):
  they hold the state and the actions on it. `ThumbnailLoader` holds the thumbnails the list is showing. Dictating
  outside the app is `HandsFreeDictation`, a pure state machine, run
  by `HandsFreeDictationSession`. Snap an Idea is `SnapIdeaModel`, which opens and ends a `SnapIdeaSession`, one per
  time the camera is open. The session tells a tap on the shutter, a picture, from a hold, a clip.
- **Services** are `Sendable` protocols with `async throws` methods (`CaptureStore`, `AuthService`,
  `SpeechTranscriber`, `BufferClient`, `ConnectivityMonitor`, `BatchWindowSetting`, `MediaStore`, `MediaInbox`,
  `MediaPreparer`, `MediaUploader`, `UploadTransport`, `Camera`). Each one starts with a mock or
  in-memory implementation, and a real one replaces it later without touching the models. `JSONFileCaptureStore`,
  `OAuthAuthService`, `GraphQLBufferClient`, `NetworkPathConnectivityMonitor`, `FileMediaStore`, `FileMediaInbox`,
  `FileMediaPreparer`, `BufferMediaUploader` and `BackgroundUploadTransport` are the real ones so far.
  `SubmissionQueue` and `MediaIntake` are actors on top of them. `AppleSpeechTranscriber` lives in the app rather than Core, because
  `AVAudioSession` doesn't exist on macOS, where Core's tests run. `AppleCamera` does too, for the same reason.
- **`AppEnvironment`** bundles the services. `BufferSnapApp` builds it once, as the composition root, and is the
  only place that picks which implementations run.
- **Models** are plain `Sendable` values (`Capture`, `CaptureMedia`, `AppVersion`). `ProjectLinks` holds where the
  app's help and code live. `CaptureMethod` is the three ways to capture (say it, snap it, share it), which the How to
  Capture guide starts with. `ControlPlacement` lists where a `CaptureControl` (Dictate an Idea, Snap an Idea) can go
  and the steps to put it there, and `SharingGuide` how to share, each step a `GuideStep` with a sketch and the
  gesture it acts out. `Appearance` is how the app looks (System, Light or Dark), with each choice's name and symbol
  for the account menu, and reads a stored choice back.
- **Views** (`App/Views/`) only render. `RootView` shows the capture list, signed in or not, or the camera while Snap an Idea has it open.
  Signing in is a row on the list. A screen feeds a stateless view (`CaptureListView`) plain values and closures, and
  `CaptureListScreen` owns its feature model. Conventions: [`App/CLAUDE.md`](../App/CLAUDE.md).
- **The widget** (`Widget/`) is a WidgetKit extension: the "Dictate an Idea" control and widget, and the "Snap an
  Idea" control and widget, which is on the Home Screen and the Lock Screen. The Dictate pair run `DictateIdeaIntent`
  (`Shared/`, compiled into both the app and the widget), which dictates without opening the app, and the extension
  draws its Live Activity. The Snap pair run `SnapIdeaIntent`, which opens the app on its camera. A tap on the Snap
  widget that only opens the app comes with an `NSUserActivity` naming the widget's kind, from which
  `SnapWidgetActivity` opens the camera too. Conventions: [`Widget/CLAUDE.md`](../Widget/CLAUDE.md).
- **The share extension** (`Share/`) saves pictures and videos from other apps' share sheets to the inbox, says so, and
  closes. Conventions: [`Share/CLAUDE.md`](../Share/CLAUDE.md).

Why: [`5-spm-core.md`](decisions/5-spm-core.md), [`5-core-ui-import-lint.md`](decisions/5-core-ui-import-lint.md).

## Layers

Arrows point from a layer to what it uses.

```mermaid
flowchart TD
    subgraph shells["UI shells (SwiftUI)"]
        App["App: BufferSnapApp → RootView<br/>(CaptureListScreen, BatchingSettingsScreen, SnapIdeaScreen)"]
        Widget["Widget: DictateWidget, DictateIdeaControl, SnapWidget, SnapIdeaControl"]
        Intent["Shared: DictateIdeaIntent, SnapIdeaIntent"]
        Share["Share: ShareViewController → ShareView"]
        AppleSpeech["App: AppleSpeechTranscriber"]
        AppleCamera["App: AppleCamera"]
    end

    subgraph core["BufferSnapCore (no UI imports)"]
        Env["AppEnvironment"]
        subgraph features["Features"]
            AppModel["AppModel"]
            Session["HandsFreeDictationSession"]
            SnapIdea["SnapIdeaModel → SnapIdeaSession"]
            CaptureListModel["CaptureListModel"]
            Thumbnails["ThumbnailLoader"]
            BatchingSettings["BatchingSettingsModel"]
        end
        subgraph services["Services (protocols)"]
            CaptureStore["CaptureStore"]
            AuthService["AuthService"]
            SpeechTranscriber["SpeechTranscriber"]
            BufferClient["BufferClient"]
            Connectivity["ConnectivityMonitor"]
            Window["BatchWindowSetting"]
            AccountStore["AccountStore"]
            AvatarStore["AvatarImageStore"]
            AvatarDownloader["AvatarDownloader"]
            MediaStore["MediaStore"]
            Uploader["MediaUploader"]
            Transport["UploadTransport"]
            Preparer["MediaPreparer"]
            Camera["Camera"]
        end
        Queue["SubmissionQueue (planner, back-off)"]
        Intake["MediaIntake"]
        subgraph impls["Implementations"]
            InMemory["InMemoryCaptureStore"]
            MockCamera["MockCamera"]
            MockAuth["MockAuthService"]
            MockSpeech["MockSpeechTranscriber"]
            FileStore["JSONFileCaptureStore"]
            Capped["CappedCaptureStore (wraps a store)"]
            Cleaning["MediaCleaningCaptureStore (wraps a store)"]
            MediaImpls["FileMediaStore, InMemoryMediaStore"]
            BufferUploader["BufferMediaUploader, MockMediaUploader"]
            Transports["BackgroundUploadTransport, InProcessUploadTransport (mock)"]
            PreparerImpls["FileMediaPreparer, MockMediaPreparer"]
            OAuth["OAuthAuthService → KeychainSessionStore"]
            GraphQL["GraphQLBufferClient, MockBufferClient"]
            Path["NetworkPathConnectivityMonitor, MockConnectivityMonitor"]
            Defaults["UserDefaultsBatchWindowSetting, InMemoryBatchWindowSetting"]
            AccountImpls["KeychainAccountStore, InMemoryAccountStore"]
            AvatarStoreImpls["FileAvatarImageStore, InMemoryAvatarImageStore"]
            AvatarDownloaderImpls["HTTPAvatarDownloader, MockAvatarDownloader"]
        end
        Capture["Models: Capture"]
    end

    subgraph inbox["BufferSnapInbox (part of BufferSnapCore for everyone but the share extension)"]
        ShareSession["ShareSession"]
        ProvidedItem["ProvidedItem (an NSItemProvider)"]
        MediaInbox["MediaInbox"]
        InboxImpls["FileMediaInbox, InMemoryMediaInbox"]
    end

    App --> Env
    App --> features
    App --> Intent
    Widget --> Intent
    Share --> ShareSession
    ShareSession --> ProvidedItem
    ShareSession --> MediaInbox
    Env --> services
    AppModel --> AuthService
    AppModel -->|"account: fetchAccount()"| Queue
    AppModel --> AccountStore
    AppModel -->|"picture, from S3"| AvatarDownloader
    AppModel --> AvatarStore
    AppModel -->|permission only| SpeechTranscriber
    Session --> CaptureStore
    Session --> SpeechTranscriber
    SnapIdea --> Camera
    SnapIdea --> MediaInbox
    CaptureListModel --> CaptureStore
    CaptureListModel --> Queue
    Thumbnails -->|"a row at a time"| MediaStore
    BatchingSettings --> Window
    BatchingSettings --> Queue
    Env --> Queue
    Queue --> CaptureStore
    Queue --> AuthService
    Queue --> BufferClient
    Queue --> Connectivity
    Queue --> Window
    InMemory -->|implements| CaptureStore
    FileStore -->|implements| CaptureStore
    Capped -->|implements| CaptureStore
    Cleaning -->|implements| CaptureStore
    Cleaning -->|"deletes files no capture needs"| MediaStore
    MediaImpls -->|implements| MediaStore
    InboxImpls -->|implements| MediaInbox
    Env --> Intake
    Queue -->|"before each pass"| Intake
    Queue -->|"due batches with files"| Uploader
    BufferUploader -->|implements| Uploader
    BufferUploader --> CaptureStore
    BufferUploader --> MediaStore
    BufferUploader --> AuthService
    BufferUploader --> Preparer
    BufferUploader --> Transport
    Transports -->|implements| Transport
    PreparerImpls -->|implements| Preparer
    Intake --> MediaInbox
    Intake --> MediaStore
    Intake --> Cleaning
    MockAuth -->|implements| AuthService
    OAuth -->|implements| AuthService
    GraphQL -->|implements| BufferClient
    Path -->|implements| Connectivity
    Defaults -->|implements| Window
    AccountImpls -->|implements| AccountStore
    AvatarStoreImpls -->|implements| AvatarStore
    AvatarDownloaderImpls -->|implements| AvatarDownloader
    App -->|"SystemWebAuthenticator (needs a window)"| OAuth
    MockSpeech -->|implements| SpeechTranscriber
    AppleSpeech -->|implements| SpeechTranscriber
    MockCamera -->|implements| Camera
    AppleCamera -->|implements| Camera
    services --> Capture
```

## Data flow

```mermaid
flowchart LR
    Mic["App: AppleSpeechTranscriber"] -->|"words heard so far"| Capture
    Capture["HandsFreeDictationSession"] -->|"add(_:)"| Capped["App: CappedCaptureStore"]
    Delete["App: CaptureListView"] -->|"delete(id:)"| Capped
    Capped -->|"add(_:), delete(id:)"| Store[("captures-v2.json in the App Group<br/>(JSONFileCaptureStore)")]
    Store -->|"all()"| List["CaptureListModel.load()"]
    List -->|captures| Delete
```

A dictation saves what it heard as a pending text capture, and nothing if nothing was heard. No audio is kept. The write
goes through `CappedCaptureStore`, as a delete in the list does. It keeps at most 500 captures by dropping the oldest sent ones
([`46-storage-limit.md`](decisions/46-storage-limit.md)). When the list opens, or the app returns to the foreground, it
reads every capture from the store and shows them newest first, under one sync status with Sync now
([`105-say-when-buffer-asks-to-wait.md`](decisions/105-say-when-buffer-asks-to-wait.md)).

## Signing in

```mermaid
sequenceDiagram
    participant Model as AppModel
    participant Auth as OAuthAuthService
    participant Web as SystemWebAuthenticator
    participant Page as site/oauth/
    participant Buffer as auth.buffer.com
    participant Keychain
    participant Queue as SubmissionQueue
    participant API as api.buffer.com
    participant S3 as Buffer's bucket on S3
    Model->>Auth: signIn()
    Auth->>Web: authenticate(url, "buffersnap")
    Web->>Buffer: Sign-in and consent, with state and the PKCE challenge
    Buffer->>Page: Redirect with code and state
    Page->>Web: Forward to buffersnap://oauth
    Web->>Auth: The callback URL
    Auth->>Buffer: POST /token with the code and PKCE verifier
    Buffer->>Auth: Access and refresh tokens
    Auth->>Keychain: Save, before anything uses them
    Auth->>Model: Done, signed in
    Model->>Keychain: Forget the last account, and delete its picture
    Model->>Queue: fetchAccount(), unless rate limited
    Queue->>API: account { name email avatar }
    API->>Queue: Name, email and picture URL
    Queue->>Model: The account
    Model->>Keychain: Save it, in its own item
    Model->>Model: Ask "Send N ideas to <name>?"
    Model->>S3: GET the picture, if its URL is on the bucket
    S3->>Model: The image
    Model->>Model: Save it in Application Support
```

`AppModel` reads `hasSavedSession()` at launch, which reads the Keychain, so the first frame is already right, and the
list is the first screen either way. When the scene becomes active, `checkSession()` asks for a valid token, which
refreshes it if it's due. Only Buffer rejecting the refresh token ends the session, and the list's row then says so.
A Keychain read at launch can fail, which looks like no session, so while signed out `checkSession()` reads
`hasSavedSession()` again and signs in if it's there now. It stops looking once a sign-out or Buffer has ended a
session, as a failed sign-out leaves its tokens behind. Everything that needs a token calls `validAccessToken()`,
and `OAuthAuthService` makes sure only one refresh ever runs, because reusing a refresh token revokes the session:
[`43-single-use-refresh-tokens.md`](decisions/43-single-use-refresh-tokens.md).

**Signing in again.** A sign-in from before 1.2 can't upload, so while a picture or video waits for that, the list shows
a row with Sign in again ([`162-ask-when-a-picture-waits.md`](decisions/162-ask-when-a-picture-waits.md)). It runs the
same sign-in, with the old session still in use until the new one is saved
([`162-keep-the-session-until-the-next-one.md`](decisions/162-keep-the-session-until-the-next-one.md)):

```mermaid
sequenceDiagram
    participant Model as AppModel
    participant Queue as SubmissionQueue
    participant Auth as OAuthAuthService
    Model->>Queue: pauseSending(), then hold what waits
    Model->>Auth: signIn()
    alt It works
        Auth->>Auth: Save the new session over the old one
        Model->>Queue: sessionChanged(), then hold what was saved meanwhile
        Model->>Queue: resumeSending()
        Model->>Model: As after any sign-in: the account, then "Send N ideas to <name>?"
    else Cancelled, refused or failed
        Note over Auth: The old session was never touched
        Model->>Queue: Release what this held, then resumeSending()
    end
```

**Which account.** `AppModel.account` is who's signed in: its name and email, for the toolbar chip's initials, the
menu's header and the question after sign-in. `AppModel` asks for it right after a sign-in, before that question, and
then from `checkSession()`, once the session checks out, at most once an hour. It asks through `SubmissionQueue`
(`fetchAccount()`), as the query counts toward the same rate limit as sending ideas: the queue doesn't ask while Buffer
has asked to wait, and a 429 on it starts that wait for ideas too. A request that never reached Buffer, offline or held
back by the limit, doesn't count toward the hour. The answer is saved, with when it came, in `KeychainAccountStore`, a
Keychain item of its own with the session's accessibility, so the name shows from the first frame after a relaunch with
no network. It's never part of the saved session: [`92-account-cache.md`](decisions/92-account-cache.md). A failed
fetch keeps what's saved and never changes `isSignedIn`. The account is forgotten, here and in the Keychain, on
sign-out, when Buffer ends the session, and when a sign-in succeeds, as that may be someone else; a fetch that finishes
after any of those shows nothing.

**The account's picture.** The account query also asks for `avatar`, which `BufferAccount` keeps as `avatarURL` only
if it's `https` on exactly `buffer-account-avatars-bucket.s3.amazonaws.com` (`BufferAccount.avatarHost`), Buffer's own
bucket on S3. Anything else is `nil`, and the chip shows initials. `AccountCache` hands the URL to `AvatarCache`, which
downloads it through `AvatarDownloader` only when it differs from the saved picture's, and never asks for one URL twice
in a launch, even if it failed. At sign-in that comes after the question, so the question never waits for a picture; at
each foreground it comes after the hourly account check. `HTTPAvatarDownloader` checks the host again, sends no token
or cookies, follows no redirect (`URLSession.forAvatars()`), and keeps only what ImageIO can draw. It's S3, not Buffer's
API, so it doesn't go through `SubmissionQueue` or count toward the rate limit. `FileAvatarImageStore` keeps the
picture as one file in the app's own Application Support, never the App Group or `URLCache`, named after a SHA-256 of
its URL, readable after first unlock and out of backups. `AppModel.avatarImage` shows it from the first frame after a
relaunch with no network. A failed download, or one that isn't an image, keeps the picture that was showing, or
initials, and never changes `isSignedIn`. An account with no picture deletes the saved one, and the picture is deleted
everywhere the account is forgotten; a download that ends after that shows nothing. The URL holds the account's ID, so
it's never logged: [`108-avatar-from-buffers-s3.md`](decisions/108-avatar-from-buffers-s3.md).

## Sending to Buffer

```mermaid
flowchart LR
    subgraph when["When: anything may call run()"]
        Launch["Launch, foreground"]
        Saved["A dictation saved"]
        Back["Connection returns"]
        Bg["Background refresh, leaving the screen,<br/>an upload that ended without the app"]
        Timer["Back-off or rate limit ends, or a batch's window"]
    end
    subgraph queue["SubmissionQueue: one pass at a time"]
        TakeIn["Take in the inbox"]
        Read["Read pending captures"]
        Planner["What: SubmissionPlanner.plan"]
        Close["Close the batch: store its batchID"]
        Send["createIdea, one per batch"]
        Read --> Planner -->|"send, or upload first"| Close --> Send
        Send -->|next| Read
    end
    when --> TakeIn --> Read
    Close -->|"files to upload"| Uploader["BufferMediaUploader"]
    Uploader -->|"asset IDs"| Store
    Uploader -.->|"all in: run()"| TakeIn
    Send -->|"Submitted or Failed"| Store[("CaptureStore")]
    Send -.->|"capturesChanged"| List["CaptureListModel"]
    Send -.->|"sessionLost"| Check["AppModel.checkSession()"]
    Send -.->|"rateLimitChanged"| List
    Planner -.->|"wait until"| Timer
```

`SubmissionQueue` asks `validAccessToken()` for a token and reports a 401 with `accessTokenRejected(_:)`. Each pass looks up the organization once. A capture stays `pending` until Buffer has it (`submitted`) or it can't get there without someone stepping in (`failed`). What each failure leads to: [`44-what-gets-retried.md`](decisions/44-what-gets-retried.md). Why a lost response can leave a duplicate: [`44-duplicate-ideas.md`](decisions/44-duplicate-ideas.md).

While Buffer rate limits the queue, `rateLimitedUntil` says until when, and no pass starts before then. The list says
"Buffer asked BufSnap to wait. Trying again in 2 min" and turns Sync now off until then, so it doesn't flash "Syncing…"
for a pass that can't start: [`105-say-when-buffer-asks-to-wait.md`](decisions/105-say-when-buffer-asks-to-wait.md).

All of this runs in the app's process, on the one `AuthService`, except the bytes of pictures and videos, which iOS sends: [`161-background-uploads.md`](decisions/161-background-uploads.md). Signed out, the queue waits quietly without calling Buffer. Before any sign-in, pending captures are held, so they can't reach the next account by themselves, and it asks once what to do with them: [`68-ideas-at-sign-in.md`](decisions/68-ideas-at-sign-in.md).

### Pictures and videos

A batch's files go to Buffer first, each in a request of its own to `uploads.buffer.com`, and then `createIdea` names
them. `SubmissionQueue` closes a batch that's due and hands it to `BufferMediaUploader`, and goes on with the next one,
so a note never waits for a video. Once the last file is in, the uploader asks for another pass:
[`161-uploads-apart-from-the-queue.md`](decisions/161-uploads-apart-from-the-queue.md).

```mermaid
sequenceDiagram
    participant Queue as SubmissionQueue
    participant Uploader as BufferMediaUploader
    participant Preparer as MediaPreparer
    participant Store as captureStore
    participant Transport as UploadTransport
    participant Buffer as uploads.buffer.com
    Queue->>Uploader: upload(batches, organizationID)
    loop Each file without an asset ID, ten at a time
        Uploader->>Preparer: prepare(): no location, within the limits
        Uploader->>Store: record(.sending): the upload's ID
        Uploader->>Transport: start(request, file)
        Transport->>Buffer: POST /uploads, done by iOS, with or without the app
        Buffer->>Transport: 201 with the asset ID, saved at once
        Transport->>Uploader: response(to:)
        Uploader->>Store: record(.finished), if it still waits for that ID
        Uploader->>Transport: discard()
    end
    Uploader-->>Queue: batchReady
    Queue->>Queue: createIdea(text, media)
```

- **A relaunch** uploads only what has no asset ID. If the transport still knows a file's upload, the uploader waits for
  that answer instead of sending the file again.
- **Asset IDs belong to one account.** Any change of a capture's status forgets them in the same write, which covers a
  hold for a sign-in and a Resend, and an answer to an upload from before that isn't saved:
  [`161-upload-ids.md`](decisions/161-upload-ids.md). Uploads also stop then, and when someone signs out.
- **What Buffer answers** decides what's next. No connection only ever waits, however long. The fifth `408`, `5xx` or
  unreadable success for one file fails its batch with `serverTrouble`, as a large video that goes again and again uses
  up mobile data, and Resend starts the count again.
- **A sign-in that can't upload** isn't a failure: pictures wait, text goes on, and `needsSignInForMedia` says so. The
  list then asks to sign in again: see "Signing in".
- **For the list,** `uploadProgress` has the files done and in total of each batch that's uploading right now. The events
  `uploadsChanged` and `signInForMediaChanged` say when to ask again. `CaptureListModel` reads the progress with each
  load, and the batch's header says "Sending 2 of 5".
- **With the app off the screen,** iOS goes on with the uploads it has, and wakes the app once they've ended:
  [`161-background-uploads.md`](decisions/161-background-uploads.md). The app itself stays awake for up to 18 seconds
  after leaving, and after a dictation or a camera session ends, so that a picture gets in and its idea goes. A video that's still being compressed waits for the app to
  run again.

```mermaid
sequenceDiagram
    participant iOS as iOS (background URLSession)
    participant App as BufferSnapApp
    participant Transport as BackgroundUploadTransport
    participant Queue as SubmissionQueue
    participant Uploader as BufferMediaUploader
    Note over iOS: An upload ends with the app suspended or gone
    iOS->>App: Start or resume in the background
    App->>Transport: init: connect to the session, and read the records in Uploads/
    iOS->>Transport: Each answer, saved to its record
    iOS->>Transport: Everything was told
    App->>Transport: collectAnswers() returns
    App->>Queue: run()
    Queue->>Uploader: upload(batches)
    Uploader->>Transport: knownUploads(), response(to:)
    Uploader-->>Queue: batchReady, so createIdea
    App->>iOS: Done, after 18 seconds of waiting at most
```

To try it on a simulator, a Debug build adds a made-up picture with the launch argument `-samplePicture YES`. With
`-mockAuth signedIn` its upload goes nowhere and takes 3 seconds, and `-mockUpload missingScope` or
`-mockUpload refuseFirst` makes it fail. With `missingScope`, Sign in again then works, or fails once first with
`-mockSignIn cancelFirst`.

## Batches

Captures with less than the window between them (5 minutes unless the setting says otherwise) become one idea, in the order they were made, separated by blank lines. Pictures and videos join them the same way, so a picture and the words dictated just after it are one idea. One idea takes at most 10 attachments, and what goes past that starts the next: [`159-ten-attachments-per-idea.md`](decisions/159-ten-attachments-per-idea.md).

A batch with pictures or videos closes before its first upload, and its idea goes once every file is in. Until then
`SubmissionPlanner` passes over it, its text included, and it doesn't hold up later ideas.

```mermaid
stateDiagram-v2
    [*] --> Open: Saved
    Open --> Open: Another capture restarts the window
    Open --> Closed: The window has ended, or Send now
    Open --> Held: Before a sign-in
    Closed --> Submitted: createIdea succeeds
    Closed --> Closed: No answer, so the same text goes again
    Closed --> Failed: Refused, too many server failures, or held
    Failed --> Closed: Resend
    Held --> Closed: Yes to "Send N ideas?"
```

`CaptureBatch.batches` is the one place that groups, and it's pure. An open batch comes from timestamps and the current window, so a relaunch mid-window needs nothing restored, and a wake-up follows from what the planner says. A closed batch comes from its captures' `batchID`, written just before the first attempt, so a retry sends the same text and a capture saved after that goes in the next batch: [`45-batch-membership.md`](decisions/45-batch-membership.md).

- Changing the setting applies at once to whatever is open: [`45-changing-the-window.md`](decisions/45-changing-the-window.md). On a simulator, the launch argument `-batchWindow 20` makes the window 20 seconds, which saves waiting while trying it out.
- Resend works on a batch, and delete on a capture: [`45-resend-and-delete.md`](decisions/45-resend-and-delete.md).
- A batch of several captures shows one status, `CaptureBatch.status`, in its header, and its rows show none: [`189-one-status-per-idea.md`](decisions/189-one-status-per-idea.md).
- A joined batch has no length limit of its own: [`45-joined-batch-length.md`](decisions/45-joined-batch-length.md).
- The wake-up iOS is asked for: [`45-background-wake-at-window-end.md`](decisions/45-background-wake-at-window-end.md).

## The capture file

Only the app reads and writes the captures, in a file in the App Group container. The widget extension isn't in the
App Group: [`106-widget-without-app-group.md`](decisions/106-widget-without-app-group.md). The contract is in
[`App/CLAUDE.md`](../App/CLAUDE.md).

Installs from before #40 have a `captures.json` holding only mock captures. The app deletes it at launch and nothing
reads it: [`40-new-capture-file.md`](decisions/40-new-capture-file.md). Installs from between #40 and #41 can have mock
captures among real ones in `captures-v2.json`, and the app deletes just those at launch:
[`41-remove-mock-captures-by-text.md`](decisions/41-remove-mock-captures-by-text.md).

## Pictures and videos

A capture made by a camera session or a share has `media`: a list of `CaptureMedia`, each naming one file in the
`MediaStore`. `FileMediaStore` keeps the files in the app's own Application Support, each with a small thumbnail that has
none of the file's metadata. They come through the inbox below.

```mermaid
flowchart LR
    Source["A file in the inbox"] -->|"MediaStore.add(copying:)"| Files[("CaptureMedia/<br/>file + thumbnail")]
    Files -->|"CaptureMedia"| Save["captureStore.add(_:)"]
    Save -->|"claim(_:)"| Files
    Change["Delete, Clear Submitted,<br/>sent, launch"] --> CleanUp["MediaCleaningCaptureStore.cleanUp()"]
    CleanUp -->|"deletes what no capture needs"| Files
```

There's one clean-up. `AppEnvironment` puts `MediaCleaningCaptureStore` in front of the capture store, so every delete and
every send goes through it. An unsent capture keeps its files and thumbnails, and a sent one only its thumbnails. A file
whose capture is still to be saved is out of its reach, and if the captures can't be read, it deletes nothing:
[`159-media-files.md`](decisions/159-media-files.md).

The list shows the thumbnails, never the files. `ThumbnailLoader` reads and decodes them off the main thread as rows come
on screen, and keeps only the last 120:
[`163-thumbnails-load-per-row.md`](decisions/163-thumbnails-load-per-row.md).

### The inbox

The share extension and the camera never touch the captures. Each share or camera session is a folder in `MediaInbox/` in
the App Group container, and `MediaIntake`, in the app's process, makes captures of it.

```mermaid
sequenceDiagram
    participant Writer as MediaInboxWriter (extension or camera)
    participant Inbox as MediaInbox/ID/
    participant Intake as MediaIntake (app)
    participant Media as MediaStore
    participant Store as captureStore
    Writer->>Inbox: start(): entry.json
    loop Each file
        Writer->>Inbox: add(): 1.jpg.partial, renamed to 1.jpg once whole
    end
    Writer->>Inbox: complete(at:): entry.json
    Intake->>Inbox: closeReady(): rename to ID.closed, then list the files
    Intake->>Media: add(copying:) each file
    Intake->>Store: add(_:) one capture per 10 files, in one write
    Intake->>Inbox: remove(): rename to ID.done, then delete
```

A crash at any step leaves either the folder or the captures, and the captures' IDs come from the folder's, so the next
try makes exactly what's missing. A folder that was never completed is taken in with the whole files it has: a camera
session's once the app has been relaunched, and a share's after an hour. Why, and what each step prevents:
[`171-media-inbox.md`](decisions/171-media-inbox.md). More files than one idea holds become several captures:
[`171-split-a-big-share.md`](decisions/171-split-a-big-share.md).

`AppEnvironment.takeInMedia()` runs when the app comes to the foreground and on a background refresh. The queue takes in
the inbox too, before each pass and before it holds captures for a sign-in, so a dictation that wakes the app brings along
a picture shared just before it.

### Sharing from another app

```mermaid
flowchart LR
    Sheet["Another app's share sheet"] -->|"NSItemProviders"| Session["ShareSession<br/>(in the extension)"]
    Session -->|"one at a time, file to file"| Inbox[("MediaInbox/ID/")]
    Session --> Whole{"Every file whole,<br/>and the entry complete?"}
    Whole -->|yes| Saved["Saved, and it closes by itself"]
    Whole -->|no| Problem["How many are in BufSnap, and why<br/>the rest isn't, until it's closed"]
    Inbox -.->|"once iOS starts the app"| Intake["MediaIntake (in the app)"]
```

`ProvidedItem` asks for the best format that the other app offers, and copies the file while it has it. Nothing is decoded
or loaded whole, except a picture that was never a file, such as a screenshot that's shared while it's being edited. What
each case leads to: [`164-what-a-share-says.md`](decisions/164-what-a-share-says.md).

The extension has no token and no captures, and never talks to Buffer. To get the share going with the app closed, it
leaves iOS a tiny download that starts 20 seconds later, when the extension is suspended. iOS then starts the app to say
that it ended: [`164-wake-the-app-with-a-download.md`](decisions/164-wake-the-app-with-a-download.md).

```mermaid
sequenceDiagram
    participant Share as Share extension
    participant iOS
    participant Site as wake.txt on BufSnap's site
    participant App
    Share->>iOS: WakeUpDownloads.ask(), once the share is saved
    Note over Share: The sheet closes, and iOS suspends the extension
    iOS->>Site: GET, 20 s later or once there's a connection
    iOS->>App: Start in the background: backgroundTask(.urlSession(matching:))
    App->>App: BackgroundSubmission.takeInShare(): take in the inbox
    App->>iOS: Wake me when the batching window ends
    iOS->>App: Background refresh: send the idea
```

If iOS doesn't start it, the share goes the next time the app runs.

### Before uploading

`MediaPreparer` makes the copy that gets uploaded, without its location and within Buffer's limits. `PreparedMedia` is the
proof: `checked(_:kind:limits:)` reads the copy back, and nothing else can make one. The uploader sends nothing else, with
the kind the copy turned out to be. The copies are in `PreparedMedia/` in Application Support, out of backups, until
their file is in.

```mermaid
flowchart LR
    File["The file in the MediaStore"] --> Kind{"What's in it?"}
    Kind -->|picture| Picture["PictureWriter<br/>same pixels if it fits, or a JPEG"]
    Kind -->|GIF| GIF["GIFMetadata<br/>same frames"]
    Kind -->|video| Video["VideoExporter<br/>same frames if it fits, or compressed"]
    Picture --> Check{"PreparedMedia.checked<br/>no location, and it fits?"}
    GIF --> Check
    Video --> Check
    Check -->|yes| Upload["PreparedMedia, for the uploader"]
    Check -->|"no"| Next["The next smaller copy,<br/>or failed(Capture.Failure)"]
```

An export that iOS stops throws `interrupted` instead, and the capture stays pending. Why:
[`160-always-remove-location.md`](decisions/160-always-remove-location.md),
[`160-hundred-megabytes-per-video.md`](decisions/160-hundred-megabytes-per-video.md).

### The camera

```mermaid
sequenceDiagram
    participant Control as Snap an Idea control
    participant Intent as SnapIdeaIntent (in the app's process)
    participant Model as SnapIdeaModel
    participant Session as SnapIdeaSession
    participant Camera as AppleCamera
    participant Inbox as MediaInboxWriter
    Control->>Intent: Press
    Intent->>Model: open(), before the app is on screen
    Note over Control,Model: A Lock Screen widget tap may only open the app: SnapWidgetActivity calls open() instead
    Model->>Session: A new one, so RootView shows the camera
    Session->>Camera: permission, start()
    loop Each tap: a picture
        Session->>Camera: takePicture(flash:), as the finger comes up
        Camera-->>Session: HEIC, without a location
        Session->>Inbox: add(), then its thumbnail shows in the strip
    end
    loop Each hold of 0.3 s or more: a clip
        Session->>Camera: record(withSound:), after asking for the microphone the first time
        Camera-->>Session: started
        Note over Session,Camera: Let go, 60 s, 95 MB, Done or leaving the app
        Session->>Camera: stopRecording()
        Camera-->>Session: finished(CameraClip): a movie that plays, or none
        Session->>Inbox: add(copying:), then delete the camera's file. Under 0.5 s, a picture instead
    end
    Note over Model,Session: Done, or the app goes to the background
    Model->>Session: Stop the clip under way, and wait for it and the picture under way
    Session->>Inbox: complete(at:)
    Model->>Model: takeIn: the inbox becomes captures, and only then the list shows
    Model->>Camera: stop()
    Model->>Model: onSaved: send or schedule, as after a dictation
```

`SnapIdeaModel` keeps the process awake from the end of a session until what it saved is on its way. Every way a session
can end, and what becomes of its pictures: [`165-camera-session.md`](decisions/165-camera-session.md). Why the app opens
for this: [`165-camera-from-the-control.md`](decisions/165-camera-from-the-control.md). How the Lock Screen widget
gets there: [`191-snap-lock-screen-widget.md`](decisions/191-snap-lock-screen-widget.md).

A clip is a movie from the same capture session as the pictures: `AppleCamera`'s `ClipRecorder` keeps a movie output
there, and adds the microphone only while a clip with sound records. A dictation can run at the same time, so both use
`AppAudioSession`, the app's one audio session, which only the last of them turns off. Every way a clip ends, and why:
[`190-record-clips-in-snap.md`](decisions/190-record-clips-in-snap.md).

## Dictating without opening the app

```mermaid
sequenceDiagram
    participant Surface as Control or widget
    participant Intent as DictateIdeaIntent (in the app's process)
    participant Session as HandsFreeDictationSession
    participant Rules as HandsFreeDictation
    participant Mic as AppleSpeechTranscriber (mixes with others)
    participant Activity as LiveActivityDictationDisplay
    participant Store as CappedCaptureStore
    Surface->>Intent: Press
    Intent->>Session: press()
    Session->>Rules: press(at:) → .start
    Session->>Activity: show(listening), before the mic
    Session->>Mic: start()
    Mic-->>Session: Words so far
    Session->>Activity: show(listening, words)
    Note over Session,Rules: A second press, Stop, 3 s of silence or 60 s → .finish
    Session->>Mic: finish(), cancel() after 3 s
    Session->>Store: add(text capture)
    Session->>Activity: show(saved), then dismiss() 3 s later
```

The system runs `DictateIdeaIntent` in the app's process with the app closed, because it's a `LiveActivityIntent`. Each
press may be a new intent, so it only calls the one `HandsFreeDictationSession` that `BufferSnapApp.init` sets up through
`DictateIdeaIntent.onRun`. `HandsFreeDictation` decides everything from the events and the time: a press only starts a
dictation from idle ([`58-press-while-busy.md`](decisions/58-press-while-busy.md)), and only listening shows a timer.
The `audio` background mode keeps the app running while it listens, and a background task (`BackgroundTaskKeepAlive`)
from the stop until the outcome is gone and the capture is on its way. Why:
[`58-dictate-outside-app.md`](decisions/58-dictate-outside-app.md).

The microphone and speech recognition can only be asked for with the app on screen, so `askForPermissionIfNeeded()` asks when the app opens on the list, until both are decided. It doesn't over the camera, which asks for its own permission, and for the microphone's the first time someone holds the shutter to record a clip.

When only the app can say what went wrong, `press()` returns `.needsTheApp` with a reason: `.liveActivitiesOff` when
there was no Live Activity to show the press on ([`69-no-live-activity-no-mic.md`](decisions/69-no-live-activity-no-mic.md)),
or `.permission(_:)` when a permission isn't granted, which also shows "Can't listen yet" in the Live Activity. On iOS 26
and later, `DictateIdeaIntent` then calls `continueInForeground`, and `AppModel.showDictationNotice(for:)` turns the
reason into a `DictationNotice`, an alert with Open Settings (none for `.restricted`, and no alert for an undecided
permission, which the app asks for as it opens). `AppModel.speechPermission` is read each time the app becomes active,
after any asking, and while it's refused or restricted, `permissionNotice` puts a `PermissionRow` at the top of the
list: [`99-say-when-a-permission-is-off.md`](decisions/99-say-when-a-permission-is-off.md).
