"""Summarize saved answers with frozen prompts and keys. Missing results stay blank."""
import sys,json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent.parent))
from Night import report as g

def summarize(path):
    results={}
    for s in g.sets:
        try: result=g.stats(path,s)
        except AssertionError:
            print(f'Incompatible inputs: {path.name}/{s}',file=sys.stderr)
            continue
        if result: results[s]=result
    return results

def main():
    history=Path(sys.argv[1]) if len(sys.argv)>1 else g.work/'history'
    runs={'original':summarize(history/'base'),'b16':summarize(g.home/'b16')}
    for i in range(1,7):runs['r'+str(i)]=summarize(history/f'c{i}')
    for i in range(7,12):
        name=f'r{i}'
        path=g.home/name if i<=8 else g.work.parent/('night11' if i==11 else 'night9')/name
        runs[name]=summarize(path)
    print('set count',*runs)
    for s in g.sets:
        print(s,runs['b16'][s]['count'],*(r.get(s,{}).get('correct','–') for r in runs.values()))
    for name,r in runs.items():
        if len(r)==len(g.sets):
            print(name,*(sum(row[k] for row in r.values()) for k in ('correct','count','model_correct','model','unavailable')))
if __name__=='__main__':main()
