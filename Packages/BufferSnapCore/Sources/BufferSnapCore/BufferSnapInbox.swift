// Whoever imports BufferSnapCore gets the inbox too. It's a module of its own only for the share extension, which must
// not link the rest: `docs/decisions/164-the-extension-links-only-the-inbox.md`.
@_exported import BufferSnapInbox
