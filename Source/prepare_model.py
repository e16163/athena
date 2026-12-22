"""Developer-only staging. The app never runs this file."""
import hashlib, json, pathlib, shutil, urllib.request, sys
root = pathlib.Path(__file__).resolve().parent / 'TutorModel'
repo = 'mlx-community/Qwen3-VL-2B-Instruct-4bit'
def digest(file):
    sha = hashlib.sha256()
    with file.open('rb') as f:
        for chunk in iter(lambda:f.read(1024*1024), b''):
            sha.update(chunk)
    return sha.hexdigest()
def verify():
    manifest = json.loads((root/'manifest.json').read_text())
    if manifest['repo'] != repo or not {'model.safetensors','tokenizer.json','config.json','preprocessor_config.json','tokenizer_config.json'} <= set(manifest['files']):
        raise ValueError('Wrong or incomplete model')
    for name, sha in manifest['files'].items():
        if pathlib.Path(name).name != name or digest(root/name) != sha:
            raise ValueError('Model file verification failed for '+name)
    if json.loads((root/'config.json').read_text())['model_type'] != 'qwen3_vl':
        raise ValueError('Expected Qwen3 VL')
    print('Offline model verified', manifest['revision'])
def prepare():
    with urllib.request.urlopen('https://huggingface.co/api/models/'+repo+'?blobs=true',timeout=60) as r:
        metadata=json.load(r)
    revision=metadata['sha']
    manifest={'revision':revision,'repo':repo,'files':{}}
    for entry in metadata['siblings']:
        name=entry['rfilename']
        if pathlib.Path(name).name!=name or not name.endswith(('.json','.safetensors','.txt','.jinja')):
            continue
        target=root/name
        remote=(entry.get('lfs') or {}).get('sha256')
        if name.endswith('.safetensors') and not remote:
            raise ValueError('Missing weight hash')
        if not(remote and target.exists() and digest(target)==remote):
            print('Staging',name,flush=True)
            part=target.with_suffix(target.suffix+'.part')
            with urllib.request.urlopen(f'https://huggingface.co/{repo}/resolve/{revision}/{name}',timeout=180) as r, part.open('wb') as out:
                shutil.copyfileobj(r,out,1024*1024)
            if part.stat().st_size!=entry['size'] or (remote and digest(part)!=remote):
                raise ValueError('Download verification failed for '+name)
            part.replace(target)
        manifest['files'][name]=digest(target)
    (root/'manifest.json').write_text(json.dumps(manifest,indent=2))
if __name__=='__main__':
    if '--release' in sys.argv:
        root=root.parent/'Release'/'TutorModel'
        if json.loads((root/'manifest.json').read_text())['revision']!='athena-rms-276c1fc1c0d7f6e1':
            raise ValueError('Wrong offline release checkpoint')
    elif '--verify' not in sys.argv:
        prepare()
    verify()
