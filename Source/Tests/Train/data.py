"""Build training rows, all offline.
usage: data.py asks wiki.sqlite asks.json              everyday prompts for the current model to answer
       data.py pool SEED PER_SKILL wiki.sqlite pool.json   fresh problems for the current model to attempt
       data.py rows pool.json pool.out.json out_dir extra_pool.json|- asks.out.json...
rows keeps the model's own correct replies on skills it has mastered, and teaches written-out steps on the rest.
Its own prose skips steps, so learning from that on weak skills made it worse.
Everyday replies are repeated as they are, so training does not make the model forget them."""
import json, random, re, sqlite3, subprocess, sys
import skills
from pathlib import Path
here = Path(__file__).parent
WEAK = 'walk socks python work order sequence'.split()  # below 9/10 before training

def prompts(turns):
    js = 'const p=require("./Tutor.js"),d=JSON.parse(require("fs").readFileSync(0));console.log(JSON.stringify(d.map(t=>{const r=p(t.at(-1),t.slice(0,-1),true);return [r.rules,r.current,!!r.tool]})))'
    got = json.loads(subprocess.run(['node', '-e', js], input=json.dumps(turns), capture_output=True, text=True, check=True, cwd=here/'../..').stdout)
    def past(t): return ''.join(f'<|im_start|>user\n{x}<|im_end|>\n' if i % 2 == 0 else f'<|im_start|>assistant\n<think>\n\n</think>\n\n{x}<|im_end|>\n' for i, x in enumerate(t))
    return [None if tool else f'<|im_start|>system\n{rules}<|im_end|>\n{past(t[:-1])}<|im_start|>user\n{now}<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n' for t, (rules, now, tool) in zip(turns, got)]

def talks(n, r):
    """Conversations with a checkable last reply: remembering, using a correction, and saying when something was never mentioned."""
    N, out = skills.NAMES, []
    days, cities = 'Monday Tuesday Wednesday Thursday Friday Saturday Sunday'.split(), 'Lisbon Denver Oslo Austin Kyoto Perth Dublin Quito'.split()
    foods, pets = 'ramen tacos curry dumplings lasagna falafel'.split(), 'cat dog parrot rabbit turtle hamster'.split()
    small = [('How do I keep bread fresh?', 'Keep it in a sealed bag at room temperature, and freeze what you will not eat within a few days.'), ('Tell me a fun fact.', 'Honey can stay edible for a very long time because it holds so little water.'), ('What is 6 times 7?', '42.'), ('Any tips for sleeping better?', 'Keep a steady bedtime, make the room dark and cool, and put screens away an hour before bed.'), ('Suggest a movie genre for tonight.', 'A light comedy is an easy pick if you want to unwind.')]
    facts = [
        (lambda v: f'The {r.choice(["dinner", "meeting", "recital", "game"])} is on {v}.', days, 'What day is it on?', lambda v: f'It is on {v}.'),
        (lambda v: f'I am flying to {v} next month.', cities, 'Where am I flying?', lambda v: f'You are flying to {v}.'),
        (lambda v: f'My favorite food is {v}.', foods, 'What is my favorite food?', lambda v: f'Your favorite food is {v}.'),
        (lambda v: f'I just got a pet {v}.', pets, 'What kind of pet did I get?', lambda v: f'You got a {v}.'),
        (lambda v: f'My sister is called {v}.', N, "What is my sister's name?", lambda v: f'Your sister is called {v}.'),
        (lambda v: f'We need {v} chairs for the event.', [str(x) for x in range(8, 60)], 'How many chairs do we need?', lambda v: f'You need {v} chairs.')]
    missing = [('What is my dog called?', "You haven't told me your dog's name yet."), ('When is my birthday?', "You haven't mentioned your birthday yet."), ('What street do I live on?', "You haven't told me your address."), ('What did my boss say yesterday?', "You haven't told me what your boss said.")]
    while len(out) < n:
        say, values, ask, reply = r.choice(facts); a, b = r.sample(values, 2); t = [say(a), r.choice(['Got it.', 'Noted!', 'Sounds good. How can I help?', f'Got it: {a}.', f'{a}, noted. Do you need help with anything for it?'])]
        def chat(k):
            for q, w in r.sample(small, k): t.extend([q, w])
        if r.random() < .3:  # changes that need working out, or joining two facts
            h, m, k = r.randint(4, 8), r.choice([0, 15, 30]), r.choice([30, 45, 60, 90]); late = r.random() < .5
            e = h*60+m+(k if late else -k); what = r.choice(['Practice', 'Lunch', 'The call', 'The show']); f = lambda z: f'{z//60}:{z%60:02d} pm'
            if r.random() < .6:
                span = {30: 'half an hour', 45: '45 minutes', 60: 'an hour', 90: '90 minutes'}[k]
                out.append(([f'{what} is at {f(h*60+m)}.', 'Got it.', r.choice(['It got pushed back {}.', 'Push it back {}.', 'It is running {} later.', 'It was delayed by {}.'] if late else ['It got moved up {}.', 'Move it up {}.', 'It is now {} earlier.']).format(span), 'Thanks, noted.', f'What time is {what[0].lower()+what[1:]} now?'], f'{what} is now at **{f(e)}**, {span} {"later" if late else "earlier"} than {f(h*60+m)}.'))
            else:
                x, y = r.sample(N, 2); p, z, does = r.choice([('horse', 'parrot', 'can fly'), ('goldfish', 'dog', 'needs walks'), ('cat', 'cow', 'gives milk'), ('duck', 'cat', 'purrs')])
                out.append(([f'My {p} is called {x} and my {z} is called {y}.', 'Lovely names!', f'Which one {does}?'], f'{y}, your {z}.'))
            continue
        kind = r.random()
        if kind < .5:
            chat(r.choice([0, 0, 1])); t += [r.choice(['Sorry, it is {} now.', 'sorry its {} now', 'It changed to {}.', 'Scratch that, {}.', 'Actually, make that {}.', 'Correction: {}, not {}.', 'Wait, I meant {}.', "Oops, it's {} instead."]).format(b, a), r.choice(['Thanks, updated.', 'Got it, changed.', 'No problem.', f'Got it: {b}, not {a}.', f'No problem, {b} it is.'])]
            chat(r.choice([0, 1, 2])); out.append((t+[ask], reply(b)))
        elif kind < .8: chat(r.choice([1, 2, 3])); out.append((t+[ask], reply(a)))
        else: chat(r.choice([0, 1])); q, w = r.choice(missing); out.append((t+[q], w))
    return out

if sys.argv[1] == 'asks':
    db, r = sqlite3.connect(f'file:{sys.argv[2]}?mode=ro', uri=True), random.Random(11)
    topics = [t for t, in db.execute("select title from page where links>150 and title not glob '*[0-9(,:]*' order by title")]
    r.shuffle(topics)
    forms = ['What is {}?', 'Explain {} in simple terms.', 'tell me about {}', 'Why is {} important?', 'Give me three quick facts about {}.', 'what should i know about {}', 'Write a short paragraph about {}.', 'How would you explain {} to a child?']
    life = [a.format(b) for a in ('Write a short, friendly email to {}.', 'Help me think through how to talk to {}.', 'Write a thank you note to {}.') for b in ('my landlord about a leaking tap', 'a coworker who covered my shift', 'my teacher about a late project', 'a neighbor about loud music', 'a friend who is moving away', 'a customer whose order is late')]
    life += [a.format(b) for a in ('Give me ideas for {}.', 'Make a simple plan for {}.', 'What are common mistakes with {}?') for b in ('a rainy weekend', 'learning guitar', 'saving money', 'a small garden', 'running a first 5k', 'a birthday on a budget', 'studying for finals', 'packing for a camping trip', 'better sleep', 'cooking for one')]
    life += [f'Write a Python function that {x}.' for x in ('returns the median of a list', 'removes duplicates but keeps order', 'counts vowels in a string', 'checks if a year is a leap year', 'transposes a matrix', 'finds the longest word in a sentence', 'returns the nth Fibonacci number', 'converts Celsius to Fahrenheit', 'sums the digits of an integer', 'checks if a string is a palindrome', 'chunks a list into pieces of size k', 'finds the two largest numbers in a list', 'compresses a string with run lengths', 'computes the greatest common divisor', 'parses a query string into a dict', 'reads a CSV string into a list of dicts')]
    life += [f'How do you say "{x}" in {l}?' for x in ('where is the train station', 'thank you very much', 'I would like a coffee', 'see you tomorrow') for l in ('Spanish', 'French', 'German', 'Italian')]
    life += ['hi', 'hey hows it going', 'thanks!', 'im bored', 'im feeling stressed about work', 'tell me a joke', 'good morning', 'who are you', 'what can you do', 'i had a rough day', 'write a haiku about autumn', 'write a two sentence scary story', 'can you help me with something', 'lol', 'i got the job!!']
    asks = [r.choice(forms).format(t) for t in topics[:320]]+life
    json.dump([dict(cat='anchor', accept='.', turns=[q]) for q in dict.fromkeys(asks)], open(sys.argv[3], 'w')); print(len(asks))
elif sys.argv[1] == 'short':  # short lines for the model to write; 'count' then labels each with its true length
    db, r = sqlite3.connect(f'file:{sys.argv[2]}?mode=ro', uri=True), random.Random(17)
    topics = [t for t, in db.execute("select title from page where links>200 and title not glob '*[0-9(,:]*' order by title")]; r.shuffle(topics)
    kinds = ['a coffee cart', 'a dog groomer', 'a flower stall', 'a gym', 'a bookstore', 'a bakery', 'a car wash', 'a toy shop', 'a barber', 'a pizza place', 'a surf school', 'a plant nursery']
    asks = [r.choice(['Write a very short sentence about {}.', 'Say something about {} in one short sentence.', 'Write one simple sentence about {}, under ten words.']).format(t) for t in topics[:330]]
    asks += [f'Write a {n} slogan for {k}. Reply with only the slogan.' for k in kinds for n in ('short', 'very short', 'punchy', 'funny')]
    json.dump([dict(cat='short', accept='.', turns=[q]) for q in asks], open(sys.argv[3], 'w')); print(len(asks))
elif sys.argv[1] == 'count':
    r, out = random.Random(18), []
    for x in json.load(open(sys.argv[2])):
        a, q = x['answer'].replace('*', '').strip().strip('"“”'), x['turns'][0]; k = len(re.findall(r"[A-Za-z0-9'’-]+", a))
        if '\n' in a or not 2 <= k <= 12 or re.search(r'[.!?] +[A-Z]', a): continue
        t = re.search(r'(?:about|for) (.*?)(?: in one short sentence|, under ten words)?\.', q).group(1); w = {2: 'two', 3: 'three', 4: 'four', 5: 'five', 6: 'six', 7: 'seven', 8: 'eight', 9: 'nine', 10: 'ten', 11: 'eleven', 12: 'twelve'}[k]; n = r.choice([str(k), w])
        forms = [f'Write a slogan for {t} using {n} words.', f'{n}-word slogan for {t}, just the slogan', f'Slogan for {t}. Exactly {n} words.'] if 'slogan' in q else [f'Write a sentence about {t} that is exactly {n} words long.', f'Sum up {t} in exactly {n} words.', f'{n} words about {t}, only the sentence please', f'Reply with one {n}-word sentence about {t}.']
        out.append(dict(turns=[r.choice(forms)], answer=a))
    json.dump(out, open(sys.argv[3], 'w')); print(len(out), 'counted lines')
elif sys.argv[1] == 'pool':
    seed, per = sys.argv[2], int(sys.argv[3])
    bench = set(re.findall(r"[a-z]{6,}", (here/'skills.py').read_text()))
    skills.WORDS = [w for w in open('/usr/share/dict/words').read().split() if re.fullmatch('[a-z]{4,9}', w) and w not in bench]
    r = random.Random(seed)
    # Reworded forms, so the skill is learned rather than one sentence pattern.
    REWORD = [
        (r'^Spell the word "(\w+)" backwards\.$', ['Reverse the letters in {0}.', 'What is {0} spelled backwards?', 'how do you write "{0}" in reverse', 'Give me the reverse of the word {0}.', 'Write {0} backwards']),
        (r'^What is the (\w+) letter of the word "(\w+)"\?$', ['In "{1}", what is the {0} letter?', 'Which letter is {0} in {1}?', 'tell me the {0} letter of {1}', 'Look at the word {1}. What letter is in the {0} position?']),
        (r'^What number comes next: (.*), \?$', ['Continue the pattern: {0}', '{0}, ... what is next?', 'Find the next number in the sequence {0}.', 'Which number follows {0}?']),
        (r'^From this list, add up only the even numbers greater than (\d+): (.*)\.$', ['Numbers: {1}. Sum the even ones above {0}.', 'Take {1}. Ignore odd numbers and anything {0} or below. What is the total of the rest?', 'What do the even numbers over {0} in this list add up to? {1}']),
        (r'^A drawer holds many (.*) socks\. In the dark, how many must you take to be certain of (.*)\?$', ['There are lots of {0} socks in a dark drawer. What is the fewest I can grab and be sure of {1}?', 'Without looking, how many socks do I need to pull from a drawer full of {0} ones to guarantee {1}?']),
        (r'^I walk (\d+) blocks north, (\d+) blocks east, (\d+) blocks south and (\d+) blocks west\..*$', ['Starting at home, I go {0} blocks north, {1} east, {2} south, {3} west. How many blocks is the walk home along the streets?', 'A courier rides {0} blocks north, then {1} blocks east, then {2} blocks south, then {3} blocks west. How many blocks from the start is that, following streets?']),
        (r'^(\w+) can (.*) in (\d+) hours and (\w+) can do it in (\d+) hours\..*$', ['{0} takes {2} hours to {1}. {3} takes {4} hours. How long if they do it together?', 'If {0} needs {2} hours to {1} and {3} needs {4}, how many hours would they need as a team?']),
    ]
    def reword(q):
        for pattern, forms in REWORD:
            m = re.match(pattern, q)
            if m and r.random() < .7: return r.choice(forms).format(*m.groups())
        return q
    def counted(n):
        """Real sentences whose length is known, for replies with an exact word count."""
        db, got = sqlite3.connect(f'file:{sys.argv[4]}?mode=ro', uri=True), []
        rows = db.execute("select part.title, body from part join page using(title) where lead and links>60 order by part.id").fetchall(); r.shuffle(rows)
        for title, body in rows:
            if not re.fullmatch('[A-Za-z ]{3,24}', title): continue
            for x in re.split(r'(?<=[a-z][.!?])\s+(?=[A-Z])', body)[:4]:
                k = len(x.split())
                if 3 <= k <= 12 and re.fullmatch(r"[A-Z][A-Za-z', ]+\.", x) and title.lower() in x.lower():
                    got.append((r.choice(['Write one sentence about {} with exactly {} words.', 'Describe {} in exactly {} words.', 'Tell me about {} in {} words, no more and no less.', 'Give me a {1}-word sentence about {0}.']).format(title, k), x)); break
            if len(got) == n: return got
        return got
    def casual(q):
        if r.random() < .25: q = q[0].lower()+q[1:]
        if r.random() < .15: q = q.rstrip('?.')
        return r.choice(['', '', '', '', 'Quick question: ', 'Can you help? ', 'hey, '])+q
    # Generators can repeat a benchmark question by chance. Never train on one.
    words, skills.WORDS = skills.WORDS, []
    banned = {q for a in (('bench-A', 10, None, False), ('bench-B', 6), ('bench-C', 10), ('bench-D', 10)) for _, q, _, _ in skills.make(*a)}
    skills.WORDS = words
    made = [(n, casual(reword(q)) if n not in ('python', 'lists', 'trace') else q, g, w) for n, q, g, w in skills.make(seed, per)+skills.make(seed+'+', per//2, WEAK) if n not in ('words', 'nth', 'reverse') and q not in banned]
    made += [(n, casual(q), g, w) for n, q, g, w in skills.make(seed+'m', per*4, ['maths'])+skills.make(seed+'d', per*3, ['daily']) if q not in banned]
    made += [('words', q, 'WORDS'+str(len(a.split())), a) for q, a in counted(per)]
    json.dump([dict(cat=n, accept=g, turns=[q], worked=w) for n, q, g, w in made], open(sys.argv[5], 'w')); print(len(made))
else:
    pool, tried, out = json.load(open(sys.argv[2])), json.load(open(sys.argv[3])), Path(sys.argv[4]); out.mkdir(parents=True, exist_ok=True)
    made, own, marks = [], 0, {}
    for x, y in zip(pool, tried): marks.setdefault(x['cat'], []).append(skills.right(x['accept'], y['answer']))
    strong = {k for k, v in marks.items() if sum(v)/len(v) >= .95}; print('mastered:', sorted(strong))
    for x, y in zip(pool, tried, strict=True):
        assert x['turns'] == y['turns']
        good = x['cat'] in strong and skills.right(x['accept'], y['answer']) and len(y['answer']) < 700 and not re.search(r'\b(?:wait|actually|let me re|correction)\b', y['answer'], re.I)
        own += good; made.append((x['turns'], y['answer'] if good else x['worked']))
    if sys.argv[5] != '-': made += [(x['turns'], x['worked']) for x in json.load(open(sys.argv[5])) if x['cat'] not in strong]
    for f in sys.argv[6:]: made += [(x['turns'], x['answer']) for x in json.load(open(f)) if len(x['answer']) < 1800]
    r = random.Random(5); made += talks(500, r)
    rows = [dict(prompt=p, answer=a) for p, (_, a) in zip(prompts([q for q, _ in made]), made) if p and a]
    r.shuffle(rows); cut = 48
    json.dump(rows[cut:], open(out/'train.json', 'w')); json.dump(rows[:cut], open(out/'valid.json', 'w'))
    print(len(rows), 'rows;', own, 'of', len(pool), 'problems use the model\'s own correct reply')
