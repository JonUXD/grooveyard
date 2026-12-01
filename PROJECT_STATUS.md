# PROJECT_STATUS

Updated: 2026-11-30 · Checkpoint 003 · Phase: Local MVP, Milestones 1–2 done; naming schemes and Music reader written, not yet run on the Mac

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
| Naming schemes | `Sources/ExporterCore/NamingScheme.swift`, `DestinationPlanner.swift` | 🟡 **Written, unverified**: levels, album/song formats, presets, folder-level collisions; about 20 new tests. Run `swift test`. The original 19 tests are unchanged. |
| Music reader + parser | `Sources/MusicReader/MusicReader.swift`, `Sources/ExporterCore/LibraryParser.swift` | 🟡 **Written, unverified**: `osascript` child process, bulk fetches, RS/US-separated output, unavailable-track reasons from class/kind/cloud status. |
| Source folders | `Sources/ExporterCore/SourceFolders.swift` | 🟡 **Written, unverified**: main folder = deepest directory with more than half the tracks; per-folder counts; exclusion filter. |
| CLI | `Sources/music-scan/main.swift` | 🟡 **Written, unverified**: `swift run music-scan` prints counts, unavailable reasons, source folders and the plan; writes the plan to `/tmp/music-scan-plan.tsv`. |
| Copier, SwiftUI app, `.app`, `.dmg`, user README | — | Not started |
| UI mockup | clickable artifact (not in repo) | Approved 2026-11-30: Scan, Select (folder style builder), Preview, Export |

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
- `Package.swift` deployment target (macOS 12) is provisional.

## Next task
1. On the Mac: `swift build`, `swift test` (expect the 19 old tests plus the new ones), then `swift run music-scan --limit 25`, then the full library.
2. Review the printed source folders and the plan file (`/tmp/music-scan-plan.tsv`) for each preset, especially `album-only` (folder collisions) before any copy code is written.
3. Fix whatever the first compile or run shows. Then M4 (safe copier).
