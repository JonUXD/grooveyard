# Apple Music Library Exporter

Exports tracks from Apple Music (Music.app) into `Music/Album Artist/YYYY - Album/NN - Title.ext` for generic MP3 players. Audio files are copied byte-for-byte; Apple Music stays the master library.

**Status: pre-alpha.** There is no `.app` or `.dmg` yet. See `PROJECT_STATUS.md` for exactly what is verified.

## What exists today
- `Sources/ExporterCore` — naming schemes, destination planning, library parsing, source folders (Swift package). First 19 tests verified on a Mac; later additions (checkpoint 003) not yet run.
- `Sources/MusicReader`, `Sources/music-scan` — Music reader and command line scan (verified on a real library).
- `Sources/ExporterEngine` — safe copier (written, not yet run on the Mac).
- `tools/poc/dump_library.applescript` — read-only script that dumps the Music library and tests path conversion. Verified on a ~2900-track library.
- `tools/export_context.py` — bundles the repo's text files into one file for pasting into a chat model.

## Try it (Mac with Xcode)
```sh
swift test
osascript tools/poc/dump_library.applescript 25 > /tmp/poc_25.tsv
```
The first `osascript` run asks for permission to control Music (System Settings → Privacy & Security → Automation). The prompt names the app you ran it from.

## Docs
`SPECIFICATION.md` (requirements) · `AGENTS.md` (rules for AI agents) · `PROJECT_STATUS.md` · `ROADMAP.md` · `DEVELOPMENT_LOG.md` · `docs/checkpoints/`.
