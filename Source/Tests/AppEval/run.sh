#!/bin/bash
# usage: run.sh <model dir> <out dir> <set name>...   Runs with all network access denied.
# With no set names it only builds. SKIP_BUILD=1 reuses that build.
set -euo pipefail
cd "$(dirname "$0")/../.."
model=$(cd "$1"&&pwd); mkdir -p "$2"; out=$(cd "$2"&&pwd); shift 2
D=$(echo ~/Library/Developer/Xcode/DerivedData/KythoriDesktop-*)
P=$D/Build/Products/Release; S=$D/SourcePackages/checkouts; M=$D/Build/Intermediates.noindex/GeneratedModuleMaps
a=$out/AppEval.app
if [ -z "${SKIP_BUILD:-}" ]; then
rm -rf "$a"; cp -cR "$P/KythoriProbe.app" "$a"
rm -rf "$a/Contents/Resources/TutorModel"; cp -cR "$model" "$a/Contents/Resources/TutorModel"
if [ -n "${HELPER:-}" ]; then cp -cR "$HELPER" "$a/Contents/Resources/TutorHelper"; fi
if [ -n "${ADAPTER:-}" ]; then cp -cR "$ADAPTER" "$a/Contents/Resources/TutorAdapter"; fi
cp Tutor.js Knowledge.json Places.json "$a/Contents/Resources/"
swiftc -O -module-cache-path "$out/modules" -target arm64-apple-macos26.0 -I "$P" -I "$S/mlx-swift/Source/Cmlx/include" -I "$S/swift-numerics/Sources/_NumericsShims/include" -Xcc -fmodule-map-file="$M/yyjson.modulemap" Shared/*.swift Tests/AppEval/AppEval.swift "$P"/*.o -lc++ -framework Metal -framework Accelerate -o "$a/Contents/MacOS/KythoriProbe"
codesign --force -s - "$a" 2>/dev/null
fi
for s in "$@"; do
  sandbox-exec -p '(version 1)(allow default)(deny network*)' "$a/Contents/MacOS/KythoriProbe" "$PWD/Tests/AppEval/$s.json" "$out/$s.out.json" 2>"$out/$s.log"
  python3 Tests/AppEval/score.py "$out/$s.out.json"
done
