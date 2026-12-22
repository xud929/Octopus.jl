"""Check stage 7/8 and historical tables separately. Run with the reports directory."""
import csv
import sys
from collections import Counter
from pathlib import Path

def rows(path):
    with path.open() as f:
        return list(csv.DictReader(f, delimiter="\t"))

root=Path(sys.argv[1])
for stage in (7,0):
    d=root/f"stage{stage}"
    cases=rows(d/"cases.tsv")
    problems=rows(d/"exceptions.tsv")
    print("Compared with",stage)
    assert len(cases)==len({(r["arm"],r["backend"],r["record"]) for r in cases})==320
    assert all(x["compiled_projected"]=="True" for x in cases)
    for x in cases:
        hybrid = stage==0 and x["record"].startswith("GaussianPICPoissonSolver") and x["arm"] in ("baseline","repeat")
        assert x["configuration"] == ("strong_strong_collision" if hybrid else "equal"),x
    if stage==7:
        assert not rows(d/"ramp.tsv")
        assert all(float(r["max_abs"])==0 for r in rows(d/"draws.tsv"))
        assert all(r["exact"]=="True" for r in rows(d/"fixtures.tsv"))
    for b in ("cpu","cuda"):
        diff={x["record"] for x in rows(root/"api.tsv") if x["backend"]==b and x["baseline_final_sha256"]!=x["repeat_final_sha256"]}
        print("current variable endpoints",b,len(diff))
        if b=="cpu": assert not diff
        for a in ("control","baseline","repeat","same_tree"):
            selected=[x for x in cases if x["backend"]==b and x["arm"]==a]
            assert len(selected)==40
            issues=[x for x in problems if x["backend"]==b and x["arm"]==a]
            assert {x["record"] for x in selected if x["accepted"]=="False"} == {x["record"] for x in issues}
            misses=[x["record"] for x in selected if float(x["endpoint_max_abs"])>float(x["bound"])]
            print(b,a,'accepted',sum(x["accepted"]=="True" for x in selected),
                  'endpoint peak',max(float(x["endpoint_max_abs"]) for x in selected),
                  'endpoint misses',misses,
                  'exceptions',dict(Counter(x['output'].strip('/').split('/')[0] for x in issues)))
