#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
d="$1"
a="$d/AthenaLab.app"
test ! -e "$a"
cp -cR "$HOME/Applications/Athena.app" "$a"
python3 Tests/OfflineEval/fit/materialize.py "$a/Contents/Resources/TutorModel" "$d/round2/norm16.bin"
D=$(echo ~/Library/Developer/Xcode/DerivedData/KythoriDesktop-*)
P=$D/Build/Products/Release
S=$D/SourcePackages/checkouts
M=$D/Build/Intermediates.noindex/GeneratedModuleMaps
cp Tutor.js Knowledge.json "$a/Contents/Resources/"
swiftc -D ATHENA_LAB -O -module-cache-path "$d/modules" -j 2 -target arm64-apple-macos26.0 -I "$P" -I "$S/mlx-swift/Source/Cmlx/include" -I "$S/swift-numerics/Sources/_NumericsShims/include" -Xcc -fmodule-map-file="$M/yyjson.modulemap" Shared/*.swift Mac/View.swift "$P"/*.o -lc++ -framework Metal -framework Accelerate -o "$a/Contents/MacOS/Athena"
info="$a/Contents/Info.plist"
plutil -replace CFBundleVersion -string 12 "$info"
plutil -replace CFBundleName -string AthenaLab "$info"
plutil -replace CFBundleDisplayName -string 'Athena Lab' "$info"
plutil -replace CFBundleIdentifier -string local.bd.AthenaLab "$info"
codesign -f -s - "$a"
codesign --verify --strict --deep "$a"
