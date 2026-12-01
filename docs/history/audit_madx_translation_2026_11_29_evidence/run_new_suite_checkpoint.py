"""Run all campaign-added suite files under the full-lane package driver."""
from pathlib import Path
import datetime as dt
import json
import os
import re
import subprocess
import time

here = Path(__file__).resolve().parent
repo = Path(__file__).resolve().parents[3]
directory = here/'checkpoint_03'
directory.mkdir(exist_ok=False)
names = subprocess.check_output(['git', 'ls-files', '--others', '--exclude-standard',
    '--', 'test/suite/'], cwd=repo, text=True).splitlines()
selection = sorted(Path(name).stem for name in names if name.endswith('.jl'))
assert selection and not set(selection).intersection(('core', 'common'))
joined = ','.join(selection)
command = ['julia', '--project=.', '--threads=4', '-e',
    'using Pkg; Pkg.test(test_args=["only='+joined+'"], julia_args=["--threads=4"])']
environment = dict(os.environ, OCTOPUS_REQUIRE_GPU_CONTRACT='1')
receipt = dict(completed=False, passed=False, lane='full', gate=False, threads=4,
    selection=['core']+selection, selection_source='untracked test/suite/*.jl on campaign tree',
    command=command, started_utc=dt.datetime.now(dt.timezone.utc).isoformat())
path = directory/'receipt.json'
path.write_text(json.dumps(receipt, indent=2)+'\n')
start = time.monotonic()
with (directory/'transcript.txt').open('w', buffering=1) as output:
    process = subprocess.Popen(command, cwd=repo, env=environment,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
        errors='replace', bufsize=1)
    for line in process.stdout:
        output.write(line)
        print(line, end='', flush=True)
    exit_code = process.wait()
raw = (directory/'transcript.txt').read_text()
clean = re.sub(r'\x1b\[[0-?]*[ -/]*[@-~]', '', raw)
receipt.update(completed=True, exit_code=exit_code, elapsed_seconds=time.monotonic()-start,
    finished_utc=dt.datetime.now(dt.timezone.utc).isoformat(),
    selected_files_banner_present='suite files NOT RUN' in clean,
    lane_skip_present='LANE SKIP' in clean,
    observations=[line for line in clean.splitlines()
        if re.search(r'LANE SKIP|skipped:|not run:|NOT RUN|SKIPPED|Broken', line)])
receipt['passed'] = (exit_code == 0 and receipt['selected_files_banner_present'] and
    not receipt['lane_skip_present'] and bool(re.search(r'Testing\s+Octopus tests passed', clean)))
path.write_text(json.dumps(receipt, indent=2, sort_keys=True)+'\n')
print('CHECKPOINT_RECEIPT '+json.dumps(receipt, sort_keys=True), flush=True)
raise SystemExit(0 if receipt['passed'] else 1)
