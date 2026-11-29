# DEVELOPMENT_LOG

Significant discoveries and decisions, newest last.

## 2026-11-22 — Checkpoint 001
- **Environment finding:** the first session ran on Linux (no `swift`, `swiftc`, `xcodebuild`, `osascript`, `hdiutil`). Building, running and testing were impossible, so M1 could not be executed. Code written this session is unverified.
- **Decision — bulk AppleScript reads:** the PoC fetches each property for all tracks in one Apple event (`name of (tracks 1 thru N of library playlist 1)`) instead of one event per track, which should matter for libraries with thousands of tracks. Unverified.
- **Decision — location conversion deferred:** the PoC records three strategies side by side (`location as text`/HFS, `POSIX path of (loc as alias)`, `POSIX path of loc`). No Swift converter is written until the real behaviour is known. If only HFS text works, use `CFURLCreateWithFileSystemPath(..., .cfurlhfsPathStyle, ...)` (deprecated; verify) or a shell/`alias` fallback.
- **Decision — filename safety is FAT-aware:** besides `/` and `:`, the sanitizer replaces `\ * ? " < > |` with `_`, strips leading dots (hidden files / traversal), trims trailing dots and spaces, suffixes Windows-reserved names (`CON`, `NUL`, …) with `_`, normalizes to NFC and caps components at 180 UTF-8 bytes. Rationale: destination is usually a removable MP3-player volume (FAT32/exFAT).
- **Decision — album year:** use Music's `year`; if tracks of one album disagree, take the most common positive year, ties to the earliest. Isolated behind `AlbumYearSelecting`.
- **Decision — collisions:** deterministic order (disc, track, title, persistentID). First track keeps the name; later ones get ` (Track Artist)`, then ` (2)`, ` (3)`. Comparison is case-insensitive and NFC-normalized (APFS default and FAT are case-insensitive).
- **Decision — tracks with unset disc in a multi-disc album** go in the album folder root (no `Disc 0`).
- **Decision — duplicate sources:** if two Music entries point at the same file, export it once and report the other.
- **Provisional:** `Package.swift` targets macOS 12 / tools 5.7 until the Mac's versions are known. MVP is expected to be non-sandboxed for local builds; if sandboxed or hardened, add `NSAppleEventsUsageDescription` and the `com.apple.security.automation.apple-events` entitlement.
