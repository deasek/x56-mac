#!/bin/bash
# Draws the icon again: Resources/X56.icns and docs/icon.png.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
swiftc -parse-as-library -o "$work/make-icon" scripts/make-icon.swift Sources/X56App/StickShape.swift
mkdir -p Resources
"$work/make-icon" "$work/X56.iconset" docs/icon.png
iconutil -c icns -o Resources/X56.icns "$work/X56.iconset"
