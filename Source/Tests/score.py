import json, re, unicodedata, statistics
from pathlib import Path
def load(name):
    return json.loads((Path(__file__).parent/name).read_text())
def norm(text):
    return ''.join(c for c in unicodedata.normalize('NFKD',text.lower()) if c.isalnum())
base=load("baseline.json")
for cat in ['symbol','number','capital']:
    cases=[r for r in base if r[0]==cat]
    print(cat,len(cases),sum(norm(a)==norm(b) for _,_,a,b,_ in cases))
print('baseline median ms',statistics.median(int(t) for *_,t in base))
rows={}
for i,mode,expected,reply,ms,refs in load('science-results.json')+load('selected-results.json'):
    ok=bool(re.match('^'+expected+r'(?:$|\. )',reply.strip('* .'))) and '\n' not in reply.strip()
    record=rows.setdefault(i,{})
    record[mode]=record['base'] if reply=='BASE' else (ok,int(ms),int(i in refs.split(',')))
print(len(rows))
for mode in ['base','library','select']:
    print(mode, sum(v[mode][0] for v in rows.values()),sum(v[mode][1] for v in rows.values()),sum(v[mode][0] and not v['base'][0] for v in rows.values()),sum(v['base'][0] and not v[mode][0] for v in rows.values()))
print('reused',sum(r[3]=='BASE' for r in load('selected-results.json')))
tests={}
for i,mode,expected,reply,ms,split,uid in load('transfer-results.json'):
    correct=bool(re.match('^'+expected+r'(?:$|\. )',reply.strip('* .'))) and '\n' not in reply.strip()
    tests.setdefault(split,{}).setdefault(uid,{})[mode]=int(correct)
for split,x in tests.items():
    print(split,len(x),sum(r['base'] for r in x.values()),sum(r.get('library',r['base']) for r in x.values()),'routed',sum('library' in r for r in x.values()))
fresh={}
for i,mode,gold,reply,ms,refs,strength,hint in load('holdout-results.json'):
    assert mode not in fresh.setdefault(i,{}) and reply!='ERROR'
    fresh[i][mode]=bool(re.match('^'+gold+r'(?:$|\. )',reply.strip('* .'))) and '\n' not in reply.strip()
    fresh[i].update(strong=strength=='strong',match=hint==gold if hint!='-' else None,refs=refs)
print('fresh questions',len(fresh))
for i,r in fresh.items():
    r['select']=r.get('library',r['base'])
    r['filtered']=r['select'] if r['strong'] else r['base']
    r['override']=r['filtered'] if r['match'] is None else r['match']
for mode in ['base','select','filtered','override']:
    print(mode,sum(r[mode] for r in fresh.values()),'misses',[i for i,r in fresh.items() if not r[mode]])
print('library calls',sum('library' in r for r in fresh.values()),'unique matches',sum(r['match']!=None for r in fresh.values()))
