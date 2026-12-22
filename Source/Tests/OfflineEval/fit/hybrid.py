from pathlib import Path
import json,subprocess,sys,os
d=Path(sys.argv[1])
def evaluate(name,rows):
 tools=d/(name+'.tools.json')
 env=dict(os.environ,TARGETS='1',CHECK_TOOLS=str(tools),ATHENA_NORM=str(d/'round2/norm16.bin'),MIXED='1',EVAL_DIR=str(d))
 if os.getenv("BASELINE"):env.pop("ATHENA_NORM")
 ids=json.loads(subprocess.check_output([d/'KythoriProbe.app/Contents/MacOS/KythoriProbe'],input=json.dumps([seq+[ans] for _,ans,seq in rows]).encode(),env=env))
 calc=json.loads(tools.read_text())
 path=d/(name+'.tokens')
 path.write_text(json.dumps([[1 if short else 1.08]+toks[:n] for i,(short,n,*toks) in enumerate(ids) if str(i) not in calc]))
 data=subprocess.check_output([sys.executable,'Tests/OfflineEval/run.py',str(path),'24','32'],env=env,text=True)
 (d/(name+".timing.jsonl")).write_text(data)
 responses=iter(sum([json.loads(line)['answers'] for line in data.splitlines()],[]))
 results=[]
 for i,(cat,g,q) in enumerate(rows):
  tool=str(i) in calc
  a=calc[str(i)] if tool else next(responses)
  hit=a.casefold().strip().rstrip('.')==g.casefold()
  results.append(dict(category=cat,question=q,expected=g,answer=a,correct=hit,via='tool' if tool else 'model'))
  if not hit:print(i,q,g,a)
 print(name,sum(r['correct'] for r in results),'/',len(rows),'tools',len(calc),flush=True)
 (d/(name+'.results.json')).write_text(json.dumps(results,indent=2,ensure_ascii=False))
for file in sys.argv[2:]:
 evaluate(Path(file).stem,json.loads(Path(file).read_text()))
