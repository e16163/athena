"""Run from Source with ../Models/night11. Same exclusions and planner as R9."""
import examples as e
import json
from collections import Counter

assert e.root.name == 'night11'
e.rng.seed(11039)
n=e.num

def practice():
    a,b,c=e.rng.sample(e.names,3)
    x,y,z=n(2,35),n(3,30),n(1,18)
    total=x+y+z
    question,result=e.pick([
        (f'How many attended both workshops if {total} people came, {x+z} registered for art, {y+z} for music, and everyone registered for at least one?',f'{x+z} + {y+z} − {total} = **{z}** people counted twice.'),
        (f'{x+z} laptops have HDMI, {y+z} have USB-C and {z} have both. Count the devices with either port, including those with both.',f'Subtract the double count once: {x+z} + {y+z} − {z} = **{total}**.'),
        (f'I have {x+z} red cards and {y+z} shiny cards. Exactly {z} are red and shiny. How many are just red?',f'Remove the shared cards: {x+z} − {z} = **{x}**.')])
    yield 'sets',question,result
    k=n(3,7)
    vals=[n(20,60) for _ in range(k-1)]
    missing=n(19,50)
    missing+=(-sum(vals)-missing)%k
    m=(sum(vals)+missing)//k
    yield 'mean',f'My {k} rides averaged {m} km. The distances I remember are {", ".join(map(str,vals))} km. Find the forgotten distance.',f'The total is {k} × {m} = {k*m} km. Subtract the known {sum(vals)} km to get **{missing} km**.'
    # Exactly one true report. Check all three possible locations.
    candidates=[a,b,c]
    while True:
        claims=[(e.pick(candidates),e.pick([True,False])) for _ in range(3)]
        counts=[sum((who==v)==positive for v,positive in claims) for who in candidates]
        if counts.count(1)==1: break
    lines=' '.join(f"{u} says the key is {'' if pos else 'not '}with {v}." for u,(v,pos) in zip(candidates,claims))
    yield 'claims',f'{lines} One of these three has the key. Only one report is true. Who has it?', 'True reports by possible holder: '+', '.join(f'{u} → {v}' for u,v in zip(candidates,counts))+f'. Only **{candidates[counts.index(1)]}** gives one.'
    p=e.pick([10,20,25,50])
    base=400*n(1,16)
    mid=base*(100+p)//100
    sign=e.pick([-1,1])
    end=mid*(100+sign*p)//100
    yield 'successive',f'A stock of {base} units increases by {p}% and then {"falls" if sign<0 else "rises"} by {p}%. How many remain?',f'After the first change there are {mid}. Apply the next change to that amount: {mid} × {(100+sign*p)/100:g} = **{end}**.'

e.samples=practice
fresh=e.clean(e.make(160))
recent=e.clean(e.read(e.root.parent/'night9/round7.json'))
old=e.clean(e.read(e.root.parent/'night7/round7.json'))
train=fresh[:400]+recent[:240]+old[:240]
check=fresh[400:480]
assert len(train)==880 and len(check)==80
for name,rows in [('round7',train),('practice',[]),('check',check)]:
    print(name,Counter(r.get('cat') for r in rows))
    (e.root/(name+'.json')).write_text(json.dumps(rows))
