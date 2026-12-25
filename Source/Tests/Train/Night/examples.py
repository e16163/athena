"""Procedural training only. Evaluation examples only supply exclusion keys."""
from pathlib import Path
import json,re,datetime,random,subprocess,sys,collections
root=Path(sys.argv[1]).resolve()
rng=random.Random(83127)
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
def samples():
    a,b,c,d=rng.sample(names,4)
    x,y=num(2,9),num(2,8)
    price,fee=num(6,24),num(2,19)
    total=x*price+y*fee
    cash=pick([400,450,600,700,800,900])
    yield 'cost',pick([f'At the supply depot I paid with ${cash} for {x} rolls (${price} each) and {y} brushes (${fee} each). What should the clerk return?',f'{a} has ${cash}. After buying {y} entries for ${fee} per person and {x} meal vouchers at ${price} each, how much money is left?',f'Subtract the cost of {x} units at ${price} per unit plus {y} at ${fee} per unit from ${cash}.']),f'The two charges are {x} × {price} = ${x*price} and {y} × {fee} = ${y*fee}. That makes ${total}, leaving {cash} − {total} = ${cash-total}.'
    birth=num(1970,2001);gap=num(2,14);age=gap+num(2,19)
    event=pick([f'{a} is {age} today. They started piano on birthday number {gap}. How many years have they played?',f'A tree was planted when I turned {gap}. On my birthday today I am {age}. How old is the tree?',f'It is {birth+age}. A workshop opened in {birth+gap}. How many anniversaries have passed including this year’s? Assume the date has passed.'])
    base=birth if 'workshop' in event else 0
    yield 'elapsed',event,f'{base+age} − {base+gap} = {age-gap} years.'
    seq=[a,b,c,d]
    facts=[f'{b} placed directly after {a}',f'{c} finished behind {b}',pick([f'{d} lost to everyone',f'no runner took longer than {d}',f'{d} was beaten by the other three'])]
    rng.shuffle(facts);k=num(0,3)
    yield 'rank','In a four-person sprint, '+', and '.join(facts)+'. Who placed '+['first','second','third','last'][k]+'?',f'{d} was last. {a} finished before {b}, who beat {c}. Order: {a}, {b}, {c}, {d}. So the answer is {seq[k]}.'
    date=datetime.date(num(2017,2031),num(1,12),num(1,28)); days=pick([-1,1])*num(3,49)
    end=date+datetime.timedelta(days=days)
    yield 'calendar',f'On {date:%d %B %Y} a deadline shifts {abs(days)} days {"earlier" if days<0 else "later"}. Give the new date.',f'{"Subtract" if days<0 else "Add"} {abs(days)} days {"from" if days<0 else "to"} {date:%Y-%m-%d}. The new date is {end:%B %d, %Y}.'
    h=num(1,12); n=num(1,6); delta=pick([1,-1]);t=h%12+12;result=(t+delta*n)%24
    yield 'time',f'The {h} pm class was {pick(["delayed by","postponed by","pushed back"]) if delta>0 else "moved earlier by"} {n} hours. When does it start now?',f'Move {"forward" if delta>0 else "back"} {n} hours from {h} pm. It starts at {result%12 or 12} {"pm" if result>=12 else "am"}.'
    m=num(2,6);step=num(1,4);start=num(0,7)
    terms=list(range(start,start+m*step,step))
    yield 'trace',f'What does this Python loop print?\ns = {x}\nfor j in range({start}, {start+m*step}, {step}):\n    s += j\nprint(s)',f'j takes the values {", ".join(map(str,terms))}. Starting at {x}, add {sum(terms)}. It prints {x+sum(terms)}.'
    yield 'nested',f'Count the output lines here (one line per print):\nfor i in range({m}):\n    for j in range(i + {y}):\n        print({x}, i,j)',f'The inner counts are {" + ".join(str(y+i) for i in range(m))}. That gives {sum(range(y,y+m))} lines.'
    yield 'recursion',f'What value is returned by fn({m})?\ndef fn(k):\n    if k == 0: return {x}\n    return fn(k-1) + {y}',f'Start at {x} and add {y} on each of {m} returns: {x} + {m} × {y} = {x+m*y}.'
    p,q=rng.sample([10,20,30,40,50,60,70,80,90],2)
    yield 'blend',f'A juice blend uses {x} L at {p}% fruit and {x} L at {q}% fruit. What percentage is fruit?',f'The volumes are equal, so take the average: ({p} + {q}) / 2 = {(p+q)//2}%.'
    leak=num(1,6);rate=num(2,12);minutes=num(4,28)
    yield 'flow',f'A pool already contains {x} L. A pump adds {rate+leak} L/min while {leak} L/min drains away. When will it reach {x+rate*minutes} L?',f'The net gain is {rate+leak} − {leak} = {rate} L/min. It needs {rate*minutes} L more, so it takes {rate*minutes} / {rate} = {minutes} minutes.'
    yield 'edit',f'Fix the grammar only: their bringing there {pick(["notes","lunches","bags","coats"])} too {a}’s house.',None
def make(n):
    items={}
    for _ in range(n):
        for cat,q,a in samples():
            if not a:a=q.split(': ')[1].replace('their bringing there','They’re bringing their').replace(' too ',' to ')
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
fresh=clean(make(235))
practice=fresh[:620]; valid=fresh[620:690]
replay=clean(read(root/'train.json'))
training=replay+fresh[690:]
rng.shuffle(training)
valid+=clean(read(root/'valid.json'))
for name,rows in [('practice',practice),('check',valid),('round7',training)]:
    print(name,len(rows),collections.Counter(r.get('cat','prior') for r in rows))
    (root/(name+'.json')).write_text(json.dumps(rows,ensure_ascii=False))
