"""Recompute stage 2 summary from the tracked measurements, Python 3.11."""
import csv
import statistics as stats
from pathlib import Path
from collections import Counter

root = Path(__file__).resolve().parent

def read(file):
    with (root/file).open() as f:
        return list(csv.DictReader(f, delimiter="\t"))

def report():
    cases, errors = read("cases.tsv"), read("exceptions.tsv")
    assert len(cases) == 320
    assert all(r["compiled_projected"] == "True" and r["configuration"] == "equal" for r in cases)
    assert set((r["arm"],r["backend"],r["record"]) for r in cases if r["accepted"] == "False") == {
        (r["arm"],r["backend"],r["record"]) for r in errors}
    print("Changes",Counter(r["category"] for r in read("changes.tsv")))
    for why in ("D8", "7a"):
        changed = [r for r in read("ramp.tsv") if r["change"] == why]
        print(why, "ramp rows",len(changed), "max by coordinate", *(max(float(r[k]) for r in changed)
            for k in "x px y py z pz".split()))
    for b in ("cpu","cuda"):
        for arm in ("control","baseline","repeat","same_tree"):
            subset = [r for r in cases if r["arm"]==arm and r["backend"]==b]
            assert len(subset)==40
            print(arm,b,"accepted",sum(r["accepted"]=="True" for r in subset),"of",len(subset))
            for precision in ("Float32","Float64"):
                selected = [r for r in subset if precision in r["record"]]
                failed = [r for r in errors if r["arm"]==arm and r["backend"]==b and precision in r["record"]]
                draws = [r for r in read("draws.tsv") if r["arm"]==arm and r["backend"]==b and precision in r["record"]]
                assert len(selected)==20 and len(draws)==36
                types = Counter(r["output"].lstrip("/").split("/")[0] for r in failed)
                maximum = max(float(r["endpoint_max_abs"]) for r in selected)
                print(" ",precision,"endpoint max",maximum,"draw max",max(float(r["max_abs"]) for r in draws),
                      "exceptions",len(failed),dict(types))
        original = read("old-phase-"+b+".tsv")
        bounds = {r["record"]:float(r["bound"]) for r in cases if r["arm"]=="control" and r["backend"]==b}
        assert len(original)==36 and all(r["unchanged_initial"]=="true" for r in original)
        print("old phase",b,len(original),"exact",sum(r["unchanged_final"]=="true" for r in original),
              "max",max(float(r["max_abs"]) for r in original),
              "above stage 0",sum(float(r["max_abs"])>bounds[r["case"]] for r in original))
    for r in read("fixtures.tsv"):
        if r["record"].startswith("rf."):
            print(r["backend"],r["record"],r["quantity"],r["changed_count"],r["max_abs"])

def timing():
    new, prior = read("production.tsv"),read("../turn_values_stage1b_2026_12_21_evidence/production.tsv")
    def key(r):
        return tuple(r[k] for k in ("backend","type","length","dynamic"))
    old = {key(r):r for r in prior}
    assert len(new)==len(old)==40 and set(map(key,new))==set(old)
    for r in new:
        assert all(r[k]==old[key(r)][k] for k in ("digest","short_digest","n"))
        assert int(r["bytes_per_100"])==0
        med = lambda col: stats.median(float(x) for x in r[col].split(","))
        assert abs(med("live_turns")-float(r["live_ns"]))<=1
        r["wall_pct"]=100*(med("live_windows")/med("plain_windows")-1)
    for b in ("cpu","cuda"):
        for t in ("Float32","Float64"):
            group = [r for r in new if r["backend"]==b and r["type"]==t]
            print(b,t,"rows",len(group),"misses",sum(r["target"]=="miss" for r in group))
            for k in ("host_pct","total_pct","wall_pct","short_pct"):
                values = [float(r[k]) for r in group]
                print(" ",k,min(values),max(values))
    before, after = read("noise-before.tsv"), read("noise-after.tsv")
    assert len(before)==len(after)==4
    for x,y in zip(before,after,strict=True):
        assert key(x)==key(y)
        if y["type"]=="Float64":
            assert x["digest"]==y["digest"]
        print("noise", *key(y), "equal",x["digest"]==y["digest"])
        for k in ("bytes_per_100","host_ns","host_pct","live_ns","wall_ns"):
            print(" ",k,x[k],y[k])

if __name__ == "__main__":
    report()
    timing()
