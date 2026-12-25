"""Developer-only. Fetch (or with --verify, check) the larger Mac model and its speed helper. The app never runs this."""
import json, pathlib, sys
import prepare_model as m
models = pathlib.Path(__file__).resolve().parent.parent/'Models'
pinned = {'Qwen3.5-4B-MLX-4bit':'32f3e8ecf6', 'Qwen3.5-4B-MTP-4bit':'ab6f59bc66'}
# The stock template drops the empty thinking block from past replies, so each follow-up no longer
# matches the cached conversation and the engine rereads all of it. Keep the block instead.
def keep_cache(folder):
    file = folder/'chat_template.jinja'
    old = "{{- '<|im_start|>' + message.role + '\\n' + content }}"
    new = "{{- '<|im_start|>' + message.role + '\\n' + ('<think>\\n\\n</think>\\n\\n' if message.role == 'assistant' and enable_thinking is defined and enable_thinking is false else '') + content }}"
    text = file.read_text()
    if new in text:
        return
    if text.count(old) != 1:
        raise SystemExit('Chat template changed upstream')
    file.write_text(text.replace(old, new))
    manifest = json.loads((folder/'manifest.json').read_text())
    manifest['files'][file.name] = m.digest(file)
    (folder/'manifest.json').write_text(json.dumps(manifest, indent=2))
for name, revision in pinned.items():
    m.root, m.repo = models/name, 'mlx-community/'+name
    if '--verify' not in sys.argv:
        m.root.mkdir(parents=True, exist_ok=True)
        m.prepare()
        if 'MTP' not in name:
            keep_cache(m.root)
    manifest = json.loads((m.root/'manifest.json').read_text())
    if manifest['repo'] != m.repo or not manifest['revision'].startswith(revision) or 'model.safetensors' not in manifest['files']:
        raise SystemExit('Wrong or changed model: '+name)
    for file, sha in manifest['files'].items():
        if m.digest(m.root/file) != sha:
            raise SystemExit('Model file verification failed for '+file)
    print('Offline model verified', name, manifest['revision'])
