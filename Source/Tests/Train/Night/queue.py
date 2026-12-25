"""Wait for both existing jobs, then monitor and score saved local outputs."""
import time,sys,json,shutil,datetime
from report import report,home,work,Path
old=Path(sys.argv[1])
def note(s):
    print(datetime.datetime.now().isoformat(timespec='seconds'),s,flush=True)
def tail(p):
    return p.read_text(errors='replace').strip().splitlines()[-1:] if p.exists() else []
def copy(p,d):
    if p.is_file():
        d.mkdir(exist_ok=True,parents=True)
        shutil.copy2(p,d/p.name)
assert (home/'run.log').is_file()
note('Monitoring trainer' if (home/'START').exists() else 'Waiting for both previous jobs')
last=None
while not (home/'START').exists():
    if (home/'STOP').exists():sys.exit('Stopped')
    status=[tail(old/(s+'.log')) for s in ['fast6','phone']]
    if status!=last:note(str(status)[:300]);last=status
    if status==[['FAST6 DONE'],['PHONE DONE']]:break
    time.sleep(20)
if not (home/'START').exists():(home/'START').touch(exist_ok=False)
note('Released GPU queue')
for s in ['base','phold','phnew']:
    for p in (old/'m'/s).glob('*.json'):copy(p,work/'history'/s)
for s in ['fast6','phone']:copy(old/(s+'.log'),work/'history')
for i in range(1440):
    line=tail(home/'run.log')
    if line!=last:note(str(line));last=line
    for name in ['r7','r8']:
        d=home/name
        if (d/'adapter_config.json').exists() and not (work/name/'adapter_config.json').exists():
            for f in ['adapters.safetensors','adapter_config.json']:copy(d/f,work/name)
    done=line and ('Finished' in line[0] or 'Stopped:' in line[0])
    if i%4==0 or done:
        copy(home/'run.log',work)
        report()
    if done:break
    time.sleep(30)
