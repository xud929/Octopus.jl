"""Run this single trusted task via the standalone campaign worker interface."""
import json
import os
from pathlib import Path
import subprocess
import sys
import uuid

here = Path(__file__).resolve().parent
root = here.parents[2]
request = json.load(sys.stdin)
if (request["version"] != 1 or request["task_id"] != "57.8" or request["prior"]
        or request["inputs"] or len(request["outputs"]) != 1
        or os.environ["JULIA_NUM_THREADS"] != "4" or os.environ["CUDA_VISIBLE_DEVICES"] != ""):
    sys.exit("expected one standalone CPU 57.8 request with four threads and one output")
head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
# The scheduler guards the full checkout. Also check the runtime inputs here.
if head != request["head"] or subprocess.check_output(
        ["git", "status", "--porcelain", "--", "src", "Project.toml", "Manifest.toml"], cwd=root):
    sys.exit("worker checkout changed")
julia, = sys.argv[1:]
if not Path(julia).is_absolute():
    sys.exit("supply the approved absolute Julia executable")
output = subprocess.check_output(
    [julia, "--startup-file=no", "--project=.", "--threads=4", str(here / "probe.jl")],
    cwd=root, text=True)
json.dump(dict(task_id=request["task_id"], attempt_id=request["attempt_id"],
               session=uuid.uuid4().hex, files={request["outputs"][0]: output},
               summary="Repeated the counter and storage measurements with the Julia probe "
                       "in docs/history/deploy_streams_2026_12_30_evidence."), sys.stdout)
