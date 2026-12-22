set -e
p=Tests/OfflineEval
d=$1
export EVAL_DIR=$d/round2 MIXED=1
for i in 3 4 5;do cp "$d/x$i.json" "$d/split$i.json" "$EVAL_DIR/";done
cp "$d"/{regression0,fresh0,valid0,chat0}.out "$EVAL_DIR/"
for step in 16 32 60 8;do
 export ATHENA_NORM="$EVAL_DIR/norm$step.bin"
 python3 $p/run.py "$EVAL_DIR/x1.json" 14 32 >"$EVAL_DIR/valid$step.out"
 python3 $p/run.py "$EVAL_DIR/x4.json" 16 32 >"$EVAL_DIR/regression$step.out"
done
