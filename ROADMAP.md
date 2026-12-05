# ROADMAP

Legend: ✅ done and verified · 🟡 written, unverified · ⬜ not started

| # | Milestone | Acceptance criteria | State |
|---|---|---|---|
| M0 | Repo + docs scaffold | Docs in place per spec "Documentation structure"; pushed to GitHub | ✅ |
| M1 | Environment + Music scripting PoC | Environment recorded; full library dumped; location → POSIX strategy chosen and tested with accents/apostrophes; count plausible | ✅ (checkpoint 002) |
| M2 | ExporterCore (sanitizer, year, planner) | `swift test` passes; rules match spec §5, §8 | ✅ 19 tests, synthetic data |
| M2b | Naming schemes | `NamingScheme` (levels, album format, song format, presets); folder-level collision handling; tests | ✅ 20 tests pass; plans reviewed on the real library |
| M3 | Swift Music reader + `music-scan` | Reads full library off the main thread; converts locations; classifies unavailable tracks (no location, purchased-not-downloaded, streaming via `kind`); source-folder grouping with main folder; handles permission denied, empty library; feeds `DestinationPlanner`; plan for the real library inspected | ✅ verified on the real library 2026-11-30 (Trash rule added after) |
| M4 | Safe copier | Temp-file copy then atomic rename; identical-file skip (SHA-256); conflict reporting; cancellation; cleanup of partial files; source untouched; refuses a destination that overlaps any library folder | ✅ verified 2026-12-01: 26 tests pass; 20 real files copied and re-checked as identical |
| M5 | SwiftUI app (Xcode app target, ExporterCore as local package) | Scan → summary → choose folder → dry-run preview → export with progress/cancel → final summary | ✅ verified 2026-12-02 (`swift run MusicExporterApp`); Xcode target next |
| M6 | Real-library testing | Spec §11 test list on real tracks; SHA-256 equality; sources unchanged | 🟡 full library (2882 files) exported to a USB drive and re-run in 1 s with the quick check; memory bug found and fixed; hash spot check and player playback not yet recorded |
| M7 | Packaging + README | `.app` and `.dmg` built and opened; Gatekeeper notes; user README | ✅ 2026-12-04: v1.0.0 dmg (unsigned) published on GitHub Releases; README and MIT licence added |
| Later | Public release | Signing/notarization, multi-version testing, website | 🟡 v1.0.0 released unsigned; licence chosen (MIT); signing/notarisation and website not done |

## Post-MVP ideas (not in scope now)
- Optional `cover.jpg` per exported album, taken from Music's artwork via scripting (no tag editing).
- Track-list filter to exclude albums/artists from export (folder-level filter is already in scope, see spec §7).
- Custom token pattern editor (e.g. `{albumartist}/{year} - {album}/{track} - {title}`) on top of `NamingScheme`; a read-only pattern string already exists.
- Multi-disc filename prefix (`1-01`) as an alternative to `Disc N` folders.
- Album Artist fallback by most common track artist, if the simple fallback splits too many albums.

Decisions pending the developer: signing with a paid Apple Developer account (not needed for the unsigned release).
