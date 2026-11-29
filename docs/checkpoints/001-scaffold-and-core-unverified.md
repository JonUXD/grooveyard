# Checkpoint 001 — 2026-11-22

**Phase:** Local MVP. **Objective:** scaffold the repo and prepare M1/M2 as far as possible without a Mac.
**Spec:** see `SPECIFICATION.md` (not repeated here).

## Completed (all unverified)
- Project docs: `AGENTS.md`, `SPECIFICATION.md` (copy of the brief), `PROJECT_STATUS.md`, `ROADMAP.md`, `DEVELOPMENT_LOG.md`.
- `tools/poc/dump_library.applescript` — full-library dump + three location-conversion strategies + on-disk existence check.
- Swift package `MusicExporter` with library `ExporterCore`: `TrackRecord`, `NameSanitizer`, `AlbumYearSelecting`/`MusicYearSelector`, `DestinationPlanner`, and XCTest tests.

## Files created
All files in the repo (new project). No existing files modified.

## Decisions
See `DEVELOPMENT_LOG.md`, entry 2026-11-22.

## Dependencies / tools introduced
None (Foundation + XCTest only).

## Build and test commands and actual results
- `uname -a` → Linux. `which swift swiftc xcodebuild osascript hdiutil` → none found (only `git`, `zip`, `tar`).
- **No build, no `swift test`, no script run was possible.** Nothing was executed against Music.

## Known bugs / outstanding issues
- Code never compiled; expect possible compile errors and test mismatches.
- PoC script never run; AppleScript behaviour (bulk `location` fetch, enum-to-text for `cloud status`, `do shell script` Unicode handling) is assumed.
- Not a git repository yet.

## Remaining work
M1 verification, M3–M7 per `ROADMAP.md`.

## Git commit
None (no repository).

## Next recommended task
Run the four steps under "Next task" in `PROJECT_STATUS.md` on the Mac, then write checkpoint 002 with real results. Suggested first commit after `swift test` passes: `git init && git add -A && git commit -m "Scaffold, docs, ExporterCore"`.
