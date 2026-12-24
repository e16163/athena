"""Report all sets using the previous scorers. Incomplete and unavailable runs cannot pass."""
from pathlib import Path
import json,statistics,sys,shutil
here=Path(__file__).resolve().parent
sys.path.insert(0,str(here.parent))
from Night import report as grading
round11='--r11' in sys.argv
night='Night12' if '--r12' in sys.argv else 'Night11' if round11 else 'Night9'
work=grading.work.parent/night.lower()
home=Path.home()/f'Library/Containers/local.bd.Athena{night}/Data/Library/Application Support/{night}'
grading.work=work
def collect():
    summary={}
    rounds=['r11'] if round11 else ['r9','r10']
    if night=='Night12':
        rounds=sorted(d.name for d in home.glob("r[0-9]*") if d.is_dir())
    for name,d in [('b16',grading.home/'b16'),('r7',grading.home/'r7')]+[(n,home/n) for n in rounds]:
        sets={}
        if name in rounds and (d/'adapter_config.json').exists():
            (work/name).mkdir(exist_ok=True)
            for key in ['adapter_config.json','adapters.safetensors']:
                if not (work/name/key).exists():shutil.copy2(d/key,work/name/key)
        for s in grading.sets:
            rec=grading.stats(d,s)
            if rec:
                sets[s]=rec
                if name in rounds:shutil.copy2(d/(s+'.json'),work/name/(s+'.json'))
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
