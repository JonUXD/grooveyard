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

## 2026-11-29 — Checkpoint 002 (first run on the real Mac)
- **Environment:** macOS 26.7.3, Xcode 27.2, Swift 6.3.3. Command Line Tools alone were active at first; Xcode had to be selected (`xcode-select -s`). Swift Testing prints "0 tests" because our tests are XCTest; harmless.
- **Bug fixed — test helper:** three test calls passed `trk:` before `year:`; Swift requires declaration order. Library code compiled unchanged.
- **Bug fixed — PoC variable names:** inside `tell application "Music"`, the variable `names` raised `-10003 Access not allowed`. Renamed all list variables to `*List`. Note for scripts: macOS `sed` does not support `\b`; use `perl -pi -e` for word-boundary renames.
- **Automation permission:** the prompt names the host app (VSCodium when run from its terminal), not "Terminal".
- **Finding — location conversion:** `POSIX path of loc` and `POSIX path of (loc as alias)` both work for every track that has a location (2905/2905), including accents, `¿`, apostrophes. **Decision:** use the direct form, alias as fallback; Swift side to confirm what `NSAppleScript` returns.
- **Finding — unavailable tracks:** missing `location` shows as `missing value`. Includes iCloud purchases not downloaded (`cloud status` = `purchased`) and `unknown` tracks. `cloud status` is `unknown` for normal local files, so it is not a local-file signal. One no-location track plays in Music (likely streaming); to confirm with the track `kind`.
- **Finding — performance:** full dump takes 1–2 minutes, dominated by the per-track `test -e` shell calls in the PoC; the Swift reader should use `FileManager` and bulk property fetches. Unverified.
- **Finding — artwork:** source files have no embedded artwork; Music displays covers from its own cache (and fetches missing ones from its catalog over time). The exporter copies bytes unchanged, so copies carry only embedded art. Per-track artwork is readable through the scripting interface, so a future optional `cover.jpg` is feasible without tag editing.
- **Decision — Album Artist fallback:** keep track Artist when Album Artist is blank (605 tracks affected; only 2 are "feat." cases; at most 12 albums could split). Revisit after seeing the real preview.
- **Decision — safety rule:** destination must not be inside Music's own media folder.

## 2026-11-30 — Checkpoint 003 (naming schemes, Music reader, source folders; unverified)
- **Environment:** written in a Linux sandbox again, so nothing below has been compiled or run. The first job on the Mac is `swift build && swift test`.
- **Decision — configurable folder styles:** layout is data (`NamingScheme`): folder levels (Artist > Album > Song, Album > Song, Song only), album folder format, song number format, song content, disc-folder toggle. Presets are named after common conventions and are shortcuts over those choices; the UI shows "Custom" when the choices match no preset. A token pattern string is derived for display only. A free-text token editor is post-MVP. Trigger: the user previously kept album-only folders (`2023 - Album/01 - Title.mp3`).
- **Decision — folder-level collisions:** without an artist level two albums can share a folder name. The later album in (album artist, album) order gets ` (Album Artist)` appended, then a number. Albums with different years do not collide in year formats.
- **Decision — year-less albums:** every year-bearing format writes `Unknown Year` rather than dropping the year.
- **Decision — reader via `osascript` child process:** off the caller's thread, no `NSAppleScript` main-thread rules, stdout parsed by a pure parser. Output uses ASCII RS/US separators so no escaping is needed. No per-track shell or existence checks in the script (the PoC's `test -e` per track was the slow part); the parser checks files with `FileManager`. **Risk to verify:** when this moves into a signed `.app`, the Automation prompt must name our app, not `osascript`; if it does not, switch to in-process `NSAppleScript` or ScriptingBridge in M5.
- **Decision — unavailable reasons** come from track class, `kind` and `cloud status`: purchased/matched not downloaded, streaming only (URL track / subscription / Apple Music kind), file missing on disk (path shown), or no file in Music.
- **Decision — source folders:** main folder = deepest directory with more than half the tracks (stops early at a directory that holds files itself); other tracks are grouped by their containing folder; the biggest group is labelled main. The library folder is whatever the tracks say, never assumed. Known limit: a tiny library dominated by one artist may label an album folder as main; all folders are still listed and filterable, so this only affects the label.
- **UI:** mockup approved with a Folder levels builder (preset dropdown, three level cards, album/song options, live preview with collision notes) and a "Where your files are" card on the scan page.
- **Decision — Trash (2026-11-30):** a track whose file is in a `.Trash`/`.Trashes` folder is reported as unavailable ("File is in the Trash") and never exported. Found when the first real scan showed one track in `~/.Trash`. First real runs: 2897 tracks read in about 10 s (PoC took about 2 min); fixing blank Album Artists in Music cut folders from 222 to 192 and adjusted names from 42 to 0.

## 2026-12-01 — Checkpoint 004 (safe copier, M4; unverified)
- **Environment:** written in a Linux sandbox while the developer was away; nothing compiled or run. Unattended-run reading of open questions: take the conservative option and record it here.
- **Decision — separate target:** `ExporterEngine` (Foundation + CryptoKit) holds all file copying so `ExporterCore` stays pure. The engine is blocking; the app and the CLI call it off the main thread.
- **Decision — copy method:** chunked copy (1 MiB) to a hidden temp file in the destination folder (`.musicexporter-partial-<uuid>`), flushed to disk, then (default) read back and compared by SHA-256 with the hash computed while reading the source, then `moveItem` to the final name. `moveItem` fails if the destination exists, so a file that appears meanwhile is reported as a conflict, never replaced. A half-written file therefore never carries its final name. Verification can be switched off (`verifyAfterCopy: false`). Caveat: a read-back may be served from the OS cache, so it proves the bytes written match, not necessarily what the device stored; the SHA-256 acceptance check (spec section 11) is still done by hand with `shasum -a 256` in M6.
- **Decision — repeated exports (spec section 8):** destination exists and is byte-identical (same size, same SHA-256) -> "already present"; exists but differs (size or content) -> "conflict", not overwritten, run continues.
- **Decision — destination guard:** the export folder is `<destination>/Music`. Refused when it is inside, equal to, or contains any folder holding library tracks. The guard gets every library folder from the full scan (not only the ones in a partial plan), so a small test batch cannot be pointed at another part of the library. Comparison resolves symlinks and is case/NFC-insensitive. This covers the "pick `~/Documents/iPod Music` as destination" mistake.
- **Decision — per-file failures never stop the run;** whole-export problems (missing or unwritable destination, overlap, not enough free space plus 16 MiB margin) throw before anything is written. Free space counts only files not already present with the same size.
- **Decision — cancellation:** checked between files and between chunks; the current temp file is deleted; remaining items are reported as cancelled. `music-scan` maps Ctrl-C to cancellation.
- **Decision — stale temp files:** at the start of a run, leftover `.musicexporter-partial-*` files below `<destination>/Music` (from a crash or power loss) are removed and counted.
- **Decision — path safety:** planned paths must be relative, start with `Music/`, and contain no empty, `.` or `..` components; otherwise the item fails without touching the disk.
- **Decision — copies are real copies:** data is read and written chunk by chunk, so no clones, aliases, symlinks or hard links. The source is only ever opened for reading. Modification time is copied best-effort (FAT stores 2 s resolution).
- **Decision — CLI safety:** `music-scan --export-to FOLDER` is a dry run (it classifies files and checks space and the guard, writes nothing). Only `--copy` writes. `--max-files N` limits the batch for the first real test. Report: `/tmp/music-scan-export-report.tsv`.
- **Not done on purpose:** parallel copying (USB players are slower with parallel writes), resume of half-copied files (they are deleted and redone), deleting files from the destination (exporter, not a sync tool), artwork or tag handling.
- **Verified (2026-12-01 evening):** 70 tests pass. Real batch of 20 files copied and re-run: all "already present" (the engine only says that after matching size and SHA-256). Artwork present. Destination folder must exist before the run (design choice, not a bug).


## 2026-12-01 — Checkpoint 006 (SwiftUI app, M5; unverified)
- **Environment:** Linux sandbox again, nothing compiled. First job on the Mac: `swift build && swift test`.
- **Decision — structure:** all screens and state live in a library target `ExporterUI` (so `swift build` checks them and tests could reach them); `MusicExporterApp` is a tiny executable (`swift run MusicExporterApp`) for development; the Xcode app target will contain only a `@main` file importing `ExporterUI`.
- **Decision — one `AppModel`** (`@MainActor ObservableObject`) holds scan results, selection, scheme, plan, destination checks and export progress. Reading Music, planning, preflight and copying run off the main thread; planning restarts (previous task cancelled) whenever folders, artists or the scheme change.
- **Decision — selection:** artists come from Album Artist, else Artist, else "Unknown Artist" (same rule as the artist folder), grouped case/NFC-insensitively. Unticking a source folder or artist removes those tracks from the plan. Only tracks with a file can be selected.
- **Decision — Preview** shows at most 300 lines of the folder tree plus "...and N more folders"; the full plan is still what gets copied.
- **Decision — destination:** picked with a folder panel; must already exist; export goes into `<chosen>/Music`. The overlap guard gets every library folder from the full scan.
- **Decision — duplicates in the destination:** skip-only for the MVP (identical = already there, different = conflict, never overwritten). A "keep both" option is post-MVP.
- **Decision — macOS 13 minimum** (SwiftUI window and formatting APIs).
- **Open risk:** Automation permission when the osascript child process runs inside a signed `.app` (the prompt may name `osascript` or not appear). Test in the Xcode build; fall back to in-process `NSAppleScript` if needed.

## 2026-12-02 — Memory growth during a big export (fix)
- **Finding:** exporting about 29 GB made the app use about 29 GB of memory (macOS "out of application memory", app paused). Cause: the copy and hash loops run synchronously on one background thread and never drained their autorelease pool, so every 1 MiB chunk read stayed allocated until the export finished. Small tests (20 files) hid it.
- **Fix:** `autoreleasepool` around every chunk (copy and SHA-256 loops) and around each file in the run loop. Memory should now stay near the size of one chunk. To verify on the next big export: Activity Monitor, Memory column for the app, should stay in the tens of MB.
- **Lesson:** M6 must watch memory on a large export, not only correctness.

## 2026-12-02 — First full-library export (M6 start) and `._` helper files
- **Result:** full library exported to a SanDisk USB stick (exFAT/FAT type): 2882 files on the stick, equal to the plan; no `.musicexporter-partial` leftovers; export finished after the memory fix. (Spot checks and player test: to be recorded.)
- **Finding:** macOS wrote a hidden `._name` helper file next to every copied file on the USB stick (2634 of them while counting mid-run). They are not music and some MP3 players list them as broken tracks. Removed by hand with `find ... -name '._*' -type f -delete`.
- **Decision:** the app now removes them itself at the end of every export (`ExportEngine.removeAppleDoubleFiles`), only below `<destination>/Music`, and only when the real file with the same name sits next to it. The summary shows how many were removed. Disk-level files (`.Spotlight-V100`, `.Trashes`, `.fseventsd`) are macOS's and are left alone.

## 2026-12-02 — Speeding up repeat exports
- **Finding:** re-running a 25 GB export reads every original and every copy in full to compare checksums (about an hour over USB).
- **Decision — quick check (app default, CLI `--quick`):** a file already at the destination with the same size and a modification time within 2 seconds of the original is "already there" without reading either file. We copy the original's modification time onto each copy, so this matches files this app wrote. If size or time differ, the full SHA-256 comparison still runs, and differing content is a conflict (never overwritten). The engine's own default stays the full comparison so the tests and the CLI check stay strict.
- **Trade-off:** the quick check cannot see silent corruption on the drive (same size and date, different bytes). The full comparison remains available (untick the option; CLI without `--quick`) for an occasional deep check, e.g. before a release or after a drive problem.
- **Decision — verify-after-write is a switch** (`--no-verify`, app checkbox); default stays on.
- **Testing without full runs:** use `--max-files`, a one- or two-artist selection in the app, dry runs, and spot `shasum` checks. Reserve full-library runs for milestones.

## 2026-12-04 — Name decided: Grooveyard
- **Decision:** the app is called **Grooveyard** (working name "Music Exporter" retired). It can still be changed before the repo goes public; web search on 2026-12-03 found no Mac app or GitHub project with that name (a DJ and a royalty-free music album use it; a different Mac app is called "grooves"). Domain and exact GitHub names not checked.
- **Decision:** wording says "player" / "MP3 player", not "USB stick": the destination is any folder, in practice usually an MP3 player that shows up as a drive. The icon (USB stick with a vinyl record) stays; the tagline is "Copy your Apple Music library to your MP3 player".
- **Done:** window title, sidebar title and permission text in the app now say Grooveyard. Xcode project rename steps in `docs/XCODE_APP_SETUP.md`. Internal module names unchanged.
- **Open:** README and licence, bundle identifier, GitHub repo name, public release.

## 2026-12-04 — Release 1.0.0
- Published v1.0.0 on GitHub Releases: unsigned, ad-hoc-signed `Grooveyard-1.0.0.dmg`; users do the one-time "Open Anyway". No paid Apple account used.
- Licence: MIT. Copyright holder: the developer's name.
- Privacy decision: commits use the GitHub noreply email. History was rewritten (`git filter-branch`) before the repo was published; the repository was recreated as `grooveyard` and the old private repository deleted so the old email does not remain on GitHub.
- Wording decision: the README and app talk about an "MP3 player"; the destination is any existing folder.
