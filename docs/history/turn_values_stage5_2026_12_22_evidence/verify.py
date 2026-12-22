"""Run independent controls, each with a private first depot and log."""
import os, sys, concurrent.futures as cf, subprocess, time
from pathlib import Path
root = Path(sys.argv[1]).resolve()
root.mkdir(parents=True, exist_ok=False)
drivers = {s: 'validation/'+s+'_backend_consistency.jl' for s in
           ('tracking','strong_strong_gaussian','strong_strong_pic_cache','moment_observer')}
drivers.update(targeted='docs/history/turn_values_stage4_2026_12_21_evidence/targeted.jl',
               active='test/run_extracted_testsets.jl')
if len(sys.argv)>2 and sys.argv[2]=='scripts':
    drivers.pop('active')
def run(tag):
    out = root/(tag+'.txt')
    depot = root/(tag+'-depot')
    depot.mkdir()
    env = dict(os.environ, JULIA_DEPOT_PATH=f'{depot}:{Path.home()}/.julia:')
    args=['julia','--startup-file=no','--project=.','--threads=4']
    if tag=='active':
        args.append('--check-bounds=yes')
        titles=[l.split('"')[1] for f in ('reference_preparation','artifact_observers')
                for l in Path('test/suite/'+f+'.jl').read_text().splitlines()
                if l.startswith('@testset "Programmed ring') or
                   l.startswith('@testset "Reference preparation: the ramp\'s entrance check')]
        args+=[drivers[tag],*titles]
    else:
        if tag != 'targeted':
            env['OCTOPUS_REQUIRE_GPU_CONTRACT']='1'
        args.append(drivers[tag])
    print(time.ctime(),tag, *args,flush=True)
    with out.open("x") as file:
        p = subprocess.run(args, stdout=file, stderr=subprocess.STDOUT, env=env)
    print(time.ctime(), tag, p.returncode, flush=True)
    return p.returncode
with cf.ThreadPoolExecutor(max_workers=6) as pool:
    codes = list(pool.map(run, drivers))
sys.exit(bool(any(codes)))
