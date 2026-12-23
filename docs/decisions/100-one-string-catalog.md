---
date: 2026-12-23
issue: 100
status: accepted
---

# One String Catalog for the app, the widget and the share extension

**Decision:** Every text is in `Shared/Localizable.xcstrings`, which all three targets compile into their own bundle, Core's
texts included. The English text is the key. `just strings` updates the catalog from the texts the compiler finds, and
`just test` fails if the two differ. The permission prompts are in `App/InfoPlist.xcstrings`.

**Why:**

- **One catalog:** a `LocalizedStringResource` looks in the main bundle of the process it runs in, so Core's guide steps and
  the control's name are found wherever they're shown, without a bundle at each text. The app and the widget share many
  texts, which are translated once. The tests compile the widget's and the share extension's views into the app's test
  host, whose bundle then has their texts too. Each extension carries the app's texts as well, which is a few KB.
- **From the terminal:** Xcode fills a catalog only when its GUI builds. `xcstringstool sync` does the same with the
  `.stringsdata` files that `SWIFT_EMIT_LOC_STRINGS` makes the compiler write. The setting is on `xcodebuild`'s command
  line, since `project.yml`'s settings don't reach a Swift package.
- **One of a kind keeps a sentence of its own** ("1 picture", "3 pictures"), as before. English and Chinese need no more. A
  language with more plurals gets them as variations of the second sentence.

**What to look out for:**

- The compiler leaves out the second text of a `? :` that's assigned to an optional `LocalizedStringResource`. No check
  notices, so write an `if` there.
- A prompt in `InfoPlist.xcstrings` without English shows its key, such as `NSCameraUsageDescription`, to the user.
  `LocalizationTests` compares the English with Info.plist's.

Rejected: a catalog per target, which would translate the shared texts several times, and one in Core with
`Bundle.module`, which every text there would have to name.
