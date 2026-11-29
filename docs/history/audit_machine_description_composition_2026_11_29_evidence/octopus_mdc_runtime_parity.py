import datetime, json, os, subprocess, time
from pathlib import Path
out = Path('result/machine_description_composition_2026_11_29')
while True:
    stages=json.loads((out/'check_pipeline_final.json').read_text())
    failures=[s for s in stages if s.get('exit_code',0)!=0]
    if failures: raise SystemExit('prior pipeline failed; runtime parity not started')
    final=[s for s in stages if s['name']=='final_benchmark']
    if final and 'exit_code' in final[0]: break
    time.sleep(1)
records=[]
for case in ('ws','ss'):
    name='runtime_parity_'+case
    env={k:v for k,v in os.environ.items() if not k.startswith('OCTOPUS_')}
    config={'JULIA_THREAD_SLEEP_THRESHOLD':'0','OPENBLAS_NUM_THREADS':'1','OCTOPUS_PARITY_CASE':case,'OCTOPUS_PARITY_N_MACRO':'2000','OCTOPUS_PARITY_TURNS':'2','OCTOPUS_PARITY_REPEATS':'3','OCTOPUS_CPU_THREADS':'4'}
    env.update(config)
    cmd=['taskset','-c','0-3','julia','--project=.','--threads=4','profiling/machine_description_parity.jl']
    record=dict(name=name,command=cmd,configuration=config,started_utc=datetime.datetime.now(datetime.timezone.utc).isoformat())
    records.append(record)
    (out/'runtime_parity_receipt.json').write_text(json.dumps(records,indent=2)+'\n')
    print('START',name,record['started_utc'],flush=True)
    with (out/(name+'.log')).open('w') as log:
        p=subprocess.run(cmd,env=env,stdout=log,stderr=subprocess.STDOUT)
    record.update(exit_code=p.returncode,finished_utc=datetime.datetime.now(datetime.timezone.utc).isoformat())
    (out/'runtime_parity_receipt.json').write_text(json.dumps(records,indent=2)+'\n')
    print('FINISH',name,p.returncode,record['finished_utc'],flush=True)
    if p.returncode: raise SystemExit(p.returncode)
