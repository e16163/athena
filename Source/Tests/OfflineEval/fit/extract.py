import os,json,subprocess,sys
from pathlib import Path
d=Path(sys.argv[1])
for part in range(3):
 rows=json.loads((d/f'split{part}.json').read_text())
 enc=json.loads(subprocess.check_output([d/'KythoriProbe.app/Contents/MacOS/KythoriProbe'],input=json.dumps([seq+[ans] for _,ans,seq in rows]).encode(),env=dict(os.environ,TARGETS='1')))
 (d/f'x{part}.json').write_text(json.dumps([[1 if short else 1.08]+toks[:n] for short,n,*toks in enc]))
 (d/f'y{part}.json').write_text(json.dumps(enc))
 if part:continue
 with (d/'features.bin').open('wb') as output:
  proc=subprocess.Popen([d/'extract'],stdin=subprocess.PIPE,stdout=output,text=True,env=dict(os.environ,VECLIB_MAXIMUM_THREADS='2'))
  f=open('TutorModel/model.safetensors','rb')
  header=json.loads(f.read(int.from_bytes(f.read(8),'little')))
  for k in header:
   if k.startswith('language_model.'):print(k,f.tell()+header[k]['data_offsets'][0],file=proc.stdin)
  print('END',file=proc.stdin)
  for i in range(0,len(enc),25):
   group=enc[i:i+25]
   print(len(group),file=proc.stdin)
   for short,n,*tokens in group:print(n,len(tokens),*tokens,file=proc.stdin)
  proc.stdin.close()
  assert proc.wait()==0
