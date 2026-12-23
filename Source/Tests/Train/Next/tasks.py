from fractions import Fraction
from math import comb
def batches(r):
    pick=r.choice
    n=r.randint
    names="Emi Bo Cai Anya Lev Yasmin Neve JR Keira Amit Xin Leah Vincenzo".split()
    a,b,c,d=r.sample(names,4)
    first,second,drain=n(2,10),n(3,14),n(16,32)
    v=Fraction(1,first)+Fraction(1,second)-Fraction(1,drain)
    yield 'rate',pick([f'Two hoses can each fill the same basin from empty in {first} and {second} hours respectively. An outlet can remove one basin every {drain} hours. How long from empty to full with everything running?',f'In hours per pool, inlet A needs {first}, inlet B needs {second}, and the outflow needs {drain}. Find the combined filling time in hours.']),f'Add the inlet rates and subtract the outlet rate: 1/{first} + 1/{second} − 1/{drain} = {v} pools/hour. Invert to get **{1/v} hours**.'
    x,y=n(3,11),n(2,10)
    p,t,q=sorted(r.sample(range(5,100,5),3))
    f=Fraction(x*(t-p),q-t)
    yield 'balance',pick([f'{a} wants a solution at {t}%. Starting with {x} L at {p}%, what volume at {q}% should be mixed in?',f'Mixing juice at {p}% and {q}% to reach {t}%. If the weaker portion is {x} liters, how many liters of the stronger portion do I need?']),f'Let v be liters added. Balance the solute: {p}×{x} + {q}v = {t}({x} + v). Thus {q-t}v = {x*(t-p)}, so v = **{f} liters**.'
    h=n(1,4);s=n(4,13)*5;dv=n(2,7)*5
    yield 'relative',f'{a} runs at {s} km/h for {h} hours before {b} starts on the same path from the start at {s+dv} km/h. How long does {b} travel to catch up?',f'The lead is {s} × {h} = {s*h} km. The gap closes by {s+dv} − {s} = {dv} km each hour. The time after {b} starts is **{Fraction(s*h,dv)} hours**.'
    m=n(2,5); u=n(2,5)
    yield 'choose',f'Form a team of {m} from {x+m} novices and {u} from {y+u} veterans. Order is irrelevant. Count all possible teams.',f'Choose each group independently. C({x+m},{m}) = {comb(x+m,m)} and C({y+u},{u}) = {comb(y+u,u)}. Multiply for **{comb(x+m,m)*comb(y+u,u)}** teams.'
    yield 'sample',f'An urn contains {x} gold and {y} gray disks. Two are sampled without replacement. Find the chance both are gold.',f'After one gold disk, one fewer gold disk and one fewer total disk remain. Multiply {x}/{x+y} × {x-1}/{x+y-1} = **{Fraction(x*(x-1),(x+y)*(x+y-1))}**.'
    rate=pick([5,10,15,20,25,30,40,50,60,75]);base=n(2,25)*20
    sign=pick([-1,1]);after=base+sign*rate*base//100
    yield 'percent',f'The fee changed from ${base} to ${after}. Give the percentage {"increase" if sign==1 else "decrease"} relative to the original fee.',f'The change in magnitude is {abs(after-base)}. Divide by the starting amount: {abs(after-base)} / {base} × 100 = **{rate}%**.'
    k=n(1,7)
    yield 'distance',f'{a} walks {x} blocks east, {y} north and {k} west. Using only grid streets, what is the shortest distance back?',f'The net east-west distance is |{x} − {k}| = {abs(x-k)}. Add the north-south distance of {y} to get **{abs(x-k)+y} blocks**.'
    if x>y:
        height=n(15,68);days=1+(height-x+x-y-1)//(x-y)
        yield 'progress',f'Each morning a climber gains {x} meters, each evening loses {y}. A ledge is {height} meters above the start. Which morning is the first arrival?',f'The final climb needs no slide. The previous mornings must cover at least {height-x} meters net at {x-y} per day. That takes {days-1} full cycles, so the answer is **day {days}**.'
    statements=[f'No {a}s are {b}s',f'All {c}s are {a}s']
    r.shuffle(statements)
    yield 'logic','. '.join(statements)+f'. Is it possible for a {c} to be a {b}?',f'No. Every {c} belongs to the {a} group, which excludes all {b}s.'
    z=n(1,7);terms=[m,u]
    for j in range(z):terms.append(terms[-1]+x*terms[-2])
    yield 'recursion',f'Start with g(0)={m} and g(1)={u}. For k above 1, g(k)=g(k-1)+{x}g(k-2). Find g({z+1}).',f'Working forward from index 0 gives {", ".join(map(str,terms))}. Therefore g({z+1}) = **{terms[-1]}**.'
    vals=r.sample(range(3,80),7);ev=pick([0,1]); chosen=[v for v in vals if v%2==ev]
    if chosen:yield 'filter',f'Only sum the {"odd" if ev else "even"} entries in {vals}.',f'The selected numbers are {chosen}. Their sum is **{sum(chosen)}**.'
    location=pick("dock train valley kitchen farm road station market library park office".split())
    subject=pick("We They Visitors Students Friends Travelers".split())
    verb=pick("gather wait meet talk rest".split())
    phrase=pick(['near','by','beside','outside'])
    time=pick(['',' today',' before dawn',' in the morning',' after a long journey'])
    reply=f'{subject} {verb} {phrase} the {location}{time}.'
    yield 'words',f'In exactly {len(reply.split())} words, write a sentence featuring a {location}. Only the sentence please.',reply
