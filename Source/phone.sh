#!/bin/bash
set -eu
cd "$(dirname "$0")"
bash stage_r9.sh
xcodebuild -project Kythori.xcodeproj -scheme Kythori -destination 'generic/platform=iOS' -derivedDataPath "$PWD/Derived" -jobs 1 CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO build > phone.log 2>&1
