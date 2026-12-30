#!/bin/bash
# Build Athena.app from this source and install it, keeping the previous app as a backup.
set -euo pipefail
cd "$(dirname "$0")"
bash stage_combo.sh
D=$(echo ~/Library/Developer/Xcode/DerivedData/KythoriDesktop-*)
P=$D/Build/Products/Release; S=$D/SourcePackages/checkouts; M=$D/Build/Intermediates.noindex/GeneratedModuleMaps
app=~/Applications/Athena.app; w=$(mktemp -d); new=$w/Athena.app
build=$(sed -n 's/.*CURRENT_PROJECT_VERSION: //p' desktop.yml | head -1)
cp -cR "$P/Athena.app" "$new"
r=$new/Contents/Resources
for folder in TutorModel TutorHelper TutorAdapter Meaning Rerank; do
  rm -rf "$r/$folder"
  cp -cR "Release/Combo/$folder" "$r/$folder"
done
diff -qr Adapters/r7control "$r/TutorAdapter"
cp Tutor.js Knowledge.json Places.json Postal.tsv Art/Kythori.png Art/Kythori.icns "$r/"
swiftc -j 1 -O -module-cache-path "$w/modules" -target arm64-apple-macos26.0 -I "$P" -I "$S/mlx-swift/Source/Cmlx/include" -I "$S/swift-numerics/Sources/_NumericsShims/include" -Xcc -fmodule-map-file="$M/yyjson.modulemap" Shared/*.swift Mac/View.swift "$P"/*.o -lc++ -framework Metal -framework Accelerate -o "$new/Contents/MacOS/Athena"
plutil -replace CFBundleVersion -string "$build" "$new/Contents/Info.plist"
codesign --force -s - "$new"; codesign --verify --strict --deep "$new"
if [ -e "$app" ]; then
  old=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist"); b=~/Documents/Athena/Backups; mkdir -p "$b"
  test ! -e "$b/Athena-$old.app" || { echo "Backup $b/Athena-$old.app already exists; move it first."; exit 1; }
  mv "$app" "$b/Athena-$old.app"; echo "Backed up build $old to $b/Athena-$old.app"
fi
mv "$new" "$app"; echo "Installed build $build"
