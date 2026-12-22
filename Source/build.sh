#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p Kythori.app/Contents/MacOS
cp Mac/Info.plist Kythori.app/Contents/
swiftc -module-cache-path "$TMPDIR/ky-build-cache" -j 1 -O Shared/*.swift Mac/View.swift -o Kythori.app/Contents/MacOS/Kythori
mkdir -p Kythori.app/Contents/Resources
cp Places.json Postal.tsv Tutor.js Knowledge.json Art/Kythori.icns Art/Kythori.png Kythori.app/Contents/Resources/
codesign -f -s - Kythori.app
codesign --verify --strict Kythori.app
