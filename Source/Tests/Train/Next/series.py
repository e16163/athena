"""Run from Source: python3 Tests/Train/Next/series.py ../Models/night12
Start after submitting the R7 control. No release actions. Limit one worker."""
import array, json, shutil, sys, time, math, subprocess, fcntl
from pathlib import Path
from submit import home,submit
from curriculum import dataset
from examples import root,read

def blend(a,b,out,f):
    """Interpolate aligned LoRA factors along the same training trajectory."""
    def tensors(d):
        with (d/'adapters.safetensors').open('rb') as file:
            header=json.loads(file.read(int.from_bytes(file.read(8),'little')))
            header.pop('__metadata__',None)
            return header,file.read()
    ha,da=tensors(a)
    hb,db=tensors(b)
    assert ha.keys()==hb.keys() and 0<=f<=1
    assert read(a/'adapter_config.json')==read(b/'adapter_config.json')
    result=bytearray(da)
    for key,v in ha.items():
        other=hb[key]
        assert v['shape']==other['shape'] and v['dtype']==other['dtype']=='F32'
        i,j=v['data_offsets']
        k,l=other['data_offsets']
        assert j-i==l-k==4*math.prod(v['shape'])
        x,y=array.array('f',da[i:j]),array.array('f',db[k:l])
        weights=array.array('f',((1-f)*u+f*w for u,w in zip(x,y)))
        assert all(map(math.isfinite,weights))
        result[i:j]=weights.tobytes()
    out.mkdir(exist_ok=True)
    shutil.copy2(a/'adapter_config.json',out/'adapter_config.json')
    with (a/'adapters.safetensors').open('rb') as src:
        length=int.from_bytes(src.read(8),'little')
        (out/'adapters.safetensors').write_bytes(length.to_bytes(8,'little')+src.read(length)+result)

def score(name):
    subprocess.run([sys.executable,str(Path(__file__).with_name('report.py')),'--r12'],check=True,stdout=subprocess.DEVNULL)
    r=read(root/'report.json')[name]
    assert r['count']==1396 and not r['unavailable']
    return r

def complete(r):
    return not r['below_target'] and not r['regressions'] and r['median_ms']<=baseline['median_ms'] and r['mean_ms']<=baseline['mean_ms']

def quality(r):
    return (r['sets']['hardA']['correct']>=80,r['correct'],-len(r['regressions']),-r['median_ms'])

baseline=read(root.parent/'night9/report.json')['r9']
def run():
    assert root.name=='night12'
    lock=(root/'series.lock').open('w')
    fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    control=root.parent/'night7/r7'
    previous=root.parent/'night9/r9'
    best,source=baseline,previous
    # Fixed trial plan. Only aggregate checkpoint selection uses evaluation metrics.
    # steps, new examples, broad replay, learning rate, seed
    recipes=[
        (400,120,160,4e-6,'control'),
        (400,120,160,4e-6,'r9'),
        (0,0,0,0,'middle'),
        (560,220,220,6e-6,'best'),
        (320,60,160,2e-6,'best'),
        (0,0,0,0,'early'),
        (640,280,250,7e-6,'control'),
        (480,160,200,3e-6,'best'),
        (0,0,0,0,'late'),
        (360,180,110,5e-6,'best'),
        (520,120,260,2e-6,'best')]
    for i in range(len(recipes)+1):
        name='r7control' if i==0 else f'r{11+i}'
        while True:
            log=(home/'run.log').read_text()
            if f'Completed {name}\n' in log:break
            if 'Stopped:' in log or (home/'STOP').exists():return
            time.sleep(10)
        r=score(name)
        print(name,r['correct'],r['median_ms'],r['below_target'],flush=True)
        if quality(r)>quality(best):best,source=r,root/name
        if i==len(recipes):return
        if (home/f'trial-{i+1}.json').exists():continue
        if complete(r):
            submit('done')
            return
        count,new,old,rate,kind=recipes[i]
        trial=f'r{12+i}'
        if count:
            seed={'best':source,'r9':previous,'control':control}[kind]
            # First two runs have identical practice and ordering.
            training,valid=dataset(1200+max(i-1,0),count,new,old)
        else:
            seed=root/(trial+'seed')
            blend(control,previous,seed,{'middle':.5,'early':.25,'late':.75}[kind])
            training,valid=[],[]
        print('Next',trial,seed,rate,flush=True)
        submit(trial,seed,training,valid,rate)
if __name__=='__main__':run()
