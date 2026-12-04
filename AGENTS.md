# AGENTS.md — permanent instructions for AI coding agents

Product: **Grooveyard**, a native macOS app that exports an Apple Music library into `Music/Album Artist/YYYY - Album/NN - Title.ext` for a generic MP3 player. Full requirements: `SPECIFICATION.md` (source of truth; do not silently change goals).

## Start of every session
1. Read this file, then `PROJECT_STATUS.md`, `ROADMAP.md`, and the latest file in `docs/checkpoints/`.
2. Read only the `SPECIFICATION.md` sections relevant to the current task.
3. Inspect the real repo and `git status`; report any mismatch with the docs before changing code.
4. Do not trust earlier AI summaries. Verify by building and running tests.

## Hard rules
- Never reconstruct a source path from metadata; use the location Music reports.
- Never modify, move, rename or delete source files. Copy bytes unchanged (no transcoding, no tag edits).
- Never overwrite an existing destination file silently.
- No network access, telemetry, accounts or third-party dependencies in the MVP.
- Never claim something works unless it was built/run. Label status as Implemented / Tested / Unverified.
- No paid API or service usage without explicit developer approval.
- No destructive git commands without explicit approval.

## Architecture (keep these layers separate)
- `Sources/ExporterCore` — pure Swift logic (models, name sanitizing, year selection, naming schemes, destination planning, library-output parsing, source-folder grouping). No AppKit/SwiftUI/AppleScript. Must stay testable with `swift test`.
- `Sources/MusicReader` — reads Music via an `osascript` child process (macOS only, no UI). `Sources/ExporterEngine` — the safe copier (Foundation + CryptoKit; no UI). `Sources/music-scan` — command line check of the real library (`swift run music-scan`); it copies only with an explicit `--export-to FOLDER --copy`.
- Music access (AppleScript bridge + location conversion) — separate module/file group, not yet written.
- File copier (temp-file copy, SHA-256 compare, cleanup) — not yet written.
- SwiftUI app — thin; talks to the layers above.
- `tools/poc` — throwaway scripts used for investigation.

## Working style
- One small milestone at a time; define acceptance criteria first; test before calling it done.
- Prefer focused edits over rewrites. Do not refactor unrelated code.
- At each milestone end follow the checkpoint procedure in `SPECIFICATION.md` ("Checkpoint procedure") and update `PROJECT_STATUS.md`, `ROADMAP.md`, `DEVELOPMENT_LOG.md`, plus a new numbered file in `docs/checkpoints/`.

## Environment note
Build/test needs a Mac with Xcode and Music.app. Verified environment: macOS 26.7.3, Xcode 27.2, Swift 6.3.3 (see `PROJECT_STATUS.md`). Code may be drafted on any machine, but only `swift build`, `swift test` and the Music scripts run on the Mac count as verification.
