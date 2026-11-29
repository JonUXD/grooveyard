# PROJECT_STATUS

Updated: 2026-11-22 · Checkpoint 001 · Phase: Local MVP, Milestone 1 pending

## Honest summary
Nothing has been compiled, run or tested. The code and script below were written in a Linux sandbox with no Swift toolchain, no Xcode and no Music.app. Treat all of it as **Unverified** until the commands under "Next task" are run on a Mac.

## Status by component
| Component | Files | Status |
|---|---|---|
| Spec + steering docs | `SPECIFICATION.md`, `AGENTS.md`, `ROADMAP.md`, `DEVELOPMENT_LOG.md` | Written |
| Music scripting PoC | `tools/poc/dump_library.applescript` | Implemented, **Unverified** (never run) |
| Core: name sanitizer | `Sources/ExporterCore/NameSanitizer.swift` | Implemented, **Unverified** (never compiled) |
| Core: year selection | `Sources/ExporterCore/YearSelection.swift` | Implemented, **Unverified** |
| Core: destination planner (layout, multi-disc, collisions, unavailable/duplicate sources) | `DestinationPlanner.swift`, `TrackRecord.swift` | Implemented, **Unverified** |
| Core unit tests | `Tests/ExporterCoreTests/` | Written, **never run** |
| Music reader / location conversion | — | Not started (depends on PoC result) |
| Copier / SHA-256 verification | — | Not started |
| SwiftUI app, `.app`, `.dmg`, README for users | — | Not started |

## Key open questions (answer via Milestone 1 on the Mac)
- Does `location` convert via `as alias` + `POSIX path of`, via direct `POSIX path of`, or only via HFS text → URL?
- Does `location of (tracks 1 thru N of library playlist 1)` work in bulk, and what does it return for cloud-only tracks?
- Does Music expose any original-release-date property usable for the album year? (MVP: no; uses `year`.)
- macOS version, Xcode/Swift version, resulting deployment target (`Package.swift` says macOS 12, provisional).

## Known issues
- Repo is not yet under git. Run `git init` and commit before continuing.
- No `.xcodeproj`/app target yet; only a Swift package exists.

## Next task (Milestone 1)
On the Mac, in the project root:
1. `sw_vers; xcodebuild -version; swift --version`
2. `swift test` — fix any compile errors/test failures in ExporterCore.
3. `osascript tools/poc/dump_library.applescript 25 > /tmp/poc_25.tsv` (approve the Automation prompt), inspect which location columns work, then run without the limit and compare `# library tracks` with Music's own count.
4. Record results in `DEVELOPMENT_LOG.md`, then write checkpoint 002.
