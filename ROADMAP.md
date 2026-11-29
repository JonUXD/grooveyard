# ROADMAP

Legend: ✅ done and verified · 🟡 written, unverified · ⬜ not started

| # | Milestone | Acceptance criteria | State |
|---|---|---|---|
| M0 | Repo + docs scaffold | Docs in place per spec "Documentation structure" | ✅ |
| M1 | Environment + Music scripting PoC | `sw_vers`/Xcode recorded; PoC dumps full library; location → POSIX strategy chosen and tested with spaces, accents, apostrophes; count plausible vs Music | 🟡 script written, not run |
| M2 | ExporterCore (sanitizer, year, planner) | `swift test` passes; layout/collision/multi-disc rules match spec §5, §8 | 🟡 written, not compiled |
| M3 | Swift Music reader | Reads full library off the main thread; converts locations; classifies unavailable/cloud tracks; handles permission denied, Music not running, empty library | ⬜ |
| M4 | Safe copier | Temp-file copy then atomic rename; identical-file skip (SHA-256); conflict reporting; cancellation; cleanup of partial files; source untouched | ⬜ |
| M5 | SwiftUI app | Scan → summary → choose folder → dry-run preview → export with progress/cancel → final summary | ⬜ |
| M6 | Real-library testing | Spec §11 test list on real tracks; SHA-256 equality; artwork present; sources unchanged | ⬜ |
| M7 | Packaging + README | `.app` and `.dmg` built and opened; Gatekeeper notes; user README | ⬜ |
| Later | Public release | Signing/notarization, multi-version testing, website, GitHub (out of MVP scope) | ⬜ |

Decisions pending the developer: whether to use a paid Apple Developer account for signing (not required for local MVP).
