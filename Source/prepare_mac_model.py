"""Developer-only. Fetch (or with --verify, check) the larger Mac model and its speed helper. The app never runs this."""
import json, pathlib, sys
import prepare_model as m
models = pathlib.Path(__file__).resolve().parent.parent/'Models'
pinned = {'Qwen3.5-4B-MLX-4bit':'32f3e8ecf6', 'Qwen3.5-4B-MTP-4bit':'ab6f59bc66'}
for name, revision in pinned.items():
    m.root, m.repo = models/name, 'mlx-community/'+name
    if '--verify' not in sys.argv:
        m.root.mkdir(parents=True, exist_ok=True)
        m.prepare()
    manifest = json.loads((m.root/'manifest.json').read_text())
    if manifest['repo'] != m.repo or not manifest['revision'].startswith(revision) or 'model.safetensors' not in manifest['files']:
        raise SystemExit('Wrong or changed model: '+name)
    for file, sha in manifest['files'].items():
        if m.digest(m.root/file) != sha:
            raise SystemExit('Model file verification failed for '+file)
    print('Offline model verified', name, manifest['revision'])
