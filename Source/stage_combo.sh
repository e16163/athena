#!/bin/bash
# Stage only the verified 4B model, helper, and R7 adapter for the iOS and Mac builds.
set -euo pipefail
cd "$(dirname "$0")"
python3 prepare_mac_model.py --verify
a=Adapters/r7control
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
# The app reads weights in place, which needs aligned tensors. Pad the header with spaces; the weights do not change.
python3 - ../Models/Qwen3.5-4B-MLX-4bit/model.safetensors Release/Combo/TutorModel/model.safetensors <<'PY'
import hashlib, os, shutil, sys
def weights(f):
    n = int.from_bytes(f.read(8), 'little')
    return n, f.read(n)
def rest(f):
    h = hashlib.sha256()
    while b := f.read(1 << 24): h.update(b)
    return h.digest()
source, staged = sys.argv[1:]
with open(source, 'rb') as a:
    n, header = weights(a)
    pad = -(8+n) % 16384
    if os.path.getsize(staged) != os.path.getsize(source)+pad:
        with open(staged+'.new', 'wb') as b:
            b.write((n+pad).to_bytes(8, 'little')+header+b' '*pad)
            shutil.copyfileobj(a, b, 1 << 24)
        os.replace(staged+'.new', staged)
with open(source, 'rb') as a, open(staged, 'rb') as b:
    x, y = weights(a), weights(b)
    assert (8+y[0]) % 16384 == 0 and y[1] == x[1]+b' '*(y[0]-x[0]) and rest(a) == rest(b), 'Staged weights differ'
PY
diff -qr -x model.safetensors ../Models/Qwen3.5-4B-MLX-4bit Release/Combo/TutorModel
diff -qr ../Models/Qwen3.5-4B-MTP-4bit Release/Combo/TutorHelper
for f in adapters.safetensors adapter_config.json; do cmp "$a/$f" "Release/Combo/TutorAdapter/$f"; done
