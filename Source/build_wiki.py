"""Developer-only. Turn a Simple English Wikipedia dump into the offline search file the Mac app ships.
usage: build_wiki.py dump.xml.bz2 out.sqlite
       build_wiki.py index out.sqlite   rebuild only the name and spelling lists"""
import bz2, collections, html, multiprocessing, os, re, sqlite3, sys, unicodedata
from xml.etree import ElementTree

KEEP = 3600   # characters kept per article; the opening holds most facts
CHUNK = 700

def template(m):
    p = [x.strip() for x in m.group(1).split('|')]
    name, args = p[0].lower(), [x for x in p[1:] if '=' not in x]
    if name in ('convert', 'cvt') and len(args) > 1: return args[0]+' '+args[1]
    if name.startswith(('birth date', 'death date', 'start date', 'film date')) and len(args) > 2: return '-'.join(args[:3])
    if name in ('nowrap', 'nobr', 'small', 'val', 'circa', 'c.', 'abbr', 'as of') and args: return args[0]
    if name.startswith('lang') and args: return args[-1]
    return ''

def clean(t):
    t = re.sub(r'<!--.*?-->|<ref[^>/]*/>|<ref.*?</ref>|<(gallery|math|timeline|score|syntaxhighlight)\b.*?</\1>', ' ', t, flags=re.S|re.I)
    for _ in range(6):
        n = re.sub(r'\{\{([^{}]*)\}\}', template, t)
        if n == t: break
        t = n
    for _ in range(3): t = re.sub(r'\{\|(?:(?!\{\|).)*?\|\}', ' ', t, flags=re.S)
    for _ in range(3): t = re.sub(r'\[\[(?:file|image|category):(?:[^\[\]]|\[\[[^\[\]]*\]\])*\]\]', ' ', t, flags=re.I)
    t = re.sub(r'\[\[(?:[^\[\]|]*\|)?([^\[\]|]*)\]\]', r'\1', t)
    t = re.sub(r'\[https?://\S+ ?([^\]]*)\]', r'\1', t)
    t = re.split(r'\n==+ *(?:references|related pages|other websites|see also|external links|notes|sources|further reading|bibliography) *==+', t, flags=re.I)[0]
    t = html.unescape(re.sub(r'<[^>]+>', ' ', t)).replace("'''", '').replace("''", '')
    t = re.sub(r'\n==+ *(.*?) *==+', r'\n\1: ', t)
    t = re.sub(r'\( *[,;]? *\)', '', t)
    lines = [re.sub(r'\s+', ' ', l).strip(' *#:;') for l in t.split('\n')]
    return '\n'.join(l for l in lines if l and not re.match(r'^[|!{}_]', l))

def work(page):
    title, text = page
    links = {x[:1].upper()+x[1:] for x in (y.strip().replace('_', ' ') for y in re.findall(r'\[\[([^\[\]|#:]+)', text)) if x}
    m = re.match(r'\s*#redirect\s*:?\s*\[\[([^\]|#]+)', text, re.I)
    if m: return title, m.group(1).strip().replace('_', ' '), None, ()
    body = clean(text)[:KEEP]
    if len(body) < 40 or re.search(r'\{\{\s*(?:disambig|dab|hndis|geodis)', text, re.I): return title, None, None, links
    chunks, now = [], ''
    for s in re.split(r'(?<=[.!?])\s+|\n', body):
        if now and len(now)+len(s) > CHUNK: chunks.append(now); now = ''
        now += (' ' if now else '')+s[:CHUNK]
    return title, None, chunks+([now] if len(now) > 40 or not chunks else []), links

def plain(t):
    """Lowercase words without accents or apostrophes. Wiki.swift does the same to the question."""
    t = unicodedata.normalize('NFKD', re.sub(r"['’‘`]", '', t)).lower().replace('đ', 'd').replace('ø', 'o').replace('ł', 'l').replace('æ', 'ae').replace('œ', 'oe').replace('ß', 'ss').replace('ı', 'i')
    return re.findall(r'[a-z0-9]+', ''.join(c for c in t if not unicodedata.combining(c)))

def words(rows): return collections.Counter(w for _, body in rows for w in set(plain(body)))

def index(db):
    """Names people type for a page, and how common each word is, to repair misspellings."""
    db.executescript('drop table if exists name; drop table if exists word; create table name(name text, title text, links integer); create table word(word text primary key, n integer) without rowid;')
    links = dict(db.execute('select title, links from page'))
    real = {t.lower(): t for t in links}
    pairs = [(t, t) for t in links]+[(a, real.get(t.lower())) for a, t in db.execute('select name, title from alias')]
    seen = {(' '.join(plain(x)), t) for a, t in pairs if t for x in (a, re.sub(r' *\(.*?\)', '', a))}
    db.executemany('insert into name values(?,?,?)', ((a, t, links[t]) for a, t in seen if a))
    count = collections.Counter()
    rows = db.execute('select title, body from part').fetchall()
    with multiprocessing.Pool(max(2, os.cpu_count()//2)) as pool:
        for c in pool.imap_unordered(words, [rows[i:i+20000] for i in range(0, len(rows), 20000)]): count.update(c)
    named = {w for a, _ in seen for w in a.split()}
    # A word in a page's own name counts by how often other pages link there, so "Ronaldo" beats a rare lookalike.
    for a, t in seen:
        for w in set(a.split()): count[w] += min(200, links[t]//5)
    db.executemany('insert into word values(?,?)', ((w, n) for w, n in count.items() if (n > 2 or w in named) and len(w) > 2 and not w.isdigit()))
    db.execute('create index name_name on name(name)')
    db.commit()

def pages(path):
    with bz2.open(path) as f:
        ns = title = None
        for _, e in ElementTree.iterparse(f):
            tag = e.tag.rsplit('}', 1)[-1]
            if tag == 'title': title = e.text
            elif tag == 'ns': ns = e.text
            elif tag == 'text' and ns == '0': yield title, e.text or ''
            elif tag == 'page': e.clear()

if __name__ == '__main__':
    assert clean("'''Rome''' is {{nowrap|the capital}} of [[Italy|Italy]].<ref>x</ref> {{Infobox|a={{b}}}}[[File:a.jpg|thumb|the [[x]]]]\n== See also ==\n* z") == 'Rome is the capital of Italy.'
    assert plain("Raising Cane's Øen") == ['raising', 'canes', 'oen']
    if sys.argv[1] == 'index': db = sqlite3.connect(sys.argv[2]); index(db); sys.exit()
    out = sys.argv[2]
    if os.path.exists(out): os.remove(out)
    db = sqlite3.connect(out)
    db.executescript('''pragma page_size=8192; pragma journal_mode=off; pragma synchronous=off;
      create table part(id integer primary key, title text, lead integer, body text);
      create table alias(name text, title text);
      create table page(title text primary key, links integer) without rowid;''')
    n, seen, moved, kept = 0, collections.Counter(), {}, []
    with multiprocessing.Pool(max(2, os.cpu_count()//2)) as pool:
        for title, target, chunks, links in pool.imap(work, pages(sys.argv[1]), 400):
            seen.update(links)
            if target: moved[title] = target; db.execute('insert into alias values(?,?)', (title.lower(), target))
            if chunks: kept.append(title)
            for i, c in enumerate(chunks or []): db.execute('insert into part(title,lead,body) values(?,?,?)', (title, i == 0, c))
            n += bool(chunks)
    for a, b in moved.items(): seen[b] += seen.pop(a, 0)
    db.executemany('insert or ignore into page values(?,?)', ((t, seen[t]) for t in kept))
    db.executescript('''create index alias_name on alias(name); create index part_title on part(title collate nocase);
      create virtual table find using fts5(title, body, content=part, content_rowid=id, tokenize='porter unicode61 remove_diacritics 2');
      insert into find(find) values('rebuild'); insert into find(find) values('optimize');''')
    index(db); db.execute('vacuum'); db.close()
    print(n, 'articles', round(os.path.getsize(out)/1e6), 'MB')
