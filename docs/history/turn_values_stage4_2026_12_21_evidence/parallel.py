import concurrent.futures, os, subprocess, sys, time
from pathlib import Path
sys.path.insert(0, 'validation')
import turn_value_preservation as tv
root = Path(sys.argv[1]).resolve()
root.mkdir(parents=True,exist_ok=False)
def replay(key):
    backend, instrument, name = key
    depot = root.parent/f"{root.name}-depot-{backend}-{instrument}-{name}"
    depot.mkdir()
    for name in (name,):
        dest = root/name/backend
        dest.mkdir(parents=True,exist_ok=True)
        cmd = ["julia","--startup-file=no","--project=.","--threads=4","validation/"+tv.INSTRUMENTS[instrument][0],f"out={dest/instrument}"]+[f"{k}={v}" for k,v in tv.settings(instrument,backend).items()]
        print(time.ctime(), *cmd,flush=True)
        with (dest/f"{instrument}.log").open("x") as log:
            subprocess.run(cmd,env=dict(os.environ,JULIA_DEPOT_PATH=f"{depot}:{Path.home()}/.julia:"),stdout=log,stderr=subprocess.STDOUT,check=True)
        print(time.ctime(),name,*key,"ok",flush=True)
with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
    list(pool.map(replay, [(b,i,p) for p in tv.PASSES for b in tv.BACKENDS for i in tv.INSTRUMENTS]))
