import datetime,hashlib,json,os,re,statistics,subprocess,time,tomllib
from pathlib import Path
out=Path('result/machine_description_composition_2026_11_29')
while True:
    rfile=out/'runtime_parity_receipt.json'
    if rfile.exists():
        try: stages=json.loads(rfile.read_text())
        except json.JSONDecodeError:
            time.sleep(1)
            continue
        if any(s.get('exit_code',0) for s in stages): raise SystemExit('runtime parity failed')
        if len(stages)==2 and 'exit_code' in stages[-1]: break
    time.sleep(1)
reference=Path('/tmp/octopus_mdc_reference_20261129')
current=Path.cwd()
records=[]
config={'OCTOPUS_BENCH_SOLVER':'pic','OCTOPUS_BENCH_N_ELE':'8192','OCTOPUS_BENCH_N_PRO':'4096','OCTOPUS_BENCH_SLICES':'3','OCTOPUS_BENCH_GRID':'16','OCTOPUS_BENCH_REPEATS':'21','JULIA_THREAD_SLEEP_THRESHOLD':'0','OPENBLAS_NUM_THREADS':'1'}
for label,tree in [('old_1',reference),('new_1',current),('new_2',current),('old_2',reference)]:
    driver=tree/'profiling/benchmark_collide_cpu.jl'
    env={k:v for k,v in os.environ.items() if not k.startswith('OCTOPUS_BENCH_')}
    env.update(config)
    cmd=['taskset','-c','0-3','julia','--startup-file=no','--project='+str(current),'--threads=4','/tmp/octopus_mdc_pic_raw.jl',str(driver)]
    rec=dict(label=label,tree=str(tree),reference_commit='f20331a4509a01cdb7d0bb17d4e72eb254222d10' if tree==reference else 'current frozen feature source',configuration=config,cpus='0-3',threads=4,driver_sha256=hashlib.sha256(driver.read_bytes()).hexdigest(),command=cmd,started_utc=datetime.datetime.now(datetime.timezone.utc).isoformat())
    print('START',label,rec['started_utc'],flush=True)
    with (out/('matched_pic_'+label+'.log')).open('x') as log: p=subprocess.run(cmd,env=env,stdout=log,stderr=subprocess.STDOUT)
    rec.update(exit_code=p.returncode,finished_utc=datetime.datetime.now(datetime.timezone.utc).isoformat())
    if p.returncode:
        records.append(rec)
        (out/'matched_pic_receipt.json').write_text(json.dumps(records,indent=2)+'\n')
        raise SystemExit(p.returncode)
    text=(out/('matched_pic_'+label+'.log')).read_text()
    raw=text.split('PIC-CONTROL-RAW-TOML-BEGIN\n',1)[1].split('PIC-CONTROL-RAW-TOML-END',1)[0]
    values=tomllib.loads(raw)
    rec.update(raw=values,median_seconds=statistics.median(values['seconds']),median_allocated_bytes=statistics.median(values['allocated_bytes']))
    records.append(rec)
    (out/'matched_pic_receipt.json').write_text(json.dumps(records,indent=2)+'\n')
    print('FINISH',label,rec['median_seconds'],rec['median_allocated_bytes'],flush=True)
assert len({r['driver_sha256'] for r in records})==1
assert len({d for r in records for d in r['raw']['digests']})==1
assert len({d for r in records for d in r['raw']['luminosities']})==1
old=[v for r in records if r['label'].startswith('old') for v in r['raw']['seconds']]
new=[v for r in records if r['label'].startswith('new') for v in r['raw']['seconds']]
print('MATCHED PIC pooled old median',statistics.median(old),'new',statistics.median(new),'ratio',statistics.median(new)/statistics.median(old),'exact coordinates/luminosity',flush=True)
print('MATCHED PIC allocated medians',[(r['label'],r['median_allocated_bytes']) for r in records],flush=True)
