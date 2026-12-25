"""Benchmark skills asked in wordings training never uses. usage: reworded.py SEED N out.json   (score with skills.py score)
Answers are computed. Never copy these wordings into skills.py or data.py."""
import datetime, json, math, random, sys
from skills import NAMES, right
LETTERS = 'harvest compass lantern blanket thunder whisper cabinet orchard pilgrim voyager'.split()

def tills(r): a, b, p, q = r.randint(2, 9), r.randint(2, 9), r.randint(3, 15), r.randint(3, 15); return f'My receipt shows {a} candles at {p} dollars apiece plus {b} mugs at {q} dollars apiece. I handed over a 500 dollar bill. How much comes back to me?', str(500-a*p-b*q)
def teamwork(r): a, b = r.choice([(3, 6), (4, 12), (6, 12), (10, 15), (12, 24), (20, 30)]); return f'Working solo, the old printer needs {a} minutes for the brochure run and the new one needs {b}. If I split the run perfectly so both finish together, how many minutes does it take?', str(a*b//(a+b))
def markdown(r): p, d = r.choice([40, 60, 80, 120, 200]), r.choice([10, 25, 30, 50]); return f'The tag says ${p} but the sign on the rack says take {d} percent off. How many dollars leave my wallet, ignoring tax?', f'{p*(100-d)/100:g}'
def marbles(r):
    p = r.sample(NAMES, 3); hats = r.sample(['purple', 'orange', 'silver', 'brown'], 3); now = dict(zip(p, hats)); s = []
    for _ in range(3): a, b = r.sample(p, 2); now[a], now[b] = now[b], now[a]; s.append(f'{a} trades hats with {b}')
    q = r.choice(p); return f'At a party {p[0]} wears a {hats[0]} hat, {p[1]} a {hats[1]} one and {p[2]} a {hats[2]} one. First {s[0]}, next {s[1]}, and finally {s[2]}. Which color is on {q}\'s head now?', now[q]
def finish(r): a, b, c, d = r.sample(NAMES, 4); f = [f'{b} crossed the line right behind {a}.', f'{c} came in later than {b}.', f'Nobody was slower than {d}.']; r.shuffle(f); return ' '.join(f)+' Give me the finishing order, winner first.', '(?is)'+'.*'.join([a, b, c, d])
def weekday(r): d = datetime.date(2025, 3, r.randint(1, 28)); n = r.randint(11, 75); return f'My visa interview is exactly {n} days away and this morning was a {d:%A}. Which weekday is the interview?', f'{d+datetime.timedelta(n):%A}'
def bothclubs(r): a, b, x = r.randint(14, 30), r.randint(14, 30), r.randint(3, 10); return f'The chess club has {a} members and the drama club has {b}, but {x} kids belong to both. If the two clubs share one bus, how many kids get on?', str(a+b-x)
def ages(r): k, s = r.randint(8, 16), r.randint(3, 9); return f'{r.choice(NAMES)} turns {k} this year and was {s} when the family got its cat as a newborn kitten. How old is the cat turning?', str(k-s)
def ladder(r): a, d = r.randint(2, 9), r.randint(2, 6); v = [a]; [v.append(v[-1]+d+i) for i in range(5)]; return f'Someone wrote {", ".join(map(str, v[:5]))} on the whiteboard and erased the sixth number. What was it?', str(v[5])
def loop(r):
    n, k = r.randint(4, 7), r.randint(2, 4); t = 1
    for i in range(1, n): t = t+k if i % 3 else t*2
    return f'I ran this and forgot to save the output. What did it show?\n\nscore = 1\nfor i in range(1, {n}):\n    if i % 3 == 0:\n        score *= 2\n    else:\n        score += {k}\nprint(score)', str(t)
def taxi(r): a, b = r.choice([(3, 4), (5, 2), (6, 3), (7, 5)]); c = r.randint(1, a-1); return f'A cab goes {a} streets uptown, {b} avenues over to the right, and then {c} streets back downtown. Sticking to the grid, how many blocks is it from where it began?', str(a-c+b)
def gloves(r): k = r.randint(3, 8); return f'My hamper has loads of identical-size socks in {k} colors and the bulb is dead. What is the minimum handful that has to contain two of one color?', str(k+1)
def implies(r):
    a, b, c = r.sample(['zorbs', 'klips', 'mavens', 'trunds', 'pelks'], 3)
    return r.choice([(f'Suppose every one of the {a} is also one of the {b}, and not a single one of the {b} is one of the {c}. Is it possible for one of the {a} to be one of the {c}?', 'no'), (f'Suppose every one of the {a} is also one of the {b}, and every one of the {b} is also one of the {c}. Are the {a} guaranteed to be {c}?', 'yes'), (f'Suppose every one of the {a} is also one of the {b}. I have one of the {b} in my hand. Is it guaranteed to be one of the {a}?', 'no')])
def odds(r): v = r.sample(range(10, 90), 6); return f'Here are six lottery balls: {", ".join(map(str, v))}. Toss out every even one and tell me what the leftovers sum to.', str(sum(x for x in v if x % 2))
def journey(r): s, h = r.choice([40, 50, 60, 70]), r.choice([1.5, 2.5, 3.5]); return f'The coach covered {int(s*h)} miles and the ride lasted {h} hours. How fast was it going on average, in miles per hour?', str(s)
def comeback(r): p, d = r.choice([40, 60, 80, 120, 160]), r.choice([20, 25, 50]); return f'I paid ${p*(100-d)//100} for headphones because they were {d} percent cheaper than normal. What do they normally sell for in dollars?', f'(?i)\\${p}(?!\\d)'
def crew(r): w, h, z = r.choice([(4, 6, 8), (3, 8, 6), (6, 4, 3), (5, 12, 10), (2, 9, 6)]); return f'It took {w} painters {h} days to finish one house. The next house is identical but {z} painters show up. How many days this time?', str(w*h//z)
def fourth(r): v = [r.randint(5, 30) for _ in range(4)]; v[3] += -sum(v) % 4; return f'Over four nights I slept an average of {sum(v)//4} units on my tracker. Three nights read {v[0]}, {v[1]} and {v[2]}. What did the fourth night read?', str(v[3])
def gardener(r): n, k = r.randint(5, 12), r.randint(2, 6); return f'A gardener plants trees every {k} meters along one side of a {n*k} meter path, with a tree at the very start and one at the very end. How many trees is that?', str(n+1)
def tournament(r): n = r.randint(5, 14); return f'In our ping pong league all {n} players meet each other exactly once. How many matches do I need to schedule?', str(n*(n-1)//2)
def frog(r): u, d, n = r.randint(4, 8), r.randint(1, 3), r.randint(3, 7); return f'A frog sits at the bottom of a {(u-d)*n+u} inch bucket. By day it hops up {u} inches and overnight it slides down {d}. On which day does it get out?', f'(?i)(?:day\\s+|\\b){n+1}(?:th|rd|nd)?\\b'
def shares(r): a, b, u = r.randint(1, 4), r.randint(5, 8), r.randint(3, 12); return f'Two roommates split a ${(a+b)*u} bill {a} to {b}. How many dollars does the one with the bigger share owe?', str(b*u)
def stock(r): a, b = r.choice([20, 40, 50, 80, 200]), r.choice([10, 25, 50]); return f'Rent went from ${a*10} to ${a*10+a*10*b//100} a month. By what percent did it go up?', str(b)
def missing(r): n = r.choice(NAMES); return r.choice([(f'{n} bought some apples and paid $6 in total. What was the price of each apple?', 'MISSING'), (f'{n} drove at 60 mph to the coast. How many miles was the trip?', 'MISSING'), (f'{n} is older than a cousin who is 12. Exactly how old is {n}?', 'MISSING')])

ALL = [tills, teamwork, markdown, marbles, finish, weekday, bothclubs, ages, ladder, loop, taxi, gloves, implies, odds, journey, comeback, crew, fourth, gardener, tournament, frog, shares, stock, missing]
r, out, seen = random.Random(sys.argv[1]), [], set()
for f in ALL:
    k = 0
    for _ in range(int(sys.argv[2])*40):
        q, g = f(r)
        if q in seen: continue
        seen.add(q); k += 1; out.append(dict(cat=f.__name__, accept=g, turns=[q]))
        if k == int(sys.argv[2]): break
json.dump(out, open(sys.argv[3], 'w'), indent=1); print(len(out))
