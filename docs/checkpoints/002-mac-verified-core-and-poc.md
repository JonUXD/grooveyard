# Checkpoint 002 — 2026-11-29

**Phase:** Local MVP. **Objective:** verify ExporterCore and the Music scripting PoC on the real Mac.
**Spec:** see `SPECIFICATION.md`. Previous: checkpoint 001.

## Completed and verified
- Environment: macOS 26.7.3 (25G342), Xcode 27.2 (27B52), Swift 6.3.3, arm64.
- `swift build` succeeds. `swift test`: **19 XCTest tests, 0 failures** (13 DestinationPlanner, 6 NameSanitizer; synthetic data).
- PoC `tools/poc/dump_library.applescript` run on the real library: 25-track sample, then full dumps (2928 tracks, ~2 min; 2897 tracks and 1 unavailable at the last dump, ~1 min; the last one was fixed afterwards, not re-dumped).
- Location conversion: direct `POSIX path of` and `as alias` both succeeded for 2905/2905 tracks with a location; all files exist on disk; accents and 305 apostrophe paths fine.
- Repo pushed to GitHub (private): commit `a8aec04` on `main`.

## Files modified since checkpoint 001
`tools/poc/dump_library.applescript` (variable renames), `Tests/.../ExporterCoreTests.swift` (argument order), `.gitignore` (created), `tools/export_context.py` (new). Docs updated in this checkpoint: `PROJECT_STATUS.md`, `ROADMAP.md`, `DEVELOPMENT_LOG.md`.

## Decisions
See `DEVELOPMENT_LOG.md`, entry 2026-11-29 (path strategy, Album Artist fallback, destination-inside-library guard, artwork handling).

## Tools introduced
`tools/export_context.py` (Python 3 stdlib only): bundles repo text files into one .txt for pasting into chat models. Sandbox-tested only.

## Commands and results
- `xcodebuild -version` → Xcode 27.2 · `sw_vers` → 26.7.3 · `swift --version` → 6.3.3
- `swift build` → Build complete · `swift test` → 19 tests, 0 failures
- `osascript tools/poc/dump_library.applescript [N] > /tmp/poc*.tsv` → see findings in `PROJECT_STATUS.md`

## Known issues
- Earlier no-location tracks (cause unconfirmed: missing file vs streaming) have since been fixed in Music; the PoC does not read track `kind` yet.
- Planner has not been run on real library data.
- Not yet tested: Swift Music reader, copier, SHA-256 verification, UI, packaging.

## Remaining work
M3–M7 per `ROADMAP.md`.

## Next recommended task
Milestone 3: Swift Music reader (with `kind`), then run `DestinationPlanner` on the real library and review the planned folder list before building any copier.
