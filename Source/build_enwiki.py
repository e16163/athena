"""Developer-only. Pulls openings, fact boxes and section starts out of a full English Wikipedia dump.
usage: build_enwiki.py dump.xml.bz2 stage.sqlite [pages]   follows the dump while it is still downloading
       build_enwiki.py deep dump.xml.bz2 packed.sqlite deep.sqlite   whole articles for the most popular pages
       build_enwiki.py pack stage.sqlite wiki.sqlite [full,medium,short] [deep.sqlite]   the file the app ships
       build_enwiki.py records wiki.sqlite   adds the table of records to it"""
import array, bz2, collections, heapq, html, itertools, lzma, math, multiprocessing, os, re, sqlite3, sys, time, zlib
from build_wiki import clean, plain

SLOTS = 1 << 26   # link counts by hashed title: 256 MB instead of several GB of names
SKIP = re.compile(r'image|caption|logo|alt$|_alt|map|coord|latd|longd|width|size|style|colou?r|website|url|footnote|module|embed|signature|pushpin|flag|seal|icon|ref|^name$|native_name|honorific|module|upright|blank|_note|title$|file|iso|postal|area_code|timezone|utc|governing|^type$|below|above|header|bodyclass|label', re.I)

DULL = re.compile(r'^(?:area|unit|pop(?:ulation)? (?:density|as of|est|footnote|blank|rank)|population (?:density|as of|est|footnote|blank|rank)|established (?:title|date)|leader (?:title|name)|subdivision|parts|term (?:start|end)|predecessor|successor|elevation ft|coor|gridref|os grid|dim|mapframe|years?\d|caps|goals|statleague|stat\d|medal|updated|allegiance|serviceyears|birth name|former names?|native lang|years active)', re.I)
DRY = re.compile(r'^Lists? of|^\d|\b(?:1[5-9]|20)\d\d\b|season\b|discography|filmography|Township|\bat the \d|constituency|\bRoute \d|Championships?\b|squads?$|electoral district|results$|National Register', re.I)
NEW = time.strftime("%Y")  # Pages about this year have few links yet, and are what people ask about.

def slot(title): return zlib.crc32(title.encode())*2654435761 % (1 << 32) % SLOTS

def value(v):
    """One fact-box value as plain words. Keeps names inside list, marriage and date templates."""
    v = re.sub(r'<!--.*?-->|<ref[^>/]*/>|<ref.*?(?:</ref>|$)', '', v, flags=re.S)
    v = re.sub(r'<br ?/?>|\n\s*\*+', '; ', v)
    v = re.sub(r'\[\[(?:[^\[\]|]*\|)?([^\[\]|]*)\]\]', r'\1', v)
    def t(m):
        p = [x.strip() for x in m[1].split('|')]; name = p[0].lower(); a = [x for x in p[1:] if x and not re.match(r'\w+ ?=', x)]
        if name.startswith(('birth', 'death', 'start date', 'end date', 'film date', 'bda', 'dda')):
            n = [x for x in a if x.isdigit()][:3]; return '-'.join(n)
        if name in ('marriage', 'married'): return a[0]+(' (married '+a[1]+(' to '+a[2] if len(a) > 2 else '')+')' if len(a) > 1 else '') if a else ''
        if name in ('convert', 'cvt'): return ' '.join(a[:2])
        if name in ('height', 'weight', 'infobox person/height', 'infobox person/weight'): return ' '.join(x.split('=')[1].strip()+' '+x.split('=')[0].strip() for x in p[1:] if re.match(r'(?:ft|in|m|cm|kg|lbs?|st) *= *[\d.]', x))
        if name.startswith(('ubl', 'unbulleted', 'plainlist', 'flatlist', 'hlist', 'ublist', 'plain list')): return '; '.join(a)
        # {{NFL Year|2000|2019}} and {{nbay|2009|end}}: the season a player left was dropped.
        if a and re.search(r'year$|^(?:nfl|afl|nba|wnba|nhl|mlb|aba|by|cfb|cbb)y?$', name) and re.fullmatch(r'(?:\d{4}|present)', a[0], re.I):
            return str(int(a[0])+1) if 'end' in a[1:] and a[0].isdigit() else '–'.join(x for x in a[:2] if re.fullmatch(r'\d{4}|present', x, re.I))
        if name.startswith(('nowrap', 'small', 'circa', 'c.', 'lang', 'nobr', 'us$', 'usd', 'abbr')): return a[-1 if name.startswith('lang') else 0] if a else ''
        return ''
    for _ in range(4):
        n = re.sub(r'\{\{([^{}]*)\}\}', t, v)
        if n == v: break
        v = n
    v = re.sub(r"<[^>]+>|'''?|&nbsp;|\{\{|\}\}|\[\[|\]\]", ' ', v)
    return re.sub(r'\s*;[\s;]*', '; ', re.sub(r'\s+', ' ', v)).strip(' ;,|*')

def stints(parts):
    """years1 and team1 sit in separate slots, so LeBron's teams lost their years. Join them into one line."""
    box = {k.strip().lower().replace('_', ''): v for k, eq, v in (p.partition('=') for p in parts) if eq}
    out, used = [], set()
    for team, years, name in (('team', 'years', 'teams'), ('clubs', 'years', 'clubs'), ('nationalteam', 'nationalyears', 'national teams')):
        said = []
        for n in range(1, 26):
            v = value(box.get(f'{team}{n}', ''))
            if v: used |= {f'{team}{n}', f'{years}{n}'}; y = value(box.get(f'{years}{n}', '')); said.append(f'{v} ({y})' if y else v)
        if said: out.append(f'{name}: '+'; '.join(said)[:600])
    return out, used

def facts(text, room=900):
    m = re.search(r'\{\{\s*(?:infobox|taxobox|speciesbox|chembox|drugbox)', text[:30000], re.I)
    if not m: return ''
    depth, i, start = 0, m.start(), m.start()
    for x in re.finditer(r'\{\{|\}\}|\[\[|\]\]|\|', text[start:start+80000]):
        k = x.group()
        if k in ('{{', '[['): depth += 1
        elif k in ('}}', ']]'):
            depth -= 1
            if depth == 0: i = start+x.start(); break
    else: return ''
    box, parts, depth, last = text[start+2:i], [], 0, 0
    for x in re.finditer(r'\{\{|\}\}|\[\[|\]\]|\|', box):
        k = x.group()
        if k in ('{{', '[['): depth += 1
        elif k in ('}}', ']]'): depth -= 1
        elif depth == 0: parts.append(box[last:x.start()]); last = x.end()
    parts.append(box[last:]); out, used = stints(parts[1:]); size = sum(map(len, out))
    for p in parts[1:]:
        k, eq, v = p.partition('=')
        k = k.strip()
        if k.lower().replace('_', '') in used: continue
        if not eq or not v.strip() or SKIP.search(k): continue
        v = value(v)[:160]
        # A single digit is a real value: height ft: 6.
        if len(v) < 2 and not v.isdigit() or v.lower() in ('yes', 'no', 'n/a', 'none'): continue
        line = k.replace('_', ' ')+': '+v
        if size+len(line) > room: break
        out.append(line); size += len(line)
    return ' | '.join(out)

def work(raw):
    raw = raw.decode('utf-8', 'replace')
    m = re.search(r'<title>(.*?)</title>\s*<ns>0</ns>', raw)
    if not m: return None
    title = html.unescape(m[1]); r = re.search(r'<redirect title="(.*?)"', raw)
    if r: return title, html.unescape(r[1]), None, None, None, None
    b = raw.find('<text'); text = html.unescape(raw[raw.find('>', b)+1:raw.rfind('</text>')])
    links = array.array('I', {slot(x[:1].upper()+x[1:]) for x in (y.strip().replace('_', ' ') for y in re.findall(r'\[\[([^\[\]|#:]+)', text[:60000])) if x}).tobytes()
    if re.search(r'\{\{\s*(?:[^{}|]*disambig|dab\b|hndis|geodis|set index|surname|given name)', text[-3000:], re.I): return title, None, None, None, None, links
    text = re.sub(r'\{\{\s*(?:snd|spnd|spaced ndash|ndash|spndash|–)\s*\}\}', ' – ', re.sub(r'&nbsp;|\{\{\s*(?:nbsp|space|thinsp|nnbsp)\s*\}\}', ' ', text), flags=re.I)
    body = clean(re.sub(r'\n==+ *(?:references|see also|external links|notes|sources|further reading|bibliography|citations) *==+.*', '', text[:120000], flags=re.S | re.I))
    head = re.search(r'\n[A-Z][^\n:]{1,60}: ', body)
    cut = head.start() if head else len(body)
    lead = body[:cut]
    if cut > 1800: lead = lead[:max(400, lead.rfind('. ', 0, 1800)+1)]
    more, size = [], 0
    if len(text) > 6000:
        for s in re.split(r'\n(?=[A-Z][^\n:]{1,60}: )', body[len(lead):]):
            s = s.strip().replace('\n', ' ')[:600]
            if len(s) > 80 and size < 6000: more.append(s); size += len(s)
    if len(lead) < 30: return title, None, None, None, None, links
    z = lambda s: zlib.compress(s.encode(), 1)
    return title, None, z(lead.replace('\n', ' ')), facts(text), z('\n'.join(more)) if more else None, links

def pages(path):
    d, buf, idle = bz2.BZ2Decompressor(), b'', 0
    with open(path, 'rb') as f:
        while True:
            c = f.read(1 << 20)
            if not c:
                if os.path.exists(path+'.done') or idle > 900: return
                idle += 1; time.sleep(2); continue
            idle = 0; buf += d.decompress(c)
            *done, buf = buf.split(b'</page>')
            yield from done

GREEK = dict(zip('alpha beta gamma delta epsilon varepsilon zeta eta theta iota kappa lambda mu nu xi pi rho sigma tau phi varphi chi psi omega Gamma Delta Theta Lambda Pi Sigma Phi Psi Omega'.split(), 'α β γ δ ε ε ζ η θ ι κ λ μ ν ξ π ρ σ τ φ φ χ ψ ω Γ Δ Θ Λ Π Σ Φ Ψ Ω'.split()))
MATH = dict(GREEK, times='×', cdot='·', pm='±', mp='∓', le='≤', leq='≤', ge='≥', geq='≥', ne='≠', neq='≠', approx='≈', sim='~', infty='∞', int='∫', sum='Σ', prod='Π', partial='∂', nabla='∇', to='→', rightarrow='→', Rightarrow='⇒', cdots='...', ldots='...', dots='...', equiv='≡', propto='∝', hbar='ħ', circ='°', quad=' ', qquad=' ', div='÷')
def latex(x):
    """One formula as plain text: \\frac{1}{2}mv^{2} becomes (1/2)mv^2. The first pass dropped every formula."""
    x = html.unescape(x)
    if '\\begin' in x or len(x) > 260: return ' '
    x = re.sub(r'\\(?:left|right|big|Big|bigg|displaystyle|textstyle|limits|,|;|!|:)(?![a-zA-Z])', ' ', x)
    for _ in range(4):
        x = re.sub(r'\\(?:text|mathrm|mathbf|mathit|mathsf|mathbb|mathcal|boldsymbol|operatorname|vec|hat|bar|overline|ce|textbf|textit|rm|bf)\*?\s*\{([^{}]*)\}', r'\1', x)
        x = re.sub(r'\\sqrt\s*\{([^{}]*)\}', r'√(\1)', x)
        x = re.sub(r'\\[dt]?frac\s*\{([^{}]*)\}\s*\{([^{}]*)\}', lambda m: '('+'/'.join(y if re.fullmatch(r'\s*[\w.√α-ωΑ-Ω]+\s*', y) else '('+y.strip()+')' for y in m.groups())+')', x)
        x = re.sub(r'([\^_])\s*\{\s*([^{}\s]{1,2})\s*\}', r'\1\2', x)
        x = re.sub(r'([\^_])\s*\{([^{}]*)\}', r'\1(\2)', x)
    x = re.sub(r'\\([a-zA-Z]+)', lambda m: MATH.get(m[1], m[1]+' ' if m[1] in ('sin', 'cos', 'tan', 'log', 'ln', 'exp', 'lim', 'max', 'min') else ' '), x)
    return ' '+re.sub(r'\s+', ' ', re.sub(r'[{}\\]', '', x)).strip()+' '
def formula(m):
    p = [x.strip() for x in m[1].split('|')]; name = p[0].lower(); a = [re.sub(r'^\d ?= ?', '', x) for x in p[1:] if x and not re.match(r'[a-z]+ ?=', x)]
    if not a: return m[0]
    if name in ('chem', 'chem2', 'ce'): return ''.join(a).replace('->', ' → ').replace('_', '')
    if name in ('math', 'mvar', 'big', 'math2', 'bigmath', 'mathcal', 'tmath'): return a[0] if name != 'tmath' else latex(a[0])
    if name in ('sup', 'su'): return '^'+a[0]
    if name == 'sub': return a[0]
    if name in ('sfrac', 'frac'): return '('+a[0]+'/'+a[1]+')' if len(a) == 2 else a[0]+' '+a[1]+'/'+a[2] if len(a) == 3 else '1/'+a[0]
    if name in ('sqrt', 'radic'): return '√('+a[0]+')'
    if name in ('convert', 'cvt'):
        if len(a) > 3 and a[1] in ('to', '-', '–', 'and', 'by', 'x', 'or', 'to(-)'): return a[0]+' '+a[1]+' '+a[2]+' '+a[3]
        if len(a) > 3 and a[1] in ('ft', 'lb', 'st') and a[3] in ('in', 'oz', 'lb'): return ' '.join(a[:4])
        return ' '.join(a[:2])
    if name == 'val':
        u = re.search(r'\|\s*(?:u|ul|p)\s*=\s*([^|]*)', m[1]); e = re.search(r'\|\s*e\s*=\s*([^|]*)', m[1])
        return a[0]+(' × 10^'+e[1].strip() if e else '')+(' '+u[1].strip() if u else '')
    return m[0]
def formulas(text):
    text = re.sub(r'<(?:math|chem|ce)\b[^>/]*>(.*?)</(?:math|chem|ce)>', lambda m: latex(m[1]), text, flags=re.S | re.I)
    text = re.sub(r'<sup>([^<>{}]{1,12})</sup>', r'^\1', re.sub(r'<sub>([^<>{}]{1,12})</sub>', r'\1', text))
    for _ in range(3): text = re.sub(r'\{\{((?:chem2?|ce|math2?|mvar|big|bigmath|tmath|sup|sub|sfrac|frac|sqrt|radic|val|convert|cvt)\s*\|[^{}]*)\}\}', formula, text, flags=re.I)
    return text

def deep(title, text):
    """The whole cleaned article, for pages people ask about most. The first pass keeps only the start of each section."""
    text = re.sub(r'\{\{\s*(?:snd|spnd|spaced ndash|ndash|spndash|–)\s*\}\}', ' – ', re.sub(r'&nbsp;|\{\{\s*(?:nbsp|space|thinsp|nnbsp)\s*\}\}', ' ', text), flags=re.I)
    text = formulas(text)
    return zlib.compress(clean(re.sub(r'\n==+ *(?:references|see also|external links|notes|sources|further reading|bibliography|citations) *==+.*', '', text[:400000], flags=re.S | re.I)).encode(), 6)

MAGIC, END = 0x314159265359, 0x177245385090
FIND = [(MAGIC >> k & ((1 << 40)-1)).to_bytes(5, 'big') for k in range(8)]
def starts(data):
    """Bit offsets of bzip2 blocks. They begin at any bit, so look for the magic number at all eight shifts."""
    out = []
    for k, f in enumerate(FIND):
        i = data.find(f, 1)
        while i > 0:
            # The five whole bytes sit one byte after the block's first bit.
            if int.from_bytes(data[i-1:i+7], 'big') >> (16-k) & ((1 << 48)-1) == MAGIC: out.append((i-1)*8+k)
            i = data.find(f, i+1)
    return sorted(out)
def slice_(job):
    path, a, b, popular = job[0], job[1], job[2], POPULAR
    with open(path, 'rb') as f: f.seek(a); data = f.read(b-a+6_000_000)
    at, text, done = starts(data), [], []
    for x, y in zip(at, at[1:]):
        past = x >= (b-a)*8
        n = y-x; raw = int.from_bytes(data[x//8:(y+7)//8], 'big') >> (-y % 8) & ((1 << n)-1)
        whole = ((raw << 48 | END) << 32) | (raw >> (n-80) & 0xffffffff); size = n+80; pad = -size % 8
        try: block = bz2.decompress(b'BZh9'+(whole << pad).to_bytes((size+pad)//8, 'big'))
        except OSError: continue
        text.append(block)
        if past and b'</page>' in block: break
    text = b''.join(text); end = None
    for p in text.split(b'</page>')[0 if a == 0 else 1:-1]:
        i = p.find(b'<title>')
        if i < 0: continue
        t = html.unescape(p[i+7:p.find(b'</title>', i)].decode()); rank = popular.get(t)
        if rank and (rank <= 60000 or len(p) > 40000 or b'&lt;math' in p or b'{{chem' in p) and b'<redirect ' not in p[:600]:
            k = p.find(b'>', p.find(b'<text'))+1
            raw = html.unescape(p[k:p.rfind(b'</text>')].decode('utf-8', 'ignore'))
            done.append((t, deep(t, raw), zlib.compress(facts(formulas(raw[:60000]), 3000).encode(), 1)))
    return done

def load(packed):
    global POPULAR
    os.nice(5); POPULAR = dict((t, i) for i, t in sqlite3.connect(packed).execute('select id, title from page where id <= 300000'))
def rescan(path, packed, out, limit=0):
    if os.path.exists(out): os.remove(out)
    db = sqlite3.connect(out); db.executescript('pragma journal_mode=off; pragma synchronous=off; create table deep(title text primary key, body blob, box blob)')
    size, step, n, start = int(limit) or os.path.getsize(path), 48_000_000, 0, time.time()
    with multiprocessing.Pool(6, load, (packed,)) as pool:
        for k, r in enumerate(pool.imap_unordered(slice_, [(path, a, min(a+step, size)) + (0,) for a in range(0, size, step)])):
            db.executemany('insert or replace into deep values(?,?,?)', r); n += len(r); db.commit()
            if k % 20 == 0: print(k, 'of', size//step, n, round(time.time()-start), 's', flush=True)
    print('done', n, round(time.time()-start), 's')

def squeeze(records): return lzma.compress(b'\0'.join(records), lzma.FORMAT_XZ, check=lzma.CHECK_CRC32, preset=6)

def cut(t, n):
    """Whole sentences up to n characters."""
    if len(t) <= n: return t
    i = t.rfind('. ', 60, n)
    return t[:i+1] if i > 0 else t[:n]

NAME = re.compile(r"(?<![.!?:] )(?<!^)\b[A-Z][\w'’-]+(?: (?:(?:of|the|de|van|von) )?[A-Z][\w'’-]+)*|\b\d[\d,.]*\d\b|\b\d\b")
LIFE = re.compile(r'\b(?:high school|attended|graduat\w+|dropped out|married|wife|husband|spouse|proposed to|engaged to|girlfriend|boyfriend|sisters?|brothers?|siblings|children|weigh\w*|\d+ pounds|net worth|top \d+|killed|died (?:of|from|in))\b', re.I)
ASKED = re.compile(r'\b(?:school|university|college|graduated|dropped out|married|divorced|children|siblings|parents|founded|invented|net worth|highest|largest|only|record|top \d+|\d+(?:st|nd|rd|th)|first|second|third|fourth|fifth|sixth|seventh|never|total of)\b', re.I)
def dense(body, have, budget):
    """The sentences that cover the most names and numbers for their length. Names the article repeats count for more."""
    lines, head = [], ''
    for para in body.split('\n'):
        para = para.strip()
        if 0 < len(para) < 60 and para[-1:] not in '.!?"': head = para; continue
        for x in re.split(r'(?<=[a-z0-9)"’\'][.!?]) (?=[A-Z"])', para):
            if 40 < len(x) < 420 and x not in have and not re.search(r'\[\[|\|thumb|(?:File|Image):', x): lines.append((len(lines), head, x, set(NAME.findall(x))))
    seen = collections.Counter(n for l in lines for n in l[3])
    known = {n for n in seen if n in have}
    # People ask about school, family, records and how many, so those sentences are kept first.
    gain = lambda l: (sum(math.log(1.6+seen[n]) for n in l[3] if n not in known)+(4 if LIFE.search(l[2]) else 1.5 if ASKED.search(l[2]) else 0))/(len(l[2])+45)
    heap = [(-gain(l), l[0]) for l in lines]; heapq.heapify(heap); keep, size = [], 0
    while heap and size < budget:
        g, i = heapq.heappop(heap); now = -gain(lines[i])
        if now > g+1e-9 and heap and now > heap[0][0]: heapq.heappush(heap, (now, i)); continue
        if now > -.004: break
        keep.append(i); known |= lines[i][3]; size += len(lines[i][2])+1
    out, last = [], None
    for i in sorted(keep):
        _, h, x, _ = lines[i]
        out.append(x if h == last or not h else h+': '+x); last = h
    return '\n'.join(out)

# School subjects get twice the text.
ACADEMIC = re.compile(r'\b(?:mathematic|algebra|geometr|calculus|theorem|statistic|probability|physic|chemi|biolog|genetic|anatom|physiolog|medicine|disease|astronom|geolog|geograph|ecolog|botan|zoolog|psycholog|sociolog|anthropolog|archaeolog|economic|philosoph|linguist|grammar|literary|rhetoric|computer science|algorithm|programming|data structure|engineering|scientist|scientific|science|empire|dynasty|revolution|treaty|civil war|world war|ancient|medieval|constitution|branch of|field of|study of|enzyme|protein|molecule|element|particle|equation)', re.I)
def pick(job):
    title, rank, body, have = job
    more = 2 if ACADEMIC.search(have[:500]) else 1
    # Few pages link to a gamer or a new star, however much people ask about them. A long article is the better sign.
    long = len(body) > 5000
    body = zlib.decompress(body).decode(); lead = opening(body); have += ' '+lead
    return title, zlib.compress((lead+'\0'+dense(body, have, more*(8000 if rank <= 15000 else 3500 if rank <= 60000 else 5000 if long and not DRY.search(title) else 1500))).encode(), 1)

def measures(facts):
    """Feet and inches are separate boxes on Wikipedia. Read apart, they made Michael Jordan 6 feet tall."""
    ft, inch = re.search(r'height ?ft: (\d+)(?= \||$)', facts), re.search(r'height ?in: ([\d.]+)(?= \||$)', facts)
    if ft: facts = re.sub(r'(?: \| )?height ?in: [\d.]+(?= \||$)', '', facts).replace(ft[0], 'height: '+ft[1]+' ft'+(' '+inch[1]+' in' if inch else ''))
    return re.sub(r'weight ?(lbs?|kg): (\d+)(?= \||$)', r'weight: \2 \1', facts).lstrip(' |')

def opening(body):
    """Everything before the first heading. The first pass stopped at 1,800 characters, which lost how Kobe Bryant died."""
    m = re.search(r'\n[A-Z][^\n.!?:]{1,60}\n', body)
    return cut(body[:m.start()] if m else body[:1800], 5000).replace('\n', ' ').strip()

def pack(stage, out, tiers, full=None):
    """Popular pages keep everything, others their opening and facts. Text is packed in blocks of about 64 KB."""
    src = sqlite3.connect(stage); start = time.time()
    count = array.array('I'); count.frombytes(zlib.decompress(src.execute("select v from info where k='links'").fetchone()[0]))
    for a, b in src.execute('select name, title from alias'): count[slot(b)] = min(4000000000, count[slot(b)]+count[slot(a)])
    z = lambda b: zlib.decompress(b).decode() if b else ''
    # Links alone would drop a long article on a new restaurant chain and keep thousands of season tables and village stubs.
    def worth(links, title, size, new): return (links+1)*(size/600)**1.3*(.2 if DRY.search(title) else 1)*(2 if new else 1)
    best = heapq.nlargest(sum(tiers), ((worth(count[slot(t)], t, n, NEW in t or NEW in z(l)), count[slot(t)], r) for r, t, n, l in src.execute('select rowid, title, length(lead)+ifnull(length(more), 0), lead from page')))
    # Numbered by popularity, so the best-known page wins when several share a name.
    ranked = sorted(((links, r) for _, links, r in best), reverse=True)
    print(len(ranked), 'pages, fewest links', ranked[-1][0], round(time.time()-start), 's', flush=True)
    if os.path.exists(out): os.remove(out)
    db = sqlite3.connect(out)
    db.executescript("""pragma page_size=4096; pragma journal_mode=off; pragma synchronous=off;
      create table page(id integer primary key, title text, links integer, block integer, at integer);
      create table block(id integer primary key, data blob);
      create table name(name text, page integer, primary key(name, page)) without rowid;
      create table word(word text primary key, n integer) without rowid;
      create virtual table find using fts5(body, content='', detail=none, columnsize=0, tokenize='porter unicode61 remove_diacritics 2');""")
    ids, words, named, block, size, n = {}, collections.Counter(), collections.Counter(), [], 0, 0
    richer = {}; bd = sqlite3.connect(full) if full else None
    if full:
        rank = {}
        for i, (_, row) in enumerate(ranked[:300000]): rank[row] = i+1
        fd = sqlite3.connect(full)
        def todo():
            for row, i in rank.items():
                t, lead, f, more = src.execute('select title, lead, facts, more from page where rowid=?', (row,)).fetchone()
                b = fd.execute('select body from deep where title=?', (t,)).fetchone()
                if b: yield t, i, b[0], z(lead)+' '+f+' '+(z(more) if i <= tiers[0] else '')
        with multiprocessing.Pool(6) as pool:
            for batch in itertools.batched(todo(), 3000): richer.update(pool.map(pick, batch, 50))
        print(len(richer), 'pages with deeper text', round(time.time()-start), 's', flush=True)
    def blocks():
        nonlocal block, size, n
        for i, (links, row) in enumerate(ranked):
            title, lead, facts, more = src.execute('select title, lead, facts, more from page where rowid=?', (row,)).fetchone()
            lead, more = z(lead), z(more) if i < tiers[0] else ''
            whole, _, extra = z(richer.get(title)).partition('\0')
            if len(whole) > len(lead): lead = whole
            b = bd.execute('select box from deep where title=?', (title,)).fetchone() if title in richer else None
            if b and len(z(b[0])) > 40: facts = z(b[0])
            facts = ' | '.join(f for f in facts.split(' | ') if not re.search(r'\.(?:png|jpe?g|svg|gif|ogg|webm|tiff?)\b|^\w*(?:photo|insignia)|^(?:lc|ld|ll|lingua|glotto|subdivision type|settlement type|nickname|motto|coordinates|oclc|isbn|dewey|congress|follow|preced|succeed|label)[\w ]*:', f, re.I))
            # What people ask for comes first, so shortening drops water areas and terms of office instead of the population.
            facts = ' | '.join(sorted(facts.split(' | '), key=lambda f: bool(DULL.search(f)) and not re.match(r'area(?: total)?(?: km2)?: ', f)))
            facts = measures(facts)
            # The United States lost its area to a long box, and Canada gives its own only in the text. Then it made one up.
            sized = [f for f in facts.split(' | ') if re.match(r'(?:area(?: total)?(?: km2| sq mi)?|population (?:estimate|census|total)): \d', f)][:2]
            if 'area rank:' in facts and not any(f.startswith('area') for f in sized) and title in richer:
                m = re.search(r'(?:encompass|cover|total area|area of)[^.\n]{0,60}?(\d[\d,]{4,}) km2', z(bd.execute('select body from deep where title=?', (title,)).fetchone()[0]))
                if m: sized.insert(0, 'area km2: '+m[1])
            facts = facts if len(facts) <= 1300 else facts[:1300].rsplit(' | ', 1)[0]
            facts = ' | '.join(filter(None, [facts, *(f for f in sized if f not in facts)]))
            if i >= tiers[0]+tiers[1]: lead, facts = cut(lead, 450), facts[:420].rsplit(' | ', 1)[0] if len(facts) > 420 else facts
            elif i >= tiers[0]: lead = cut(lead, 1200)
            ids[title] = i+1
            db.execute('insert into page values(?,?,?,?,?)', (i+1, title, links, n, len(block)))
            text = title+' '+lead[:700]+' '+facts
            if i < tiers[0]+tiers[1]: db.execute('insert into find(rowid, body) values(?,?)', (i+1, text+' '+more[:1500]))
            words.update(set(plain(text)))
            record = '\1'.join((lead, facts, '\n'.join(filter(None, (more, extra))))).encode(); block.append(record); size += len(record)
            if size > 65536: yield block; block, size, n = [], 0, n+1
        if block: yield block
    with multiprocessing.Pool(6) as pool:
        done = 0
        # In batches, so half-packed text never piles up in memory.
        for batch in itertools.batched(blocks(), 96):
            db.executemany('insert into block values(?,?)', enumerate(pool.map(squeeze, batch), done)); done += len(batch)
    print('text packed', round(time.time()-start), 's', flush=True)
    def names():
        for t, i in ids.items(): yield t, i
        for a, t in src.execute('select name, title from alias'):
            if t in ids: yield a, ids[t]
    for a, i in names():
        for x in {' '.join(plain(a)), ' '.join(plain(re.sub(r' *\(.*?\)', '', a)))}:
            if x and len(x) < 80:
                db.execute('insert or ignore into name values(?,?)', (x, i))
                for w in set(x.split()): named[w] = max(named[w], ranked[i-1][0])
    # Words in names count by how often pages link there, so "Ronaldo" beats a rare lookalike.
    db.executemany('insert into word values(?,?)', ((w, words[w]+min(1400, named[w]//5)) for w in words.keys() | named.keys() if 2 < len(w) < 24 and not w.isdigit() and (words[w] > 4 or named[w] > 1)))
    db.commit(); db.execute("insert into find(find) values('optimize')"); db.commit(); db.execute('vacuum')
    for t, b in db.execute('select name, sum(pgsize) from dbstat group by 1 order by 2 desc limit 6'): print('  ', t, round(b/1e6), 'MB')
    print(round(os.path.getsize(out)/1e6), 'MB', round(time.time()-start), 's')

EST = r"(?:largest|biggest|tallest|longest|smallest|shortest|oldest|youngest|fastest|slowest|highest|lowest|deepest|heaviest|lightest|richest|wealthiest|busiest|hottest|coldest|wettest|driest|strongest|hardest|loudest|brightest|deadliest|bloodiest|costliest|nearest|closest|farthest|earliest|greatest|widest|densest|rarest|poorest|latest)"
MOST = r"most (?:[a-z-]+(?:ed|ous|ful|ent|ive|ant|ular|ar|al|ing|on|ble|ne)|goals|wins|points|titles|championships|medals|awards|home runs|hits|caps|appearances|followers|subscribers|people|gold)"
LEAD = re.compile(rf"\b(?:is|was|are|were|became|remains|being|considered|as|also) (?:\w+ ){{0,5}}?the (?:[\w'’.-]+ ){{0,4}}?(?:{EST}|{MOST})\b|\bthe first (?:[\w-]+ ){{0,3}}?(?:person|man|woman|human|people|animal|american|president|team|player|ever|to|successful|commercial|computer|video|artificial|state|country|city|university|film|movie|book)\b",re.I)
ANY = re.compile(rf"\bhold(?:s|ing)? (?:the |a |several |multiple )?(?:[\w-]+ ){{0,3}}records?\b|\b(?:set|broke|surpass\w*|overt\w+) (?:\w+ ){{0,6}}?(?:all-time|world) (?:\w+ ){{0,3}}?(?:record|list|leader)|\ball[- ]time (?:[\w-]+ )?(?:leader|leading|top|record|most|scorer|winner)|\b(?:world|earth|planet|solar system|universe)['’]s (?:[\w-]+ ){{0,2}}?(?:{EST}|{MOST})\b|\b(?:{EST}|{MOST})\b[^.]{{0,60}}? (?:in (?:the )?(?:world|history|solar system|universe|human body|nba|nfl|mlb|nhl)|on earth|of all[- ]time|ever)\b|\bmost [a-z ]{{3,40}} (?:won )?by (?:an?|any|one) \w+",re.I)
VAGUE = re.compile(r"\bone of (?:the|its|his|her|earth)|\bamong the|\bsome of the|\b(?:second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|\d+(?:st|nd|rd|th))[- ](?:\w+[- ])?(?:most|\w+est)\b|\b(?:would be|claims? to be)\b",re.I)
def records(out):
    """Collects every sentence that claims a record, "the world's largest lake", so the app can look records up directly."""
    db, start, by = sqlite3.connect(out), time.time(), collections.defaultdict(list)
    db.executescript("""drop table if exists top; drop table if exists topfind; create table top(id integer primary key, page integer, body text);
      create virtual table topfind using fts5(body, content='', detail=none, columnsize=0, tokenize='porter unicode61 remove_diacritics 2');""")
    for i, title, links, b, at in db.execute("select id, title, links, block, at from page where links >= 12 and title not like 'List of%' order by block"): by[b].append((i, title, links, at))
    split = lambda t: re.split(r'(?<=[a-z0-9)\]"”][.!?]) +(?=[A-Z"“])', t)
    n = 0
    for b, pages in by.items():
        texts = lzma.decompress(db.execute('select data from block where id=?', (b,)).fetchone()[0]).split(b'\0')
        for i, title, links, at in pages:
            x = texts[at].decode().split('\1')
            if len(x) != 3: continue
            got = [q for q in split(x[0])[:14] if LEAD.search(q) or ANY.search(q)] + [q for l in x[2].split('\n') for q in split(l) if ANY.search(q)]
            for q in dict.fromkeys([q for q in got if 30 < len(q) < 420][:8 if links < 2000 else 14]):
                if VAGUE.search(q): continue
                n += 1; db.execute('insert into top values(?,?,?)', (n, i, q)); db.execute('insert into topfind(rowid, body) values(?,?)', (n, title+' '+q))
    db.execute("insert into topfind(topfind) values('optimize')"); db.commit()
    print(n, 'records', round(os.path.getsize(out)/1e6), 'MB', round(time.time()-start), 's')

if __name__ == '__main__':
    if sys.argv[1] == 'records': records(sys.argv[2]); sys.exit()
    if sys.argv[1] == 'deep': rescan(*sys.argv[2:]); sys.exit()
    if sys.argv[1] == 'pack': pack(sys.argv[2], sys.argv[3], [int(x) for x in (sys.argv[4] if len(sys.argv) > 4 else '50000,250000,1000000').split(',')], sys.argv[5] if len(sys.argv) > 5 else None); sys.exit()
    assert facts("{{Infobox person\n| name = A\n| spouse = {{marriage|[[Lori Mills]]|1985}}\n| education = [[Oregon State University]] ([[BS]])<br>[[Stanford University|Stanford]] (MS)<ref>x</ref>\n| image=a.jpg}}") == 'spouse: Lori Mills (married 1985) | education: Oregon State University (BS); Stanford (MS)'
    assert facts("{{Infobox basketball biography\n| years1 = {{nbay|2003|start}}–{{nbay|2009|end}}\n| team1 = [[Cleveland Cavaliers]]\n| years2 = 2010–2014\n| team2 = [[Miami Heat]]}}") == 'teams: Cleveland Cavaliers (2003–2010); Miami Heat (2010–2014)'
    assert facts("{{Infobox NFL biography\n| past_teams = * [[New England Patriots]] ({{NFL Year|2000|2019}})\n* [[Tampa Bay Buccaneers]] ({{NFL Year|2020|2022}})}}") == 'past teams: New England Patriots (2000–2019); Tampa Bay Buccaneers (2020–2022)'
    path, out = sys.argv[1:3]; limit = int(sys.argv[3]) if len(sys.argv) > 3 else 0
    if os.path.exists(out): os.remove(out)
    db = sqlite3.connect(out); db.executescript('pragma journal_mode=off; pragma synchronous=off; create table page(title text, lead blob, facts text, more blob); create table alias(name text, title text); create table info(k text, v blob);')
    count, n, start = array.array('I', bytes(4*SLOTS)), 0, time.time()
    def source():
        for i, p in enumerate(pages(path)):
            if limit and i >= limit: return
            yield p
    os.nice(10)
    with multiprocessing.Pool(6) as pool:
        for r in pool.imap_unordered(work, source(), 64):
            n += 1
            if n % 200000 == 0: db.commit(); print(n, round(time.time()-start), 's', flush=True)
            if not r: continue
            title, target, lead, f, more, links = r
            if links:
                for s in memoryview(links).cast('I'): count[s] += 1
            if target: db.execute('insert into alias values(?,?)', (title, target))
            elif lead: db.execute('insert into page values(?,?,?,?)', (title, lead, f, more))
    db.execute("insert into info values('links',?)", (zlib.compress(count.tobytes(), 1),)); db.commit()
    print('done', n, round(time.time()-start), 's', db.execute('select count(*) from page').fetchone()[0], 'pages')
