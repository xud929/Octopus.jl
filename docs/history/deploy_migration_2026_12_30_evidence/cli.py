"""python3 -B cli.py WORK. Exercise the real comparator on the raw runs."""
import json
import math
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

from capture import HERE, ROOT, REVISIONS, require

work = Path(sys.argv[1])
old, new, lock, live = [work / ("run-" + rev) for rev in REVISIONS]
declaration = HERE / "declarations.json"
summary = {}


def run(label, target, code, status, declarations=declaration, *, base=old, count=4):
    cmd = [sys.executable, "-B", ROOT / "validation/api_migration_compare.py", base, target]
    if declarations:
        cmd.extend(["--declare", declarations])
    result = subprocess.run(cmd, text=True, capture_output=True)
    require(result.returncode == code, label + " " + result.stderr)
    if not result.stdout:
        require(code != 0 and status in result.stderr, label)
        summary[label] = {"exit": code, "refusal": status}
        return
    row = json.loads(result.stdout)
    require(row["status"] == status and row["exit_code"] == code and row["records_compared"] == count, label)
    summary[label] = dict(exit=code, status=status, unmet=row["declarations_unmet"],
                          matched=[d["matched_records"] for d in row["declarations"]],
                          exact=[r["case"] for r in row["cases"] if r["exact"]],
                          max_coordinate_gap={r["case"]: max(c["max_abs_difference"] for c in r["coordinates"])
                                              for r in row["cases"]})


run("identity", old, 0, "exact", None)
run("raw", new, 1, "different", None)
run("step9", new, 0, "exact_after_declarations")
run("later_lock", lock, 1, "different")
run("current", live, 1, "different")
for key, code, status in (("d03cafae", 0, "exact_after_declarations"), ("live", 1, "different")):
    run("explicit " + key, work / ("explicit-" + key), code, status,
        base=work / "explicit-272301ee", count=2)
with TemporaryDirectory() as directory:
    target = Path(directory)
    for path in new.iterdir():
        if path.suffix in (".toml", ".txt", ".bin"):
            shutil.copyfile(path, target / path.name)
    path = target / "ws_derived_Float64_artifact_rank0.toml"
    text = path.read_text()
    series = list(re.finditer(r"(?m)^\s*m100000 = \[([^,]+),", text))
    require(len(series) == 3, "expected split, whole, primary")
    for label, hit in zip(("split", "whole", "primary"), series, strict=True):
        value = math.nextafter(float(hit[1]), math.inf)
        path.write_text(text[:hit.start(1)] + repr(value) + text[hit.end(1):])
        run(label, target, 1, "different")
    predictions = target / "predictions.json"
    decl, = json.loads(declaration.read_text())
    predictions.write_text(json.dumps([decl, dict(decl, id="duplicate")]))
    run("overlap", new, 2, "requires an exclusive exact comparison", predictions)
    omit = dict(decl, kind="output_key", key="moments", old="present", new="absent")
    predictions.write_text(json.dumps([omit, dict(omit, id="duplicate")]))
    run("two deletions", new, 2, "multiple declarations for the same output key", predictions)
    decl["new"]["s"] = 0.25
    predictions.write_text(json.dumps([decl]))
    run("wrong prediction", new, 1, "declaration step9_channel_and_probe: expected", predictions)
print(json.dumps(summary, indent=2, sort_keys=True))
