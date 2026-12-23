#!/bin/bash
# Stage only the verified 4B model, helper, and R7 adapter for the internal iOS build.
set -euo pipefail
cd "$(dirname "$0")"
python3 prepare_mac_model.py --verify
a=../Models/night7/r7
echo "1ba2f559c5f877e48040f7bb29f596e6047b32f7e66deeeb9fc85e4c099c51ed  $a/adapters.safetensors" | shasum -a 256 -c -
mkdir -p Release
if [[ ! -d Release/Combo ]]; then
  stage=$(mktemp -d Release/staging.XXXXXX)
  cp -cR ../Models/Qwen3.5-4B-MLX-4bit "$stage/TutorModel"
  cp -cR ../Models/Qwen3.5-4B-MTP-4bit "$stage/TutorHelper"
  mkdir "$stage/TutorAdapter"
  cp "$a"/{adapters.safetensors,adapter_config.json} "$stage/TutorAdapter/"
  mv "$stage" Release/Combo
fi
diff -qr ../Models/Qwen3.5-4B-MLX-4bit Release/Combo/TutorModel
diff -qr ../Models/Qwen3.5-4B-MTP-4bit Release/Combo/TutorHelper
for f in adapters.safetensors adapter_config.json; do cmp "$a/$f" "Release/Combo/TutorAdapter/$f"; done
