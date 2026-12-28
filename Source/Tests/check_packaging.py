import json, hashlib, io, pathlib, sys, tempfile, re
from unittest.mock import patch
sys.path.insert(0,'.')
import prepare_model as m
from pathlib import Path
data={'config.json':b'{"model_type":"qwen3_vl"}','model.safetensors':b'fixture','tokenizer.json':b'{}','tokenizer_config.json':b'{}','preprocessor_config.json':b'{}'}
def fixture(url,timeout):
    if '/api/models/' in url:
        return io.BytesIO(json.dumps({'sha':'fixture','siblings':[{'rfilename':k,'size':len(v),'lfs':{'sha256':hashlib.sha256(v).hexdigest()}} for k,v in data.items()]}).encode())
    return io.BytesIO(data[url.split('/')[-1]])
with tempfile.TemporaryDirectory() as directory, patch.object(m.urllib.request,'urlopen',fixture):
    m.root=Path(directory)
    m.prepare()
    m.verify()
    (m.root/'model.safetensors').write_bytes(b'truncated')
    try: m.verify()
    except ValueError: pass
    else: raise AssertionError('Bad weights passed verification')
    m.prepare()
    m.verify()
proj=Path('Kythori.xcodeproj/project.pbxproj').read_text()
defs=set(re.findall(r'^\s*([A-F0-9]{24}) (?:/\*.*?\*/ )?= \{',proj,re.M))
assert set(re.findall('[A-F0-9]{24}',proj))==defs
for file in [*Path('Shared').glob('*.swift'),*Path('Phone').glob('*.swift'),Path('Tutor.js')]:
    assert ('path = '+file.name+';') in proj,file
for folder in ['TutorModel','TutorHelper','TutorAdapter','Meaning','Rerank']:
    assert f'path = Release/Combo/{folder};' in proj and f'{folder} in Resources' in proj
print('Model staging fixture, corruption recovery and project references passed')
