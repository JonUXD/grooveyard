# Releasing a version (unsigned .dmg)

## Version numbers
- The version lives in one place: the `VERSION` file at the repo root (for example `1.0.0`).
- Rules (semantic versioning): `1.0.0` -> `1.0.1` for fixes, `1.1.0` for new features, `2.0.0` for big or breaking changes.
- The app's "build" number is the number of git commits, set automatically.
- Git tags mirror the version: `v1.0.0`.

## Make a release
1. Make sure everything is committed and `swift test` passes.
2. Edit `VERSION` if the version changes, and add a short entry to `DEVELOPMENT_LOG.md`.
3. Run `scripts/build-dmg.sh`. It builds a Release app with Xcode, signs it ad hoc, checks the version inside the app, and writes `dist/MusicExporter-<version>.dmg` (and prints its SHA-256).
4. Open the dmg and try the app from it (copy to Applications, first launch, Scan).
5. Commit `VERSION`, then tag and push:
   ```
   git commit -am "Release 1.0.0"
   git tag v1.0.0
   git push origin main v1.0.0
   ```
6. On GitHub: Releases > Draft a new release > choose the tag > attach the dmg > paste the SHA-256 in the notes.

`build/` and `dist/` are not committed (see `.gitignore`).

## Unsigned: what users see
The app is ad-hoc signed, not notarised (that needs a paid Apple Developer account). On first launch macOS refuses to open it; the user goes to System Settings > Privacy & Security > **Open Anyway**. The dmg contains a "Read Me First.txt" saying this. Put the same note in the README download section.

## If we pay for the Developer account later
Replace the ad-hoc signing step in the script with a Developer ID signature, then notarise with `xcrun notarytool submit ... --wait` and `xcrun stapler staple`. Nothing else changes.
