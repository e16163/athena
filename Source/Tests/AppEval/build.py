"""Validate questions.txt and split it in half per category. Even rows are dev, odd rows are sealed."""
import json,re,collections
from pathlib import Path
here=Path(__file__).parent
sets={'dev':[],'sealed':[]};seen=collections.Counter()
for line in (here/'questions.txt').read_text().splitlines():
    if not line or line.startswith('#'):continue
    cat,rest=line.split('|',1)
    # The regex can contain | itself, so split on the last one.
    pattern,chat=rest.rsplit('|',1)
    re.compile(pattern)
    sets['sealed' if seen[cat]%2 else 'dev'].append(dict(cat=cat,accept=pattern,turns=chat.split('~')))
    seen[cat]+=1
for k,v in sets.items():
    (here/(k+'.json')).write_text(json.dumps(v,indent=1,ensure_ascii=False));print(k,len(v),dict(collections.Counter(x['cat'] for x in v)))
