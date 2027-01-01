"""Run python3 -B neighbours.py from the project root. Python 3.11+, tracked inputs only.

The previous repeat harness patched a one-argument loader. Keep its test
functions and supply records at the file boundary instead. The previous
step-9 harness pins the old tool by hash. Replay its data checks separately.
"""
import importlib.util
import json
import sys

from verify import HISTORY, NAME, RUNS, api, compare, replay


def load(directory):
    folder = HISTORY / directory
    sys.path.insert(0, str(folder))
    spec = importlib.util.spec_from_file_location(directory, folder / "verify.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def trial(left, right, declarations=(), device=False):
    old = left, {}
    return replay(old, (right, {}), old if device else None, declarations=declarations)


if not __debug__:
    raise SystemExit("run with Python assertions enabled")
prior = load("todo_migration_repeats_2026_12_31_evidence")
prior.compare = trial
prior.controls()
prior.declarations()
prior.floors()
print("Repeat observations, output declarations and both floor branches passed")
bare = RUNS["live"]["records"][NAME.replace("artifact", "bare")]
nonroot = dict(bare, output=True, receipts=[dict(consumer="run_artifact_output", values={"execution": "nothing"})])
for record, name in ((bare, NAME.replace("artifact", "bare")), (nonroot, NAME.replace("rank0", "rank1"))):
    pair = record, {}
    row = compare(pair, pair, name=name)
    assert row["exact"] and row["control_output_counts"] == row["control_output_provenance"] == {"old": None, "new": None}
lost = dict(nonroot, receipts=[dict(consumer="run_artifact_output", values={"execution": 1})])
assert trial(lost, lost)["cases"][0]["invalid_artifacts"]["old"] == "missing run artifact"
print("Bare, non-root and missing primary controls passed")
step = load("deploy_migration_2026_12_30_evidence")
for key, run in RUNS.items():
    step.check_run(run, api.STEP9_OLD if key == "272301ee" else api.STEP9_NEW)
result = step.check_delta(*(RUNS[k] for k in step.REVISIONS))
assert api.same(result, json.loads((step.HERE / "controls.json").read_text()))
step.repeat(RUNS["live"]["repeat"], RUNS["live"])
print("Step 9 arms", len(RUNS), "refusals", len(result["refused"]))
rules = api.load_declarations(HISTORY / "api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json")
assert len(rules) == 4
print("Stage 7 declarations", len(rules))
