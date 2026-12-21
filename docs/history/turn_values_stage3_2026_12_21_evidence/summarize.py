"""Pass the path containing stage2 and stage0 distance reports, e.g. the evidence directory."""
import collections
import csv
from pathlib import Path
import sys

def data(path):
    with path.open() as f:
        return list(csv.DictReader(f, delimiter="\t"))

root = Path(sys.argv[1])
for stage in ("stage2", "stage0"):
    print("Prior:", stage)
    d = root / stage
    cases, errors = data(d / "cases.tsv"), data(d / "exceptions.tsv")
    assert len(cases) == 320
    assert all(v["configuration"] == "equal" and v["compiled_projected"] == "True" for v in cases)
    if stage == "stage2":
        assert all(float(v["max_abs"]) == 0 for v in data(d / "draws.tsv"))
        assert all(v["exact"] == "True" for v in data(d / "fixtures.tsv"))
        assert not data(d / "ramp.tsv")
    for arm in ("control", "baseline", "repeat", "same_tree"):
        for backend in ("cpu", "cuda"):
            def select(rows):
                return [r for r in rows if r["backend"] == backend and r["arm"] == arm]
            x, e = select(cases), select(errors)
            assert len(x) == 40
            accepted = sum(v["accepted"] == "True" for v in x)
            assert {r["record"] for r in e} == {r["record"] for r in x if r["accepted"] == "False"}
            peak = max(float(v["endpoint_max_abs"]) for v in x)
            print(arm, backend, accepted, "accepted, endpoint peak", peak)
            by = collections.defaultdict(list)
            for row in e:
                by[row["output"].lstrip("/").split("/")[0]].append(row)
            for key, rows in sorted(by.items()):
                high = max(rows, key=lambda r: float(r["max_abs"]))
                print("  ", key, len(rows), "in", len(set(r["record"] for r in rows)), "records",
                      "peak", high["max_abs"], "bound", high["bound"], high["output"], high["record"])
