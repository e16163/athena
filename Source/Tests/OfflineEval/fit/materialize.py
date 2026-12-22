"""Apply an experimental final-layer checkpoint to a staged copy, preserving the original."""
from pathlib import Path
import json,sys,math,struct,hashlib
root=Path(sys.argv[1]).resolve()
def sha(path):
 with path.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
if root==Path('TutorModel').resolve():raise ValueError('Stage a separate copy first')
model=root/'model.safetensors'
manifest=root/'manifest.json'
info=json.loads(manifest.read_text())
base='4750d95a2162829e127a94e83ac350d498d02070aab216c4687da48804a06ffb'
if model.is_symlink() or model.stat().st_nlink!=1 or sha(model)!=base:raise ValueError('Expected an independent copy of the verified base')
checkpoint=Path(sys.argv[2]).read_bytes()
def unpack(b):return [struct.unpack('<f',b'\0\0'+b[i:i+2])[0] for i in range(0,len(b),2)]
with model.open('r+b') as f:
 header=json.loads(f.read(int.from_bytes(f.read(8),'little')))
 entry=header['language_model.model.norm.weight']
 if entry!={'shape':[2048],'dtype':'BF16','data_offsets':[0,4096]} or len(checkpoint)!=4096:raise ValueError('Wrong geometry')
 pos=f.tell()
 v=unpack(f.read(4096));w=unpack(checkpoint)
 if not all(math.isfinite(b) and abs(b-a)<=.31*abs(a) for a,b in zip(v,w)):raise ValueError('Unexpected scale')
 f.seek(pos);f.write(checkpoint);f.flush()
 f.seek(pos)
 if f.read(4096)!=checkpoint:raise ValueError('Readback failed')
info['base_revision']=info['revision']
info['revision']='athena-rms-'+hashlib.sha256(checkpoint).hexdigest()[:16]
info['files'][model.name]=sha(model)
info['base_sha256']=base
manifest.write_text(json.dumps(info,indent=2))
print(info['revision'],sum(a!=b for a,b in zip(v,w)),'changed weights')
