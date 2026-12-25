"""Score AppEval output. Prints totals by category and route; --misses lists failures."""
import json,re,sys,statistics as st,collections
def clean(s):
    s=re.sub(r'[*`$]','',s).replace('−','-').replace('’',"'")
    s=re.sub(r'\\[dt]?frac\{(\d+)\}\{(\d+)\}',r'\1/\2',s)
    return re.sub(r'(?<=\d),(?=\d{3}\b)','',s).strip()
# Second-guessing or running to the length limit fails even when the right answer appears somewhere.
DITHER=re.compile(r"\b(but wait|wait[,—– ]|let me (clarify|double-check|rephrase|correct|re-?check)|that's not (quite )?right)|\bStop\.$|</?think>",re.I)
def dithers(r):return bool(DITHER.search(clean(r['answer']))) or len(r['answer'])>2500
def hit(r):
    return not dithers(r) and bool(re.search(r['accept'],clean(r['answer']),0 if 'GOOD JOB' in r['accept'] else re.I))
if __name__=='__main__':
    for f in [a for a in sys.argv[1:] if not a.startswith('--')]:
        rows=json.load(open(f));ok=[hit(r) for r in rows]
        cats=collections.defaultdict(list)
        for r,o in zip(rows,ok):cats[r['cat']].append(o)
        model=[r for r in rows if r['label'].startswith('Qwen')]
        print(f"{f}: {sum(ok)}/{len(ok)} = {100*sum(ok)/len(ok):.1f}% | dithering {sum(map(dithers,rows))} | answered by model {len(model)}, tools {len(rows)-len(model)}")
        print('  ',{k:f'{sum(v)}/{len(v)}' for k,v in cats.items()})
        if model:print(f"   model median first text {st.median(r['firstMS'] for r in model):.0f} ms, complete {st.median(r['totalMS'] for r in model):.0f} ms, mean {st.mean(r['totalMS'] for r in model):.0f} ms")
        if '--misses' in sys.argv:
            for r,o in zip(rows,ok):
                if not o:print('  x',r['cat'],'|',' ~ '.join(r['turns']),'|',r['label'],'|',r['answer'][:260].replace('\n',' / '))
