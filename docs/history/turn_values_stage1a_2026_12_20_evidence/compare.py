"""Regenerate the reported distances. Run from the repository root.
python3 -B docs/history/turn_values_stage1a_2026_12_20_evidence/compare.py STAGE0 CONTROL STAGE1A OUTPUT
CONTROL contains cpu/api and cuda/api captured with the stage 0 driver.
STAGE0 and STAGE1A have the directory layout of turn_value_preservation.py.
Return 1 if any comparator verdict is different, even on the controls.
"""
from pathlib import Path
import sys
import tomllib
import csv

sys.path.insert(0, "validation")
import api_migration_compare as api
import turn_value_preservation as tv


def compare_arms(old, new, arm, backend, cases, failures):
    gpu = backend == "cuda"
    report = api.compare(old, new, device=old if gpu else None)
    assert not report["missing"] and not report["extra"]
    assert report["records_compared"] == 40 and report["configuration_status"] == "exact"
    first, second = api.records(old), api.records(new)
    passed = 0
    for r in report["cases"]:
        name = r["case"]
        assert r["compiled"]["equal"] and r["configuration"]["equal"]
        assert all(c["exact"] for c in r["coordinates"] if c["stage"] == "initial")
        a, b = first[name][1], second[name][1]
        rule = r.get("device_rule", {})
        diff = max(c["max_abs_difference"] for c in r["coordinates"] if c["stage"] == "final")
        cases.writerow((arm,backend,name,diff,rule.get("F_r",0),r["physics_exact"],r["physics_accepted"]))
        passed += r["physics_accepted"]
        if r["physics_accepted"]:
            continue
        if r["physics_differences"] != ["outputs"] or (gpu and not rule.get("final_accepted",False)):
            failures.writerow((arm,backend,name,"+".join(r["physics_differences"]) or "coordinates",
                               diff,api.control_floor(a),api.control_floor(b),2*rule.get("F_r",0)))
        left, right = (api.leaves(api.physics_outputs(x,())) for x in (a,b))
        assert left.keys() == right.keys()
        f1,f2 = (api.output_floors(x,()) for x in (a,b))
        for k in sorted(left):
            d = api.series_difference(left[k],right[k])
            bound = 2*max(f1[k],f2[k]) if gpu and rule.get("F_r",0)>0 else 0.0
            if d>bound:
                failures.writerow((arm,backend,name,k,d,f1[k],f2[k],bound))
    print(arm, backend, passed, "of 40 accepted")
    return passed == 40


def ramps(old, new, backend, rows):
    for file in sorted(old.glob("*_split*.toml")):
        left, right = [tomllib.loads((root/file.name).read_text()) for root in (old,new)]
        assert left["initial_digest"] == right["initial_digest"]
        for x,y in zip(left["rows"],right["rows"],strict=True):
            assert all(x[k] == y[k] for k in x if k not in {"coordinates","digest"})
            if x["digest"] == y["digest"]:
                continue
            assert left["case"] == "weak_derived" and not left["flat"] and x["next_turn"]>=2
            deltas = [max(abs(u-v) for u,v in zip(a,b,strict=True))
                      for a,b in zip(x["coordinates"],y["coordinates"],strict=True)]
            rows.writerow((backend,file.name,x["next_turn"],x["compiled_kbb"],y["counterfactual_live_kbb"],
                           *deltas,x["digest"],y["digest"]))


def main(original, control, migrated, dest):
    dest.mkdir(parents=True,exist_ok=True)
    good = True
    with (dest/"cases.tsv").open("w") as c, (dest/"exceptions.tsv").open("w") as e, (dest/"ramp.tsv").open("w") as f:
        cases, failures, rows = (csv.writer(s,delimiter="\t",lineterminator="\n") for s in (c,e,f))
        cases.writerow("arm backend record endpoint_max_abs control_floor exact accepted".split())
        failures.writerow("arm backend record output max_abs first_floor second_floor bound".split())
        rows.writerow("backend record next_turn construction_kbb live_entrance_kbb x px y py z pz old_sha256 new_sha256".split())
        for backend in tv.BACKENDS:
            baseline = original/"baseline"/backend
            for arm,root in [("control",control)]+[(a,migrated/a) for a in tv.PASSES]:
                good &= compare_arms(baseline/"api",root/backend/"api",arm,backend,cases,failures)
            ramps(baseline/"ramp",migrated/"baseline"/backend/"ramp",backend,rows)
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main(*map(Path,sys.argv[1:])))
