"""Report all sets using the previous scorers. Incomplete and unavailable runs cannot pass."""
from pathlib import Path
import json,statistics,sys,shutil
here=Path(__file__).resolve().parent
sys.path.insert(0,str(here.parent))
from Night import report as grading
work=grading.work.parent/'night9'
home=Path.home()/'Library/Containers/local.bd.AthenaNight9/Data/Library/Application Support/Night9'
grading.work=work
def collect():
    summary={}
    for name,d in [('b16',grading.home/'b16'),('r7',grading.home/'r7'),('r9',home/'r9'),('r10',home/'r10')]:
        sets={}
        if name in ('r9','r10') and (d/'adapter_config.json').exists():
            (work/name).mkdir(exist_ok=True)
            for key in ['adapter_config.json','adapters.safetensors']:
                if not (work/name/key).exists():shutil.copy2(d/key,work/name/key)
        for s in grading.sets:
            rec=grading.stats(d,s)
            if rec:
                sets[s]=rec
                if name in ('r9','r10'):shutil.copy2(d/(s+'.json'),work/name/(s+'.json'))
        v=summary[name]=dict(sets=sets)
        if len(sets)==len(grading.sets):
            base=summary['b16']['sets']
            rows=[row for s in sets for row in json.loads((d/(s+'.json')).read_text())]
            v.update(count=len(rows),correct=sum(r['correct'] for r in sets.values()),below_target=[s for s,r in sets.items() if r['correct']*100 < (80 if s=='hardA' else 99)*r['count']],regressions=[s for s,r in sets.items() if r['correct']<base[s]['correct']],slower=[s for s,r in sets.items() if r['median_ms']>base[s]['median_ms']],median_ms=statistics.median(r['totalMS'] for r in rows),mean_ms=statistics.mean(r['totalMS'] for r in rows),unavailable=sum(r['unavailable'] for r in sets.values()))
        print(name, ' '.join(f"{s}={r['correct']}/{r['count']}" for s,r in sets.items()))
        if 'correct' in v:print({k:n for k,n in v.items() if k!='sets'})
    (work/'report.json').write_text(json.dumps(summary,indent=2))
    shutil.copy2(home/'run.log',work/'run.log')
if __name__=='__main__':collect()
