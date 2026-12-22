set -eu
export EVAL_DIR=$1 MIXED=1
candidate=$2
for spec in '2 test 14' '3 fresh 16' '4 regression 16' '5 chat 60'; do
 read -r index split limit <<< "$spec"
 for step in 0 "$candidate"; do
   ATHENA_NORM="$EVAL_DIR/norm$step.bin" python3 Tests/OfflineEval/run.py "$EVAL_DIR/x$index.json" "$limit" 32 > "$EVAL_DIR/$split$step.out"
 done
done
