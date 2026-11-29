import datetime,json,subprocess
from pathlib import Path
out=Path('result/machine_description_composition_2026_11_29')
records=[]
for name,cmd in [
    ('catalogue_followup',['julia','--project=.','--threads=4','test/run_extracted_testsets.jl','the Example core object answers with real scripts']),
    ('comprehensive_example_followup',['julia','--project=.','--threads=4','examples/machine_description.jl'])]:
    rec=dict(name=name,command=cmd,started_utc=datetime.datetime.now(datetime.timezone.utc).isoformat())
    records.append(rec)
    print('START',name,rec['started_utc'],flush=True)
    with (out/(name+'.log')).open('x') as log: p=subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT)
    rec.update(exit_code=p.returncode,finished_utc=datetime.datetime.now(datetime.timezone.utc).isoformat())
    (out/'catalogue_followup_receipt.json').write_text(json.dumps(records,indent=2)+'\n')
    print('FINISH',name,p.returncode,flush=True)
    if p.returncode: raise SystemExit(p.returncode)
assert Path('examples/machine_description.toml').read_bytes()==Path('result/20261129/machine_description.toml').read_bytes()
print('Committed TOML remains byte-identical to the rerun output',flush=True)
