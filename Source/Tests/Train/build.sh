#!/bin/bash
# usage: build.sh <out dir> [main file]   Builds the trainer against the macOS Release build's cached libraries.
set -euo pipefail
cd "$(dirname "$0")/../.."; mkdir -p "$1"; out=$(cd "$1"&&pwd)
D=$(echo ~/Library/Developer/Xcode/DerivedData/KythoriDesktop-*); P=$D/Build/Products/Release; S=$D/SourcePackages/checkouts; M=$D/Build/Intermediates.noindex/GeneratedModuleMaps
a=$out/Train.app; rm -rf "$a"; cp -cR "$P/KythoriProbe.app" "$a"; rm -rf "$a/Contents/Resources/TutorModel"
swiftc -O -module-cache-path "$out/modules" -target arm64-apple-macos26.0 -I "$P" -I "$S/mlx-swift/Source/Cmlx/include" -I "$S/swift-numerics/Sources/_NumericsShims/include" -Xcc -fmodule-map-file="$M/yyjson.modulemap" Shared/*.swift Tests/Train/Adapt.swift "${2:-Tests/Train/Train.swift}" "$P"/*.o -lc++ -framework Metal -framework Accelerate -o "$a/Contents/MacOS/KythoriProbe"
codesign --force -s - "$a" 2>/dev/null
