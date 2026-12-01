"""Retain the selected fast-lane checkpoint, including skip accounting."""
from pathlib import Path
import datetime as dt
import json
import os
import re
import subprocess
import sys
import time

repo = Path(__file__).resolve().parents[3]
directory = Path(__file__).resolve().parent / 'checkpoint_01'
directory.mkdir(exist_ok=False)
command = ['julia', '--project=.', '--threads=4', '-e',
    'using Pkg; Pkg.test(test_args=["lane=fast", "only=madx_ptc,large_lattice_execution"], julia_args=["--threads=4"])']
receipt = dict(completed=False, passed=False, lane='fast', threads=4,
    selection=['core', 'madx_ptc', 'large_lattice_execution'], command=command,
    started_utc=dt.datetime.now(dt.timezone.utc).isoformat(), gate=False)
path = directory / 'receipt.json'
path.write_text(json.dumps(receipt, indent=2)+'\n')
environment = dict(os.environ)
environment['OCTOPUS_REQUIRE_GPU_CONTRACT'] = '1'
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
receipt.update(completed=True, exit_code=exit_code,
    elapsed_seconds=time.monotonic()-start,
    finished_utc=dt.datetime.now(dt.timezone.utc).isoformat(),
    skip_banner_present='LANE SKIP [fast]' in clean and 'FAST LANE:' in clean,
    selected_files_banner_present='suite files NOT RUN' in clean,
    observations=[line for line in clean.splitlines()
        if re.search(r'LANE SKIP|skipped:|not run:|NOT RUN|SKIPPED', line)])
receipt['passed'] = (exit_code == 0 and receipt['skip_banner_present'] and
    receipt['selected_files_banner_present'] and
    bool(re.search(r'Testing\s+Octopus tests passed', clean)))
path.write_text(json.dumps(receipt, indent=2, sort_keys=True)+'\n')
print('CHECKPOINT_RECEIPT '+json.dumps(receipt, sort_keys=True), flush=True)
sys.exit(0 if receipt['passed'] else 1)
