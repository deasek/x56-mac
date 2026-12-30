#!/bin/bash
# Builds build/X56-<version>.dmg for other people: Apple and Intel processors, signed with a "Developer ID Application" certificate and notarised by Apple.
# The notary service needs a sign-in, stored once in the keychain:  xcrun notarytool store-credentials x56-notary
# Another name goes in X56_NOTARY. Without it the image is built for a test and named "not-notarised": macOS refuses it on other computers.
set -euo pipefail
cd "$(dirname "$0")/.."
profile="${X56_NOTARY:-x56-notary}"
scripts/build-app.sh dist
app=build/dist/X56.app
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
notarise() { xcrun notarytool submit "$1" --keychain-profile "$profile" --wait; }

work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
if xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1; then
    ready=yes; dmg="build/X56-$version.dmg"
    # The program gets its own ticket, so that it also starts without a network after it was copied out of the image.
    ditto -c -k --keepParent "$app" "$work/X56.zip"
    notarise "$work/X56.zip"
    xcrun stapler staple "$app"
else
    ready=no; dmg="build/X56-$version-not-notarised.dmg"
fi

mkdir "$work/image"
ditto "$app" "$work/image/X56.app"
ln -s /Applications "$work/image/Applications"
hdiutil create -quiet -ov -volname "X56" -srcfolder "$work/image" -format UDZO "$dmg"
codesign --force --timestamp --sign "${X56_SIGN:-$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2; exit}')}" "$dmg"
if [ "$ready" = yes ]; then
    notarise "$dmg"
    xcrun stapler staple "$dmg"
    spctl --assess --type open --context context:primary-signature --verbose "$dmg"
    spctl --assess --type execute --verbose "$app"
else
    echo "NOT NOTARISED: no sign-in \"$profile\" in the keychain. See the top of scripts/make-dmg.sh."
fi
shasum -a 256 "$dmg"
