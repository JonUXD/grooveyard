# Checkpoint 005 — 2026-12-01

**Phase:** Local MVP. **Objective:** Milestone 4, the safe copier. **Spec:** §6 (copying and integrity), §8 (repeated exports and collisions), §9 (edge cases). Previous: checkpoint 003.

## Verified on the Mac since checkpoint 003 (from the developer's runs)
- `swift build` OK; `swift test`: 59 of 60 passed at first (one test of mine was wrong; replaced). The re-run result was not pasted, but the developer went on to real-library scans.
- `swift run music-scan` on the real library: 2897 tracks, 0 unavailable (one file turned out to be in the Trash), 8-11 s. Year-first and album-only plans reviewed. Split albums fixed in Music (222 -> 192 folders).

## Result (added the same evening)
Built and tested by the developer: 70 tests, 0 failures (26 engine tests). Real run: `--max-files 20 --copy` to `/tmp/export-test`; a second run showed 20 already present, 0 conflicts, 0 failures; artwork present in the copies. The destination must exist (the first attempt failed with "destination folder does not exist": by design, and the instructions now say to create it). The overlap-guard command was deliberately not run on the real library; the unit tests cover it.

## Written this session (written without a Swift toolchain; verified afterwards as above)
- `Sources/ExporterEngine/`: `ExportEngine.swift` (preflight, dry run, run, per-file copy), `DestinationGuard.swift`, `FileHasher.swift` (streaming SHA-256), `ExportError.swift`.
- `Tests/ExporterEngineTests/ExportEngineTests.swift`: 26 tests with real temp files (byte-for-byte copy, source untouched, no hard links, large multi-chunk file, repeated export, conflicts never overwritten, missing source, cancellation, unsafe paths, stale temp cleanup, destination overlap rules, free space, preflight and dry-run classification).
- `Sources/music-scan/main.swift` and `Cancel.swift`: `--export-to FOLDER` (dry run), `--copy`, `--max-files N`, Ctrl-C cancellation, report TSV.
- `LibraryParser.swift`: files in `.Trash` or `.Trashes` are unavailable ("File is in the Trash"); tests added in `LibraryParsingTests.swift` (from the trash-fix zip, included again here).
- `Package.swift`: new targets `ExporterEngine`, `ExporterEngineTests`.
- Docs: `PROJECT_STATUS.md`, `ROADMAP.md`, `DEVELOPMENT_LOG.md`, `AGENTS.md`, `README.md`, this file.

## Decisions
See `DEVELOPMENT_LOG.md`, entry 2026-12-01.

## Commands to run on the Mac
```
swift build
swift test 2>&1 | grep -E "Executed|error|failed"
swift run music-scan --export-to /tmp/export-test --max-files 20            # dry run, copies nothing
swift run music-scan --export-to /tmp/export-test --max-files 20 --copy     # small real batch
swift run music-scan --export-to /tmp/export-test --max-files 20 --copy     # again: everything "already present"
```
Then check by hand: files play; `shasum -a 256` of a few sources and copies match; the Music folder (`~/Documents/iPod Music`) is unchanged; try `--export-to ~/Documents/iPod\ Music` and confirm it is refused.

## Known issues / risks
- Compile errors are possible (unverified Swift). Most likely places: `FileHandle` async-free APIs, `ExportOutcome` pattern matches, the `nonisolated(unsafe)` global in `Cancel.swift`.
- Read-back verification may be served from the OS cache (see log). Hash comparison by hand is part of M6.
- Large exports to FAT32 have a 4 GB per-file limit; not handled (a failure is reported per file).
- No SwiftUI yet; the engine has no async wrapper (M5 adds one).

## Remaining work
M5 SwiftUI app (mockup approved), M6 real-library testing against spec §11, M7 `.app` and `.dmg`.

## Next recommended task
Build and test on the Mac, run the small real batch, then start M5.
