#!/bin/bash
set -eu
cd "$(dirname "$0")"
python3 prepare_model.py --verify --release
dest="$HOME/Library/Developer/Xcode/Archives/$(date +%F)/Kythori-$(date +%H%M%S).xcarchive"
xcodebuild -project Kythori.xcodeproj -scheme Kythori -configuration Release -destination 'generic/platform=iOS' -archivePath "$dest" -allowProvisioningUpdates -jobs 1 archive
app="$dest/Products/Applications/Athena.app"
test -s "$app/Tutor.js"
test -s "$app/TutorModel/model.safetensors"
codesign --verify --strict "$app"
open "$dest"
