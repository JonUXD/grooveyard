# Apple Music Library Exporter — MVP Build Prompt

You are a senior macOS engineer. Build a working, native macOS application that exports tracks from the user's Apple Music (Music.app) library into a conventional folder structure suitable for a generic MP3 player.

This document is the product specification and implementation brief. Treat it as the source of truth. Do not silently change the product goals. Where a detail is deliberately left open, choose the simplest safe MVP behavior, document the choice, and keep it easy to change later.

## 1. Product goal

The user maintains their master music collection in Apple Music. They download audio files, add them to Music, let Music manage the library and metadata, and use Music to sync their iPod.

This app is a separate **exporter**. It reads the user's existing Music library and makes independent copies of the audio files in a normal folder hierarchy for use with a generic portable MP3 player.

It is not:
- a replacement for Apple Music;
- a music player or library manager;
- an importer into Apple Music;
- an audio converter, transcoder, normalizer, or tag editor;
- an iPod synchronizer.

Apple Music remains the master library and remains responsible for syncing the user's iPod.

## 2. Required deliverable

Build a native macOS application, preferably using **Swift + SwiftUI** and standard macOS frameworks.

The final deliverable should include:
1. A runnable `.app` bundle.
2. A `.dmg` disk image containing the app, suitable for the user to open and drag into Applications.
3. The complete source code and straightforward build instructions.
4. A short README explaining permissions, first launch, exporting, and known MVP limitations.

Do not stop after producing a design, pseudocode, a command-line prototype, or a project that has not been built. The goal is a working MVP on this Mac.

First inspect the development environment:
- macOS version (`sw_vers`);
- available Xcode / Swift toolchain;
- signing constraints and available build tools.

Do not assume a particular macOS deployment target without checking. Choose a target compatible with the machine and explain it. Do not require a paid Apple Developer account merely to build and run locally. If code signing or notarization cannot be completed, still produce a locally runnable app and DMG, and clearly explain the Gatekeeper implications.

## 3. Source of truth: Apple Music

Read the library through Music.app's supported macOS scripting interface (AppleScript / Music scripting dictionary, or another well-supported native integration if demonstrably more reliable).

The app must:
- request and explain macOS Automation permission to control Music when needed;
- read the full library, not only the current selection or currently visible playlist;
- retrieve the actual file location reported by Music for each track;
- retrieve relevant track metadata from Music;
- handle permission denial, Music not running, unavailable tracks, and scripting errors gracefully.

**Critical path requirement:** Never reconstruct a source file path from artist, album, or title. Use the actual location returned by Music. Artist and album names are for destination naming only.

The developer must investigate and test the exact representation of Music's `location` property on this macOS version. Prior AppleScript experiments returned HFS-style paths when coercing a location to string, for example:

`Macintosh HD:Users:...:Artist:Album:Track.mp3`

A direct `POSIX path of (location of t)` attempt failed. Do not assume either conversion works. Implement and test a reliable conversion to a filesystem URL / POSIX path, including paths with spaces, accented characters, apostrophes, and other non-ASCII characters. If a track has no accessible local file, classify it as unavailable rather than guessing a path.

A previous test successfully read selected-track metadata and exported artwork using AppleScript, but full-library enumeration and robust path conversion still need to be verified.

## 4. Metadata to retrieve

For each track, retrieve as many of these fields as Music exposes:

- Track title (`Name`)
- Track artist (`Artist`)
- Album artist (`Album Artist`)
- Album title (`Album`)
- Year / release year (`Year`)
- Track number
- Disc number
- File location
- File extension / format, derived from the actual source file
- Duration, if readily available
- Persistent Music track identifier, if exposed and useful for diagnostics

Treat missing, empty, or zero track/disc numbers as **unset**, not as real track 0 or disc 0.

Do not rewrite or “correct” metadata. The exporter should interpret the library metadata to create folders and filenames, while preserving the original audio file and its embedded tags.

### Artist versus Album Artist

Use **Album Artist** for the artist folder. Do not use the individual track Artist field for the folder.

The track Artist field may contain featured performers (for example, `Artist feat. Another Artist`), while the album still belongs under one Album Artist. Preserve the individual Artist tag in the copied file.

If Album Artist is blank, use a sensible fallback (for example, track Artist); if both are blank, use `Unknown Artist`. Make this behavior predictable and document it.

### Album year

Preferred behavior: use the **original album release year** when it is reliably available from Music's metadata.

If the original year cannot be reliably distinguished from the year of a reissue / edition, use the year recorded in Apple Music. Do not guess, scrape the web, or infer an original year from song dates in the MVP.

Examples:
- Original album year is reliably known as 2005, Music edition year is 2012 → use 2005.
- A compilation released in 2023 contains much older songs → use 2023 if that is the reliable album year available.
- Missing year → use a clear fallback such as `Unknown Year`.

The app should keep year selection logic isolated so it can be improved later if the user decides to add a better source for original release dates.

## 5. Destination folder and naming convention

The user chooses the export destination. Inside that destination, create:

```text
Music/
  Album Artist/
    YYYY - Album/
      01 - Track Title.mp3
```

Example:

```text
Music/
  Arde Bogotá/
    2023 - COWBOYS DE LA A3/
      01 - Track Title.mp3
```

Rules:
- Top-level folder: `Music`
- Artist folder: Album Artist
- Album folder: `YEAR - ALBUM`
- Track filename: `TRACKNUMBER - TITLE.EXT`
- Preserve the source file extension. Do not force `.mp3`; the library may contain other formats.
- Use the track number as a two-digit minimum (`01`, `02`, ...). Do not truncate numbers above 99.
- If track number is missing / zero, do not invent one. Use a safe filename based on the title, without a fake `00` number.
- Preserve disc information in a sensible way for multi-disc albums. For the MVP, use a disc subfolder only when the album has multiple discs and Music supplies meaningful disc numbers, e.g. `Disc 1/01 - Title.mp3`. Do not create `Disc 0`.
- Do not add redundant artist names to every normal track filename.
- Do not include bitrate, sample rate, codec, Music IDs, or other technical metadata in folder or file names.

### Folder styles (configurable, decided 2026-11-30)

The layout above is the **default** ("Year first"). The user can change it in the app. A layout is a `NamingScheme` (`Sources/ExporterCore/NamingScheme.swift`) built from independent choices:

1. **Folder levels**: `Artist > Album > Song` (default), `Album > Song` (no artist folder, e.g. `2023 - COWBOYS DE LA A3/01 - Title.mp3`), or `Song only` (one flat `Music/` folder).
2. **Artist folder** (only with an artist level): always the Album Artist. No options.
3. **Album folder name** (only with an album level): `2023 - Album`, `(2023) Album`, `Album (2023)`, `Album`, or `Artist - Album`. A missing year reads `Unknown Year` in year formats.
4. **Song file name**: track number `01 - Title` / `01 Title` / `01. Title` / none; content `Title`, `Artist - Title`, `Album - Title`, or `Artist - Album - Title`. An unset track number never produces `00`.
5. **Disc folders** (on by default): `Disc N` subfolders only for albums with more than one real disc number. Ignored for `Song only`.

Named presets (common conventions, not formal standards) fill in these choices: Year first (default), Album only no artist folder, Classic (Music, beets), Plex style, Jellyfin style, Picard style, Single folder (`Artist - Album`). The UI shows the preset that matches the current choices, or "Custom".

Collision rules for every scheme, deterministic and case-insensitive/NFC-folded:
- **Folder level:** when two different albums resolve to the same folder (typical without an artist level, e.g. two "Greatest Hits"), the album that sorts later by (album artist, album) gets ` (Album Artist)` added to its folder name, then ` (2)`, ` (3)` if still taken.
- **File level:** first track keeps the name; later ones get ` (Track Artist)`, then ` (2)`, ` (3)`.

### Compilations

Use Music's Album Artist field as the main folder rule. If Music identifies an album artist as `Various Artists`, the album will naturally be grouped under that folder.

Do not create a complicated compilation-specific naming system in the MVP. Preserve each track's own Artist metadata in the audio file. Avoid adding the artist to every filename unless it is necessary to prevent a filename collision; if collision handling is needed, make the behavior deterministic and document it.

### Filesystem-safe names

Sanitize folder and file names for the destination filesystem:
- remove or replace characters that are invalid in macOS filenames;
- trim leading/trailing whitespace and trailing periods where relevant;
- avoid empty names and reserved/problematic names;
- preserve readable Unicode characters and accents;
- prevent path traversal (`..`, `/`, etc.);
- handle two names that become identical after sanitization.

Do not alter the metadata stored inside the audio file.

## 6. Copying and audio integrity

The app must copy the original audio file to the destination.

It must **not**:
- decode and re-encode audio;
- change bitrate or sample rate;
- change the audio format or extension;
- modify tags;
- modify embedded artwork;
- modify, move, rename, or delete the source file.

Use a filesystem copy operation. The exported audio should be an independent copy, not an alias, symlink, or hard link to the source.

The copy should preserve the original file's embedded metadata and artwork because the source file is copied unchanged. Do not add an artwork-writing or tag-editing pipeline to the MVP.

If a source file is missing, cloud-only, inaccessible, or otherwise cannot be copied, skip it and report it clearly. Never silently substitute a different track or fabricate a source path.

## 7. Export workflow and user interface

Keep the first version simple and native-feeling. A single main window is sufficient.

Required workflow:
1. User opens the app.
2. App explains that it needs permission to access Music.
3. User grants Automation permission if prompted.
4. User clicks a button such as **Scan Music Library**.
5. App reads the library and shows a summary.
6. User chooses a destination folder using the standard macOS folder picker.
7. App presents a preview / dry run of the destination structure and planned actions.
8. User clicks **Export**.
9. App displays progress and allows cancellation.
10. App displays a final summary.

The UI should make these visible:
- number of tracks discovered;
- number ready to export;
- number unavailable / skipped and why;
- destination folder;
- export progress;
- completed, skipped, and failed counts.

**Source folders (decided 2026-11-30).** After scanning, the app lists the folders the track files live in, with a track count and a tick box each. Unticked folders are left out of the export (for example `~/Downloads` or a stray campaign folder). The *main folder* is the deepest directory holding more than half of all tracks (so any library folder works, not only `~/Music`); every track under it counts as one group. Other tracks are grouped by the folder that directly contains the file. The group with the most tracks is labelled main. Logic: `Sources/ExporterCore/SourceFolders.swift`. Tracks inside an excluded folder are removed from the plan, not reported as unavailable. The destination safety rule still applies to every folder that holds source tracks.

A basic searchable or filterable track list is useful, but do not let UI complexity delay the working exporter.

The preview should show representative paths and make it possible to inspect the planned folder structure before copying. It should not require the user to manually approve every track.

### Cancellation and errors

- Cancellation should stop starting new copies promptly.
- A file already being copied may finish before cancellation takes effect.
- Do not leave partially copied files presented as successful exports. Clean up incomplete destination files where safe.
- Show actionable error messages without crashing.
- Continue exporting other tracks after an individual file failure, then include the failure in the summary.

## 8. Repeated exports and filename collisions

The user may run exports more than once.

Implement conservative, predictable behavior:
- Never overwrite an existing destination file silently.
- If a destination file already exists and is byte-for-byte identical to the source, mark it as already present / skipped.
- If a destination file exists but differs, do not overwrite it. Report a conflict and continue with other tracks.
- If two source tracks would map to the same destination path, detect the collision before copying. Do not silently overwrite one with the other.
- Make the preview show conflicts where possible.

Do not build a complex bidirectional sync or deletion mechanism. This app is an exporter, not a synchronizer.

## 9. Library and file edge cases

Handle at least:
- empty library;
- Music not installed / unavailable;
- Music not running;
- Automation permission denied;
- track with no file location;
- file path that no longer exists;
- file inaccessible due to permissions;
- cloud-only / not downloaded track;
- missing Album Artist;
- missing Album;
- missing Year;
- missing Track Number;
- missing Disc Number;
- multi-disc album;
- duplicate titles in one album;
- special characters and accented names;
- mixed file formats.

For missing album metadata, use a clear fallback such as `Unknown Album`. Do not silently drop tracks with incomplete metadata if their audio file is accessible.

The scan must not trigger downloads of cloud-only tracks without explicit user consent. For the MVP, treat non-local tracks as unavailable and explain that they need to be downloaded in Music first.

## 10. Performance and implementation quality

- Do not block the main UI thread while scanning or copying.
- Keep the UI responsive and show progress.
- Use clear separation between Music-library access, metadata normalization, destination-path generation, file copying, and UI.
- Keep the implementation small and maintainable; avoid unnecessary dependencies.
- Log useful diagnostic information for development, but do not expose private full file paths unnecessarily in normal UI.
- Do not request broad disk access if a narrower user-selected destination and Music Automation access are sufficient. If macOS sandboxing makes the required workflow materially harder, explain the trade-off and choose the simplest reliable local-build approach.
- Do not require network access. The MVP should work offline.

## 11. Testing and acceptance criteria

Do not declare completion until the app has been built and tested on the user's Mac.

At minimum, test with a small selection of real tracks from the user's Music library, including examples with:
- accented artist / album / track names;
- a track with embedded artwork;
- a track with a valid track number;
- a track with missing / zero track number;
- a track with missing / zero disc number;
- a multi-disc album if available;
- a track whose Artist differs from Album Artist, if available.

Then test a full-library scan without exporting everything. Confirm the discovered count is plausible and that the app is reading the full library rather than only selected tracks.

Acceptance criteria:
1. The app can request permission and read the user's Music library.
2. It reads the actual file locations from Music and converts them reliably to usable filesystem paths.
3. It scans the full library.
4. It previews the expected folder and filename structure.
5. It copies at least a small test batch successfully.
6. The copied files open and play.
7. The copied audio files have the same file size and cryptographic hash (e.g. SHA-256) as their source files.
8. Embedded artwork remains present in the copied files.
9. The source files are unchanged.
10. Existing destination files are never silently overwritten.
11. Errors and unavailable tracks are reported accurately.
12. The app can be rebuilt from the supplied source.
13. A `.dmg` containing the `.app` is created and tested.

If a test cannot be completed, state exactly what was not tested and why. Do not claim success based only on code inspection.

## 12. Development approach

Work incrementally, but continue through to a working MVP rather than stopping after planning.

Recommended implementation sequence:
1. Inspect environment and Music scripting dictionary.
2. Build a small proof of concept that enumerates the full library and prints metadata plus actual source paths.
3. Verify path conversion against real files with Unicode names and spaces.
4. Implement metadata normalization and destination path generation.
5. Implement a dry-run preview.
6. Implement safe copying, collision handling, and progress.
7. Build the SwiftUI interface.
8. Test against real Music tracks and verify SHA-256 equality.
9. Package the `.app` into a `.dmg`.
10. Write README and report the exact build/test results.

Do not spend time polishing the UI before the core library scan and file-copy path have been proven.

If a technical assumption fails, investigate the actual behavior on this Mac and adapt the implementation. Do not paper over a failed AppleScript call with guessed paths or fake sample data.

## 13. Final handoff

When finished, provide:
- the `.dmg` path;
- the `.app` path;
- the source project path;
- the README path;
- concise installation and first-run instructions;
- what was tested, including test track counts and hash checks;
- known limitations and any steps requiring the user's action.

The app must be usable by a non-developer. Do not make the user run Python or AppleScript manually for normal exports.


## Long-Term Product Vision and Distribution

Although the initial goal is to build a working MVP for the developer's Mac, the project should be designed with the possibility of becoming a free, publicly available product.

### Product vision
- A free, easy-to-use macOS utility that exports music from an Apple Music managed library into a conventional folder structure suitable for generic MP3 players.
- The product should be accessible to users beyond the original developer.
- Prioritise simplicity, reliability, privacy and ease of installation over unnecessary features.

### Architecture principles
- The application must operate locally on the user's Mac.
- No user account, subscription, backend server or internet connection should be required for its core functionality.
- Music files and metadata must remain on the user's machine.
- Avoid unnecessary external services, telemetry and dependencies.
- Keep the architecture maintainable and suitable for future development and distribution.

### Planned distribution
The intended distribution model is:
1. A native macOS application (`.app`).
2. A downloadable disk image (`.dmg`) containing the application, suitable for installation by dragging it into the Applications folder.
3. Eventually, a properly signed and notarised application to minimise macOS security warnings.
4. A public product website with an explanation of the tool, screenshots, documentation, FAQs and download links.
5. Ideally, a public GitHub repository containing the source code, issue tracking and release history.

### Development scope

**Current phase — Local MVP**
- Build and test the application on the developer's Mac.
- Prioritise the core Apple Music library reading and music export workflow.
- Provide a working `.app` and, if practical, a `.dmg`.
- Do not build the public website, user accounts, backend infrastructure or marketing features at this stage.

**Future phase — Public release**
- Polish the interface and user experience.
- Improve error handling, compatibility and documentation.
- Test on different macOS versions and configurations.
- Prepare signed and notarised builds.
- Publish the application, website and source code.

### Important instruction to the coding LLM
Do not overengineer the MVP in anticipation of public distribution. However, avoid architectural decisions that would unnecessarily prevent the application from being packaged, maintained, open-sourced or distributed to other Mac users later.


## AI DEVELOPMENT STEERING: CHECKPOINTS, CONTEXT AND TOKEN EFFICIENCY

### Core principle

The repository and its documentation must be the single source of truth for the project. Development must never depend on the memory or conversation history of a particular AI assistant.

The developer prefers working in independent sessions, using Markdown checkpoints to preserve progress and enable switching between AI models and coding tools without losing context.

### 1. Documentation structure

Maintain these files in the project repository:

- `AGENTS.md` — Permanent instructions for AI coding agents, architecture conventions, restrictions and development rules.
- `SPECIFICATION.md` — Complete product requirements and agreed functional decisions.
- `PROJECT_STATUS.md` — Current implementation status, verified functionality, known issues and next task.
- `ROADMAP.md` — Development phases, milestones and acceptance criteria.
- `DEVELOPMENT_LOG.md` — Historical record of significant technical discoveries and decisions.
- `docs/checkpoints/` — Historical checkpoint and session handover documents.

Keep permanent instructions and current status concise. Avoid duplicating the full specification or historical information across multiple files.

### 2. Incremental development

- Divide implementation into small, logically independent and testable milestones.
- Implement one clearly defined task at a time.
- Do not attempt to build the entire application in one large implementation step.
- Define acceptance criteria before implementing each milestone.
- Test each milestone before considering it complete.
- Preserve existing working functionality when introducing changes.
- Avoid unnecessary refactoring or architectural changes unrelated to the current task.

### 3. Checkpoint procedure

At the end of each meaningful milestone:

1. Stop implementing new features.
2. Inspect the actual repository and Git status.
3. Run relevant builds and tests.
4. Record what was implemented and what was actually verified.
5. Document important technical decisions and their rationale.
6. Record known bugs, limitations and unresolved questions.
7. Update `PROJECT_STATUS.md` and `ROADMAP.md`.
8. Append significant discoveries to `DEVELOPMENT_LOG.md`.
9. Create a new numbered checkpoint in `docs/checkpoints/`.
10. Recommend a Git commit for the verified working state.

Never claim functionality is working simply because code was generated. Clearly distinguish implemented, tested, partially tested and unverified functionality.

### 4. Checkpoint contents

Each checkpoint must include:

- Checkpoint number and date.
- Current development phase and objective.
- Completed functionality.
- Files created or modified.
- Important technical decisions.
- Dependencies and tools introduced.
- Build and test commands and their actual results.
- Known bugs and outstanding issues.
- Remaining work.
- Git commit hash, if available.
- The precise next recommended task.

Do not reproduce the entire project specification in every checkpoint. Reference the relevant project documents instead.

### 5. Starting a fresh AI session

When starting a new session, the AI assistant must:

1. Read `AGENTS.md`.
2. Read `PROJECT_STATUS.md`.
3. Consult the relevant sections of `SPECIFICATION.md`.
4. Read `ROADMAP.md` and the latest checkpoint.
5. Inspect the actual repository and Git status.
6. Identify discrepancies between the documentation and implementation.
7. Confirm its understanding of the current state before making changes.

Do not blindly trust previous AI-generated summaries. Verify the actual code and test results.

The assistant must be able to continue development independently of previous conversations or AI providers.

### 6. Token and cost efficiency

- Do not assume free AI models, subscriptions, API calls or coding-agent usage are unlimited.
- Prefer free-tier and locally available models.
- Never activate paid usage or incur costs without explicit developer approval.
- Use fresh sessions at meaningful milestones to avoid unnecessarily carrying large conversation histories.
- Load only the documentation and source files relevant to the current task.
- Avoid repeatedly analysing unchanged files or regenerating existing documentation.
- Prefer focused code changes over rewriting entire files or applications.
- Avoid unnecessary agent delegation, repeated planning and redundant tool calls.
- If approaching a usage limit, create an interim checkpoint and provide a concise handover before stopping.

A fresh session reduces inherited conversation context but still consumes tokens when reading project files. Optimise context usage rather than assuming it is free.

### 7. Git and code preservation

- Use Git to track all meaningful implementation changes.
- Commit verified working milestones with descriptive messages.
- Inspect diffs before accepting substantial AI-generated changes.
- Never discard working code or overwrite significant changes without understanding their impact.
- Do not use destructive Git commands without explicit developer approval.
- Treat Git history as the authoritative record of code changes and Markdown checkpoints as the record of development knowledge.

### 8. Session handover

At the end of each development session, provide a concise handover containing:

- Current checkpoint and development phase.
- Completed work.
- Tests performed and their results.
- Known issues.
- Documentation updated.
- Next recommended task.

The developer must be able to close one AI session, switch to another model or coding assistant, and resume development using only the repository.

### Final instruction

**No important project knowledge should exist exclusively in an AI conversation.**

Prioritise reproducibility, incremental progress, low token consumption, minimal financial cost and portability between AI tools.