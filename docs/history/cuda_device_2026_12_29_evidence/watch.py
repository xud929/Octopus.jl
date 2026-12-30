"""Linux load and per-thread placement for a tracking check or full gate.
Only change affinity on a tracking child of the explicitly launched gate.
Physical cores 0..63, SMT siblings 64..127 on the reference host.
Usage: watch.py trace.tsv 14,15,16,17 gate|single command...
"""
from pathlib import Path
import os,sys,time,psutil,subprocess
out=Path(sys.argv[1])
cpus=set(map(int,sys.argv[2].split(',')))
assert len(cpus)==4 and all(Path(f'/sys/devices/system/cpu/cpu{i}/topology/thread_siblings_list').read_text().strip()==f'{i},{i+64}' for i in cpus)
mask=cpus|{c+64 for c in cpus}
gate=dict(gate=True,single=False)[sys.argv[3]]
def clients():
    return subprocess.check_output(['nvidia-smi','--query-compute-apps=pid','--format=csv,noheader'],text=True).strip().split()
assert not clients()
assert not out.exists()
allowed=os.sched_getaffinity(0)
assert (mask.isdisjoint(allowed) if gate else mask==allowed)
script=Path('validation/tracking_backend_consistency.jl').resolve()
def now():return time.strftime('%FT%T%z')
job=subprocess.Popen(sys.argv[4:])
root=psutil.Process(job.pid)
tracked=set()
def children():
    try:return [root]+root.children(recursive=True)
    except psutil.Error:return []
def fmt(seq):return ','.join(str(i) for i in sorted(seq)) or '-'
def affinities(p):
    return {tuple(sorted(os.sched_getaffinity(t.id))) for t in p.threads()}
with out.open('x') as f:
    def row(*args): print(*args,sep='\t',file=f,flush=True)
    row('start',now(),fmt(allowed),fmt(mask),' '.join(sys.argv[4:]))
    last=0
    psutil.cpu_percent(percpu=True)
    while job.poll() is None:
        mine=set()
        for p in children():
            try:
                mine.add(str(p.pid))
                if p.name()!='julia' or p.pid in tracked: continue
                if not any(x.endswith('tracking_backend_consistency.jl') and Path(x).resolve()==script for x in p.cmdline()):continue
                row('tracking_start',now(),p.pid,time.time()-p.create_time(),str(affinities(p)))
                if gate:
                    for _ in range(3):
                        for t in p.threads():
                            try:os.sched_setaffinity(t.id,mask)
                            except ProcessLookupError:pass
                        time.sleep(.1)
                row('tracking_mask',now(),p.pid,str(affinities(p)))
                tracked.add(p.pid)
            except (psutil.Error,ProcessLookupError):pass
        for pid in list(tracked):
            if str(pid) not in mine:
                row('tracking_exit_observed',now(),pid)
                tracked.remove(pid)
        if time.monotonic()-last>=30:
            last=time.monotonic()
            util=psutil.cpu_percent(percpu=True)
            gpu=set(clients())
            row('host',now(),*os.getloadavg(),fmt(gpu),fmt(gpu-mine),
                ','.join(f'{c}={util[c]}+{util[c+64]}' for c in sorted(cpus)))
            for p in children():
                try:
                    if p.name()!='julia':continue
                    name=next((Path(x).name for x in p.cmdline() if x.endswith('.jl')),'julia')
                    if p.pid in tracked or any(x.startswith('worker=') for x in p.cmdline()):
                        row('worker',now(),p.pid,name,next((x for x in p.cmdline() if x.startswith('worker=')),'-'),
                            round(time.time()-p.create_time(),1),p.num_threads(),str(affinities(p)))
                except (psutil.Error,ProcessLookupError):pass
        try:job.wait(3)
        except subprocess.TimeoutExpired:pass
    row('exit',now(),job.returncode)
raise SystemExit(job.returncode)
