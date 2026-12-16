---
date: 2026-12-16
issue: 164
status: accepted
---

# The share extension links a module with only the inbox in it

**Decision:** The inbox moved out of BufferSnapCore into `BufferSnapInbox`, a second module in the same package. BufferSnapCore builds on it and re-exports it, so the app's code and the tests still import only BufferSnapCore. The share extension links `BufferSnapInbox` and nothing else of ours.

**Why:** A static library comes along whole. The widget uses two small types of BufferSnapCore, and its Release binary still has `OAuthAuthService`, the Keychain stores, Buffer's URLs, `URLSession` and `UserDefaults` in it (`nm -u` and `strings`). The share extension must never sign in, refresh a token or write the captures (`43-single-use-refresh-tokens.md`, `46-no-file-coordination.md`), and what isn't in a binary can't be called by mistake, now or after some later change. It also means a smaller process to start, and nothing to declare in its privacy manifest.

**`@_exported import`** has an underscore because Swift doesn't promise to keep it as it is. The alternative is an `import BufferSnapInbox` in every file that uses the inbox, which says nothing a reader needs to know. If Swift ever drops it, that's the fix.

Rejected: linking BufferSnapCore like the widget does, and only promising not to call the rest; and compiling a list of Core's files into the extension, which the tests for its views couldn't share.
