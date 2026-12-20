"""Extract the rejected series from the unchanged-tree comparisons. See the stage 0 record."""
import sys
from pathlib import Path

sys.path.insert(0, "validation")
import api_migration_compare as api

root = Path(sys.argv[1])
print("backend\trecord\toutput\tmax_abs\tfirst_floor\tsecond_floor\tbound")
for backend in ("cpu", "cuda"):
    old, new = (root / arm / backend / "api" for arm in ("baseline", "repeat"))
    report = api.compare(old, new, device=old if backend == "cuda" else None)
    assert report["configuration_status"] == "exact"
    assert not report["missing"] and not report["extra"] and report["records_compared"] == 40
    first, second = api.records(old), api.records(new)
    for row in report["cases"]:
        if row["physics_accepted"]:
            continue
        assert row["physics_differences"] == ["outputs"] and row["compiled"]["equal"]
        name = row["case"]
        a, b = first[name][1], second[name][1]
        left, right = (api.leaves(api.physics_outputs(record, ())) for record in (a, b))
        assert left.keys() == right.keys()
        f1, f2 = (api.output_floors(record, ()) for record in (a, b))
        if backend == "cuda":
            rule = row["device_rule"]
            assert rule["initial_exact"] and rule["final_accepted"] and all(rule["exact_parts"].values())
            failed = {o["path"] for o in rule["outputs"] if not o["accepted"]}
        else:
            assert all(c["exact"] for c in row["coordinates"])
            failed = {k for k in left if api.series_difference(left[k], right[k]) > 0}
        assert failed
        for key in sorted(failed):
            delta = api.series_difference(left[key], right[key])
            bound = rule["factor"] * max(f1[key], f2[key]) if backend == "cuda" else 0.0
            assert delta > bound
            print(backend, name, key, delta, f1[key], f2[key], bound, sep="\t")
