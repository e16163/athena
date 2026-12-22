from pathlib import Path
import sys,json,subprocess
d=Path(sys.argv[1])
f=open('TutorModel/model.safetensors','rb')
header=json.loads(f.read(int.from_bytes(f.read(8),'little')))
offsets=''.join(f"{k} {f.tell()+header[k]['data_offsets'][0]}\n" for k in header if k.startswith('language_model.'))
subprocess.run([d/'fit',d/'features.bin',d],input=offsets+'END\n',text=True,check=True)
assert (d/'norm0.bin').read_bytes()==f.read(4096)
