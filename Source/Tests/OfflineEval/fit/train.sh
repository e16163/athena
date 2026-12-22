#!/bin/bash
# Run from Source, after the Mac Release build has populated DerivedData.
set -euo pipefail
cd "$(dirname "$0")/../../.."
d=$(mktemp -d "${TMPDIR:-/tmp}/athena-fit.XXXXXXXX")
echo "Training outputs in $d"
export EVAL_DIR="$d" MIXED=1 VECLIB_MAXIMUM_THREADS=2
p=Tests/OfflineEval
f=$p/fit
python3 prepare_model.py --verify
for item in Batch:batch fit/Extract:extract fit/Fit:fit;do
 clang++ -DACCELERATE_NEW_LAPACK -std=c++20 -O3 -ffast-math -framework Accelerate "$p/${item%:*}.cpp" -o "$d/${item#*:}"
done
D=$(echo ~/Library/Developer/Xcode/DerivedData/KythoriDesktop-*)
P=$D/Build/Products/Release
S=$D/SourcePackages/checkouts
M=$D/Build/Intermediates.noindex/GeneratedModuleMaps
name=KythoriProbe
src=Tests/OfflineEval/Encode.swift
a=$EVAL_DIR/$name.app
test -d "$a" || cp -cR "$P/$name.app" "$a"
cp "$f/TrainingPlanner.js" "$a/Contents/Resources/Tutor.js"
cp Knowledge.json "$a/Contents/Resources/"
swiftc -module-cache-path "$EVAL_DIR/modules" -j 2 -target arm64-apple-macos26.0 -I "$P" -I "$S/mlx-swift/Source/Cmlx/include" -I "$S/swift-numerics/Sources/_NumericsShims/include" -Xcc -fmodule-map-file="$M/yyjson.modulemap" Shared/*.swift "$src" "$P"/*.o -lc++ -framework Metal -framework Accelerate -o "$a/Contents/MacOS/$name"
plutil -replace CFBundleVersion -string 10 "$a/Contents/Info.plist"
codesign --force -s - "$a"
python3 "$f/data.py" "$d"
python3 "$f/extract.py" "$d"
python3 "$f/fit.py" "$d" | tee "$d/fit.log"
python3 "$f/more.py" "$d"
for step in 0 3 8 16 32 60; do
 ATHENA_NORM="$d/norm$step.bin" python3 "$p/run.py" "$d/x1.json" 14 31 > "$d/valid$step.out"
done
bash "$f/eval.sh" "$d" 60
python3 "$f/report.py" "$d"
mkdir "$d/round2"
for name in KythoriProbe.app batch extract fit; do ln -s "../$name" "$d/round2/$name"; done
python3 "$f/curriculum.py" "$d/round2"
python3 "$f/extract.py" "$d/round2"
cat "$d/features.bin" >>"$d/round2/features.bin"
python3 "$f/fit.py" "$d/round2" | tee "$d/round2/fit.log"
bash "$f/screen.sh" "$d"
python3 "$f/report.py" "$d/round2"
bash "$f/confirm.sh" "$d/round2"
python3 "$f/report.py" "$d/round2"

cp Tutor.js "$a/Contents/Resources/Tutor.js"
codesign --force -s - "$a"
python3 "$f/transfer.py" "$d/transfer.json"
cp "$d/round2/split2.json" "$d/mixed81.json"
python3 "$f/hybrid.py" "$d" "$d/mixed81.json" "$d/split1.json" "$d/split2.json" "$d/transfer.json" "$f/final31.json" "$d/split3.json" "$d/split4.json"
