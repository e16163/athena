#!/bin/bash
# Stage only the verified 4B model, helper, and R9 adapter for the internal iOS build.
set -euo pipefail
cd "$(dirname "$0")"
python3 prepare_mac_model.py --verify
a=../Models/night9/r9
echo "aa847a4c2e7cdf19a26ad016d7dcc7141cc9c03c47a5edcaa434e2514cb798c8  $a/adapters.safetensors" | shasum -a 256 -c -
mkdir -p Release
if [[ ! -d Release/R9 ]]; then
  stage=$(mktemp -d Release/staging.XXXXXX)
  cp -cR ../Models/Qwen3.5-4B-MLX-4bit "$stage/TutorModel"
  cp -cR ../Models/Qwen3.5-4B-MTP-4bit "$stage/TutorHelper"
  mkdir "$stage/TutorAdapter"
  cp "$a"/{adapters.safetensors,adapter_config.json} "$stage/TutorAdapter/"
  mv "$stage" Release/R9
fi
diff -qr ../Models/Qwen3.5-4B-MLX-4bit Release/R9/TutorModel
diff -qr ../Models/Qwen3.5-4B-MTP-4bit Release/R9/TutorHelper
for f in adapters.safetensors adapter_config.json; do cmp "$a/$f" "Release/R9/TutorAdapter/$f"; done
