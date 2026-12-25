"""Rewrites a practice answer so no arithmetic step is skipped. Returns None if it can't."""
import re
from fractions import Fraction as F
from math import lcm,ceil
def f(v):return str(v.numerator) if v.denominator==1 else f'{v.numerator}/{v.denominator}'
def stepped(cat,question,worked):
    q=[int(v) for v in re.findall(r'\d+',question)];w=worked.replace('−','-');end=re.findall(r'\*\*(.+?)\*\*',w)[-1]
    if cat=='rate':
        a,b,c=map(int,re.findall(r'1/(\d+) \+ 1/(\d+) - 1/(\d+)',w)[0]);d=lcm(a,b,c);x,y,z=d//a,d//b,d//c;n=x+y-z;r=F(n,d)
        text=f'Add the inlet rates and subtract the outlet rate, using {d} as the common denominator. 1/{a} = {x}/{d}, 1/{b} = {y}/{d} and 1/{c} = {z}/{d}. {x} + {y} = {x+y}, and {x+y} − {z} = {n}. The net rate is {n}/{d}'+(f' = {f(r)}' if f(r)!=f'{n}/{d}' else '')+' of the pool per hour. Invert it to get '
        value=1/r
    elif cat in('progress','stopping'):
        pairs=[(g,l,h) for g in q for l in q for h in q if h>g>l]
        if cat=='progress':need,per=map(int,re.findall(r'at least (\d+) \w+ net at (\d+) per',w)[0]);hit={p for p in pairs if p[0]-p[1]==per and p[2]-p[0]==need}
        else:
            per,k,s,t=map(int,re.findall(r'gains (\d+)\. After (\d+) \w+ the score is (\d+)\. The next gain reaches (\d+)',w)[0]);hit={p for p in pairs if p[0]-p[1]==per and s+p[0]==t and ceil(F(p[2]-p[0],per))==k}
        if len(hit)!=1:return None
        g,l,h=hit.pop();per,need=g-l,h-g;k=ceil(F(need,per));value=k+1
        unit,noun=('day','full days') if cat=='progress' else ('turn','full turns')
        text=f'Each full {unit} nets {g} − {l} = {per}. The last gain of {g} has no loss after it, so the total before it must be at least {h} − {g} = {need}. '
        text+=(f'{need} ÷ {per} = {k} exactly' if need%per==0 else f'{per} × {k-1} = {per*(k-1)} is too little and {per} × {k} = {per*k} is enough')+f', so that takes {k} {noun}. Then {per*k} + {g} = {per*k+g}, which reaches {h}. The answer is '
    elif cat=='balance':
        m=re.findall(r'(\d+)×(\d+) \+ (\d+)v = (\d+)\(\2 \+ v\)',w)
        if not m:return None
        a,v,b,t=map(int,m[0]);value=F((t-a)*v,b-t)
        x,y,p,s=(t-a,b-t,(t-a)*v,f'{t} − {a} = {t-a}') if t>a else (a-t,t-b,(a-t)*v,f'{a} − {t} = {a-t}')
        text=f'The {v} at {a}% is {s} points from the target, and {x} × {v} = {p}. The added part at {b}% is {max(b,t)} − {min(b,t)} = {y} points from the target. The two sides must balance, so {y}v = {p} and v = {p}/{y}'+(f' = {f(value)}' if f(value)!=f'{p}/{y}' else '')+'. You need '
    elif cat=='recursion':
        a,b,m,k=map(int,re.findall(r'g\(0\)=(\d+) and g\(1\)=(\d+).*?\+(\d+)g\(k-2\)\. Find g\((\d+)\)',question)[0]);text=''
        for i in range(2,k+1):
            text+=f'g({i}) = {b} + {m}×{a} = {b} + {m*a} = {b+m*a}\n';a,b=b,b+m*a
        value=F(b);text+=f'\nSo g({k}) = '
    else:return None
    n=re.search(r'\d+(?:/\d+)?',end)
    return text+f'**{end}**.' if n and F(n[0])==value else None
if __name__=='__main__':
    import json,sys,collections
    c=collections.Counter();seen=set()
    for x in json.load(open(sys.argv[1])):
        if x['cat'] not in('rate','progress','stopping','balance','recursion'):continue
        r=stepped(x['cat'],x['prompt'].split('<|im_start|>user\n')[-1].split('<|im_end|>')[0],x['worked']);c[x['cat'],bool(r)]+=1
        if r and x['cat'] not in seen:seen.add(x['cat']);print(x['cat'],r)
    print(dict(c))
