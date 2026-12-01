# Checkpoint 004 — 2026-11-30

**Phase:** Local MVP. **Objective:** verify the naming-scheme planner, Music reader and source-folder grouping on the real library, and fix the `DestinationPlanner` initializer. **Spec:** `SPECIFICATION.md` §4 (metadata), §5 (folder styles), §7 (source folders), §8 (collisions). Previous: checkpoint 003.

## Completed and verified
- `swift build` clean. `swift test`: **63 XCTest tests, 0 failures** (19 original + 20 `NamingSchemeTests` + 14 `MusicLibraryParserTests` + 10 `SourceFoldersTests`).
- `swift run music-scan` on the real library: 2895 tracks read in ~7.4 s, 2894 with a file, 1 unavailable (in Trash), 12 duplicate sources collapsed, 0 malformed records.
- `swift run music-scan --scheme album-only`: 2882 files, 192 folders, 1 folder collision resolved with the artist suffix.
- Source-folders detection: one folder, `~/Documents/iPod Music/Music` (2894 tracks), correctly labelled main.

## Files modified since checkpoint 003
Rewritten: `Sources/ExporterCore/DestinationPlanner.swift` (added `init(scheme:yearSelector:)`, `NamingScheme`-driven layout, full-path folder collision handling, split helpers `albumFolderName` / `baseName(for:scheme:)`). Docs updated: `PROJECT_STATUS.md`, `ROADMAP.md`, `DEVELOPMENT_LOG.md`, this file.

## Decisions
See `DEVELOPMENT_LOG.md`, entry 2026-11-30 (checkpoint 004): default app preset `year-first`; keep `album-only` available; folder collision operates on the full folder path.

## Tools introduced
None.

## Commands and results