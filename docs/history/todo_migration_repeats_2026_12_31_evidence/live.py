"""Run python3 -B live.py LEFT RIGHT [READER] after the two CPU runs in the audit.

Invoke the real CLI against unchanged files and against a one-step edit in
one copied TOML. Print the observed statuses before checking the verdicts.
The input directories are read-only. Temporary copies omit the HDF5 inputs
already read by Julia. Use TMPDIR for scratch.
"""
import json
import math
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import tomllib

ROOT = Path.cwd()
sys.path.insert(0, str(ROOT / "validation"))
sys.path.insert(0, str(ROOT / "docs/history/deploy_migration_2026_12_30_evidence"))
import verify as prior
import turn_value_preservation as tv

left, right = map(Path, sys.argv[1:3])
reader = Path(sys.argv[3]) if len(sys.argv) > 3 else ROOT / "validation/api_migration_compare.py"
for folder in (left, right):
    run = prior.capture(folder, ROOT)
    prior.check_run(run, prior.api.STEP9_NEW)
    for name, record in run["records"].items():
        tv.api_record(folder / name, record, "cpu", run["environment"]["config"])
    print(folder.name, run["environment"]["julia"], run["environment"]["threads"], len(run["records"]))

failures = []


def compare(label, target, wanted, key=None, *flags):
    p = subprocess.run([sys.executable, "-B", reader, left, target, *flags],
                       text=True, capture_output=True)
    if p.stderr:
        raise RuntimeError(p.stderr)
    report = json.loads(p.stdout)
    changed = {r["case"]: r["physics_differences"] for r in report["cases"] if not r["exact"]}
    print(label, p.returncode, report["status"], changed)
    if (report["records_compared"] != 4 or report["configuration_status"] != "exact"
            or p.returncode != report["exit_code"] or p.returncode != wanted
            or report["status"] != ("different" if key else "exact")
            or changed != ({prior.ART: [key]} if key else {})):
        failures.append(label)


compare("clean", right, 0)
with TemporaryDirectory() as tmp:
    target = Path(tmp)
    for path in right.iterdir():
        if path.suffix in (".toml", ".bin", ".txt"):
            shutil.copyfile(path, target / path.name)
    path = target / prior.ART
    text = path.read_text()
    for field in ("m100000", "value"):
        hits = list(re.finditer(rf"(?m)^ *{field} = \[([^,]+),", text))
        for label, match in zip(("split", "whole", "primary"), hits, strict=True):
            old = float(match[1])
            new = math.nextafter(old, math.inf)
            print(label, field, old, new)
            path.write_text(text[:match.start(1)] + repr(new) + text[match.end(1):])
            data = tomllib.loads(path.read_text())
            window = data if label == "primary" else data["controls"][int(label == "whole")]
            group = window["outputs"]["moments"]["beam1"] if field == "m100000" else window["outputs"]["luminosity"]["ip"]
            assert group[field][0] == new and group["turn"][0] == int(label == "split")
            key = "outputs" if label == "primary" else "control_outputs"
            compare(label + " " + field, target, 1, key)
            if label == "split" and field == "m100000":
                compare("report only", target, 0, key, "--report-only")
                compare("cross thread", target, 1, key, "--allow-configuration-differences")
                compare("zero floor", target, 1, key, "--device-floors", left)
if failures:
    raise SystemExit("unexpected verdicts: " + ", ".join(failures))
