# U1 · CPU PIC mesh-cell sums

## Scope and provenance

Reading unit U1 inspected the worktree diff against `48daacec` for
ordering, double counting and stale entries after workspace reuse, skipped
pairs and missing directions. The reference is the unbatched CPU loop and
the earlier diagnosis in `docs/history/audit_numerical_2026_12_27.md:206–239`.
This is a targeted neighbour review. Paths in the first three rows are under
`src/tasks/strongstrong/`. Blob prefixes come from `git hash-object`.

| File and blob | Region read line by line |
|---|---|
| `interface.jl` · `ab3c20c9` | 444–632, 4169–4229, 4771–4800, 4869–4905, 5482–5544, recorder, window lifecycle and sink binding |
| `pic_cpu.jl` · `2d113f81` | 1–586, 678–759, 807–814, 1207–1374, 1690–1822, 2199–2312, scheduling, pair keys, skipped pairs, workspace reuse, grid and Green-cache branches |
| `gaussian_pic.jl` · `4d35c2b4` | 805–933, 1048–1343, 1423–1540, directed interactions, fallback, both schedules and owner mesh |
| `test/suite/artifact_observers.jl` · `475e9dd0` | 5383–5418, new regression, and 5419–5617, adjoining mesh checks |

Also read `AGENTS.md`, `docs/comprehensive_audit.md`, the 2026-10-18 full
audit summary and queue, and the test driver regions below. Ran source
searches, `git diff --check 48daacec` restricted to the four files (no
diagnostics), and the independent arithmetic model below. This unit ran
no Julia tests, benchmarks, CUDA, MPI or gates while the coordinator's
measurements ran. The sliced transport's assignment of owners and keys,
the external worker join implementation, GPU callers and the artifact
reader are outside this unit.

## Leads and correction

No outstanding lead in the reviewed diff. I initially suspected that
`set_global_rng!` at `artifact_observers.jl:5387` would affect later tests.
I withdrew this after tracing `test/suite/common.jl:213–221`,
`test/runtests.jl:440–453`, `test/parallel_driver.jl:304–394` and
`test/run_extracted_testsets.jl:127–135`. All three runners restore the
seed and method between units. The added test needs no extra restore.

## Clean checks

- Both pair loops build the same `(i,j) => p` table from collision order
  that they already use for luminosity. They end the mesh fold once after
  the pair loop and before any optional luminosity fold
  (`pic_cpu.jl:244–276,384–435`, `gaussian_pic.jl:1110–1118,1142–1209`).
  The per-pair CPU keys use the same first two indices for both directions
  (`pic_cpu.jl:555–574`, `gaussian_pic.jl:1256–1263`). Gaussian fallback
  returns directly to PIC before reaching its own mesh request (837–839).
  The hit, rebuild and uncached branches each record one settlement and
  return (`pic_cpu.jl:2230–2255`).
- For collision position p and direction d, slot 2(p−1)+d is unique.
  Scanning slots in increasing order, skipping holes, visits each direction
  in serial position order. The six Float64 values are copied by value.
  The fold adds directly into the existing window sums, preserving the
  order across turns. A duplicate trips before changing counters. Empty
  pairs skip both directions (`pic_cpu.jl:480–482`,
  `gaussian_pic.jl:1241–1243`). Every begin resizes and clears the slots,
  and finish detaches the position table (`interface.jl:499–527,550–583`).
- The node route settles during serial prebuild before the loop.
  Source-slice keys can repeat but the batching predicate excludes that
  route (`pic_cpu.jl:89,144–145,231–238,555–556,1751–1773`).
  The sink is absent without an artifact. A new record opens per label
  and window. The writer divides each column by its own solve count,
  skipping empty columns (`interface.jl:489–495,4178–4228,4790–4792,4888,5520`).
  The per-rank fold retains MPI's subsequent all-sum. This argument
  makes no claim of bitwise agreement across rank counts.
- The new test checks actual schedule receipts, solver variants, cache
  settings, both beam endpoints and entire mesh tables exactly over three
  turns. It expects 25 pairs every turn and 75 solves in each direction.
  That fixture exercises reuse with all slots occupied. A one-sided hole
  after a populated turn would independently exercise the reset and skip
  branches. The model below covers that case only at the arithmetic level.

## Independent arithmetic check

A single Float64 column per direction suffices to check the slot order.
The first turn fills all six slots for three pairs. The second enumerates
all 64 occupancy masks for each of 720 arrival orders, including repeated
arrival orders after missing slots drop out. Comparisons are exact. I ran
the following Python model, which produced `46080 45360 1920`. All 46,080
staged folds matched the serial fold. The two negative controls retained
stale entries (45,360 differences) or summed directly in arrival order
(1,920 differences). The first trial used 23 instead of 24 for the first
turn's fifth slot. It yielded `46080 45360 0`, so it could not distinguish
arrival order. Changing that slot brings the starting sum to 52, where
adding 1 twice after 2⁵³ rounds differently from adding both units first.

```bash
python3 - <<'PY'
from itertools import permutations
n = stale = unordered = 0
for arrivals in permutations(range(6)):
    for mask in range(64):
        n += 1
        vals = [2.**53, 3., 1., 5., 1., 7.]
        prev = [11., 13., 17., 19., 24., 29.]
        def fold(a, seq):
            s = a[:]
            for p, x in seq:
                if x is not None:
                    s[p%2] += x
            return s
        start = fold([0., 0.], enumerate(prev))
        serial = fold(start, ((p, v) for p,v in enumerate(vals) if mask>>p & 1))
        now = [(p, vals[p]) for p in arrivals if mask>>p & 1]
        slots = [None]*6
        dirty = prev[:]
        for p, v in now:
            slots[p] = dirty[p] = v
        assert fold(start, enumerate(slots)) == serial
        stale += fold(start, enumerate(dirty)) != serial
        unordered += fold(start, now) != serial
print(n, stale, unordered)
PY
```
