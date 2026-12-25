"""Everyday questions for the teacher to answer: facts, explaining, writing, reading. Benchmark questions are excluded.
Run from Source: python3 Tests/Train/Next/broad.py <seed> <count> <worked rows.json> <worked count> <out.json>"""
import json,random,re,sqlite3,subprocess,sys
seed,count,worked,extra,out=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3],int(sys.argv[4]),sys.argv[5]
sys.argv=['x','../Models/night12'];sys.path.insert(0,'Tests/Train/Next')
import examples as e
r=random.Random(seed)
db=sqlite3.connect('file:../Models/simplewiki/wiki.sqlite?mode=ro',uri=True)
pages=[t for t,_ in db.execute('select title,links from page order by links desc limit 3000') if not re.search(r'\d|:|List|\(|disambig|Category',t) and len(t)<40]
def passage(t):
    row=db.execute('select body from part where title=? and lead=1 limit 1',(t,)).fetchone()
    return re.sub(r'\s+',' ',row[0])[:480].rsplit('.',1)[0]+'.' if row and len(row[0])>200 else None
ask=['What is {t}?','Tell me about {t}.','Explain {t} to a beginner.','Give me three facts about {t}.','Why is {t} important?','hey whats {t}','Explain {t} like I am ten.','In one sentence, what is {t}?','What should I know about {t} for a school quiz?','Is there anything surprising about {t}?','Write a short paragraph about {t}.','How would you describe {t} to a friend?','Write one quiz question about {t} and give the answer.','What do {t} and {u} have in common?','Compare {t} and {u}.','Write a two line poem about {t}.','give me a quick summary of {t} pls']
read=['Summarize this in one sentence: {p}','What is the main point of this text? {p}','Rewrite this in simpler words: {p}','List the key facts in this text: {p}','Give this text a short title: {p}','Turn this into bullet points: {p}']
life=['Write a polite email asking {n} to move our meeting to {d}.','How do I tell {n} that I cannot come on {d}?','{n} is nervous about a test on {d}. What should I say?','Plan a simple study schedule that ends on {d}.','Write a short thank you note to {n}.','I keep putting off my homework until {d}. Any advice?','Write a friendly reminder that rent is due {d}.','Make this more formal: hey {n}, cant do {d}, soz','Fix the grammar: me and {n} was going to the shop on {d}','Suggest three cheap dinner ideas for {d}.','Write a python function that returns the largest number in a list. Name it best_{x}.','What does this python code print? print([{x}*i for i in range({y})])','What is wrong with this python code? for i in range({x}) print(i)','Translate to Spanish: I will see {n} on {d}.','Translate to French: {n} has {x} cats.','How many days are there until my birthday?','What did {n} say to me yesterday?','What will the weather be like on {d}?']
days='Monday Tuesday Wednesday Thursday Friday Saturday Sunday'.split()
def one():
    k=r.random()
    if k<.5:return r.choice(ask).format(t=r.choice(pages),u=r.choice(pages))
    if k<.72:
        p=passage(r.choice(pages))
        return r.choice(read).format(p=p) if p else one()
    return r.choice(life).format(n=r.choice(e.names),d=r.choice(days),x=r.randint(2,9),y=r.randint(3,6))
qs=list(dict.fromkeys(one() for _ in range(count*3)))
qs=[q for q in qs if e.keep(dict(prompt=f'<|im_start|>user\n{q}<|im_end|>',answer='x'))][:int(count*1.3)]
script='const plan=require("./Tutor.js");const q=JSON.parse(require("fs").readFileSync(0));console.log(JSON.stringify(q.map(x=>{const p=plan(x,[],true);return p.tool?null:[p.rules,p.current]})))'
plans=json.loads(subprocess.run(['node','-e',script],input=json.dumps(qs),text=True,capture_output=True,check=True).stdout)
rows=[dict(prompt=f'<|im_start|>system\n{p[0]}<|im_end|>\n<|im_start|>user\n{p[1]}<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n',answer='') for p in plans if p][:count]
# Known questions with checked answers keep the math in place.
rows+=[dict(prompt=x['prompt'],answer=x['answer']) for x in r.sample(json.load(open(worked)),extra)]
r.shuffle(rows)
json.dump(rows,open(out,'w'))
print(len(rows),'rows',sum(not x['answer'] for x in rows),'for the teacher to answer')
