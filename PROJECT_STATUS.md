# PROJECT_STATUS

Updated: 2026-12-01 · Checkpoint 006 · Phase: Local MVP. Milestones 1–4 verified on the Mac; SwiftUI app (M5) written, not yet compiled

## Environment (verified)
macOS 26.7.3 (25G342), arm64 · Xcode 27.2 (27B52) · Swift 6.3.3 · repo: github.com/JonUXD/apple-music-exporter (private), branch `main`.

## Status by component
| Component | Files | Status |
|---|---|---|
| Spec + steering docs | `SPECIFICATION.md`, `AGENTS.md`, `ROADMAP.md`, `DEVELOPMENT_LOG.md`, `docs/checkpoints/` | Written |
| Core: sanitizer, year selection, destination planner | `Sources/ExporterCore/*` | **Tested**: `swift build` OK, 19 XCTest tests pass (13 planner, 6 sanitizer) with synthetic data only. Not yet run on real library data. |
| Music scripting PoC | `tools/poc/dump_library.applescript` | **Tested** on the real library: 25-track sample and full 2928-track dump (about 1–2 min). Read-only. |
| Location → POSIX path | (PoC columns) | **Verified** in AppleScript: `POSIX path of loc` and `POSIX path of (loc as alias)` both work on 2905/2905 tracks that have a location; all files exist; accents and apostrophes fine. Swift implementation not written. |
| Context bundler | `tools/export_context.py` | Tested in a Linux sandbox and committed; not run on the Mac. |
| Naming schemes | `Sources/ExporterCore/NamingScheme.swift`, `DestinationPlanner.swift` | **Tested** on the Mac (20 tests) and on the real library: year-first and album-only plans look right. |
| Music reader + parser | `Sources/MusicReader/MusicReader.swift`, `Sources/ExporterCore/LibraryParser.swift` | **Verified** on the real library: 2897 tracks read in about 8-11 s. Trash handling written after the last run (tests not yet run). |
| Source folders | `Sources/ExporterCore/SourceFolders.swift` | **Tested**; real library shows one main folder (plus a trashed track, now excluded). |
| CLI | `Sources/music-scan/main.swift` | **Verified**: counts, unavailable reasons, folders, plan file, split-album report, `--export-to` dry run and `--copy` with `--max-files`. The destination folder must already exist (by design). |
| Safe copier | `Sources/ExporterEngine/*`, `Tests/ExporterEngineTests/*` | **Verified 2026-12-01**: 26 engine tests pass (70 tests in total, 0 failures). Real batch of 20 files copied to `/tmp/export-test`; a second run reported all 20 "already present" (same size and SHA-256 as the sources); artwork present in copies. Not tried by choice: the overlap-guard command on the real library (covered by unit tests). |
| SwiftUI app (M5) | `Sources/ExporterUI/*`, `Sources/MusicExporterApp/*`, `Sources/ExporterCore/LibrarySelection.swift`, `PlanTree.swift` | **Written in a Linux sandbox, never compiled.** Four screens (Scan, Select, Preview, Export) over one `AppModel`. Run with `swift run MusicExporterApp`. New tests `SelectionAndTreeTests.swift` (10) not yet run. |
| Xcode app target, `.app`, `.dmg`, user README | — | Not started (steps in checkpoint 006) |
| UI mockup | clickable artifact (not in repo) | Approved 2026-11-30: Scan, Select (folder style builder), Preview, Export |

## Real-library findings (first Swift scans, 2026-11-30)
- 2897 tracks read in 8-11 s (PoC: about 2 min). All had a file. One track's file was in `~/.Trash`; Music still listed it. Decision: trashed files are unavailable.
- Setting Album Artist on split albums in Music cut folders from 222 to 192 and adjusted names from 42 to 0. Some albums show year 1970 (bad year metadata in Music).
- 12-13 Music entries point to a file already listed (duplicate sources, exported once).

## Real-library findings (from PoC)
- Full library read: 2928 tracks at first dump; 2897 at the last dump after the owner cleaned up the library. Not limited to a selection.
- 23 tracks had no `location`: 12 iCloud purchases not downloaded (cloud status `purchased`) and 11 with status `unknown`. At the last dump 1 remained (`unknown`); the owner has since fixed it in Music (not re-dumped).
- `cloud status` is `unknown` for ordinary local files, so it cannot be used to detect local files. A missing `location` is the signal.
- Unset disc number is reported as `0`; unset track number and year as `0`.
- Edge cases present in the library (first dump): 68 without year, 330 without track number, 444 with a disc number, 13 on disc >1, 605 without Album Artist, 32 where Artist ≠ Album Artist, 305 paths containing apostrophes. 12 albums at most have a blank Album Artist and several track artists (upper bound, second dump).
- One track without a file location plays normally in Music, so some `unknown` tracks may be streaming-only, not missing files. Unconfirmed.

## Known issues / open questions
- Cause of the earlier `unknown` no-location tracks (missing file vs streaming) was never confirmed; PoC does not yet read the track `kind`. The library currently has no unavailable tracks, so the "unavailable" path needs a synthetic or temporary test case.
- Embedded artwork: source files have none; Music shows artwork from its own cache. Exported copies carry only embedded art (see log).
- Deployment target is now macOS 13 (needed for SwiftUI `windowResizability`, `Format` styles). Provisional.
- Open risk: Automation prompt attribution when the osascript child process runs inside a signed `.app` (check in the Xcode build, M5/M7).

## Next task
1. Build and test M5 on the Mac: `swift build`, `swift test`, then `swift run MusicExporterApp`. Fix compile errors (expected: a few, nothing has been compiled).
2. Walk through the app on the real library: Scan -> Select -> Preview -> choose an existing empty test folder -> Export.
3. Create the Xcode app target (checkpoint 006) and test the Automation prompt there.
4. M6: full-library test against spec section 11 (including `shasum -a 256` comparisons on a larger batch and a real player). M7: sign, notarise, `.dmg`.
