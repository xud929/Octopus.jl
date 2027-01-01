# U3 · Exact comparison of repeat observations

edf014b53ca24cecacb62b25514ed69a

Read-only at `a6190c5d7e846eccff958ec71e17d72453e8f4c1`, Unix
1798769164–1798769211, Python 3.13.14, one CPU thread. `git rev-parse HEAD`
matched and `git status --short` was empty before and after.
Read `validation/api_migration_compare.py:306–412,639–844` line by line.
Inspected `same`, `applies`, `output_key_status`, `environments`, `beam_count`,
`control_floor` and `physics_outputs` selectively.

### LEAD U3-1 [Moderate, confidence high] validation/api_migration_compare.py:337

Claim: A one-step change in a single repeat moment passes both default comparison and comparison with an unrelated output declaration.
Mechanism: `physical` includes primary outputs only. Lines 769–770 compare those projections, then lines 793–812 accept the result without examining controls on the ordinary route.
Repro: Run the probe below. Rows 1 and 2 each produce `exact [] 0` and `exact_after_declarations [] 0`. Row 0 produces `different ['outputs'] 0` twice.

### LEAD U3-2 [Moderate, confidence high] validation/api_migration_compare.py:769

Claim: A wrong repeat number, flipped split flag, reversed controls or one missing output still passes the ordinary comparison.
Mechanism: Even with the expected count intact, neither the physics nor receipt projection carries the repeat identity or window. The environment count check at lines 307–318 cannot distinguish these edits.
Repro: Rows `id`, `flag`, `order` and `drop` each give the same two positive verdicts as the unchanged pair. `remove` also passes when records are supplied directly, bypassing the environment count check.

## Probe and controls

Run from the repository root at intake. `step9_pair` uses the original
parent and first writer. The ordinary comparisons use two copies of
the first writer. The in-memory file stub supplies six empty coordinate
vectors with matching hashes. Only the declared arm removes
`turn_modulation` from each available output. These probes do not
exercise filesystem loading, real coordinate differences, compiled
projections, Julia, GPU or MPI.

```sh
python3 -B - <<'PY'
from copy import deepcopy
from pathlib import Path
from unittest.mock import patch
import json, math
import validation.api_migration_compare as c

n = 'ws_derived_Float64_artifact_rank0.toml'
data = json.loads(Path('docs/history/deploy_migration_2026_12_30_evidence/records.json').read_text())
a = data['d03cafae']['records'][n]
parent = data['272301ee']['records'][n]
d = dict(id='mod',kind='output_key',old='present',new='absent',records=[n],
         key='turn_modulation',reason='probe',source='U3')
for edit in ('none', 0, 1, 2, 'id', 'flag', 'drop', 'remove', 'order', 'elapsed'):
    b = deepcopy(a)
    t = b['controls']
    if type(edit) is int:
        m = [b,*t][edit]['outputs']['moments']['beam1']['m100000']
        m[0] = math.nextafter(m[0],math.inf)
    if edit == 'id': t[0]['repeat'] = 7
    if edit == 'flag': t[0]['split'] = False
    if edit == 'drop': del t[1]['outputs']
    if edit == 'remove': t.pop()
    if edit == 'order': t.reverse()
    if edit == 'elapsed': t[1]['outputs']['execution']['elapsed'][0] += 3.0
    try:
        c.step9_pair(parent,b,n)
        print(edit,'matched')
    except ValueError as exc:
        print(edit,exc)
    p=deepcopy(a)
    for x in (p,b):
        x['initial_hashes'] = x['final_hashes'] = [c.sha256(bytes(48))]
        for w in x['controls']:
            w['initial_digests'] = w['digests'] = x['initial_hashes']
    with patch.object(c,'records',lambda root:{n:(Path(n),p if root=='old' else b)}), \
         patch.object(Path,'read_bytes',return_value=bytes(48)):
        for decl in ([],[d]):
            if decl:
                for w in [b,*t]:
                    if 'outputs' in w: del w['outputs']['turn_modulation']
            r=c.compare('old','new',decl)
            print(r['status'],r['cases'][0]['physics_differences'],r['declarations_unmet'])
PY
```

`step9_pair` accepted the unchanged pair and a three-second clock change.
It refused both repeat edits as `undeclared changes in controls`, the primary
edit as `undeclared changes in outputs`, and the missing second output as
`window 2: missing artifact`. The split window retained turns 1 and 2,
the whole window 0 through 2. The first `m100000` entries before editing
were `2.7582498042196225e-06` and `-7.2934897966907905e-06` respectively.
