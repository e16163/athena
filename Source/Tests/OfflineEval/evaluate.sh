#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export EVAL_DIR=$(mktemp -d "${TMPDIR:-/tmp}/athena-eval.XXXXXXXX")
echo "Evaluation directory $EVAL_DIR"
python3 prepare_model.py --verify
p=Tests/OfflineEval
clang++ -DACCELERATE_NEW_LAPACK -std=c++20 -O3 -ffast-math -framework Accelerate "$p/Batch.cpp" -o "$EVAL_DIR/batch"
D=$(echo ~/Library/Developer/Xcode/DerivedData/KythoriDesktop-*)
P=$D/Build/Products/Release
S=$D/SourcePackages/checkouts
M=$D/Build/Intermediates.noindex/GeneratedModuleMaps
name=KythoriProbe
src=Tests/OfflineEval/Encode.swift
a=$EVAL_DIR/$name.app
test -d "$a" || cp -cR "$P/$name.app" "$a"
cp Tutor.js Knowledge.json "$a/Contents/Resources/"
swiftc -module-cache-path "$EVAL_DIR/modules" -j 2 -target arm64-apple-macos26.0 -I "$P" -I "$S/mlx-swift/Source/Cmlx/include" -I "$S/swift-numerics/Sources/_NumericsShims/include" -Xcc -fmodule-map-file="$M/yyjson.modulemap" Shared/*.swift "$src" "$P"/*.o -lc++ -framework Metal -framework Accelerate -o "$a/Contents/MacOS/$name"
plutil -replace CFBundleVersion -string 10 "$a/Contents/Info.plist"
codesign --force -s - "$a"

patch -s -o "$EVAL_DIR/base.js" "$p/fit/TrainingPlanner.js" < "$p/build9.patch"
bash "$p/bench.sh" "$EVAL_DIR/base.js" blind oldblind 1.08 16
bash "$p/bench.sh" Tutor.js blind newblind auto 16
python3 "$p/score.py" blind oldblind newblind
bash "$p/bench.sh" Tutor.js chat chatfinal auto 60
