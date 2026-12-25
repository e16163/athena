"""Procedural training only. Evaluation examples only supply exclusion keys."""
from pathlib import Path
import json,re,datetime,random,subprocess,sys,collections
root=Path(sys.argv[1]).resolve()
rng=random.Random(9031)
pick=rng.choice
num=rng.randint
def read(p):return json.loads(p.read_text())
def norm(s):return re.sub(r'[^a-z0-9]+','',s.lower())
def keys(row):
    for s in re.findall('<\\|im_start\\|>user\\n(.*?)<\\|im_end\\|>',row['prompt'],re.S):
        yield norm(s)
        yield norm(s.splitlines()[-1])
deny=set()
for name in 'dev sealed sealed2 sealed3 sealed4 sealed5 sealed6 sealed7 sealed8 skA skB reA hardA transfer general chat open'.split():
    for row in read(root/'inputs'/(name+'.json')):
        deny.update(norm(t) for t in row['turns'])
def keep(r):
    return r['answer'].strip() and len(r['prompt'])+len(r['answer'])<1450 and not any(k in deny or any(x in k for x in longkeys) for k in keys(r))
longkeys=[s for s in deny if len(s)>38]
names='Mika Otto Bea Idris Cora Zuri Erin Gio Raul Fay Theo Lila Jules Gus Sasha Dev Mira'.split()
from tasks import batches
def samples():yield from batches(rng)
def make(n):
    items={}
    for _ in range(n):
        for cat,q,a in samples():
            assert a
            items[q]=(cat,a)
    script='const plan=require("./Tutor.js");const rows=JSON.parse(require("fs").readFileSync(0));console.log(JSON.stringify(rows.map(q=>{let p=plan(q,[],true);return p.tool?null:[p.rules,p.current]})))'
    data=json.loads(subprocess.run(['node','-e',script],input=json.dumps(list(items)),text=True,capture_output=True,check=True).stdout)
    rows=[]
    for (cat,a),pair in zip(items.values(),data):
        if pair is None:continue
        rules,q=pair
        rows.append(dict(cat=cat,prompt=f'<|im_start|>system\n{rules}<|im_end|>\n<|im_start|>user\n{q}<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n',answer=a))
    return rows
used=set()
def clean(rows):
    out=[]
    for row in rows:
        k=norm(row['prompt'])
        if k in used or not keep(row):continue
        used.add(k);out.append(row)
    rng.shuffle(out)
    return out

if __name__=='__main__':
    prior=root.parent/'night7'
    replay=clean(read(prior/'round7.json'))
    fresh=clean(make(115))
    for name,rows in [('round7',fresh[:855]+replay[:535]),('practice',fresh[855:1155]),('check',fresh[1155:]+read(prior/'check.json')[:48])]:
        print(name,len(rows))
        (root/(name+'.json')).write_text(json.dumps(rows))
