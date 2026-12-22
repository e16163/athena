import json
from pathlib import Path
rows=[]
def add(k,a,q,*context):rows.append([k,str(a),[*context,q]])
for cat,lines in {
'knowledge':"""Reykjavik|Capital of Iceland
Seoul|Capital of South Korea
Peru|Country containing Machu Picchu
Nairobi|Capital of Kenya
Portugal|Country whose capital is Lisbon
Venus|Hottest planet in our solar system
Homer|Ancient poet traditionally credited with the Odyssey
Mercury|Metal liquid at room temperature with symbol Hg
Ottawa|Capital of Canada
Jupiter|Planet orbited by Europa
Bach|Surname of the composer of the Brandenburg Concertos
Darwin|Surname of the author of On the Origin of Species
Shakespeare|Surname of the playwright who wrote King Lear
Pacific|Ocean containing Guam, omit Ocean
Canberra|Capital of Australia
Mongolia|Country whose capital is Ulaanbaatar
oxygen|Gas released during photosynthesis
neutron|Electrically neutral particle in an atomic nucleus
ampere|SI base unit of electric current, full name
carbon|Element with atomic number 6""",
'language':"""mice|Plural of mouse
teeth|Plural of tooth
bought|Past tense of buy
written|Past participle of write
swam|Simple past tense of swim
leave|Opposite of arrive
shorter|Comparative of short
verde|Translate green to Spanish
chien|Translate dog into French
book|Translate libro from Spanish to English
milk|Translate Milch from German to English
cat|Translate gato from Spanish to English
agua|Translate water to Spanish
red|Translate rouge from French to English
children|Plural of child""",
'code':"""4|Python len(set('banana!'))
7|Python 23 // 3
9|Python 2 ** 3 + 1
3|Python 15 % 4
False|Python bool([])
True|Python 1 in [0,1]
e|Python 'peach'[1], omit quotes
8|Python sum([2, -1, 7])
5|Python len(range(1,11,2))
6|JavaScript [3,6,9][1]
string|JavaScript typeof '42', omit quotes
4|Java integer division 19/4
16|Python 1 << 4
0|Python min([9,0,3])
True|Python all([1,2,3])""",
'reasoning':"""Tuesday|If yesterday was Sunday, what day is tomorrow?
Thursday|Two days before Saturday is which day?
Mira|Mira is older than Jan. Jan is older than Al. Who is oldest?
Bo|Bo finished before Lin but after Sam. Who came second?
west|Facing south, turn right. Which direction are you facing?
north|Facing east, turn left. Which direction are you facing?
no|All zibs are gons. No gons are pink. Can a zib be pink?
no|All roses are flowers. Must all flowers be roses?
yes|Some dogs swim. Does at least one dog swim?
second|In a race I overtake the runner in second place. What position am I now, in words?
10|Five people shake hands once per pair. How many handshakes?
56|Continue 2, 6, 12, 20, 30, 42 using the pattern n(n+1)
9|How many edges does a triangular prism have?
6|How many faces does a cube have?
3|What is the rank of a 3 by 3 identity matrix?
0|What is the dot product of perpendicular nonzero vectors?
no|Can two parallel nonzero vectors form a basis of R2?
yes|Is the zero vector in every vector subspace?
4|How many entries does a 2 by 2 matrix have?
0|What is the determinant of a square matrix with two identical rows?"""}.items():
 for line in lines.splitlines():
  a,q=line.split('|')
  add(cat,a,q+'. Reply with just the result.' if cat=='code' else q+' Answer only.' if q.endswith('?') else q+'. Answer only.')
for k,a,b in [('bag','blue','gold'),('key','red','teal'),('tent','orange','purple'),('kite','pink','white'),('bike','silver','black')]:
 add('memory',a,f'What color was my {k} originally? One word.',f'My {k} was {a}. I painted it {b}.','Got it.')
 add('memory',b,f'Which color is my {k} now? One word.',f'My {k} was {a}. I painted it {b}.','Got it.')
for x,y,z in [(17,12,3),(26,19,8),(47,13,4),(63,24,5),(28,37,6)]:
 add('arithmetic',x*y,f'{x} * {y}')
 add('arithmetic',x+y*z,f'{x} + {y} * {z}')
 add('arithmetic',(x+y)*z,f'({x} + {y}) * {z}')
 add('prose',x+y-z,f'I had {x} pens, bought {y} and lost {z}. How many remain? Number only.')
 add('prose',x*z,f'{z} boxes each contain {x} books. Total books? Number only.')
 add('prose',y-z,f'There were {y} seats and {z} were taken. How many are free? Number only.')
assert len(rows)==110
Path(__file__).with_name('challenge.json').write_text(json.dumps(rows,indent=1))
