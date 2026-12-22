"""Second round. Broaden the training distribution with procedural supervised pairs."""
from pathlib import Path
import json,random,sys
d=Path(sys.argv[1])
source=Path(__file__).resolve().parents[1]
rng=random.Random(583)
def generate(train):
 rows=[]
 def add(cat,q,a):rows.append([cat,str(a),[q]])
 days='Monday Tuesday Wednesday Thursday Friday Saturday Sunday'.split()
 cardinal='north east south west'.split()
 for i in range(28 if train else 12):
  day=i%7; delay=1+i//7 if train else 5+i//7
  add('calendar',f'Today is {days[day]}. What day is {delay} days later? One word.' if train else f'It is {days[day]}. Which weekday is it after {delay} days? One word.',days[(day+delay)%7])
  a=rng.randrange(2,10);b=rng.randrange(2,10);x=rng.randrange(2,12)
  add('algebra',f'Solve {a}x - {b} = {a*x-b}. Digits only.' if train else f'What value of k makes {a}k - {b} equal {a*x-b}? Number only.',x)
  word=rng.choice('SHELL NORTH BOARD TOMATO DREAM PEAR LEMON FLOWER KITCHEN TRAIN TURTLE WOOL YELLOW DUCK STRAW AXE TOP TIDE POND COPPER AXIS SUMMER PLAIN GRAY'.split() if train else 'ROSE CRANE WHITE BLUE RAIN FRAME LAMP CLOCK TIME WIRE PURPLE SLATE'.split())
  add('case',f'Lowercase {word}. Output only the result.' if train else f'Convert {word} to lowercase. Result only.',word.lower())
  n=rng.randint(110,989)
  add('extract',f'Extract digits from Q{n}B. Digits only.' if train else f'Keep just the digits from F{n}R. Digits only.',n)
  v=rng.randint(2,10); w=rng.randint(1,7)
  add('math',f'How many pairs can be formed from {2*v} gloves? Number only.' if train else f'I have {2*v} mittens. How many complete pairs? Digits only.',v)
  add('code',f'Python: {v*w} // {w} returns what? Number only.' if train else f'What is the value of {v*w} // {w} in Python? One number.',v)
 for i in range(4):
  for turn,n in [('left',-1),('right',1)]:
   add('direction',f'Facing {cardinal[i]}, turn {turn}. Which direction now? One word.' if train else f'I am looking {cardinal[i]}. I pivot 90 degrees to my {turn}. Which way do I face? One word.',cardinal[(i+n)%4])
 geo=json.loads(Path('Knowledge.json').read_text())['geo']
 pairs=[(a,b) for a,b,*_ in geo if a.isalpha() and b.isalpha() and a!=b]
 rng2=random.Random(792);rng2.shuffle(pairs)
 for country,capital in (pairs[:32] if train else pairs[32:44]):
  add('geography',f'Which country has {capital} as its capital? One word.' if train else f'{capital} is the capital of what country? Name only.',country)
 return list({s[2][0]:s for s in rows}.values())
orig=json.loads((d.parent/'split0.json').read_text())
more=generate(True)
extra=generate(False)
seen={r[2][0] for r in orig+more}
assert not seen.intersection(r[2][0] for r in extra)
for i,data in enumerate([more,json.loads((d.parent/'split1.json').read_text()),extra]):
 (d/f'split{i}.json').write_text(json.dumps(data))
 print(i,len(data))
