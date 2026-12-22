import time, subprocess,os,json,sys
from pathlib import Path
os.environ['VECLIB_MAXIMUM_THREADS']='2'
path=Path('TutorModel')
f=(path/'model.safetensors').open('rb')
d=json.loads(f.read(int.from_bytes(f.read(8),'little')))
vocab=json.loads((path/'tokenizer.json').read_text())['model']['vocab']
rev={i:k for k,i in vocab.items()}
visible=list(range(33,127))+list(range(161,173))+list(range(174,256))
mapping={chr(k):k for k in visible}
mapping.update({chr(i+256):k for i,k in enumerate(j for j in range(256) if j not in visible)})
def decode(seq):
 return bytes(mapping[c] for t in seq for c in rev.get(t,'?')).decode('utf8','replace')
p=subprocess.Popen([str(Path(os.environ['EVAL_DIR'])/'batch')],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
for k in d:
 if k.startswith('language_model.'):print(k,f.tell()+d[k]['data_offsets'][0],file=p.stdin)
print('END',file=p.stdin)
def batch(rows,limit):
 start=time.monotonic()
 print(len(rows),limit,file=p.stdin)
 for ids in rows:
  if os.getenv('MIXED'):
   print(ids[0],file=p.stdin)
   ids=ids[1:]
  print(len(ids),*ids,file=p.stdin)
 p.stdin.flush()
 out=[[] for r in rows];first=None
 for line in p.stdout:
  if line.strip()=='END':break
  if first is None:first=time.monotonic()-start
  for seq,t in zip(out,map(int,line.split()),strict=True):
   if t not in [-1,151643,151645]:seq.append(t)
 else:raise RuntimeError(p.wait())
 return dict(first=first,total=time.monotonic()-start,answers=list(map(decode,out)),tokens=list(map(len,out)))
if __name__=='__main__':
 rows=json.load(open(sys.argv[1]))
 for i in range(0,len(rows),int(sys.argv[3])):
  print(json.dumps(batch(rows[i:i+int(sys.argv[3])],int(sys.argv[2])),ensure_ascii=False),flush=True)
 p.stdin.close()
