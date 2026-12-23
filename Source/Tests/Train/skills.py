"""Fresh problems with answers worked out by code, for measuring and training the model.
usage: skills.py bench SEED PER_SKILL out.json     AppEval input
       skills.py score out.json                    accuracy per skill
Each skill returns (question, gold, worked reply). Benchmark and training seeds must never overlap."""
import collections, datetime, json, math, random, re, sys

NAMES = 'Ava Ben Cleo Dan Ella Finn Gus Hana Ivan Jade Kofi Lena Milo Nora Omar Pia Quinn Rosa Sami Tess Uma Vik Wen Yara Zane'.split()
THINGS = 'apples pens stickers marbles books cards shells coins buttons badges'.split()
WORDS = []  # filled by data.py with words the benchmark never uses
def money(x): return f'{x:.2f}'.rstrip('0').rstrip('.') if x == int(x) else f'{x:.2f}'

def shop(r):
    n, a, b, c = r.choice(NAMES), r.randint(2, 9), r.randint(2, 6), r.randint(2, 15)
    d, item, other = r.randint(3, 19), *r.sample(['notebooks', 'mugs', 'plants', 'candles', 'puzzles', 'lamps'], 2)
    t = a*c+b*d; pay = (t//50+1)*50
    return (f'{n} buys {a} {item} at ${c} each and {b} {other} at ${d} each, then pays with ${pay}. How much change does {n} get?', str(pay-t),
            f'{a} {item} cost {a} × {c} = ${a*c}. {b} {other} cost {b} × {d} = ${b*d}. The total is {a*c} + {b*d} = ${t}. The change is {pay} − {t} = **${pay-t}**.')
def chain(r):
    n, t, s = r.choice(NAMES), r.choice(THINGS), r.randint(4, 15)*12
    g, l = r.choice([2, 3, 4]), r.randint(5, 25); left = s-s//g; e = left-l
    return (f'{n} has {s} {t}. {n} gives 1/{g} of them to a friend, then loses {l}. After that {n} doubles what is left. How many {t} does {n} have now?', str(e*2),
            f'1/{g} of {s} is {s//g}, so {s} − {s//g} = {left} remain. After losing {l}, {left} − {l} = {e} remain. Doubled, that is {e} × 2 = **{e*2}** {t}.')
def work(r):
    a, b, k = r.choice([(3, 6, 2), (4, 12, 3), (6, 12, 4), (10, 15, 6), (6, 3, 2), (12, 4, 3), (20, 30, 12), (5, 20, 4), (12, 24, 8), (30, 15, 10)])
    x, y = r.sample(NAMES, 2); what = r.choice(['paint a room', 'fill a tank', 'mow a field', 'sort the mail'])
    return (f'{x} can {what} in {a} hours and {y} can do it in {b} hours. Working together, how many hours does it take them?', str(k),
            f'{x} does 1/{a} of the job per hour and {y} does 1/{b}. Together that is 1/{a} + 1/{b} = 1/{k} per hour, so it takes **{k}** hours.')
def percent(r):
    p, u, d = r.choice([40, 50, 80, 120, 200, 250, 400]), r.choice([10, 20, 25, 50]), r.choice([10, 20, 25, 50])
    a = p*(100+u)/100; b = a*(100-d)/100
    return (f'A ${p} jacket goes up by {u}%, and then the new price is cut by {d}%. What is the final price in dollars?', money(b),
            f'After the rise: {p} × {1+u/100:g} = ${money(a)}. The cut applies to the new price: {money(a)} × {1-d/100:g} = **${money(b)}**.')
def order(r):
    p, w = r.sample(NAMES, 5), r.choice([('taller', 'tallest', 'shortest'), ('older', 'oldest', 'youngest'), ('faster', 'fastest', 'slowest')])
    f = [f'{p[i]} is {w[0]} than {p[i+1]}.' for i in range(4)]; r.shuffle(f)
    i = r.choice([1, 2, 3]); word = {1: 'second', 2: 'third', 3: 'fourth'}[i]
    return (' '.join(f)+f' Who is the {word} {w[1]}?', p[i], f'Putting the facts in order from {w[1]} to {w[2]}: '+', '.join(p)+f'. The {word} {w[1]} is **{p[i]}**.')
def swaps(r):
    p, c = r.sample(NAMES, 3), r.sample(['red', 'blue', 'green', 'yellow', 'white'], 3); now = dict(zip(p, c)); s, steps = [], []
    for _ in range(3):
        a, b = r.sample(p, 2); now[a], now[b] = now[b], now[a]; s.append(f'{a} and {b} swap balls.'); steps.append(f'After {a} and {b} swap: '+', '.join(f'{k} {now[k]}' for k in p)+'.')
    q = r.choice(p)
    return (', '.join(f'{a} has a {b} ball' for a, b in zip(p, c))+'. '+' '.join(s)+f' What color ball does {q} have at the end?', now[q], ' '.join(steps)+f' {q} ends with the **{now[q]}** ball.')
def dates(r):
    d = datetime.date(2025, 1, 1)+datetime.timedelta(r.randint(0, 700)); n = r.randint(10, 60); e = d+datetime.timedelta(n); k = n % 7
    f = lambda x: f'{x:%B} {x.day}'
    return (f'If today is {d:%A}, what day of the week will it be in {n} days?', f'{e:%A}', f'{n} days is {n//7} weeks and {k} days. Full weeks do not change the day, so count {k} days on from {d:%A}: **{e:%A}**.')
def nth(r):
    w = r.choice(WORDS or 'elephant calendar mountain keyboard triangle umbrella hospital sandwich notebook dinosaur airplane birthday computer festival'.split()); i = r.randint(2, len(w)-1)
    o = {2: '2nd', 3: '3rd'}.get(i, f'{i}th')
    return (f'What is the {o} letter of the word "{w}"?', w[i-1], f'{w}: '+', '.join(f'{j+1} {c}' for j, c in enumerate(w))+f'. The {o} letter is **{w[i-1]}**.')
def reverse(r):
    w = r.choice(WORDS or 'planet garden silver monkey bridge window candle rocket basket pepper winter stream dragon lizard magnet pencil'.split())
    return (f'Spell the word "{w}" backwards.', w[::-1], f'The letters are {"-".join(w)}. Reversed: {"-".join(w[::-1])}, so **{w[::-1]}**.')
def sets(r):
    a, b, both, none = r.randint(12, 20), r.randint(10, 18), r.randint(3, 9), r.randint(2, 8); t = a+b-both+none
    x, y = r.sample(['tea', 'coffee', 'juice', 'soda', 'milk'], 2)
    return (f'In a group of {t} people, {a} like {x}, {b} like {y}, and {both} like both. How many like neither?', str(none),
            f'People who like at least one: {a} + {b} − {both} = {a+b-both}. That leaves {t} − {a+b-both} = **{none}** who like neither.')
def age(r):
    a, b = r.sample(NAMES, 2); y = r.randint(4, 15); k = r.choice([2, 3, 4]); n = r.randint(3, 12)
    return (f'{a} is {k} times as old as {b}. In {n} years their ages will add up to {(k+1)*y+2*n}. How old is {a} now?', str(k*y),
            f'In {n} years the sum grows by 2 × {n} = {2*n}, so now the ages add up to {(k+1)*y+2*n} − {2*n} = {(k+1)*y}. That is {k+1} equal parts, with {b} as one part: {(k+1)*y} ÷ {k+1} = {y}. {a} is {k} × {y} = **{k*y}**.')
def sequence(r):
    a, d, m = r.randint(2, 9), r.randint(1, 6), r.choice([0, 1]); s = [a]
    for i in range(5): s.append(s[-1]+d*(i+1) if m else s[-1]*2+d)
    why = ('The gaps are '+', '.join(str(d*(i+1)) for i in range(4))+f', growing by {d}, so the next gap is {d*5}: {s[4]} + {d*5} = **{s[5]}**.') if m else f'Each number is double the one before plus {d}: {s[4]} × 2 + {d} = **{s[5]}**.'
    return ('What number comes next: '+', '.join(map(str, s[:5]))+', ?', str(s[5]), why)
def python(r):
    a, b, c = r.randint(2, 6), r.randint(1, 5), r.randint(3, 6); t, st = b, []
    for i in range(c):
        t = t+i if i % 2 == 0 else t*a; st.append(f'i={i}: x={t}')
    if WORDS and r.random() < .5:  # training only: other small programs, answers from running them
        n = [r.randint(1, 9) for _ in range(r.randint(3, 5))]; k = r.randint(2, 5); w = r.choice(WORDS); i = r.randint(1, len(w)-2)
        run, z = [], 0
        for v in n: z = z+v*k if v % 2 else z-v; run.append(f'{v} gives {z}')
        kind = r.randrange(4)
        if kind == 0: return (f'nums = {n}\nt = 0\nfor v in nums:\n    if v % 2:\n        t += v * {k}\n    else:\n        t -= v\nprint(t)\nWhat is the output?', str(z), 'Follow t through the loop: '+', '.join(run)+f'. It prints **{z}**.')
        if kind == 1: return (f'What does this print?\nprint([v * {k} for v in {n} if v > {k}])', str([v*k for v in n if v > k]), f'Keep the values above {k}: {[v for v in n if v > k]}. Multiply each by {k}: **{[v*k for v in n if v > k]}**.')
        if kind == 2: return (f's = "{w}"\nprint(s[{i}:] + s[:{i}])\nWhat is printed?', w[i:]+w[:i], f's[{i}:] is "{w[i:]}" and s[:{i}] is "{w[:i]}", so it prints **{w[i:]+w[:i]}**.')
        run, z = [], n[0]
        while z < 60: z = z*2+k; run.append(str(z))
        return (f'x = {n[0]}\nwhile x < 60:\n    x = x * 2 + {k}\nprint(x)\nWhat does this output?', str(z), f'x starts at {n[0]} and becomes '+', then '.join(run)+f'. The loop stops once x is at least 60, so it prints **{z}**.')
    return (f'What does this Python print?\nx = {b}\nfor i in range({c}):\n    if i % 2 == 0:\n        x += i\n    else:\n        x *= {a}\nprint(x)', str(t), f'Start with x={b}. '+', '.join(st)+f'. It prints **{t}**.')
def walk(r):
    x, y = r.randint(3, 9), r.randint(3, 9); a, b = r.randint(1, x-1), r.randint(1, y-1)
    return (f'I walk {x} blocks north, {y} blocks east, {a} blocks south and {b} blocks west. How many blocks must I walk along the streets to get back to the start?', str(x-a+y-b),
            f'North minus south: {x} − {a} = {x-a}. East minus west: {y} − {b} = {y-b}. The way back is {x-a} + {y-b} = **{x-a+y-b}** blocks.')
def socks(r):
    k, p = r.randint(2, 6), r.randint(1, 3); cs = r.sample(['red', 'blue', 'white', 'black', 'green', 'gray'], k); n = k+1 if p == 1 else k+2*p-1
    ask = 'one matching pair' if p == 1 else f'{p} matching pairs'
    why = f'In the worst case the first {k} socks are all different colors, so the next one must match: {k} + 1 = **{n}** socks.' if p == 1 else f'With {k} colors, {k} + 1 socks guarantee one pair. Setting that pair aside leaves {k-1} loose socks, so each further pair needs 2 more socks: {k+1} + 2 × {p-1} = **{n}** socks.'
    return ('A drawer holds many '+', '.join(cs[:-1])+f' and {cs[-1]} socks. In the dark, how many must you take to be certain of {ask}?', str(n), why)
def logic(r):
    a, b, c = r.sample(['bloops', 'razzies', 'lazzies', 'wugs', 'dorfs', 'zibs', 'tovs'], 3)
    q, g, w = r.choice([(f'All {a} are {b}. All {b} are {c}. Must all {a} be {c}?', 'yes', f'**Yes.** Every {a[:-1]} is one of the {b}, and every one of those is one of the {c}.'),
        (f'All {a} are {b}. Some {b} are {c}. Must some {a} be {c}?', 'no', f'**No.** The {b} that are {c} might not include any {a}.'),
        (f'All {a} are {b}. Must all {b} be {a}?', 'no', f'**No.** There can be {b} that are not {a}.'),
        (f'No {a} are {b}. All {c} are {a}. Can any {c} be {b}?', 'no', f'**No.** Every one of the {c} is one of the {a}, and no {a} are {b}.'),
        (f'If it is one of the {a}, it is one of the {b}. This is not one of the {b}. Could it be one of the {a}?', 'no', f'**No.** If it were one of the {a}, it would also be one of the {b}, and it is not.')])
    return q, g, w
def pick(r):
    n = r.sample(range(11, 99), 6); k = r.randint(30, 70); s = [x for x in n if x > k and x % 2 == 0]
    while not s: n = r.sample(range(11, 99), 6); s = [x for x in n if x > k and x % 2 == 0]
    return ('From this list, add up only the even numbers greater than '+str(k)+': '+', '.join(map(str, n))+'.', str(sum(s)),
            f'Even numbers greater than {k}: '+', '.join(map(str, s))+'. '+(' + '.join(map(str, s))+' = ' if len(s) > 1 else 'The total is ')+f'**{sum(s)}**.')
def missing(r):
    n, a, t = r.choice(NAMES), r.randint(3, 20), r.choice(THINGS)
    q, w = r.choice([(f'{n} bought {a} {t} and paid with a $20 bill. How much did each one cost?', 'the change or the total price'), (f'{n} drove for {a%6+2} hours. How far did {n} go?', 'the speed'),
        (f'A room is {a} feet long. What is its area?', 'the width'), (f'{n} is older than Sam, who is {a+5}. Exactly how old is {n}?', 'the exact age gap')])
    return q, 'MISSING', f"There isn't enough information to say. You would also need {w}."
def speed(r):
    a, b, h, k = r.choice([30, 40, 50, 60]), r.choice([45, 55, 65, 70]), r.randint(1, 4), r.randint(1, 4)
    return (f'A bus goes {a} mph for {h} hours and then {b} mph for {k} hours. How many miles does it travel in total?', str(a*h+b*k), f'{a} × {h} = {a*h} miles, then {b} × {k} = {b*k} miles. In total {a*h} + {b*k} = **{a*h+b*k}** miles.')
def words(r):
    k = r.randint(3, 7); s = {3: 'Fresh bread, please.', 4: 'Rain taps the window.', 5: 'The old boat sails home.', 6: 'My cat naps on warm bricks.', 7: 'We watched the moon rise over water.'}[k]
    topic = {3: 'food', 4: 'weather', 5: 'the sea', 6: 'a pet', 7: 'night'}[k]
    return f'Write one sentence about {topic} that has exactly {k} words. Reply with only the sentence.', f'WORDS{k}', s

BASE = {f.__name__: f for f in (shop, chain, work, percent, order, swaps, dates, nth, reverse, sets, age, sequence, python, walk, socks, logic, pick, missing, speed, words)}

# Wider problem types, several wordings each, added after round one learned wording instead of the skill.
def certain(r):
    k, thing, kind = r.choice([(7, 'people', 'were born on the same day of the week'), (4, 'cards from a normal deck', 'share a suit'), (26, 'surnames', 'start with the same letter'), (10, 'whole numbers', 'end in the same digit'), (2, 'coin flips', 'land the same way'), (6, 'rolls of a die', 'show the same number'), (5, 'jellybeans from a jar with 5 flavors', 'match'), (3, 'pens from a box with 3 ink colors', 'match')])
    if WORDS and r.random() < .6:  # training only: more things to count, more wordings
        k, thing, kind = r.choice([(12, 'coworkers', 'have the same star sign'), (24, 'phone calls in a day', 'start in the same hour'), (30, 'emails sent in June', 'were sent on the same date'), (4, 'trees', 'peak in the same season'), (3, 'traffic light checks', 'show the same color'), (2, 'light switches', 'are in the same position'), (9, 'nonzero digits', 'are equal'), (5, 'vowels', 'are the same letter'), (50, 'letters mailed within the US', 'came from the same state'), (13, 'cards from a normal deck', 'have the same rank')])
        q = r.choice([f'How many {thing} do you need before two of them must {kind.replace("are ", "be ", 1).replace("were ", "be ", 1)}?', f'What is the fewest {thing} that guarantees at least two {kind}?', f'I want to be 100% sure two {thing} {kind}. How many do I need?'])
        return (q, str(k+1), f'There are {k} possibilities, so {k} could all be different. One more must repeat: {k} + 1 = **{k+1}**.')
    n = r.choice([5, 8, 12, 20, 30])
    if r.random() < .4:
        a, b = r.sample(['red', 'blue', 'green', 'white', 'black'], 2); m = r.choice([x for x in range(4, 16) if x != n])
        if r.random() < .5: return (f'A box has {n} {a} marbles and {m} {b} marbles. Without looking, how many must you take to be sure of two the same color?', '3', 'There are only 2 colors, so 2 marbles could differ but a third must match one of them: **3**. The number of each color does not matter.')
        return (f'A box has {n} {a} marbles and {m} {b} marbles. Without looking, how many must you take to be sure of at least one {a} marble?', str(m+1), f'You could take all {m} {b} marbles first, so you need one more: **{m+1}**.')
    return (f'What is the smallest number of {thing} needed to be certain that two of them {kind}?', str(k+1), f'There are {k} possibilities, so {k} could all be different. One more must repeat: **{k+1}**.')
def ranking(r):
    p = r.sample(NAMES, 4); a, b, c, d = p
    v = r.randrange(3)
    if v == 0: f, end = [f'{b} arrived after {a} but before {c}.', f'{d} arrived after {c}.'], 'earliest to latest'
    elif v == 1: f, end = [f'{a} scored more than {b}.', f'{c} scored less than {b} but more than {d}.'], 'highest score to lowest'
    else: f, end = [f'{c} lives above {d}.', f'{b} lives above {c} and below {a}.'], 'top floor to bottom'
    r.shuffle(f)
    return ' '.join(f)+f' List all four from {end}.', '(?is)'+'.*'.join(p), f'From {end}: **{", ".join(p)}**.'
def where(r):
    n, m = r.sample(NAMES, 2); o, big = r.choice(['ring', 'key', 'marble', 'coin', 'button']), r.choice(['box', 'bag', 'basket']); a, b = r.sample(['kitchen', 'garage', 'bedroom', 'office', 'attic'], 2); hold = r.choice(['jar', 'mug', 'bowl'])
    return r.choice([
        (f'{n} puts a {o} in a {big} in the {a}. {m} carries the {big} to the {b}. Which room is the {o} in?', b, f'The {o} is inside the {big}, so it moves with it. It is in the **{b}**.'),
        (f'{n} puts a {o} in a {big} in the {a}, then takes the {o} out and leaves it on a shelf there. {m} carries the {big} to the {b}. Which room is the {o} in?', a, f'The {o} was taken out before the {big} moved, so it stayed in the **{a}**.'),
        (f'{n} drops a {o} into an open {hold} in the {a}, tips the {hold} over a table there so everything falls out, then takes the {hold} to the {b}. Which room is the {o} in?', a, f'The {o} fell out onto the table before the {hold} was moved, so it is still in the **{a}**.'),
        (f'{n} hides a {o} in the {a} and leaves. While {n} is away, {m} moves it to the {b}. Which room will {n} look in first?', a, f'{n} does not know it was moved, so {n} will look in the **{a}** first.')])
def turns(r):
    d = ['north', 'east', 'south', 'west']; i = r.randrange(4); s, st, j = [], [], i
    for _ in range(r.randint(2, 4)):
        t = r.choice(['left', 'right', 'around']); j = (j+{'left': 3, 'right': 1, 'around': 2}[t]) % 4; s.append(f'turn {t}'); st.append(f'{t} to {d[j]}')
    return (f'You are facing {d[i]}. You '+', then '.join(s)+'. Which direction are you facing?', d[j], f'Start facing {d[i]}: '+', '.join(st)+f'. You are facing **{d[j]}**.')
def net(r):
    x = r.randint(20, 60); v, st = x, []; w = []
    for _ in range(3):
        k, up = r.randint(3, 15), r.random() < .5; v += k if up else -k; w.append((k, up)); st.append(f'{v}')
    who = r.choice(['A shop has {} umbrellas', 'A bus carries {} people', 'A tank holds {} liters', 'A score stands at {}'])
    verb = {'A shop': ('{} are delivered', '{} are sold'), 'A bus ': ('{} get on', '{} get off'), 'A tank': ('{} liters are added', '{} liters drain out'), 'A scor': ('it rises by {}', 'it falls by {}')}[who[:6]]
    return (who.format(x)+'. Then '+', '.join(verb[0 if u else 1].format(k) for k, u in w)+'. What is the number now?', str(v), f'{x} → '+' → '.join(st)+f'. The number is now **{v}**.')
def average(r):
    n = r.choice([3, 4, 5]); v = [r.randint(4, 30) for _ in range(n)]
    while sum(v) % n: v[0] += 1
    if r.random() < .5: return (f'What is the average of {", ".join(map(str, v))}?', str(sum(v)//n), f'The sum is {sum(v)}, and {sum(v)} ÷ {n} = **{sum(v)//n}**.')
    if WORDS and r.random() < .6:
        what = r.choice(['numbers', 'days of rain in mm', 'game scores', 'bills in dollars'])
        return (r.choice([f'The mean of {n} {what} is {sum(v)//n}. The known ones are {", ".join(map(str, v[:-1]))}. Find the missing one.', f'{n} {what} have an average of {sum(v)//n}. {n-1} of them are {", ".join(map(str, v[:-1]))}. What is the last one?']), str(v[-1]), f'The total must be {n} × {sum(v)//n} = {sum(v)}. The known ones add up to {" + ".join(map(str, v[:-1]))} = {sum(v[:-1])}. The missing one is {sum(v)} − {sum(v[:-1])} = **{v[-1]}**.')
    return (f'{n} test scores average {sum(v)//n}. All but one of them are {", ".join(map(str, v[:-1]))}. What is the other score?', str(v[-1]), f'The total must be {n} × {sum(v)//n} = {sum(v)}. The known scores add to {sum(v[:-1])}, so the other is {sum(v)} − {sum(v[:-1])} = **{v[-1]}**.')
UNDO = r"(?i)(?:been|was|is|cost|costs|cost of|price|price of|=|≈)\W{0,4}\$?%s(?:\.00)?(?!\d|\.\d)"
def undo(r):
    p, d = r.choice([20, 40, 60, 80, 120, 200]), r.choice([10, 20, 25, 50, 75]); now = p*(100-d)/100
    return (r.choice([f'After {d}% off, a lamp costs ${money(now)}. What did it cost before?', f'A bag is on sale for ${money(now)}, which is {d}% less than usual. What is the usual price?']), UNDO % p, f'{money(now)} is {100-d}% of the original, so the original is {money(now)} ÷ {(100-d)/100:g} = **${p}**.')
def rate(r):
    a, b, t = r.randint(2, 6), r.randint(2, 6), r.randint(2, 8); n = a*t*r.randint(1, 3)
    v = r.randrange(3)
    if v == 0:
        w = r.choice([2, 3, 4, 6]); h = r.choice([4, 6, 12]); z = r.choice([x for x in (1, 2, 3, 4, 6, 8, 12) if x != w and w*h % x == 0])
        return (f'{w} workers finish a job in {h} days. How many days would {z} workers take at the same pace?', str(w*h//z), f'The job is {w} × {h} = {w*h} worker-days, and {w*h} ÷ {z} = **{w*h//z}** days.')
    if v == 1: return (f'If {a} cats catch {a} mice in {t} minutes, how many minutes do {a*b} cats need to catch {a*b} mice?', str(t), f'Each cat catches one mouse in {t} minutes, and all of them work at once, so it still takes **{t}** minutes.')
    return (f'One pump fills a pool in {a*b*1} hours alone. With a second pump it takes {a*b//2 if a*b % 2 == 0 else a*b} hours. How long would the second pump take alone?', str(a*b), f'Together they fill 1/{a*b//2} per hour and the first pump fills 1/{a*b} per hour. The second does 1/{a*b//2} − 1/{a*b} = 1/{a*b} per hour, so alone it takes **{a*b}** hours.') if a*b % 2 == 0 else rate(r)
def clock(r):
    h, m, d = r.randint(6, 12), r.randrange(0, 60, 5), r.randint(65, 290)//5*5; e = h*60+m+d
    return (r.choice(['A film starts at {}:{:02d} and ends at {}:{:02d}. How long is it?', 'A shift runs from {}:{:02d} to {}:{:02d} on a 24-hour clock. How long is that?']).format(h, m, e//60, e % 60), f'(?i)\\b{d//60}\\s*h\\w*\\W*(?:and )?'+(f'{d%60}\\b' if d % 60 else '')+f'|\\b{d} min', f'From {h}:{m:02d} to {e//60}:{e%60:02d} is **{d//60} hours'+(f' and {d%60} minutes' if d % 60 else '')+'**.')
def lists(r):
    n = [r.randint(1, 30) for _ in range(5)]; k = r.randint(1, 9); v = r.randrange(5)
    if v == 0: return (f'JavaScript: let b = {n[:3]}; b.pop(); b.push({k}); console.log(b)', re.escape(str(n[:2]+[k])).join(['(?i)', '']), f'pop removes {n[2]}, then push adds {k}: **{n[:2]+[k]}**.')
    if v == 1: return (f'b = {n[:4]}\nb.insert(1, {k})\nb.pop(0)\nWhat is b now?', re.escape(str([k]+n[1:4])).join(['(?i)', '']), f'After the insert, b is {[n[0], k]+n[1:4]}. pop(0) removes the first item: **{[k]+n[1:4]}**.')
    if v == 2: return (f'def g(n):\n    return {k} if n == 0 else n + g(n - 1)\nWhat is g({n[0]%5+2})?', str(k+sum(range(n[0] % 5+3))), f'g adds {" + ".join(map(str, range(n[0]%5+2, 0, -1)))} and then {k} at the end: **{k+sum(range(n[0]%5+3))}**.')
    if v == 3: return (f'Put these in order, smallest first: {", ".join(map(str, dict.fromkeys(n)))}', '(?s)'+r'\D+'.join(map(str, sorted(set(n)))), f'{", ".join(map(str, sorted(set(n))))}')
    return (f'Which of these are multiples of 3, and what is their sum? {", ".join(map(str, n))}, 9', str(sum(x for x in n+[9] if x % 3 == 0)), 'Check each one: '+', '.join(f'{x} '+('yes' if x % 3 == 0 else 'no') for x in n+[9])+f'. The sum is {" + ".join(str(x) for x in n+[9] if x%3==0)} = **{sum(x for x in n+[9] if x%3==0)}**.')
def deduce(r):
    a, b, c = r.sample(NAMES, 3); x, y, z = r.sample(['cat', 'dog', 'fish', 'bird', 'rabbit'], 3); day = r.choice(['It is snowing', 'The alarm rings', 'The shop is closed'])
    return r.choice([
        (f'{a}, {b} and {c} each own one pet: a {x}, a {y} and a {z}. {a} does not own the {x} or the {y}. {b} does not own the {x}. Who owns the {x}?', c, f'{a} must own the {z}. {b} does not own the {x}, so {b} owns the {y}. That leaves **{c}** with the {x}.'),
        (f'If {day[0].lower()+day[1:]}, {a} stays home. {a} did not stay home. Is it true that {day[0].lower()+day[1:]}?', 'no', f'**No.** If it were true, {a} would have stayed home.'),
        (f'If {day[0].lower()+day[1:]}, {a} stays home. {a} stayed home. Can we be sure that {day[0].lower()+day[1:]}?', 'no', f'**No.** {a} could have stayed home for another reason.'),
        (f'{a} always lies and {b} always tells the truth. One of them says "I am {b}\'s friend and I never lie." If the speaker is {a}, is the claim "I never lie" true?', 'no', f'**No.** {a} always lies, so the claim is false.')])
def basics(r):
    n, k = r.randint(4, 12), r.randint(3, 9)
    v = r.randrange(5)
    if v == 0: return (f'{n} people each hug everyone else in the group once. How many hugs happen?', str(n*(n-1)//2), f'Each of the {n} people hugs {n-1} others, and each hug is shared by two: {n} × {n-1} ÷ 2 = **{n*(n-1)//2}**.')
    if v == 1: return (f'There are {n+k} birds on a wire. All but {k} fly away. How many are left?', str(k), f'"All but {k}" means {k} stay: **{k}**.')
    if v == 2: return (f'How many posts are needed for a straight {n*k} meter fence with a post every {k} meters, including both ends?', str(n+1), f'There are {n*k} ÷ {k} = {n} gaps, and one more post than gaps: **{n+1}**.')
    if v == 3: return (f'A log is cut into {n} pieces. Each cut takes {k} minutes. How long does it take?', str((n-1)*k), f'{n} pieces need {n-1} cuts: {n-1} × {k} = **{(n-1)*k}** minutes.')
    return (f'A snail climbs {k+3} feet each day and slips back {k} feet each night. How many days does it take to get out of a {k+3+3*n} foot well?', str(n+1), f'On the last day it climbs {k+3} feet and does not slip back, so it must first reach {k+3+3*n} − {k+3} = {3*n} feet. It gains 3 feet per full day, so that takes {n} days. One more day gets it out: **{n+1}** days.')

def trace(r):
    k = r.randrange(5); st = []
    if k == 0:
        a = [r.randint(1, 9) for _ in range(3)]; code = [f'a = {a}']
        for _ in range(r.randint(2, 3)):
            o = r.choice(['push', 'pushlen', 'shift', 'pop', 'unshift', 'reverse']); v = r.randint(1, 9)
            if o == 'push': a = a+[v]; code.append(f'a.push({v})')
            elif o == 'pushlen': a = a+[len(a)]; code.append('a.push(a.length)')
            elif o == 'shift': a = a[1:]; code.append('a.shift()')
            elif o == 'pop': a = a[:-1]; code.append('a.pop()')
            elif o == 'unshift': a = [v]+a; code.append(f'a.unshift({v})')
            else: a = a[::-1]; code.append('a.reverse()')
            st.append(f'{code[-1]} gives {a}')
        q = 'JavaScript: let '+'; '.join(code)+'; What is in a now?'
    elif k == 1:
        a = r.choice(WORDS)[:r.randint(2, 4)] if WORDS else r.choice(['ab', 'cat', 'xyz', 'sun', 'pq']); code = [f's = "{a}"']
        for _ in range(2):
            o = r.choice(['s + s[::-1]', 's[::-1]', 's * 2', 's[1:] + s[0]', 's.upper()', 's + "!"', '"-" + s']); a = eval(o, {'s': a}); code.append(f's = {o}'); st.append(f'{o} gives "{a}"')
        q = 'In Python, '+'; '.join(code)+'. What is s?'
    elif k == 2:
        n, z, op = r.randint(4, 8), r.randint(1, 3), r.choice(['*', '+']); d = r.choice([1, 2, 3]); vals = []; m = n
        while m > z: vals.append(m); m -= d
        a = 1 if op == '*' else 0
        for v in vals: a = a*v if op == '*' else a+v
        base = 1 if op == '*' else 0
        q = f'def f(n): return {base} if n <= {z} else n {op} f(n - {d})\nWhat is f({n})?'; st = [f'f({n}) = '+f' {op} '.join(map(str, vals))+f' {op} {base}, because f({m}) returns {base}']
    elif k == 3:
        xs, m, a = [r.randint(1, 9) for _ in range(4)], r.randint(2, 3), 0
        for v in xs: a = a*m+v; st.append(f'after {v}, t is {a}')
        q = f't = 0\nfor v in {xs}:\n    t = t * {m} + v\nprint(t)\nWhat is printed?'
    else:
        x, y = r.randint(2, 20), r.randint(2, 20); code = [f'x = {x}', f'y = {y}']
        for _ in range(3):
            o = r.choice(['x = x + y', 'y = x - y', 'x, y = y, x', 'x = x * 2', 'y = y + 3']); g = {'x': x, 'y': y}; exec(o, {}, g); x, y = g['x'], g['y']; code.append(o); st.append(f'{o} gives x={x}, y={y}')
        a = x; q = '\n'.join(code)+'\nWhat is x at the end?'
    gold = str(a) if isinstance(a, int) and a >= 0 else r'(?s)'+re.escape(str(a))+r"[\]\"'`.\s]*(?:$|\n)"
    return q, gold, 'Step by step: '+'; '.join(st)+f'. The answer is **{a}**.'

CALC = [('x^2', '2x', 'x^3/3'), ('x^3', '3x^2', 'x^4/4'), ('x^5', '5x^4', 'x^6/6'), ('sin(x)', 'cos(x)', '-cos(x)'), ('cos(x)', '-sin(x)', 'sin(x)'), ('e^x', 'e^x', 'e^x'), ('ln(x)', '1/x', 'x ln(x) - x'), ('1/x', '-1/x^2', 'ln|x|'), ('tan(x)', 'sec^2(x)', '-ln|cos(x)|'), ('sqrt(x)', '1/(2 sqrt(x))', '(2/3) x^(3/2)'), ('4x', '4', '2x^2'), ('7', '0', '7x'), ('e^(2x)', '2e^(2x)', 'e^(2x)/2')]
def maths(r):
    """Everyday math. Round four lost some of this, so it needs its own practice."""
    v = r.randrange(16)
    if v == 0:
        a, b = r.sample(range(4, 25), 2); g = math.gcd(a, b); l = a*b//g
        return r.choice([(f'Find the least common multiple of {a} and {b}.', str(l), f'The greatest common factor is {g}, so the least common multiple is {a} × {b} ÷ {g} = **{l}**.'), (f'LCM of {a} and {b}?', str(l), f'{a} × {b} = {a*b}, and dividing by their common factor {g} gives **{l}**.'), (f'What is the greatest common factor of {a*3} and {b*3}?', str(g*3), f'{a*3} = {g*3} × {a//g} and {b*3} = {g*3} × {b//g}, so the greatest common factor is **{g*3}**.')])
    if v in (1, 2):
        p, t = r.choice([18, 24, 28, 36, 40, 44, 52, 60, 68, 80, 96]), r.choice([10, 15, 20, 25]); a = p*t/100
        return r.choice([(f'Dinner was ${p} and I want to leave a {t}% tip. What do I pay in all?', money(p+a), f'{t}% of {p} is {p} × {t/100:g} = ${money(a)}. The total is {p} + {money(a)} = **${money(p+a)}**.'), (f'A bill is ${p} before a {t}% service charge. What is the final amount?', money(p+a), f'The charge is {p} × {t/100:g} = ${money(a)}, so the final amount is {p} + {money(a)} = **${money(p+a)}**.'), (f'How much is a {t}% tip on ${p}?', money(a), f'{p} × {t/100:g} = **${money(a)}**.')])
    if v == 3:
        k = r.randrange(5); n = r.randint(1, 6)
        s, why = [([(n+i)**2 for i in range(6)], f'These are squares: {n}², {n+1}², {n+2}² and so on. Next is {n+5}²'), ([i**3 for i in range(1, 7)][:6], 'These are cubes, so next is 6³'), ([2*n*3**i for i in range(6)], 'Each number is 3 times the one before'), ([n*7+40-i*n for i in range(6)], f'Each number is {n} less than the one before'), ([n, n+1, 2*n+1, 3*n+2, 5*n+3, 8*n+5], 'Each number is the sum of the two before it')][k]
        return ('What is the next number? '+', '.join(map(str, s[:5])), str(s[5]), f'{why}: **{s[5]}**.')
    if v in (4, 5):
        f, d, i = r.choice(CALC); pretty = lambda x: x
        if r.random() < .5: return (r.choice(['What is the derivative of {}?', 'differentiate {}', 'd/dx of {}']).format(f), '(?s)'+re.escape(d), f'The derivative of {f} is **{d}**.')
        return (r.choice(['What is the integral of {}?', 'integrate {} dx', 'antiderivative of {}']).format(f), '(?s)'+re.escape(i), f'The integral of {f} is **{i} + C**.')
    if v == 6:
        n, b = r.choice(['Mia', 'Zoe', 'Ruth', 'Lily']), r.randint(2, 6)
        return r.choice([(f'{n} has {b} brothers. Each brother has exactly one sister. How many children are there?', str(b+1), f'{n} is the one sister they all share, so there are {b} brothers + 1 sister = **{b+1}** children.'), (f'A man has {b} daughters and each daughter has one brother. How many children does he have?', str(b+1), f'The daughters share the same brother, so there are {b} + 1 = **{b+1}** children.')])
    if v == 7:
        a, b, k = r.randint(2, 9), r.randint(2, 9), r.randint(2, 12); x = k
        return (r.choice(['Solve {}x + {} = {}', 'If {}x + {} = {}, what is x?']).format(a, b, a*x+b), str(x), f'Subtract {b}: {a}x = {a*x}. Divide by {a}: x = **{x}**.')
    if v == 8:
        a, b = r.randint(3, 15), r.randint(3, 15)
        return r.choice([(f'A garden is {a} m by {b} m. How much fence goes around it?', str(2*(a+b)), f'2 × ({a} + {b}) = **{2*(a+b)}** meters.'), (f'What is the area of a triangle with base {2*a} and height {b}?', str(a*b), f'½ × {2*a} × {b} = **{a*b}**.'), (f'What is the area of a {a} by {b} rectangle?', str(a*b), f'{a} × {b} = **{a*b}**.')])
    if v == 9:
        p, i, y = r.choice([100, 200, 500, 1000, 2000]), r.choice([2, 4, 5, 10]), r.randint(2, 5)
        return (f'${p} earns {i}% simple interest a year. How much interest after {y} years?', money(p*i*y/100), f'{p} × {i/100:g} × {y} = **${money(p*i*y/100)}**.')
    if v == 10:
        a, b = r.randint(2, 9), r.randint(2, 9); g = math.gcd(a, a+b)
        return (f'A jar has {a} green and {b} yellow beads. What is the chance of picking a green one?', f'(?i){a//g}\\s*(?:/|out of|in)\\s*{(a+b)//g}|{a}\\s*(?:/|out of|in)\\s*{a+b}', f'{a} of the {a+b} beads are green, so the chance is **{a//g}/{(a+b)//g}**, or about {a/(a+b):.0%}.')
    if v == 11:
        a, d = r.randint(2, 9), r.randint(3, 12); b, c = r.randint(1, d-1), r.randint(1, d-1); g = math.gcd(b+c, d)
        t = str((b+c)//d) if (b+c) % d == 0 else f'{(b+c)//g}/{d//g}'
        return (f'What is {b}/{d} + {c}/{d}?', '(?s)'+re.escape(t), f'The bottoms match, so add the tops: {b} + {c} = {b+c}, which gives {b+c}/{d}'+(f' = **{t}**.' if t != f'{b+c}/{d}' else '. That is **'+t+'**.'))
    if v == 12:
        a, k = r.randint(2, 5), r.randint(2, 5); return (f'What is {a} to the power of {k}, minus {a}?', str(a**k-a), f'{a}^{k} = {a**k}, and {a**k} − {a} = **{a**k-a}**.')
    if v == 13:
        a, b = r.sample(range(20, 200, 10), 2); lo, hi = sorted((a, b))
        if (hi-lo)*100 % lo: hi = lo*2
        return (f'A price rises from ${lo} to ${hi}. What percent increase is that?', str((hi-lo)*100//lo), f'The rise is {hi-lo}, and {hi-lo} ÷ {lo} = **{(hi-lo)*100//lo}%**.')
    if v == 14:
        a, b, c = r.randint(2, 9), r.randint(2, 9), r.randint(2, 6)
        return (f'What is {a} + {b} × {c}?', str(a+b*c), f'Multiply first: {b} × {c} = {b*c}. Then {a} + {b*c} = **{a+b*c}**.')
    a = r.randint(2, 9); return (r.choice([f'How many minutes are in {a} and a half hours?', f'{a}.5 hours is how many minutes?']), str(a*60+30), f'{a} × 60 = {a*60}, plus 30 more is **{a*60+30}** minutes.')

KIN = [("wife's sister", 'sister-in-law'), ("husband's brother", 'brother-in-law'), ("husband's sister", 'sister-in-law'), ("wife's mother", 'mother-in-law'), ("husband's father", 'father-in-law'), ("son's wife", 'daughter-in-law'), ("daughter's husband", 'son-in-law'), ("father's brother", 'uncle'), ("mother's sister", 'aunt'), ("sister's son", 'nephew'), ("brother's daughter", 'niece'), ("aunt's son", 'cousin'), ("mother's father", 'grandfather'), ("father's mother", 'grandmother'), ("daughter's son", 'grandson')]
SAY = {'French': ['bonjour', 'merci', "s'il vous plaît", 'au revoir', 'bonne nuit'], 'Spanish': ['hola', 'gracias', 'por favor', 'adiós', 'buenas noches'], 'German': ['hallo', 'danke', 'bitte', 'auf Wiedersehen', 'gute Nacht'], 'Italian': ['ciao', 'grazie', 'per favore', 'arrivederci', 'buonanotte']}
def daily(r):
    """Easy everyday questions the untrained model already handles. They keep training from shaking them loose."""
    v = r.randrange(5)
    if v == 0:
        k, w = r.choice(KIN); return (r.choice(['What do I call my {}?', 'How is my {} related to me?', "what's the word for my {}"]).format(k), '(?i)\\b'+w, f'Your {k} is your **{w}**.')
    if v == 1:
        h, s = r.randint(1, 6), r.choice([20, 30, 40, 50, 60, 70, 80]); t = h*s+s//2
        return (r.choice([f'I drive {s} mph for {h}.5 hours. How far do I get?', f'A train goes {s} km/h for {h} and a half hours. How many km is that?']), str(t), f'{s} × {h}.5 = {s*h} + {s//2} = **{t}**.')
    if v == 2:
        l = r.choice(list(SAY)); i = r.randrange(5); e = ['hello', 'thank you', 'please', 'goodbye', 'good night'][i]
        return (r.choice(['How do I say {} in {}?', 'What is {} in {}?', 'translate {} to {}']).format(f'"{e}"', l), '(?i)'+re.escape(SAY[l][i]), f'"{e.capitalize()}" in {l} is **{SAY[l][i]}**.')
    if v == 3:
        n = r.choice(NAMES); a, q, w = r.choice([('adopted a dog', 'What breed is it?', 'what breed the dog is'), ('bought a house', 'How much did it cost?', 'how much the house cost'), ('ordered a sandwich', 'What was in it?', 'what was in the sandwich'), ('read a book', 'Who wrote it?', 'who wrote the book'), ('went on a trip', 'Where to?', 'where the trip was'), ('got a new phone', 'Which brand is it?', 'which brand the phone is')])
        return (f'{n} {a}. {q}', "(?i)n't|not|no ", f"You haven't said {w}, so I can't tell.")
    a, b = r.randint(20, 99), r.randint(3, 9); return (r.choice([f'In Python, what is {a} % {b}?', f'What is the remainder when {a} is divided by {b}?']), str(a % b), f'{a} = {b} × {a//b} + {a % b}, so the remainder is **{a % b}**.')

MORE = {f.__name__: f for f in (certain, ranking, where, turns, net, average, undo, rate, clock, lists, deduce, basics, trace, maths, daily)}

def right(gold, answer):
    if gold.startswith('(?'): return bool(re.search(gold, answer.replace('*', '')))
    t = answer.replace(',', '').replace('−', '-').strip(); low = t.lower()
    if gold == 'MISSING': return bool(re.search(r"not enough|isn't enough|not possible|cannot (?:be )?(?:determin|calculat|say|tell|know)|can't (?:be )?(?:determin|calculat|say|tell)|need(?:ed)? (?:to know|more)|not (?:given|provided|specified|stated|enough)|missing|don't know|do not know|unknown|depends|would (?:also )?need|insufficient|impossible to", low))
    if gold.startswith('WORDS'): return len(re.findall(r"[A-Za-z0-9'’-]+", answer)) == int(gold[5:])
    if gold in ('yes', 'no'):
        m = re.search(r'\b(yes|no)\b', low)
        if not m and gold == 'no': return bool(re.search(r'not necessarily|(?:could|can|must|need) ?not|does not have to|(?:is|be) (?:actually |also )?false|not true', low))
        return bool(m) and m.group(1) == gold
    bold = re.findall(r'\*\*(.+?)\*\*', t)
    if re.fullmatch(r'[\d.]+', gold):
        n = re.findall(r'\d+(?:\.\d+)?', bold[-1] if bold and re.search(r'\d', bold[-1]) else t)
        return bool(n) and float(gold) in ({float(n[-1])} | ({float(n[0])} if bold else set()))
    return bool(re.search(r'(?<![a-z])'+re.escape(gold.lower())+r'(?![a-z])', (bold[-1] if bold else t[-60:]).lower()))

def make(seed, per, only=None, wide=True):
    out, seen = [], set()
    for name, f in ({**BASE, **MORE} if wide else BASE).items():
        if only and name not in only: continue
        r, n = random.Random(f'{seed}-{name}'), 0
        for _ in range(per*50):
            q, g, w = f(r)
            if q in seen: continue
            seen.add(q); out.append((name, q, g, w)); n += 1
            if n == per: break
    return out

if __name__ == '__main__':
    for name, q, g, w in make('self', 60): assert right(g, w), (name, q, g, w)
    if sys.argv[1] == 'bench':
        json.dump([dict(cat=n, accept=g, turns=[q]) for n, q, g, w in make(sys.argv[2], int(sys.argv[3]), wide=sys.argv[2] != 'bench-A')], open(sys.argv[4], 'w'))
    else:
        rows, by = json.load(open(sys.argv[2])), collections.defaultdict(list)
        for x in rows: by[x['cat']].append(right(x['accept'], x['answer']))
        ok = sum(map(sum, by.values())); ms = sorted(x['totalMS'] for x in rows)
        print(f'{sys.argv[2]}: {ok}/{len(rows)} = {ok/len(rows):.1%} | median {ms[len(ms)//2]} ms | mean words {sum(len(x["answer"].split()) for x in rows)/len(rows):.0f}')
        print('  '+'  '.join(f'{k} {sum(v)}/{len(v)}' for k, v in sorted(by.items(), key=lambda z: sum(z[1])/len(z[1]))))
