#!/usr/bin/env bash
# Builds Viralmark.app, with the input method (ViralmarkInput.app) inside it.
#
#   ./scripts/build-app.sh              release build → build/Viralmark.app
#   ./scripts/build-app.sh --install    …and copy it to /Applications, then open it
#   ./scripts/build-app.sh --universal  Apple silicon + Intel binaries
#   ./scripts/build-app.sh --zip        …and zip it into dist/Viralmark-<version>-mac.zip
#
# VIRALMARK_VERSION=1.2.3 sets the version (the release build uses the tag).
set -euo pipefail

cd "$(dirname "$0")/.."

INSTALL=0
ZIP=0
ARCH_ARGS=()

for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        --zip) ZIP=1 ;;
        --universal) ARCH_ARGS=(--arch arm64 --arch x86_64) ;;
        -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; exit 64 ;;
    esac
done

for lang in en ta; do
    if [ ! -s "Resources/Data/$lang/words.tsv" ]; then
        echo "Resources/Data/$lang/words.tsv is missing. Run scripts/prepare-words.py." >&2
        exit 1
    fi
done

echo "▸ Building…"
swift build -c release --product Viralmark ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"}
swift build -c release --product ViralmarkInput ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"}
BIN_DIR="$(swift build -c release ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"} --show-bin-path)"

set_version() {
    if [ -n "${VIRALMARK_VERSION:-}" ]; then
        /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VIRALMARK_VERSION" "$1"
    fi
}

# The input method.
IM="build/ViralmarkInput.app"
echo "▸ Assembling ${IM}…"
rm -rf "$IM"
mkdir -p "$IM/Contents/MacOS" "$IM/Contents/Resources/en.lproj"
cp "$BIN_DIR/ViralmarkInput" "$IM/Contents/MacOS/ViralmarkInput"
cp Resources/ViralmarkInput-Info.plist "$IM/Contents/Info.plist"
set_version "$IM/Contents/Info.plist"
cp Resources/InputMethod-en.lproj/InfoPlist.strings "$IM/Contents/Resources/en.lproj/InfoPlist.strings"
cp Resources/AppIcon.icns Resources/MenuIcon.tiff Resources/MenuIconEnglish.tiff Resources/MenuIconTamil.tiff \
   "$IM/Contents/Resources/"
for lang in en ta; do
    mkdir -p "$IM/Contents/Resources/Data/$lang"
    for f in words.tsv pairs.tsv triples.tsv; do
        if [ -f "Resources/Data/$lang/$f" ]; then cp "Resources/Data/$lang/$f" "$IM/Contents/Resources/Data/$lang/"; fi
    done
done
printf 'APPL????' > "$IM/Contents/PkgInfo"

# The app, with the input method inside.
APP="build/Viralmark.app"
echo "▸ Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Viralmark" "$APP/Contents/MacOS/Viralmark"
cp Resources/Viralmark-Info.plist "$APP/Contents/Info.plist"
set_version "$APP/Contents/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/"
printf 'APPL????' > "$APP/Contents/PkgInfo"
mv "$IM" "$APP/Contents/Resources/ViralmarkInput.app"
xattr -cr "$APP"

echo "▸ Signing ad hoc"
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP/Contents/Resources/ViralmarkInput.app"
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"

if [ "$ZIP" -eq 1 ]; then
    mkdir -p dist
    ZIP_FILE="dist/Viralmark-$VERSION-mac.zip"
    rm -f "$ZIP_FILE"
    ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP_FILE"
    echo "▸ Zipped $ZIP_FILE"
fi

if [ "$INSTALL" -eq 1 ]; then
    echo "▸ Installing to /Applications…"
    if pgrep -x Viralmark >/dev/null; then
        osascript -e 'quit app "Viralmark"' || true
        sleep 1
    fi
    rm -rf "/Applications/Viralmark.app"
    ditto "$APP" "/Applications/Viralmark.app"
    open "/Applications/Viralmark.app"
    echo "✓ Installed /Applications/Viralmark.app. Press Install (or Update) on its Set Up page."
else
    echo "✓ Built $APP  (run with: open \"$APP\")"
fi
