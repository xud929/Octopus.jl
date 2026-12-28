"""Log resource use while a child runs. Set affinity on this gate's processes only."""
import sys, time, os, subprocess, psutil
from datetime import datetime
from pathlib import Path
def log(*args): print(datetime.now().astimezone().isoformat(timespec="seconds"), *args,flush=True)
def allowed():
    return set(os.sched_getaffinity(0))
def bind(p,cores):
    for t in p.threads():
        try: os.sched_setaffinity(t.id,cores)
        except ProcessLookupError: pass
def samples():
    return subprocess.run(["nvidia-smi","--query-compute-apps=pid,process_name,used_memory",
                           "--format=csv,noheader"],capture_output=True,text=True).stdout.strip().splitlines()
host=allowed()
reserve=set()
if sys.argv[1]=='gate':
    sibling=lambda c: Path(f'/sys/devices/system/cpu/cpu{c}/topology/thread_siblings_list').read_text().strip()
    pairs=[(i,i+64) for i in range(64) if {i,i+64}<=host and sibling(i)==f"{i},{i+64}"]
    load=psutil.cpu_percent(interval=10,percpu=True)
    # Aim for eight hardware threads on four currently lightly loaded physical cores.
    chosen=sorted(pairs,key=lambda pair: sum(load[x] for x in pair))[:4]
    reserve=set(x for pair in chosen for x in pair)
    assert len(reserve)==8 and len(host-reserve)>=30
    log("reserved within this gate",sorted(reserve), "sample",[(c,load[c]) for c in sorted(reserve)])
def inherit():
    if reserve: os.sched_setaffinity(0,host-reserve)
p=subprocess.Popen(sys.argv[2:],preexec_fn=inherit)
family=psutil.Process(p.pid)
log("leader",p.pid,"command",sys.argv[2:],"allowed",sorted(host))
track=None
tick=0
while p.poll() is None:
    try:
        children = family.children(recursive=True)
        if reserve and track is None:
            for child in children:
                try:
                    if child.name()=='julia' and any(a.endswith('validation/tracking_backend_consistency.jl') for a in child.cmdline()):
                        track=child
                        for _ in range(4):
                            bind(track,reserve)
                            time.sleep(0.15)
                        log('tracking',track.pid,track.cpu_affinity())
                        break
                except psutil.Error: pass
        if tick%6==0:
            ids={p.pid}|{c.pid for c in children}
            gp=samples()
            foreign=[s for s in gp if int(s.split(',')[0]) not in ids]
            others=[]
            for proc in psutil.process_iter(['name','pid','status','cmdline']):
                info=proc.info
                if info['name']=='julia' and info['pid'] not in ids and info['status']!='zombie':
                    try: others.append((info['pid'],proc.cwd()))
                    except psutil.Error: others.append((info['pid'],'?'))
            cpus=track.cpu_affinity() if track and track.is_running() else []
            log('load',os.getloadavg(),'leader CPUs',len(family.cpu_affinity()),'tracking CPUs',cpus,
                'gpu',gp,'other GPU',foreign,'other Julia',others)
        tick+=1
    except psutil.Error as e:log(type(e).__name__)
    time.sleep(5)
log('exit',p.returncode)
sys.exit(p.returncode)
