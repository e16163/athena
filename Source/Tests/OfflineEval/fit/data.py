"""Generate training examples and disjoint generated evaluation scenarios."""
import json,random,sys,subprocess
from pathlib import Path
from collections import Counter
folder=Path(__file__).resolve().parent.parent
dest=Path(sys.argv[1])
def examples(split):
 rng=random.Random(102+split)
 rows=[]
 def put(cat,q,a):
  rows.append([cat,str(a),q.split('~')])
 if split==0:
  for name in ('dev','test'):
   for line in (folder/(name+'.txt')).read_text().splitlines():
    cat,a,q=line.split('|')
    put(cat,q,a)
 names=['Lani','Rami','Vera','Anya','Niko','Paolo','Mateo','Aria','Rina','Dan','Luke','Ben','Zuri','Kai','Mia','Ari','Beth','Rob','Finn','Freya','Ray','Tina','Jan','Wen']
 nms=names[:12] if split==0 else names[12:18] if split==1 else names[18:]
 for i in range(16 if not split else 4):
  a,b,c=rng.sample(nms,3)
  x,y,z=rng.sample(range(2,18),3)
  w=rng.choice(['bike','scarf','lamp','cup','jacket'])
  put('math',f'Solve {y}x + {z} = {x*y+z}. Number only.' if not split else f'Find n when {z} + {y}n = {x*y+z}. Digits only.',x)
  put('logic',f'{a} ranked ahead of {b} and {b} ahead of {c}. Who came last? One word.' if not split else f'{c} finished behind {a}. {b} beat {a}. Who finished first? Just the name.', c if not split else b)
  put('context',f'My {w} is called {a}.~Okay.~I renamed it {c}. Which name is current? Name only.' if not split else f'I named a project {b}.~Nice.~Now it is {a} instead.~OK.~What is the new name? One word.', c if not split else a)
  put('extract',f'{a} owns a {w}. Who owns it? One word.' if i%2 else f'{b} owns a {w}. What does it cost? If unstated reply unknown. One word.',a if i%2 else 'unknown')
  put('code',f'Python: [{x},{y},{z}][{i%3}] returns what? Number only.' if not split else f'In Python v=[{x}, {y}, {z}]. What is v[{i%3}]? Number only.',[x,y,z][i%3])
  put('count',f'A box contains {x+z} balls. I add {y} then remove {z}. Digits only.' if not split else f'How many coins remain if I start with {x+y}, spend {z} and receive 2? Number only.', x+y if not split else x+y-z+2)
  put('format',f'Sort {x},{y},{z} in increasing order. Commas without spaces. No other text.',','.join(map(str,sorted([x,y,z]))))
  put('logic',f'I am in position {x} and overtake one runner. What position now? Digits only.' if not split else f'I was ranked {x+20*split}. I dropped two places. New rank? Digits only.',x-1 if not split else x+20*split+2)
 if not split:
  rows.extend([['chat',a,[q]] for q,a in [
   ('hello!','Hey! How are you doing?'),('whats up','Hey! What’s on your mind?'),('I got accepted!','Congratulations! What did you get accepted to?'),('How is it going?','Going well, thanks! How about you?'),
   ('Can you see my phone battery level?','I can’t see your battery level.'),('Describe a vector in a sentence.','A vector has both magnitude and direction.')]])
 seen=set();unique=[]
 for r in rows:
  k=tuple(r[-1])
  if k not in seen:unique.append(r);seen.add(k)
 return unique
sets=[examples(i) for i in range(3)]
for i,rows in enumerate(sets):
 for other in sets[:i]:
  assert set(tuple(r[2]) for r in rows).isdisjoint(tuple(r[2]) for r in other)
 (dest/f'split{i}.json').write_text(json.dumps(rows))
 print(i,len(rows),Counter(x[0] for x in rows))
