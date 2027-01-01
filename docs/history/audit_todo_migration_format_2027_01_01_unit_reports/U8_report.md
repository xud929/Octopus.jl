# U8 · Repeat coverage in the comparator and device archive

dec1737cd5de478aa9b6a8e48369182f

Unix 1798789524–1798789593 by `date +%s`. `git rev-parse HEAD` gave
`f8f83b40db29d1ae9ed4e8ae9babd3f999959bf7`. The detached clone was clean
before and after. Read `validation/api_migration_compare.py:317–372,550–650,724–872`
line by line. Checked U4-2 and the frozen repeat verifier. Ran Python
3.13.14 on one CPU thread. The probe substitutes parsed TOML and matching
coordinate bytes in memory. It exercises `records`, `compare` and the
device rule on CPU evidence. No Julia, GPU, suite, CLI or disk writes.

### LEAD U8-1 [Moderate, confidence high] validation/api_migration_compare.py:558

Claim: Two stripped copies of either early revision compare as exact even with their original driver identities available.
Mechanism: `records` uses the environment only for repeat counts. `control_artifacts` infers missing observations from `turn_values` alone. The two empty `control_outputs` projections agree.
Repro: Run the command below. Each early `ab` row gave three `exact` results. Omitting both environments also gave `exact` without identifying the unavailable provenance.

### LEAD U8-2 [Moderate, confidence high] validation/api_migration_compare.py:613

Claim: The device rule accepts stripped early archives at both floors and one-sided stripping at a positive floor.
Mechanism: Archive validation uses the same permissive output check. The positive-floor rule compares primary observations and permits an absent output floor, so it can accept unequal repeat coverage.
Repro: Run the command below. Each early `c` row gave `exact` at both device floors. Each `a` and `b` row gave `within_device_floors` at 1e−10.

## Controls and reproduction

The genuine stage-0 pair and all three intact pairs gave `exact`.
Removing only the first control output on both sides gave `different`
for all three. The `live` record refused every stripped input used by
the comparison. A default comparison ignores `c`. The three columns
use default comparison, device floor zero and a synthetic archive
endpoint floor of 1e−10, with the default factor 2.

```sh
PYTHONPATH=docs/history/todo_migration_repeats_2026_12_31_evidence python3 -B - <<'PY'
from verify import RUNS, NAME, api, Path, deepcopy, patch, struct, tomllib, tarfile, HISTORY
with tarfile.open(HISTORY / "audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/green_runs_records.tar.gz") as t:
    n = next(n for n in t.getnames() if n.endswith("/"+NAME))
    legacy = tomllib.loads(t.extractfile(n).read().decode())
    env = tomllib.loads(t.extractfile(n.split('/')[0]+"/environment_rank0.toml").read().decode())
raw = struct.pack("<qd", 1, 0.) * 6
def trial(r, e, cuts="", floor=None, count=2):
    data = {}
    for side in "abc":
        row = deepcopy(r)
        row["initial_hashes"] = row["final_hashes"] = [api.sha256(raw)]
        for i,c in enumerate(row["controls"]):
            c["initial_digests"] = c["digests"] = row["initial_hashes"]
            if side in cuts and i<count: del c["outputs"]
        if side=="c": row["controls"][0]["differences"][0] = floor or 0.
        data[Path(side)/NAME] = row
        if e: data[Path(side)/"environment_rank0.toml"] = e
    def glob(p,g): return [k for k in data if k.parent==p and k.match(g)]
    def payload(p): return str(p).encode() if p in data else raw
    with patch.object(Path,"glob",glob), patch.object(Path,"read_text",lambda p:str(p)), patch.object(Path,"read_bytes",payload), patch.object(tomllib,"loads",lambda s:data[Path(s)]):
        return api.compare("a","b",device="c" if floor is not None else None)["status"]
print("legacy", trial(legacy,env))
for k in ("272301ee","d03cafae","live"):
    r,e = RUNS[k]["records"][NAME], RUNS[k]["environment"]
    print(k, trial(r,e), trial(r,e,"ab",count=1), trial(r,None,"ab"))
    for cuts in ("ab","c","a","b"):
        print(cuts, [trial(r,e,cuts,f) for f in (None,0.,1e-10)])
PY
```
