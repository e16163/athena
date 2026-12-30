#!/bin/bash
# Stage only the verified 4B model, helper, and R7 adapter for the iOS and Mac builds.
set -euo pipefail
cd "$(dirname "$0")"
python3 prepare_mac_model.py --verify
a=Adapters/r7control
echo "1ba2f559c5f877e48040f7bb29f596e6047b32f7e66deeeb9fc85e4c099c51ed  $a/adapters.safetensors" | shasum -a 256 -c -
# The photo part in 8 bits (Tests/ShrinkVision.swift). The text part is the verified model byte for byte.
m=../Models/Qwen3.5-4B-MLX-4bit-photo8
echo "81ed6ea1ae00fb66bba23bf4eeb731c1fa1942148cb6f581634932c5e2588be4  $m/model.safetensors" | shasum -a 256 -c -
echo "3bda758c8c556611a9910e1e9e3c3341df610db77efeb501b7fbf76711938ba1  $m/config.json" | shasum -a 256 -c -
mkdir -p Release
if [[ ! -d Release/Combo ]]; then
  stage=$(mktemp -d Release/staging.XXXXXX)
  cp -cR $m "$stage/TutorModel"
  cp -cR ../Models/Qwen3.5-4B-MTP-4bit "$stage/TutorHelper"
  mkdir "$stage/TutorAdapter"
  cp "$a"/{adapters.safetensors,adapter_config.json} "$stage/TutorAdapter/"
  mv "$stage" Release/Combo
fi
# The helper uses the model's own words, so its copy stays out of the app.
rm -f Release/Combo/TutorHelper/{tokenizer,vocab}.json
# The offline encyclopedia, made by build_enwiki.py and grow_enwiki.py.
cp -c ../Models/enwiki/wiki.sqlite Release/Combo/wiki.sqlite
# The two small models that find and rank its pages, in 8 bits.
rm -rf Release/Combo/Meaning Release/Combo/Rerank
cp -cR ../Models/search-60/Meaning ../Models/search-60/Rerank Release/Combo/
echo "bedf9363e2c0c6496d75d74602e14168f0c1529850ca31218199cef032687cb3  Release/Combo/Meaning/model.safetensors
800dfdc8f2a1981dba99ac2d95b4f770b4f9f8a811ec455079d184f6098c269c  Release/Combo/Meaning/pages.bin
597aff7873d81fc4c004c7401f62f391ef0878760660efb6a98766b75f08dda5  Release/Combo/Rerank/model.safetensors" | shasum -a 256 -c -
# The app reads weights in place, which needs aligned tensors. Pad the header with spaces; the weights do not change.
python3 - $m/model.safetensors Release/Combo/TutorModel/model.safetensors <<'PY'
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
diff -qr -x model.safetensors $m Release/Combo/TutorModel
diff -qr -x tokenizer.json -x vocab.json ../Models/Qwen3.5-4B-MTP-4bit Release/Combo/TutorHelper
for f in adapters.safetensors adapter_config.json; do cmp "$a/$f" "Release/Combo/TutorAdapter/$f"; done
