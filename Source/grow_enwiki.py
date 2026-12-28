"""grow_enwiki.py <out> <pages>: the phone encyclopedia (wiki-o) with its name list packed, and the best missing pages of the Mac one added after it."""
import sqlite3,lzma,sys,os,re,shutil,time,array
from multiprocessing import Pool
M=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/Models/';B=M+'enwiki/';out,room=sys.argv[1],int(sys.argv[2])
from build_enwiki import DRY,cut
F=[{'id':lzma.FILTER_LZMA2,'preset':9|lzma.PRESET_EXTREME,'pb':0,'lc':3,'lp':0}]
def sq(b): return lzma.compress(b,lzma.FORMAT_XZ,check=lzma.CHECK_CRC32,filters=F)
def look(a):
    i,b,want=a; r=lzma.decompress(b).split(b'\0'); o=[]
    for at,id,title,links in want:
        lead,facts,more=r[at].decode().split('\1')
        lead=cut(lead,450);facts=facts[:420].rsplit(' | ',1)[0] if len(facts)>420 else facts
        o.append(((links+1)*((len(r[at])+1)/600)**1.3*(.2 if DRY.search(title) else 1),id,title,links,'\1'.join((lead,facts,'')).encode()))
    return o
def chunk(rows):
    t=bytearray();prev=b'';ids=array.array('I')
    for n,p in rows:
        n=n.encode();k=0
        while k<min(len(n),len(prev),200) and n[k]==prev[k]: k+=1
        t+=bytes([k+1])+n[k:]+b'\0';prev=n;ids.append(p)
    return rows[0][0],len(t),sq(bytes(t)+ids.tobytes())
def chunks(rows):
    c=[]
    for r in rows:
        if len(c)>=512 and r[0]!=c[-1][0]: yield c; c=[]
        c.append(r)
    if c: yield c
if __name__=='__main__':
    t0=time.time();big=sqlite3.connect('file:'+B+'wiki-big.sqlite?mode=ro',uri=True,check_same_thread=False)
    tmp=out+'.tmp';shutil.copy(B+'wiki-o.sqlite',tmp);o=sqlite3.connect(tmp);o.execute('pragma journal_mode=off');o.execute('pragma synchronous=off')
    have={t for t,in o.execute('select title from page')};last,nb=o.execute('select max(id),max(block) from page').fetchone()
    jobs={}
    for id,t,l,b,a in big.execute('select id,title,links,block,at from page where links>=8'):
        if t not in have: jobs.setdefault(b,[]).append((a,id,t,l))
    print('missing pages looked at',sum(map(len,jobs.values())),flush=True)
    cand=[]
    with Pool(6) as pool:
        for r in pool.imap_unordered(look,((b,big.execute('select data from block where id=?',(b,)).fetchone()[0],w) for b,w in jobs.items()),32): cand+=r
        cand.sort(key=lambda r:-r[0]);take=cand[:room];take.sort(key=lambda r:-r[3]);print('taken',len(take),'weakest',take[-1][2:4],round(time.time()-t0),'s',flush=True)
        blocks,cur,size=[],[],0;new={};n=nb+1
        for k,(_,id,t,l,rec) in enumerate(take):
            new[id]=last+1+k;o.execute('insert into page values(?,?,?,?,?)',(last+1+k,t,l,n,len(cur)));cur.append(rec);size+=len(rec)
            if size>65536: blocks.append(b'\0'.join(cur));cur,size,n=[],0,n+1
        if cur: blocks.append(b'\0'.join(cur))
        o.executemany('insert into block values(?,?)',enumerate(pool.imap(sq,blocks,8),nb+1))
        words={w for w,in o.execute('select word from word')};add=set()
        for nm,p in big.execute('select name,page from name'):
            if p in new: o.execute('insert or ignore into name values(?,?)',(nm,new[p]));add|=set(nm.split())
        bw=dict(big.execute('select word,n from word'));o.executemany('insert or ignore into word values(?,?)',((w,bw[w]) for w in add-words if w in bw));print('words added',len([w for w in add-words if w in bw]))
        o.execute('create table names(first text primary key, size integer, data blob) without rowid')
        o.executemany('insert into names values(?,?,?)',pool.imap(chunk,chunks(o.execute('select name,page from name order by name,page').fetchall()),16))
        o.execute('drop table name');o.commit();o.execute('vacuum');o.close()
    v=open(B+'meaning-big.bin','rb').read();old=open(M+'search-small/Meaning/pages.bin','rb').read();inv=sorted(new,key=new.get)
    assert len(old)==last*48;open(out+'.pages.bin','wb').write(old+b''.join(v[(i-1)*48:i*48] for i in inv))
    os.replace(tmp,out);print('DONE',os.path.getsize(out),os.path.getsize(out+'.pages.bin'),round(time.time()-t0),'s')
