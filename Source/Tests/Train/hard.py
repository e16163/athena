"""A deliberately hard test. usage: hard.py SEED N out.json
Every answer is computed or simulated here, never typed in. Not for training: use another seed for practice."""
import datetime, itertools, json, math, random, re, sys
from fractions import Fraction as Fr
from skills import NAMES, money

def num(x): return str(x) if isinstance(x, int) else f'{x:.2f}'.rstrip('0').rstrip('.')
def frac(f): return rf'\b{f.numerator}\s*/\s*{f.denominator}\b|{float(f)*100:.1f}\s*%|0?\.{str(round(float(f), 3))[2:]}'
def invoice(r):
    a, b = r.randint(3, 9), r.randint(2, 6); p, q = r.choice([12, 15, 18, 24, 35]), r.choice([40, 55, 70, 85]); d, t = r.choice([10, 15, 20]), r.choice([5, 8, 10])
    v = round((a*p+b*q)*(100-d)/100*(100+t)/100+1e-9, 2)
    return f'I buy {a} shirts at ${p} each and {b} jackets at ${q} each. There is {d}% off everything, then {t}% sales tax on the discounted price. What do I pay?', re.escape(money(v))
def chase(r):
    s, d, h = r.choice([40, 45, 50, 60]), r.choice([10, 15, 20, 30]), r.choice([1, 2, 3])
    v = Fr(s*h, d); return f'A truck leaves at {s} mph. {h} hour{"s" if h > 1 else ""} later a car leaves from the same place on the same road at {s+d} mph. How many hours after the car leaves does it catch the truck?', re.escape(num(float(v)) if v.denominator > 1 else str(v))+(rf'|{v.numerator}/{v.denominator}' if v.denominator > 1 else '')
def committee(r):
    m, w = r.randint(4, 7), r.randint(4, 7); a, b = r.randint(1, 3), r.randint(1, 3)
    return f'A committee needs {a} of {m} engineers and {b} of {w} designers. How many different committees are possible?', str(math.comb(m, a)*math.comb(w, b))
def draw(r):
    a, b = r.randint(3, 7), r.randint(3, 7); f = Fr(math.comb(a, 2), math.comb(a+b, 2))
    return f'A bag has {a} red and {b} blue marbles. I take two without putting the first back. What is the probability both are red?', frac(f)
def atleast(r):
    n, k = r.choice([3, 4, 5]), r.choice(['heads', 'tails']); f = 1-Fr(1+n, 2**n)
    return f'I flip a fair coin {n} times. What is the probability of getting at least two {k}?', frac(f)
def base(r):
    n = r.randint(60, 250); b = r.choice([2, 16]); return f'Convert {n} to {"binary" if b == 2 else "hexadecimal"}.', '(?i)'+(f'{n:b}' if b == 2 else f'{n:x}')+r'\b'
def modpow(r):
    a, k, m = r.randint(2, 9), r.randint(10, 40), r.choice([5, 7, 10, 11]); return f'What is the remainder when {a}^{k} is divided by {m}?', str(pow(a, k, m))
def growth(r):
    p, i, y = r.choice([1000, 2000, 5000]), r.choice([5, 10, 20]), r.choice([2, 3]); return f'${p} grows at {i}% a year, compounded yearly. What is it worth after {y} years?', re.escape(money(p*(100+i)**y/100**y))
def system(r):
    x, y = r.randint(2, 12), r.randint(2, 12); a, b, c, d = (r.randint(1, 5) for _ in range(4))
    while a*d == b*c: a, b, c, d = (r.randint(1, 5) for _ in range(4))
    return f'Solve for x and y: {a}x + {b}y = {a*x+b*y} and {c}x + {d}y = {c*x+d*y}. What is x?', rf'(?is)x\W*=\W*{x}\b|^\W*{x}\W*$'
def tank(r):
    a, b = r.choice([(3, 6), (4, 6), (4, 12), (5, 10), (6, 8), (2, 6)]); c = r.choice([12, 24]); f = 1/(Fr(1, a)+Fr(1, b)-Fr(1, c))
    return f'One pipe fills a tank in {a} hours and another fills it in {b} hours. A drain empties a full tank in {c} hours. With all three open, how many hours to fill the empty tank?', rf'{f.numerator}/{f.denominator}|{num(round(float(f), 2))}|{float(f):.1f}' if f.denominator > 1 else str(f)
def mixture(r):
    a, b = r.choice([10, 20]), r.choice([50, 60, 80]); t = r.choice([30, 40]); v = r.choice([2, 4, 6, 8]); x = Fr(v*(t-a), b-t)
    return f'How many liters of {b}% acid must be added to {v} liters of {a}% acid to make a {t}% mixture?', (rf'{x.numerator}/{x.denominator}|{float(x):.1f}' if x.denominator > 1 else str(x))
def calendar(r):
    d = datetime.date(r.randint(2021, 2029), r.randint(1, 12), r.randint(1, 28)); n = r.randint(40, 200); e = d+datetime.timedelta(n)
    return f'What date is {n} days after {d:%B} {d.day}, {d.year}?', rf'(?i){e:%B} {e.day}\b'
def nested(r):
    a, b, c = r.randint(3, 6), r.randint(2, 5), r.randint(2, 4); t = sum(1 for i in range(a) for j in range(i, a) if (i+j) % b != 0)*c
    return f'What does this Python print?\ntotal = 0\nfor i in range({a}):\n    for j in range(i, {a}):\n        if (i + j) % {b} == 0:\n            continue\n        total += {c}\nprint(total)', str(t)
def alias(r):
    a, b, c = (r.randint(1, 9) for _ in range(3)); copy = r.random() < .5
    x = [a, b]; y = x[:] if copy else x; y.append(c); x[0] = 0
    return f'What does this Python print?\nx = [{a}, {b}]\ny = {"x[:]" if copy else "x"}\ny.append({c})\nx[0] = 0\nprint(y)', r'(?s)'+re.escape(str(y))+r'[\]"\'`*.\s]*(?:$|\n)'
def recurse(r):
    n, a, b = r.randint(5, 8), r.randint(1, 3), r.randint(1, 3); s = [a, b]
    while len(s) <= n: s.append(s[-1]+2*s[-2])
    return f'def f(n):\n    if n == 0: return {a}\n    if n == 1: return {b}\n    return f(n-1) + 2*f(n-2)\nWhat is f({n})?', str(s[n])
def seating(r):
    while True:
        p = r.sample(NAMES, 4); o = p[:]; r.shuffle(o); at = {x: i for i, x in enumerate(o)}; a, b, c, d = p
        tests = [(f'{a} is immediately left of {b}.', lambda z: z[a]+1 == z[b]), (f'{a} is not at either end.', lambda z: z[a] in (1, 2)), (f'{c} is somewhere right of {d}.', lambda z: z[c] > z[d]), (f'{b} and {d} are not next to each other.', lambda z: abs(z[b]-z[d]) > 1), (f'{c} is not in the first seat.', lambda z: z[c] != 0), (f'{d} sits next to {a}.', lambda z: abs(z[d]-z[a]) == 1)]
        use = r.sample(tests, 3); fit = [q for q in itertools.permutations(p) if all(t({x: i for i, x in enumerate(q)}) for _, t in use)]
        if len(fit) == 1: return f'{p[0]}, {p[1]}, {p[2]} and {p[3]} sit in a row of four seats. '+' '.join(t for t, _ in use)+' List them from left to right.', 'ORDER'+' '.join(fit[0])
def liars(r):
    while True:
        a, b, c = p = r.sample(NAMES, 3)
        S = [(a, f'{b} is lying', lambda v: not v[b]), (b, f'{c} is lying', lambda v: not v[c]), (c, f'{a} and {b} are both lying', lambda v: not v[a] and not v[b]), (c, f'{a} is telling the truth', lambda v: v[a]), (a, f'{b} and {c} are both telling the truth', lambda v: v[b] and v[c]), (b, f'exactly one of us is lying', lambda v: sum(v.values()) == 2)]
        use = [r.choice([s for s in S if s[0] == x]) for x in p]
        fit = [v for v in (dict(zip(p, t)) for t in itertools.product((True, False), repeat=3)) if all(v[n] == f(v) for n, _, f in use)]
        if len(fit) == 1 and sum(fit[0].values()) == 1:
            w = next(k for k, v in fit[0].items() if v); o = '|'.join(x for x in p if x != w)
            return 'Each person either always lies or always tells the truth. '+' '.join(f'{n} says "{t}."' for n, t, _ in use)+' Exactly one of them tells the truth. Who is it?', rf'(?s)(?:\*\*{w}\W|\b{w}\b[^.]*(?:truth|honest)[^.]*\.?\s*$|^\W*{w}\W*$)'
def syllogism(r):
    a, b, c, d = r.sample(['florbs', 'grints', 'plims', 'skerns', 'vints', 'quosks'], 4)
    return r.choice([(f'All {a} are {b}. No {b} are {c}. Some {d} are {a}. Does it follow that some {d} are not {c}?', r'(?i)^\W*yes|\byes\b'), (f'Some {a} are {b}. Some {b} are {c}. Does it follow that some {a} are {c}?', r'(?i)^\W*no\b|does not follow'), (f'All {a} are {b}. Some {c} are not {b}. Does it follow that some {c} are not {a}?', r'(?i)^\W*yes|\byes\b'), (f'No {a} are {b}. All {c} are {b}. Could any {c} be {a}?', r'(?i)^\W*no\b|cannot')])
def constraint(r):
    k, l = r.choice([4, 5, 6]), r.choice('bcdmprst'); return f'Give me exactly {k} English words that all start with "{l}", separated by commas, in alphabetical order. Nothing else.', f'LIST{k}{l}'
def overlap(r):
    n, a, b, x = 0, r.randint(25, 45), r.randint(20, 40), r.randint(5, 15); z = r.randint(3, 12); n = a+b-x+z
    return f'Out of {n} people, {a} speak French, {b} speak Spanish and {z} speak neither. How many speak exactly one of the two?', str(a+b-2*x)

ALL = [invoice, chase, committee, draw, atleast, base, modpow, growth, system, tank, mixture, calendar, nested, alias, recurse, seating, liars, syllogism, constraint, overlap]
def make(seed, n):
    r = random.Random(seed); out, seen = [], set()
    for f in ALL:
        k = 0
        for _ in range(n*50):  # some types have few distinct questions
            q, g = f(r)
            if q in seen: continue
            seen.add(q); k += 1; out.append(dict(cat=f.__name__, accept=g, turns=[q]))
            if k == n: break
    return out
def right(g, a):
    if g.startswith('LIST'):
        w = [x.strip(' .*\n').lower() for x in a.split(',')]; k, l = int(g[4:-1]), g[-1]
        return len(w) == k == len(set(w)) and all(re.fullmatch('[a-z]+', x) and x[0] == l for x in w) and w == sorted(w)
    if g.startswith('ORDER'):  # the last time each name is listed together, in order
        p = g[5:].split(); found = re.findall(r'\W+(?:and\W+|then\W+)?'.join(['('+'|'.join(p)+')']*4), a)
        return bool(found) and list(found[-1]) == p
    if re.fullmatch(r'[\d.]+', g):
        import skills; return skills.right(g, a)
    body = g[g.index(')')+1:] if g.startswith('(?') and g[2] in 'is' else g
    flags = g[:len(g)-len(body)] or '(?s)'
    return any(re.search(f'{flags}(?<![\\d.])(?:{body})(?!\\d)', t) for t in (a, a.replace(',', ''), a.replace(',', '').replace('*', '')))
if __name__ == '__main__':
    if sys.argv[1] == 'score':
        d = json.load(open(sys.argv[2])); c = {}
        for x in d: c.setdefault(x['cat'], []).append(right(x['accept'], x['answer']))
        n = sum(map(sum, c.values())); print(f'{sys.argv[2]}: {n}/{len(d)} = {n/len(d):.1%}\n  '+'  '.join(f'{k} {sum(v)}/{len(v)}' for k, v in sorted(c.items(), key=lambda t: sum(t[1])/len(t[1]))))
    else: json.dump(make(sys.argv[1], int(sys.argv[2])), open(sys.argv[3], 'w'), indent=1)
