# Checkpoint 007 — 2026-12-04

**Phase:** first public release. **Objective:** ship Grooveyard 1.0.0. Previous: checkpoint 006 (SwiftUI app).

## Done since 006 (all run on the Mac)
- Xcode app target created and run; Automation prompt works in the real app.
- Full library (2882 files, about 25 GB) exported to a USB drive. Found and fixed a memory growth bug (about the size of all files copied) with `autoreleasepool`.
- Quick compare for repeat exports (same size and date, 2 s tolerance), "verify after writing" switch, run time shown in the summary. A repeat export of the whole library took about 1 s.
- Removal of macOS `._` helper files after each export (needed `readdir`, because `FileManager` enumerators hide them; caught by a test).
- Name: **Grooveyard**. App icon (USB stick with a vinyl record). README (user), MIT licence, `docs/DEVELOPING.md`.
- `scripts/build-dmg.sh` and `VERSION`; unsigned `Grooveyard-1.0.0.dmg` tested and published as GitHub release v1.0.0.
- Git history rewritten to the GitHub noreply email; repo recreated as `grooveyard`.

## Not done / not verified
- `shasum` spot checks and playback on the real MP3 player: not recorded.
- Repo public visibility and a stranger-style download test: pending at the time of writing.
- No signing or notarisation. No README screenshot.

## Commands
```
swift build && swift test 2>&1 | grep -E "Executed|error:|failed"
swift run MusicExporterApp
scripts/build-dmg.sh        # dist/Grooveyard-<version>.dmg
```
