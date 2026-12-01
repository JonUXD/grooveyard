# Checkpoint 003 — 2026-11-30

**Phase:** Local MVP. **Objective:** configurable folder styles, Swift Music reader, source-folder filter. **Spec:** `SPECIFICATION.md` §5 (folder styles), §7 (source folders). Previous: checkpoint 002.

## Completed (written, NOT verified: no Swift toolchain in the session)
- `NamingScheme` + planner refactor: three folder levels, five album formats, four number formats, four song contents, disc-folder toggle, seven presets, folder-level collision handling. About 20 new tests in `NamingSchemeTests.swift`; the 19 existing tests are untouched and should still pass.
- `MusicLibraryParser` (pure): parses the reader output; classifies unavailable tracks. `SourceFolders` (pure): main folder and per-folder counts, exclusion filter. Tests in `LibraryParsingTests.swift`.
- `MusicReader` target (osascript child process) and `music-scan` executable. `Package.swift` now has targets `ExporterCore`, `MusicReader`, `music-scan`, tests.
- Clickable UI mockup approved (not stored in the repo).
- Docs updated: `SPECIFICATION.md`, `PROJECT_STATUS.md`, `ROADMAP.md`, `DEVELOPMENT_LOG.md`.

## Files added or modified
Added: `Sources/ExporterCore/{NamingScheme,LibraryParser,SourceFolders}.swift`, `Sources/MusicReader/MusicReader.swift`, `Sources/music-scan/main.swift`, `Tests/ExporterCoreTests/NamingSchemeTests.swift`, `Tests/ExporterCoreTests/LibraryParsingTests.swift`, this file.
Modified: `Package.swift`, `Sources/ExporterCore/DestinationPlanner.swift`, the four docs above.
Not touched on purpose: `ExporterCoreTests.swift` and `tools/poc/dump_library.applescript` (the Mac copies are newer than any sandbox copy).

## Commands to run on the Mac
```
swift build
swift test 2>&1 | grep -E "Executed|error|failed"
swift run music-scan --limit 25
swift run music-scan                      # full library, writes /tmp/music-scan-plan.tsv
swift run music-scan --scheme album-only  # check folder collisions
```
The first real run will ask for Automation permission for the host app (Terminal or VSCodium).

## Known issues / risks
- Compile errors are possible: everything is unverified Swift.
- `osascript` as the reader works from a terminal; permission attribution inside a signed `.app` is untested (decide in M5).
- Main-folder label can be wrong for tiny libraries dominated by one artist (cosmetic).
- Streaming-only vs missing-file classification depends on `kind`/`class`/`cloud status` values seen in the wild; check the printed "Unavailable" reasons on the real library.

## Next recommended task
Build and test on the Mac, review the plan files for each preset, fix issues, then M4 (safe copier).
