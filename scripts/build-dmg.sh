#!/bin/bash
# Builds the Release app with Xcode and packs it into dist/MusicExporter-<version>.dmg.
#
# Usage:   scripts/build-dmg.sh            (version comes from the VERSION file)
#          scripts/build-dmg.sh 1.1.0      (one-off override)
# The build is NOT notarised: it is ad-hoc signed only, so other Macs show the
# "Open Anyway" warning on first launch (see docs/RELEASING.md).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-$(tr -d '[:space:]' < VERSION)}"
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
  echo "Version '$VERSION' is not like 1.0 or 1.2.3" >&2; exit 1
fi
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

PROJECT="$(find App -maxdepth 3 -name '*.xcodeproj' | head -n 1)"
if [ -z "$PROJECT" ]; then echo "No .xcodeproj found under App/" >&2; exit 1; fi
SCHEME="${SCHEME:-$(basename "$PROJECT" .xcodeproj)}"

if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
  echo "Warning: uncommitted changes. The dmg will contain them, but the commit shown for this version will not match."
fi

echo "Building $SCHEME $VERSION (build $BUILD)..."
rm -rf build dist
mkdir -p build dist
LOG="build/xcodebuild.log"
if ! xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
      -destination 'generic/platform=macOS' -derivedDataPath build \
      MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
      ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO \
      build >"$LOG" 2>&1; then
  tail -n 40 "$LOG"
  echo "Build failed. Full log: $LOG" >&2
  exit 1
fi

APP="$(find build/Build/Products/Release -maxdepth 1 -name '*.app' | head -n 1)"
if [ -z "$APP" ]; then echo "Built app not found" >&2; exit 1; fi
echo "Signing ad hoc (no developer account)..."
codesign --force --deep --sign - "$APP"

BUILT_VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
if [ "$BUILT_VERSION" != "$VERSION" ]; then
  echo "App says version $BUILT_VERSION, expected $VERSION" >&2; exit 1
fi

APP_NAME="$(basename "$APP" .app)"
FILE_NAME="$(echo "$APP_NAME" | tr -d ' ')"
DMG="dist/$FILE_NAME-$VERSION.dmg"

STAGE="build/dmg-stage"
rm -rf "$STAGE"; mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read Me First.txt" <<TXT
$APP_NAME $VERSION

1. Drag $APP_NAME into Applications.
2. The first time you open it, macOS may say it cannot verify the app
   (it is not notarised). Open System Settings > Privacy & Security,
   scroll down and click "Open Anyway". You only do this once.
3. Click "Scan Music Library" and allow access to Music when asked.

The app only reads your Music library. It never changes it.
TXT

hdiutil create -volname "$APP_NAME $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null

echo
echo "Created $DMG"
shasum -a 256 "$DMG"
echo
echo "To publish: git tag v$VERSION && git push origin v$VERSION, then upload the dmg to a GitHub release."
