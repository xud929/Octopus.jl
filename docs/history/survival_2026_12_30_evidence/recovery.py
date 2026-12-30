"""Interrupt an observer after a live read. Never signal or start the Julia job."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

pid = int(sys.argv[1])
cmd = Path(f"/proc/{pid}/cmdline").read_bytes()
assert b"validation/tracking_backend_consistency.jl" in cmd

def matching():
    hits = []
    for proc in Path("/proc").glob("[0-9]*"):
        try:
            if proc.stat().st_uid == os.getuid() and (proc / "cmdline").read_bytes() == cmd:
                hits.append(int(proc.name))
        except (FileNotFoundError, PermissionError, ProcessLookupError):
            continue
    return hits

def live(state):
    check, = [c for c in state["checks"] if c["process"]["pid"] == pid]
    assert check["liveness"] == "running" and check["gate"] == "unverified"
    assert matching() == [pid]
    return check

initial = live(json.loads(subprocess.check_output(["tools/agent", "observe", str(pid)])))
monitor = subprocess.Popen([sys.executable, "-B", "-u", "-c", """
import json, subprocess, time
print(json.dumps(json.loads(subprocess.check_output(['tools/client','codex','resume']))))
time.sleep(60)
"""], stdout=subprocess.PIPE)
try:
    assert initial == live(json.loads(monitor.stdout.readline()))
finally:
    monitor.terminate()
    monitor.wait()
assert monitor.returncode == -15
for adapter in ("claude", "codex"):
    after = live(json.loads(subprocess.check_output(["tools/client", adapter, "resume"])))
    assert after == initial
    identity = json.dumps(after["process"], sort_keys=True).encode()
    print(adapter, "monitor exit", monitor.returncode, "matched jobs", matching(),
          after["liveness"], "gate", after["gate"], "identity", hashlib.sha256(identity).hexdigest())
