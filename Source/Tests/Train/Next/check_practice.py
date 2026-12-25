"""Practice whose answers a program can check. Run from Source.
make <seed> <rounds> <out.json>   new questions, never benchmark ones
mark <tries.json> <out.json>      pairs a right try with a wrong one"""
import json,re,sys,random
from fractions import Fraction
from pathlib import Path

def numbers(s):
    s=re.sub(r'(?<=\d),(?=\d{3})','',s.replace('−','-').replace('\\frac',''))
    s=re.sub(r'\{(\d+)\}\{(\d+)\}',r'\1/\2',s)
    out=[]
    for a,b in re.findall(r'(?<![\w.])-?(\d+(?:\.\d+)?)(?:\s*/\s*(\d+))?',s):
        if b and int(b):out.append(Fraction(a)/int(b))
        else:out.append(Fraction(a))
    return out
def final(s):
    bold=re.findall(r'\*\*(.+?)\*\*',s,re.S)
    return bold[-1] if bold else re.split(r'(?<=[.!?])\s+',s.strip())[-1]
def right(gold,reply):
    """True, False, or None when the reply is too unclear to mark."""
    end=final(reply)
    if gold in('Yes','No'):
        found=re.findall(r'\b(yes|no)\b',end.lower()) or re.findall(r'^\W*(yes|no)\b',reply.lower())
        return found[-1]==gold.lower() if found else None
    want,got=numbers(gold),numbers(end)
    if len(want)!=1 or not got:return None
    if want[0] in got:return True if len(got)==1 or got[-1]==want[0] else None
    # A rounded decimal of the right fraction is right too.
    return any(want[0].denominator>1 and g.denominator>1 and abs(g-want[0])<=abs(want[0])/200 for g in got)

if __name__=='__main__':
    for gold,reply,mark in [('5 hours','So **5 hours**.',True),('29/3 hours','It takes **9.67 hours**.',True),('29/3 hours','**9 hours**',False),('$1,250.00','The total is $1250.',True),
        ('Yes','The lamp is lit. **Yes**.',True),('No','**Yes**',False),('12','It could be many things.',None),('day 7','You arrive on **day 6**.',False),('5','**5 of 9**',None)]:
        assert right(gold,reply) is mark,(gold,reply,right(gold,reply))
    if sys.argv[1]=='make':
        seed,rounds,out=int(sys.argv[2]),int(sys.argv[3]),sys.argv[4]
        sys.argv=['x','../Models/night12']
        sys.path.insert(0,'Tests/Train/Next')
        import examples as e,curriculum
        old={e.norm(u) for n in('night7','night9','night11') for f in('round7','practice','check') if (p:=e.root.parent/n/(f+'.json')).exists() for x in e.read(p) for u in e.keys(x)}
        e.rng.seed(seed);rows=[]
        for source in(curriculum.problems,lambda:e.batches(e.rng)):
            e.samples=source;rows+=e.clean(e.make(rounds))
        done=[]
        for x in rows:
            gold=re.findall(r'\*\*(.+?)\*\*',x['answer'])
            if not gold or right(gold[-1],x['answer']) is not True or any(k in old for k in e.keys(x)):continue
            done.append(dict(prompt=x['prompt'],gold=gold[-1],worked=x['answer'],cat=x['cat']))
        e.rng.shuffle(done);Path(out).write_text(json.dumps(done))
        import collections;print(len(done),dict(collections.Counter(x['cat'] for x in done)))
    else:
        rng=random.Random(5);pairs=[];first=[];unclear=0
        for x in json.load(open(sys.argv[2])):
            marks=[(right(x['gold'],t),t.strip()) for t in x.get('tries') or []]
            if not marks:continue
            first.append(marks[0][0] is True);unclear+=sum(m is None for m,_ in marks)
            good=sorted({t for m,t in marks if m},key=len);bad=sorted({t for m,t in marks if m is False})
            if bad:pairs.append(dict(prompt=x['prompt'],answer=good[0] if good else x['worked'],rejected=rng.choice(bad)))
        Path(sys.argv[3]).write_text(json.dumps(pairs))
        print('first try right',sum(first),'of',len(first),'pairs',len(pairs),'unclear tries',unclear)
