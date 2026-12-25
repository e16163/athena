"""Independently generated worked examples. Exact rational arithmetic for targets."""
from fractions import Fraction
from itertools import product
from math import ceil
import examples as e

def problems():
    r=e.rng
    n=r.randint
    a,b,c=r.sample(e.names,3)
    x,y,z=n(3,26),n(4,38),n(1,18)
    t=x+y+z
    outside=n(1,12)
    yield 'union',r.choice([
        f'Of {t+outside} projects, {outside} have no tests or docs. {x+z} have tests and {y+z} have docs. How many have both?',
        f'We mailed {t+outside} surveys. {x+z} people ticked tea, {y+z} ticked coffee and {outside} ticked neither. Everyone replied. How many ticked both?']),f'At least one: {t+outside} − {outside} = {t}. The two counts add to {t+z}, so the overlap is {t+z} − {t} = **{z}**.'
    yield 'partition',f'Of {t} runners, {x+z} entered the relay and {y+z} the marathon. Everyone entered at least one. How many entered exactly one?',f'The overlap is {x+z} + {y+z} − {t} = {z}. Removing them leaves **{x+y}**.'
    k=n(2,8)
    avg=n(15,60)
    delta=n(1,10)
    yield 'mean',f'The average of {k} deliveries was {avg} minutes. One more delivery raises the average by {delta} minutes. How long did it take?', f'New total: {k+1} × {avg+delta} = {(k+1)*(avg+delta)}. Subtract the old total of {k*avg} to get **{avg+(k+1)*delta} minutes**.'
    p,q=r.sample([5,10,15,20,25,30],2)
    value=n(3,29)*20
    mid=value*(100-p)//100
    cents=mid*(100+q)
    yield 'percentages',f'A contractor discounts a ${value} job by {p}%. A {q}% surcharge applies to the discounted amount. What is due?',f'The discount leaves ${mid}. Multiply by {(100+q)/100:g} to get **${cents/100:.2f}**.'
    years=n(2,12)
    yield 'offset',r.choice([f'{a} was {x} when {b} moved in. {a} will turn {x+years+z} in {z} years. How long ago did {b} move in? Assume whole years.',f'A library opened in year {x} of a settlement. In {z} years the settlement will be {x+years+z} years old. How old is the library today?']), f'Today: {x+years+z} − {z} = {x+years}. The elapsed time is {x+years} − {x} = **{years} years**.'
    work=n(2,10)
    yield 'rates',f'{x} identical printers finish a batch in {work} hours. How many hours would {y} printers take at the same rate?',f'Fixed work is {x} × {work} = {x*work} printer-hours. Divide by {y} to get **{Fraction(x*work,y)} hours**.'
    gain=n(2,9)
    slide=n(1,gain-1)
    goal=n(13,70)
    cycles=ceil((goal-gain)/(gain-slide))
    assert cycles*(gain-slide)+gain>=goal>(cycles-1)*(gain-slide)+gain
    yield 'stopping',f'A game starts at zero. Each turn adds {gain} points, then costs {slide} unless the score reaches {goal} first. On what turn do I win?',f'Each complete turn gains {gain-slide}. After {cycles} turns the score is {cycles*(gain-slide)}. The next gain reaches {cycles*(gain-slide)+gain}, so you win on **turn {cycles+1}**.'
    labels=[a,b,c]
    # A speaker may describe a different speaker or a hidden bit.
    while True:
        statements=[(r.choice([j for j in range(4) if j!=i]),r.choice([0,1])) for i in range(3)]
        solutions=[v for v in product([0,1],repeat=4) if all(v[i]==(v[j]==s) for i,(j,s) in enumerate(statements))]
        if len(solutions)==2 and solutions[0][3]!=solutions[1][3]:break
    v=r.choice(solutions)
    claims=[]
    for i,(j,s) in enumerate(statements):
        content=('the lamp is '+('lit' if s else 'off')) if j==3 else (labels[j]+(' tells the truth' if s else ' lies'))
        claims.append(f'{labels[i]} says {content}.')
    who=r.randrange(3)
    assignment=', '.join(f'{u} {"truthful" if bit else "lying"}' for u,bit in zip(labels,v))
    yield 'consistency','Each person always lies or always tells the truth. The lamp is actually '+('lit' if v[3] else 'off')+'. '+' '.join(claims)+f' Is {labels[who]} truthful?', f'Using the lamp state and matching each statement to its speaker leaves one assignment: lamp {"lit" if v[3] else "off"}, {assignment}. **{"Yes" if v[who] else "No"}**.'
    yield 'insufficient',f'{a} processed {x} forms before lunch and {y} after lunch. How many forms did {b} process today?',f'We only know {a} processed {x+y} forms. There is no count for {b}.'

def dataset(seed,number,new,old):
    e.used.clear()
    e.rng.seed(seed)
    # Reserve previously held-out samples across all rounds by user text.
    held=set()
    def unique(rows):
        for row in rows:
            keys=set(e.keys(row))
            if keys and not held.intersection(keys) and e.keep(row):
                held.update(keys)
                yield row
    prior=e.root.parent
    valid=[]
    for d in ['night7','night9','night11']:
        subset=list(unique(e.read(prior/d/'check.json')))
        e.rng.shuffle(subset)
        valid.extend(subset[:24])
    e.samples=problems
    fresh=list(unique(e.make(130)))
    replay=list(unique(e.clean(e.read(prior/'night9/round7.json'))))
    broad=list(unique(e.clean(e.read(prior/'night7/round7.json'))))
    train=fresh[:new]+replay[:number-new-old]+broad[:old]
    assert len(train)==number and len(valid)==72
    return train,valid
