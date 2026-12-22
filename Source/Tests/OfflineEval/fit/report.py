import json,sys,statistics
from pathlib import Path
d=Path(sys.argv[1])
def norm(s):
 try:
  if s.strip().startswith('{'):return json.loads(s)
 except ValueError:pass
 return s.strip().casefold().rstrip('.')
for part,kind in [('1','valid'),('2','test'),('3','fresh'),('4','regression')]:
 if not (d/f'split{part}.json').exists():continue
 rows=json.loads((d/f'split{part}.json').read_text())
 for file in sorted(d.glob(kind+'*.out')):
  reports=[json.loads(s) for s in file.read_text().splitlines()]
  answers=sum([r['answers'] for r in reports],[])
  if len(answers)!=len(rows):continue
  errors=[i for i,(a,r) in enumerate(zip(answers,rows)) if norm(a)!=norm(r[1])]
  print(file.stem,len(rows)-len(errors),'/',len(rows),sum(sum(r['tokens']) for r in reports),round(sum(r['total'] for r in reports),2),errors)
