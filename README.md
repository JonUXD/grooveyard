<p align="center"><img src="assets/icon/icon-flat-1024.png" width="128" alt="Grooveyard icon"></p>

# Grooveyard

**Copy your Apple Music library to your MP3 player.**

Grooveyard reads your library from the Music app on your Mac and copies the songs into a plain, tidy folder tree (for example `Artist/2001 - Album/01 - Song.mp3`) on an MP3 player, a USB drive, or any folder. Music stays your master library. Grooveyard never changes it.

<!-- Add a screenshot here: ![Grooveyard window](assets/screenshots/preview.png) -->

## Why
Many MP3 players, car stereos and hi-fi systems just read folders from a drive. Your Music library stores files in its own structure, and not every player copes with it. Grooveyard gives you the folder layout you choose, and keeps everything else untouched.

## What it does
- Reads your whole library through Music itself (it never guesses file locations).
- Lets you choose which artists to copy, and which folders on your Mac to include.
- Lets you choose the folder layout: `Artist > Album > Song`, `Album > Song`, or just songs; album folders like `2001 - Album` or `Album (2001)`; track numbers; multi-disc folders.
- Shows you the folder list before anything is copied.
- Copies files **exactly as they are** (no re-encoding, no tag changes), checks every copy, and **never overwrites** a file.
- Run it again any time: files already on the player are skipped, so a repeat export is quick.

## What it does not do
Grooveyard is not a player, a tag editor, a converter, or a sync tool for iPhone and iPod. It does not change or delete anything in your Music library or on your Mac.

## Requirements
- A Mac with macOS 13 or later.
- Songs stored as files on your Mac, in the Music app.
- Songs you added or bought. Songs that are only streamed from the Apple Music catalog have no file to copy, and songs in iCloud that aren't downloaded yet must be downloaded in Music first. Grooveyard lists what it skipped and why.

## Install
1. Download the latest `Grooveyard-<version>.dmg` from the **Releases** page.
2. Open it and drag Grooveyard to Applications.
3. **First launch:** the app is not notarised by Apple (that requires a paid developer account), so macOS will say it can't verify it. Open System Settings > Privacy & Security, scroll down and click **Open Anyway**. You only do this once.
4. When asked, allow Grooveyard to control Music. It only reads your library.

## Use
1. **Scan**: click Scan Music Library. You'll see how many tracks it found and how many can't be copied.
2. **Select**: choose artists and the folder layout.
3. **Preview**: choose your player or folder, and check the folder list. It must be an existing folder; Grooveyard creates a `Music` folder inside it.
4. **Export**: click Start export. You can cancel at any time. Keep the player connected until it says it's done.

## Tips
- If an album shows up split into several folders, set the same **Album Artist** on all its tracks in Music, then scan again.
- Repeat exports use a quick check by default (same size and date counts as already copied). Untick it in the Export step for a full checksum comparison.
- Eject the player from Finder before unplugging it.

## Privacy
Everything happens on your Mac. Grooveyard has no accounts, no analytics and no network access.

## Build from source
Needs a Mac with Xcode. See [docs/DEVELOPING.md](docs/DEVELOPING.md) and [docs/RELEASING.md](docs/RELEASING.md).

## Status
Version 1.0 is a first release: tested on a library of about 2,900 tracks. Please report problems as GitHub issues.

## Licence
[MIT](LICENSE). Grooveyard is an independent project and is not affiliated with or endorsed by Apple. "Apple Music" and "Mac" are trademarks of Apple Inc.
