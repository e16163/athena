"""Submit one local experiment only after the preceding evaluation completed."""
from pathlib import Path
import json,shutil,sys,re
home=Path.home()/'Library/Containers/local.bd.AthenaNight12/Data/Library/Application Support/Night12'
def submit(name,seed=None,training=(),validation=(),rate=0):
    log=(home/'run.log').read_text().splitlines()[-1]
    m=re.search(r'Awaiting trial (\d+)$',log)
    assert m,log
    file=home/f'trial-{m[1]}.json'
    assert not file.exists() and not (home/name).exists()
    if seed:
        (home/'seed').mkdir(exist_ok=True)
        for key in ['adapters.safetensors','adapter_config.json']:
            shutil.copy2(seed/key,home/'seed'/key)
    tmp=file.with_suffix('.tmp')
    tmp.write_text(json.dumps(dict(name=name,rate=rate,training=training,validation=validation)))
    tmp.replace(file)
    print(name,seed,len(training),len(validation),rate)
if __name__=='__main__':
    submit(sys.argv[1],Path(sys.argv[2]) if len(sys.argv)>2 else None)
