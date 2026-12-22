import json,subprocess,os
from pathlib import Path
import sys
d=Path(sys.argv[1])
for j,file in enumerate(['fit/fresh','blind','chat'],3):
 rows=[]
 for l in Path('Tests/OfflineEval/'+file+'.txt').read_text().splitlines():
  cat,a,q=l.split('|'); rows.append([cat,a,q.split('~')])
 (d/f'split{j}.json').write_text(json.dumps(rows))
 enc=json.loads(subprocess.check_output([d/'KythoriProbe.app/Contents/MacOS/KythoriProbe'],input=json.dumps([seq+[ans] for _,ans,seq in rows]).encode(),env=dict(os.environ,TARGETS='1')))
 (d/f'x{j}.json').write_text(json.dumps([[1 if short else 1.08]+toks[:n] for short,n,*toks in enc]))
