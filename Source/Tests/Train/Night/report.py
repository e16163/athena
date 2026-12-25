"""Frozen graders; only count complete runs with the identical prompts and keys."""
from pathlib import Path
import sys,json,statistics,os
here=Path(__file__).resolve().parent
sys.path[:0]=[str(here.parent),str(here.parents[1]/'AppEval')]
import skills,hard,score
work=here.parents[3]/'Models/night7'
home=Path.home()/'Library/Containers/local.bd.AthenaNight7/Data/Library/Application Support/Night7'
sets='chat general open transfer reA hardA skA skB dev sealed sealed2 sealed3 sealed4 sealed5 sealed6 sealed7 sealed8'.split()
def stats(dir,name):
    p=dir/(name+'.json')
    if not p.exists():return None
    ref=json.loads((work/'inputs'/p.name).read_text())
    rows=json.loads(p.read_text())
    if len(rows)!=len(ref):return None
    for a,b in zip(ref,rows):
        assert all(a[k]==b[k] for k in ('accept','turns','cat')),p
    def hit(r):
        if name in ('skA','skB','transfer','reA'):return skills.right(r['accept'],r['answer'])
        if name=='hardA':return hard.right(r['accept'],r['answer'])
        return score.hit(r)
    model=[r for r in rows if r['label'].startswith('Qwen')]
    return dict(correct=sum(bool(hit(r)) for r in rows),count=len(rows),model=len(model),model_correct=sum(bool(hit(r)) for r in model),median_ms=statistics.median(r['totalMS'] for r in rows),mean_ms=statistics.mean(r['totalMS'] for r in rows),first_ms=statistics.median([r['firstMS'] for r in model] or [0]),unavailable=sum('unavailable' in r['label'].lower() for r in rows))
def report():
    summary={}
    for version,path in [('r6',work/'history/c6'),('b16',home/'b16'),('r7',home/'r7'),('r8',home/'r8')]:
        summary[version]={}
        for s in sets:
            try:v=stats(path,s)
            except (AssertionError,json.JSONDecodeError):v=None
            if v:summary[version][s]=v
    for k in ('r7','r8'):
        base=summary['b16'];v=summary[k]
        if len(base)==len(v)==len(sets):
            summary[k+'_comparison']={'lower':[s for s in sets if v[s]['correct']<base[s]['correct']],'slower_median':[s for s in sets if v[s]['median_ms']>base[s]['median_ms']],'below99':[s for s in sets if v[s]['correct']*100<99*v[s]['count']]}
    tmp=work/'report.tmp'
    tmp.write_text(json.dumps(summary,indent=2))
    os.replace(tmp,work/'report.json')
    return summary
if __name__=='__main__':
    for k,v in report().items():print(k,' '.join(f"{s} {a['correct']}/{a['count']}" for s,a in v.items()) if 'comparison' not in k else v)
