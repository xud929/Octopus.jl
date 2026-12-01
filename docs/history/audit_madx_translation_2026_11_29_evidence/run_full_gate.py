"""Run one exclusive full GPU gate and retain a final-tree receipt."""
from pathlib import Path
import datetime as dt
import hashlib
import json
import os
import re
import subprocess
import sys
import time

repo = Path(__file__).resolve().parents[3]
label = sys.argv[1] if len(sys.argv) == 2 else 'gate_01'
if not re.fullmatch(r'gate_[0-9]+', label):
    raise SystemExit('usage: run_full_gate.py gate_<number>')
directory = Path(__file__).resolve().parent / label
directory.mkdir(exist_ok=False)
receipt_path = directory / 'receipt.json'
driver_hash = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()

def utc():
    return dt.datetime.now(dt.timezone.utc).isoformat()

def fingerprint():
    names = subprocess.check_output(
        ['git', 'ls-files', '--cached', '--others', '--exclude-standard'], cwd=repo,
        text=True).splitlines()
    rows = []
    for name in sorted(set(names)):
        if name.startswith('docs/history/audit_madx_translation_2026_11_29_evidence/'):
            continue  # this run's growing execution records are not inputs
        path = repo / name
        if path.is_file():
            rows.append(dict(path=name, sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
    encoded = json.dumps(rows, sort_keys=True, separators=(',', ':')).encode()
    return dict(sha256=hashlib.sha256(encoded).hexdigest(), files=rows)

def stream(command, filename, environment):
    with (directory / filename).open('w', buffering=1) as output:
        process = subprocess.Popen(command, cwd=repo, env=environment,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
            errors='replace', bufsize=1)
        for line in process.stdout:
            output.write(line)
            print(line, end='', flush=True)
        return process.wait()

environment = dict(os.environ)
environment['OCTOPUS_REQUIRE_GPU_CONTRACT'] = '1'
command = ['julia', '--project=.', '--threads=4', '-e',
           'using Pkg; Pkg.test(julia_args=["--threads=4"])']
before = fingerprint()
(directory / 'input_fingerprint.json').write_text(json.dumps(before, indent=2)+'\n')
receipt = dict(status='running', completed=False, passed=False, started_utc=utc(),
    command=command, working_directory=str(repo), threads=4, lane='full',
    driver_sha256=driver_hash, input_sha256=before['sha256'],
    base_commit=subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=repo, text=True).strip(),
    environment_overrides=dict(OCTOPUS_REQUIRE_GPU_CONTRACT='1'))
receipt_path.write_text(json.dumps(receipt, indent=2, sort_keys=True)+'\n')
start = time.monotonic()
preflight = ['julia', '--startup-file=no', '--project=.', '--threads=4', '-e',
    'using CUDA; println("GATE_CUDA_FUNCTIONAL=", CUDA.functional()); '
    '@assert CUDA.functional(); println("GATE_CUDA_DEVICE=", CUDA.device()); CUDA.versioninfo()']
preflight_exit = stream(preflight, 'cuda_preflight.txt', environment)
receipt['cuda_preflight_exit_code'] = preflight_exit
if preflight_exit == 0:
    exit_code = stream(command, 'transcript.txt', environment)
else:
    exit_code = None
transcript_path = directory / 'transcript.txt'
raw = transcript_path.read_text() if transcript_path.exists() else ''
clean = re.sub(r'\x1b\[[0-?]*[ -/]*[@-~]', '', raw)
after = fingerprint()
receipt.update(completed=True, finished_utc=utc(), elapsed_seconds=time.monotonic()-start,
    exit_code=exit_code, final_input_sha256=after['sha256'],
    inputs_unchanged=before == after,
    driver_unchanged=driver_hash == hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
    cuda_arm_executed='CUDA arm: ' in clean and 'CUDA arm wall time: ' in clean,
    cuda_arm_skipped='NO CUDA DEVICE: the gate\'s CUDA arm did not run' in clean,
    pkg_test_reported_pass=bool(re.search(r'Testing\s+Octopus tests passed', clean)),
    skip_observations=[line for line in clean.splitlines()
        if re.search(r'LANE SKIP|NO CUDA DEVICE|Test Broken|\bSKIP\b|not verified|not run|skipped', line, re.I)])
receipt['passed'] = (preflight_exit == 0 and exit_code == 0 and
    receipt['inputs_unchanged'] and receipt['driver_unchanged'] and
    receipt['cuda_arm_executed'] and not receipt['cuda_arm_skipped'] and
    receipt['pkg_test_reported_pass'])
receipt['status'] = 'passed' if receipt['passed'] else 'failed'
receipt_path.write_text(json.dumps(receipt, indent=2, sort_keys=True)+'\n')
print('FINAL_GATE_RECEIPT '+json.dumps({k:v for k,v in receipt.items()
    if k not in ('skip_observations',)}, sort_keys=True), flush=True)
raise SystemExit(0 if receipt['passed'] else 1)
