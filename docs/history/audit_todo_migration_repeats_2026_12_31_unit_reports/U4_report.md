# U4 · Repeat observations and device floors

d0bccfe622114d4390b12c2cd1cc8b60

At `a6190c5d7e846eccff958ec71e17d72453e8f4c1`, Unix 1798769188–1798769240 by
`date +%s`. `git rev-parse HEAD` and `git --no-optional-locks status --short --branch`
confirmed a clean detached clone. Read `validation/api_migration_compare.py:445–638,862–992`
and `validation/api_migration_preservation.jl:484–546` line by line.
Ran Python 3.13.14 in memory on one CPU thread. No Julia, suite, GPU or
file writes. These are reader probes using CPU evidence and synthetic
device inputs.

### LEAD U4-1 [Moderate, confidence high] validation/api_migration_compare.py:599

Claim: The deterministic device branch accepts a changed moment in either control with the primary record unchanged.
Mechanism: `output_floors` validates both windows and measures a whole-window floor. At zero endpoint floor the verdict consults only the supplied physical projections and coordinate comparisons.
Repro: Run the first command below. Both `distance=0` rows at zero endpoint floor returned `True` despite a one-step edit.

### LEAD U4-2 [Minor, confidence high] validation/api_migration_compare.py:547

Claim: Removing both control outputs from an early post-stage-7 record gives the same unavailable-floor result as a genuine stage-0 record.
Mechanism: `turn_values` identifies the newer format, while `272301ee` and `d03cafae` both still contain `turn_modulation`. Absence alone cannot establish the producer's generation.
Repro: Run the second command below. Both early revisions returned `None` with both outputs removed. `live` raised `missing control artifacts`. Removing just one output always raised `missing or unexpected artifact`.

## Controls and reproduction

The producer alternates split and whole executions for three turns and
only reads artifacts on rank zero. The measured split retained turns
1 and 2 and the whole retained 0 through 2. For absolute turn 1,
one Float64 step measured `4.235164736271502e-22`. With synthetic
`F_r=1e-10` and factor 2 the split edit contributed zero floor, accepting
primary distances 0 only. The whole edit supplied one step of floor,
accepting 0, 1 and 2 and refusing 3. Both windows refused an infinite
moment. `self_controls()` passed.

```sh
python3 -B - <<'PY'
import copy, json, math
from validation import api_migration_compare as m
m.self_controls()
d=json.load(open("docs/history/deploy_migration_2026_12_30_evidence/records.json"))
a=d["live"]["records"]["ws_derived_Float64_artifact_rank0.toml"]
def obs(r): return r["outputs"]["moments"]["beam1"]["m100000"]
coords=[dict(beam=1,stage=s,exact=True,max_abs_difference=0.) for s in ("initial","final")]
for j in (0,1):
 for noisy in (0.,1e-10):
  for distance in (0,1,2,3):
   b=copy.deepcopy(a)
   b["controls"][0]["differences"][0]=noisy
   for w in (b,*b["controls"]):
    k=int(w.get("split",False))
    obs(w)[1-k]=math.nextafter(obs(w)[1-k],math.inf,steps=distance+(w is b["controls"][j]))
   z=m.device_judgement(a,b,None,coords,m.physical(a),m.physical(b),2.,())
   print(j,noisy,distance,m.output_floors(b)["/moments/beam1/m100000"],z["class"],z["accepted"])
for j in (0,1):
 b=copy.deepcopy(a)
 obs(b["controls"][j])[0]=math.inf
 try: m.output_floors(b)
 except ValueError as e: print("refused",j,e)
PY
```

The stage-0 archive contained 24 rank-zero artifact records and 26
controls. None carried outputs. All 24 returned unavailable output
floors and zero endpoint floors.

```sh
python3 -B - <<'PY'
import copy, json, tarfile, tomllib
from validation import api_migration_compare as m
d=json.load(open("docs/history/deploy_migration_2026_12_30_evidence/records.json"))
for key in ("live","272301ee","d03cafae"):
 a=d[key]["records"]["ws_derived_Float64_artifact_rank0.toml"]
 for indexes in [(0,),(1,),(0,1)]:
  b=copy.deepcopy(a)
  for j in indexes: del b["controls"][j]["outputs"]
  try: print(key,indexes,m.output_floors(b))
  except ValueError as e: print(key,indexes,e)
with tarfile.open("docs/history/audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/green_runs_records.tar.gz") as t:
 rows=[tomllib.loads(t.extractfile(n).read().decode()) for n in t.getnames() if n.endswith('_artifact_rank0.toml')]
 print(len(rows),sum(len(x['controls']) for x in rows),sum('outputs' in c for x in rows for c in x['controls']),sum(m.output_floors(x) is None for x in rows),sum(m.control_floor(x)==0 for x in rows))
PY
```

Default CLI comparison and declaration integration lie outside this unit.
The positive-floor results describe the measured reader rules and
supply no new physics tolerance.
