set -eu
export EVAL_DIR=$1 MIXED=1
p=Tests/OfflineEval
for step in 0 16;do
 ATHENA_NORM="$1/norm$step.bin" python3 $p/run.py "$1/x2.json" 16 32 > "$1/test$step.out"
done
export ATHENA_NORM="$1/norm16.bin"
python3 $p/run.py "$1/x3.json" 16 32 >"$1/fresh16.out"
python3 $p/run.py "$1/x5.json" 60 32 >"$1/chat16.out"
