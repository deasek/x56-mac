#!/bin/bash
# Builds build/X56.app; with the argument "debug" build/debug/X56.app, with "dist" build/dist/X56.app for other people (see make-dmg.sh). Signed with your own certificate if there is one: macOS then remembers the Accessibility permission from one build to the next.
set -euo pipefail
cd "$(dirname "$0")/.."
config="${1:-release}"
how=(-c "$config")
[ "$config" != dist ] || how=(-c release --arch arm64 --arch x86_64)
swift build "${how[@]}" --product X56App
bin="$(swift build "${how[@]}" --show-bin-path)/X56App"
app=build/X56.app
[ "$config" = release ] || app="build/$config/X56.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/X56"
cp Resources/X56.icns "$app/Contents/Resources/X56.icns"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>pl.upcode.x56</string>
<key>CFBundleName</key><string>X56</string>
<key>CFBundleExecutable</key><string>X56</string>
<key>CFBundleIconFile</key><string>X56</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
if [ "$config" = dist ]; then
    strip -S -x "$app/Contents/MacOS/X56" # the names of files on the computer it was built on
    identity="${X56_SIGN:-$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2; exit}')}"
    [ -n "$identity" ] || { echo "A program for other people needs a certificate \"Developer ID Application\"."; exit 1; }
    codesign --force --options runtime --timestamp --sign "$identity" "$app"
    echo "$app"; exit
fi
identity="${X56_SIGN:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')}"
codesign --force --sign "${identity:--}" "$app"
[ -n "$identity" ] || echo "No certificate found: signed ad hoc, so macOS asks for the Accessibility permission again after every build."
echo "$app"
