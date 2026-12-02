---
status: accepted
---

# The CLI reads the history database directly, read-only

The `clipt` command-line tool opens `~/Library/Application Support/clipt/history.sqlite` itself, through a read-only `ClipReader` in ClipCore. It does not talk to the running app. It never writes to the database: it runs no migrations and creates no files. `clipt copy` writes only to the system pasteboard, and a running app records that write the same way it records any other copy. We picked this over adding IPC (an XPC service, a socket or a URL scheme) because the app has no IPC surface today. Reading the database directly means the CLI works when the app isn't running, and the WAL journal lets it read while the app writes. Keeping the app as the **only writer** means the app's in-process change stream still sees every change, with no locking or cross-process notification to build.

## Consequences

- **The database schema is now an interface.** The CLI ships inside the app bundle, so the two always match versions. `ClipReader` still checks that it recognises the schema version, and it refuses to read one it doesn't.
- **`copy` depends on the app's capture.** If the app isn't running, or Terminal is on the ignored-apps list, the item reaches the clipboard but doesn't move to the top of the history.
- **Commands that change history** (delete, pin, clear, add) need IPC or a second writer, so this decision has to be revisited before they're built.
- **Encryption:** if the database is ever encrypted (the SQLCipher plan in `ClipStore.swift`), the CLI needs a way to get the key. Today that's not an issue: any process running as the user can already read the plaintext database.
