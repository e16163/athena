from pathlib import Path
import random,json,sys
rng=random.Random(7811)
out=[]
def add(topic,question,answer):out.append([topic,str(answer),question.split('~')])
for j in range(4):
 a,b,c=rng.sample(range(3,25),3)
 add('equation',f'Solve for z: {b}(z - {c}) = {a*b}. Number only.',a+c)
 add('rank',f'I was ranked {b+30}. I climbed {c} spots. New position? Number only.',b+30-c)
 add('balance',f'I had {a+20} tickets, gave {b} and received {c}. How many remain? Number only.',a+20-b+c)
 add('order',f'Sort {a},-{c},{b},{a} in descending order. Commas without spaces. Nothing else.',','.join(map(str,sorted([a,-c,b,a],reverse=True))))
 add('index',f'Python: given items = [{c},{a},{b}], what is items[{j%3}]? Digits only.',[c,a,b][j%3])
for a,b,c in [('Luca','Greta','Pavel'),('Eve','Stan','Mo'),('Sal','Tomas','Kira'),('Pia','Hana','James')]:
 add('relations',f'{a} is faster than {b}. {c} is faster than {a}. Who is fastest? One word.',c)
 add('memory',f'The boat is named {b}.~Okay.~Actually the name is now {a}.~Got it.~What is the current name? One word.',a)
for a,b in [('Elena','hat'),('Uma','book'),('Hugo','train')]:
 add('grounding',f'{a} saw a {b}. What color was it? If unstated reply unknown. One word.','unknown')
assert len(out)==31
Path(sys.argv[1]).write_text(json.dumps(out))
