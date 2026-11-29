# Apple Music Library Exporter

Exports tracks from Apple Music (Music.app) into `Music/Album Artist/YYYY - Album/NN - Title.ext` for generic MP3 players. Audio files are copied byte-for-byte; Apple Music stays the master library.

**Status: pre-alpha, nothing built or tested yet.** There is no `.app` or `.dmg` yet. See `PROJECT_STATUS.md` for exactly what exists.

## What exists today
- `Sources/ExporterCore` — naming and destination-planning logic (Swift package).
- `tools/poc/dump_library.applescript` — investigation script for reading the Music library.

## Try it (on a Mac with Xcode or the Swift toolchain)
```sh
swift test
osascript tools/poc/dump_library.applescript 25 > /tmp/poc_25.tsv
```
The first `osascript` run asks for permission to control Music (System Settings → Privacy & Security → Automation).

## Docs
`SPECIFICATION.md` (requirements) · `AGENTS.md` (rules for AI agents) · `PROJECT_STATUS.md` · `ROADMAP.md` · `DEVELOPMENT_LOG.md` · `docs/checkpoints/`.
