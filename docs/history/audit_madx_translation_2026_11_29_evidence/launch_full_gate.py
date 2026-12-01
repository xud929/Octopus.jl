"""Launch the authorized long gate independently of an attached tool lifetime."""
from pathlib import Path
import datetime as dt
import json
import re
import subprocess
import sys
import time

here = Path(__file__).resolve().parent
repo = Path(__file__).resolve().parents[3]
label = sys.argv[1] if len(sys.argv) == 2 else ''
if not re.fullmatch(r'gate_[0-9]+', label):
    raise SystemExit('usage: launch_full_gate.py gate_<number>')
if (here/label).exists():
    raise SystemExit('refusing to overwrite an existing gate record')
command = [sys.executable, str(here/'run_full_gate.py'), label]
with (here/(label+'_launcher.txt')).open('x') as output:
    process = subprocess.Popen(command, cwd=repo, stdin=subprocess.DEVNULL,
        stdout=output, stderr=subprocess.STDOUT, start_new_session=True, close_fds=True)
receipt = dict(started_utc=dt.datetime.now(dt.timezone.utc).isoformat(),
    pid=process.pid, command=command, detached_session=True,
    purpose='allow the full gate to exceed the attached tool process lifetime')
with (here/(label+'_launcher.json')).open('x') as output:
    json.dump(receipt, output, indent=2)
    output.write('\n')
time.sleep(2)
if process.poll() is not None:
    raise SystemExit('gate launcher exited early; inspect its transcript')
print(json.dumps(receipt, sort_keys=True), flush=True)
