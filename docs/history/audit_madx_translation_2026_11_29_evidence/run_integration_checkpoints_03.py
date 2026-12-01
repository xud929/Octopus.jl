"""Run the legacy neighbours, then all added suite files, exclusively."""
from pathlib import Path
import datetime as dt
import json
import subprocess
import sys
import time

here = Path(__file__).resolve().parent
repo = Path(__file__).resolve().parents[3]
path = here/'integration_checkpoints_03_receipt.json'
assert not path.exists()
commands = [
    [sys.executable, str(here/'run_legacy_registry_checkpoint.py')],
    [sys.executable, str(here/'run_new_suite_checkpoint.py')],
]
receipt = dict(started_utc=dt.datetime.now(dt.timezone.utc).isoformat(),
    completed=False, passed=False, commands=commands, runs=[])
path.write_text(json.dumps(receipt, indent=2)+'\n')
start = time.monotonic()
for command in commands:
    result = subprocess.run(command, cwd=repo)
    receipt['runs'].append(dict(command=command, exit_code=result.returncode))
    path.write_text(json.dumps(receipt, indent=2)+'\n')
    if result.returncode:
        break
receipt.update(completed=True, finished_utc=dt.datetime.now(dt.timezone.utc).isoformat(),
    elapsed_seconds=time.monotonic()-start)
receipt['passed'] = len(receipt['runs']) == len(commands) and all(run['exit_code']==0 for run in receipt['runs'])
path.write_text(json.dumps(receipt, indent=2, sort_keys=True)+'\n')
print('INTEGRATION_CHECKPOINTS_RECEIPT '+json.dumps(receipt, sort_keys=True), flush=True)
raise SystemExit(0 if receipt['passed'] else 1)
