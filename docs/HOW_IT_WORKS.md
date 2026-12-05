# How Grooveyard works

A reference for how Grooveyard reads the Apple Music library, plans the folders and copies the files, and what was learned along the way. It is a summary of `DEVELOPMENT_LOG.md`, `SPECIFICATION.md` and the checkpoints; the log has the dates and the full reasoning.

Markers: **Verified** = tried on the developer's Mac with the real library (about 2900 tracks, macOS 26.7.3). **Decision** = a design choice. **Not verified** = written down but never tested.

## 1. Reading the Music library

- Grooveyard never reads Music's database files. It asks Music.app through its scripting interface (AppleScript) and Music answers.
- The script runs in a child process, `/usr/bin/osascript`, started by `MusicReader`. This keeps scripting off the app's main thread, and the output is parsed by a plain parser (`LibraryParser`) that is easy to unit test. Output uses ASCII separator characters (RS/US) so track titles never need escaping.
- **Verified:** this works inside the signed Xcode app. macOS shows the Automation prompt once ("Grooveyard wants to control Music") and the scan then works. Whether the prompt names Grooveyard or `osascript` was a risk early on; in practice it worked.
- **Decision, bulk reads:** each property is fetched for all tracks in one Apple event (`name of (tracks 1 thru N of library playlist 1)`), not one event per track. The first proof of concept checked each file with a shell `test -e` per track, which took 1-2 minutes. The real reader skips that and checks files with `FileManager` afterwards. **Verified:** 2897 tracks in about 8-11 seconds.
- **Gotcha:** inside `tell application "Music"`, a variable called `names` caused error `-10003 Access not allowed`. Variable names that collide with Music's terminology must be avoided (the scripts use a `...List` suffix).
- **Gotcha:** during development, the Automation prompt names the app the script was run from (for example VSCodium when run from its terminal), not "Terminal".
- The scan is read-only. It does not play, change or download anything.

## 2. What a track record contains

Fields read per track: title, artist, album artist, album, year, track number, disc number, file location, kind, cloud status, duration and the persistent ID. Missing, empty or zero track or disc numbers are treated as unset, not as track 0.

### The file location

- Never rebuild a path from artist, album and title. Use the location Music returns.
- **Verified:** `POSIX path of loc` works directly, and `POSIX path of (loc as alias)` also works. Both succeeded for all 2905 tracks that had a location, including accents, `¿` and apostrophes. (An early note in `SPECIFICATION.md` says the direct form failed; that was an older experiment and is superseded by this finding.) The direct form is used, with the alias form as fallback.
- A track with no file shows `missing value` for its location.

### Tracks that cannot be copied

A track is "unavailable" and is never exported when:
- it is an iCloud purchase or match that is not downloaded (`cloud status` = purchased or matched);
- it is streaming-only (a URL track, an Apple Music subscription track);
- the file is missing on disk (the path is shown in the report);
- the file is in the Trash (`.Trash` or `.Trashes`); **found** when the first real scan showed a track in `~/.Trash`;
- it has no file in Music at all.

`cloud status` is `unknown` for normal local files, so it is not a signal that a file is local. The scan never triggers downloads; the user must download such tracks in Music first.

### Artwork

Source files have no embedded artwork in this library; Music shows covers from its own cache. Because Grooveyard copies bytes unchanged, a copy carries only the artwork that was embedded in the original. A future optional `cover.jpg` is feasible (artwork is readable through scripting) but is not implemented.

## 3. Planning the folders and names

The destination layout is configurable data (`NamingScheme`), not hard-coded: folder levels (Artist > Album > Song, Album > Song, Song only), album folder format (for example `2001 - Album`), song number format and content, and a disc-folder toggle. Presets are shortcuts; the UI shows "Custom" when the choices match none. The default plan looks like `Music/Artist/2001 - Album/01 - Song.mp3`.

Rules (all **Decisions**, unit tested):
- **Artist folder:** Album Artist, else track Artist, else `Unknown Artist`. In the real library 605 tracks had a blank Album Artist; fixing them in Music reduced the folder count from 222 to 192. Individual Artist tags inside the files are never changed.
- **Album year:** Music's `year`. If tracks of one album disagree, the most common positive year wins and ties go to the earliest. If there is none, the format writes `Unknown Year`. The selection logic is isolated (`AlbumYearSelecting`) so a better source of original release dates can be added later.
- **Unset disc in a multi-disc album:** the track goes in the album folder root (no `Disc 0`).
- **Name collisions:** order is disc, track, title, persistent ID. The first track keeps the name; later ones get ` (Track Artist)`, then ` (2)`, ` (3)`. Comparison ignores case and Unicode normalisation, because APFS and FAT are case-insensitive. Without an artist level, two albums can share a folder name; the later one gets ` (Album Artist)` appended.
- **Duplicate sources:** two Music entries that point at the same file export it once and report the other.
- **Filename safety (FAT-aware):** `/ : \ * ? " < > |` become `_`; leading dots are stripped (no hidden files, no traversal); trailing dots and spaces are trimmed; Windows reserved names (`CON`, `NUL`, ...) get a `_` suffix; names are normalised to NFC and capped at 180 UTF-8 bytes per component. Reason: the destination is usually an MP3-player drive formatted FAT32 or exFAT.
- **Source folders:** the "main" folder is the deepest directory holding more than half the tracks. The library may live anywhere, so it is never assumed. A tiny library dominated by one artist may label an album folder as main; every folder is still listed and can be ticked or unticked.

## 4. The safe copier (`ExporterEngine`)

All file copying lives in its own target so the planning code stays pure.

1. **Preflight** before anything is written: destination exists and is writable; it is not inside, equal to or containing any folder that holds library tracks (the destination guard); there is enough free space (files already present with the same size are not counted, plus a 16 MiB margin). Problems here stop the whole export.
2. **Per file:** read the source in 1 MiB chunks, write to a hidden temp file in the destination folder (`.musicexporter-partial-<uuid>`), flush to disk, read it back and compare SHA-256 with the hash computed while reading the source, then move it to its final name. The move fails if the final name already exists, so nothing is ever replaced.
3. **Real copies only:** no clones, aliases, symlinks or hard links. The source is opened read-only. The modification time is copied onto the copy (best effort; FAT stores times with 2-second resolution).
4. **Existing files:** identical (same size and SHA-256) means "already present"; different means "conflict", reported and not overwritten. One failing file never stops the run.
5. **Quick check** (app default): same size and a modification time within 2 seconds counts as already there, without reading either file. A repeat export of 25 GB took about 1 second instead of about an hour. Trade-off: it cannot see silent corruption with the same size and date, so the full comparison stays available (untick the option; CLI without `--quick`).
6. **Cancellation** is checked between files and between chunks; the current temp file is deleted and the remaining items are reported as cancelled.
7. **Cleanup:** stale temp files left by a crash are removed at the start of a run. After an export, `._name` helper files are removed (see 5).
8. **Deliberately not done:** parallel copying (USB players are slower with parallel writes), resuming half-copied files (they are redone), deleting files at the destination (this is an exporter, not a sync tool), tag or artwork editing.

**Caveat:** the read-back may be served from the operating system cache, so it proves that what was written matches the source, not necessarily what the device stored. A manual `shasum -a 256` of a few source and copy files is still the real acceptance check; this has not been recorded yet.

## 5. Lessons learned and gotchas

- **Memory growth (verified, fixed):** exporting about 29 GB made the app use about 29 GB of RAM. The copy and hash loops ran on one background thread and never drained the autorelease pool, so every 1 MiB chunk stayed allocated. Fix: `autoreleasepool` around each chunk and each file. A 20-file test hides this, so large exports must be checked in Activity Monitor.
- **`._` helper files (verified, fixed):** on an exFAT or FAT drive macOS writes a hidden `._name` AppleDouble file next to each copied file (2634 seen in one run). They are not music, and some MP3 players list them as broken tracks. Grooveyard removes them at the end of every export, only below `<destination>/Music` and only when the real file with the same name sits next to it. macOS's own disk-level files (`.Spotlight-V100`, `.Trashes`, `.fseventsd`) are left alone.
- **`FileManager` hides `._` files:** its enumerators skip them, so the cleanup uses `opendir`/`readdir`/`unlink`. A unit test caught this.
- **FAT32 limit (not handled):** FAT32 allows at most 4 GB per file; a larger file fails and is reported per file. exFAT has no such limit.
- **Reading is fast, copying is slow:** the scan takes seconds, the full 25 GB export to a USB drive took about 30 minutes. USB write speed is the bottleneck, not the app.
- **Testing without full runs:** `--max-files N`, one or two artists in the app, dry runs (`--export-to` without `--copy`) and spot `shasum` checks. Full-library runs are for milestones.
- **Tooling notes:** Xcode must be selected with `xcode-select -s` when only Command Line Tools are active. macOS `sed` has no `\b`; use `perl -pi -e`. Swift Testing prints "0 tests" because the tests use XCTest; this is harmless. Adding the `.icon` file needs Xcode's Metal Toolchain component.

## 6. Where to look next

| Topic | File |
|---|---|
| Original requirements | `SPECIFICATION.md` |
| Dated decisions and findings | `DEVELOPMENT_LOG.md` |
| Verified state today | `PROJECT_STATUS.md` |
| Milestones | `ROADMAP.md` |
| Per-milestone results | `docs/checkpoints/` |
| Building the Xcode app | `docs/XCODE_APP_SETUP.md` |
| Making a release and the dmg | `docs/RELEASING.md` |
| Developer commands | `docs/DEVELOPING.md` |
