# Developing Grooveyard

Developer notes. For what the app does and how to install it, see the main `README.md`.

Exports tracks from Apple Music (Music.app) into `Music/Album Artist/YYYY - Album/NN - Title.ext` for generic MP3 players. Audio files are copied byte-for-byte; Apple Music stays the master library.

See `PROJECT_STATUS.md` for exactly what is built and verified.

## What exists today
- `Sources/ExporterCore` — naming schemes, destination planning, library parsing, source folders (Swift package). First 19 tests verified on a Mac; later additions (checkpoint 003) not yet run.
- `Sources/MusicReader`, `Sources/music-scan` — Music reader and command line scan (verified on a real library).
- `Sources/ExporterEngine` — safe copier (written, not yet run on the Mac).
- `tools/poc/dump_library.applescript` — read-only script that dumps the Music library and tests path conversion. Verified on a ~2900-track library.
- `tools/export_context.py` — bundles the repo's text files into one file for pasting into a chat model.

## Build and try (Mac with Xcode)
```sh
swift build
swift test
swift run MusicExporterApp          # the app window, development version
swift run music-scan                # command line check of your real library
scripts/build-dmg.sh                # builds dist/Grooveyard-<version>.dmg (see docs/RELEASING.md)
osascript tools/poc/dump_library.applescript 25 > /tmp/poc_25.tsv
```
The first `osascript` run asks for permission to control Music (System Settings → Privacy & Security → Automation). The prompt names the app you ran it from.

## Docs
`SPECIFICATION.md` (requirements) · `AGENTS.md` (rules for AI agents) · `PROJECT_STATUS.md` · `ROADMAP.md` · `DEVELOPMENT_LOG.md` · `docs/checkpoints/`.
