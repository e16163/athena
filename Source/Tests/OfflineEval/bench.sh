set -eu
d="${EVAL_DIR:?Run evaluate.sh first}"
p=Tests/OfflineEval
app="$d/KythoriProbe.app/Contents"
cp "$1" "$app/Resources/Tutor.js"
python3 -c 'import json,sys;print(json.dumps([s.strip().split("|",2)[2].split("~") for s in open(sys.argv[1])]))' "$p/$2.txt" | "$app/MacOS/KythoriProbe" >"$d/$3.ids"
if [ "$4" = auto ]; then
 node - "$p/$2.txt" "$1" "$d/$3.ids" <<'JS'
const fs=require('fs'),plan=require(require('path').resolve(process.argv[3]))
const inputs=fs.readFileSync(process.argv[2],'utf8').trim().split('\n')
const ids=JSON.parse(fs.readFileSync(process.argv[4]))
inputs.forEach((l,i)=>{let seq=l.split('|').slice(2).join('|').split('~');let q=seq.pop();ids[i].unshift(plan(q,seq).compact?1:1.08)})
fs.writeFileSync(process.argv[4],JSON.stringify(ids))
JS
 export MIXED=1
 set -- "$1" "$2" "$3" 1.08 "${5:-12}"
fi
PENALTY="$4" python3 "$p/run.py" "$d/$3.ids" "${5:-12}" 32 >"$d/$3.jsonl"
