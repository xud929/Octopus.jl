"""Run the affected legacy blocks and registry neighbours before another gate."""
from pathlib import Path
import datetime as dt
import json
import os
import re
import subprocess
import time

here = Path(__file__).resolve().parent
repo = Path(__file__).resolve().parents[3]
directory = here/'legacy_registry_03'
directory.mkdir(exist_ok=False)
titles = [
    'Element parameter effectiveness',
    'Element parameters carry their own number type',
    'Machine description: the class form derives a spec from a template of its kind on every friendly constructor, and the flexible form folds a named strength',
    'Machine description: every registered element kind round-trips through the snapshot or is refused by name',
    'Machine description: every knob operator round-trips through the snapshot',
    'Machine description: every registered kind expands through @elements, derived from the registry',
    "The validators check every key: declared defaults beyond the example, discrete defaults in their alternatives, runtime maps against method lists, free text non-empty, placement entries against the one table, a method-less kind's answers, policy defaults against constructed policies",
    'Contract coverage guards: declared kinds, solver tree, broken baselines, unrun contracts',
    'Machine description: the friendly constructors accept knob expressions (D10)',
    "Machine description: the effectiveness contract's expression arm",
]
command = ['julia', '--project=.', '--threads=4', '-e',
    'using Octopus, ForwardDiff, Symbolics; include("test/run_extracted_testsets.jl")', *titles]
environment = dict(os.environ, OCTOPUS_REQUIRE_GPU_CONTRACT='1',
    JULIA_LOAD_PATH=str(repo)+':/tmp/jl_GEvf9x:@stdlib')
receipt = dict(completed=False, passed=False, gate=False, threads=4,
    kind='extracted full-lane blocks', selection=titles, command=command,
    environment_overrides={k:environment[k] for k in ('OCTOPUS_REQUIRE_GPU_CONTRACT','JULIA_LOAD_PATH')},
    started_utc=dt.datetime.now(dt.timezone.utc).isoformat())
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
    blocks_started=clean.count('=== extracted:'),
    no_failed_blocks='=== extracted run finished; failed blocks: 0 ===' in clean)
receipt['passed'] = (exit_code == 0 and receipt['blocks_started'] == len(titles) and receipt['no_failed_blocks'])
path.write_text(json.dumps(receipt, indent=2, sort_keys=True)+'\n')
print('LEGACY_CHECKPOINT_RECEIPT '+json.dumps(receipt, sort_keys=True), flush=True)
raise SystemExit(0 if receipt['passed'] else 1)
