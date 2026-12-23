#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
work=../Models/night9
a="$HOME/Applications/AthenaNight9.app"
D=$(echo ~/Library/Developer/Xcode/DerivedData/KythoriDesktop-*)
P=$D/Build/Products/Release; S=$D/SourcePackages/checkouts; M=$D/Build/Intermediates.noindex/GeneratedModuleMaps
if [[ ! -d "$a" ]];then
 cp -cR "$P/KythoriProbe.app" "$a"
 r="$a/Contents/Resources"
 mv "$r/TutorModel" "$work/originalProbeModel"
 cp -cR ../Models/Qwen3.5-4B-MLX-4bit "$r/TutorModel"
 cp -cR ../Models/Qwen3.5-4B-MTP-4bit "$r/TutorHelper"
 cp -cR ../Models/night7/r7 "$r/SeedAdapter"
 cp -cR "$work/inputs" "$r/"
 cp ~/Applications/Athena.app/Contents/Resources/Tutor.js "$r/Build16.js"
 plutil -replace CFBundleIdentifier -string local.bd.AthenaNight9 "$a/Contents/Info.plist"
 plutil -replace CFBundleName -string AthenaNight9 "$a/Contents/Info.plist"
fi
cp "$work"/{round7,practice,check}.json Tutor.js Knowledge.json Places.json Postal.tsv "$a/Contents/Resources/"
python3 - <<'PY'
from pathlib import Path
s=Path('Shared/Tutor.swift').read_text()
s=s.replace('private static let planner:JSValue? = {','private static var planner:JSValue?\n    @MainActor static func usePlanner(_ name:String){').replace('forResource:"Tutor",withExtension:"js"','forResource:name,withExtension:"js"').replace('return js?.objectForKeyedSubscript("planTurn")\n    }()', 'planner=js?.objectForKeyedSubscript("planTurn")\n        precondition(planner?.isUndefined==false)\n    }')
s=s.replace('final class LocalTutor {','final class LocalTutor {\n    static var nightAdapter:URL?').replace('Bundle.main.url(forResource:"TutorAdapter",withExtension:nil)','Self.nightAdapter')
s=s.replace('Bundle.main.url(forResource:name,withExtension:"js")','Optional(root.appending(path:name+".js"))')
assert 'Self.nightAdapter'  in s and 'static func usePlanner' in s
Path('../Models/night9/Tutor.swift').write_text(s)
PY
src=()
for f in Shared/*.swift; do [[ "$f" == Shared/Tutor.swift ]] || src+=("$f"); done
swiftc -O -j 2 -module-cache-path "$work/modules" -target arm64-apple-macos26.0 -I "$P" -I "$S/mlx-swift/Source/Cmlx/include" -I "$S/swift-numerics/Sources/_NumericsShims/include" -Xcc -fmodule-map-file="$M/yyjson.modulemap" "${src[@]}" "$work/Tutor.swift" Tests/Train/Next/Night.swift "$P"/*.o -lc++ -framework Metal -framework Accelerate -o "$a/Contents/MacOS/KythoriProbe"
echo '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/></dict></plist>' > "$work/deny.plist"
codesign --force --entitlements "$work/deny.plist" -s - "$a"
codesign --verify --strict "$a"
