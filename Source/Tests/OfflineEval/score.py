import json,sys,collections,os
from pathlib import Path
cases=[s.strip().split('|',2) for s in Path(__file__).with_name(sys.argv[1]+'.txt').read_text().splitlines()]
def norm(x):
 try:
  if x.startswith('{'):return json.loads(x)
 except ValueError:pass
 return x.strip().casefold().rstrip('.')
for name in sys.argv[2:]:
 runs=[json.loads(x) for x in (Path(os.getenv('EVAL_DIR', Path(__file__).with_name('results')))/(name+'.jsonl')).read_text().splitlines()]
 answers=sum([x['answers'] for x in runs],[])
 hits=collections.Counter()
 misses=[]
 for i,((category,expected,q),answer) in enumerate(zip(cases,answers,strict=True)):
  if norm(expected)==norm(answer):hits[category]+=1
  else:misses.append((i,expected,answer))
 print(name,sum(hits.values()),dict(hits),round(sum(x['total'] for x in runs),2),sum(sum(x['tokens']) for x in runs))
 print(misses)
