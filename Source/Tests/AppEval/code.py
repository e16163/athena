"""Run the Python that Athena wrote. usage: code.py cases.json | code.py cases.json out.json
With one file, prints AppEval input. With two, executes each answer with no network and no file writes."""
import json, re, subprocess, sys
cases = json.load(open(sys.argv[1]))
if len(sys.argv) == 2:
    print(json.dumps([dict(cat='code', accept='def ', turns=[c['q']]) for c in cases])); sys.exit()
good = 0
for c, r in zip(cases, json.load(open(sys.argv[2])), strict=True):
    blocks = re.findall(r'```(?:python|py)?\n(.*?)```', r['answer'], re.S)
    code = '\n'.join(b for b in blocks if 'def ' in b) or r['answer']
    try:
        p = subprocess.run(['sandbox-exec', '-p', '(version 1)(allow default)(deny network*)(deny file-write*)', sys.executable, '-I', '-c', code+'\n'+c['t']], capture_output=True, text=True, timeout=10)
        ok, why = p.returncode == 0, p.stderr.strip().split('\n')[-1]
    except subprocess.TimeoutExpired:
        ok, why = False, 'timeout'
    good += ok
    if not ok: print('  x', c['fn'], '|', why[:150])
print(f'code that ran correctly: {good}/{len(cases)}')
