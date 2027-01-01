# Supervised TODO closure · January 1, 2027

The [owner approval and amendment](https://github.com/xud929/Octopus.jl/blob/0b8ffc95/docs/HANDOFF.md#8-approval)
covered a single 24-hour campaign starting January 1 at 01:42:08 UTC.
The original attended coordinator published four batches. Each full
CUDA gate passed on the exact delivered tree. Each GitHub push run
passed its offline job, all CPU shards, MPI and the accounting join
on attempt 1.

## Work completed

The opening ledger at `41ffa4aa` had 56 open rows. Nine closed.
The reviews opened 13 new rows, six of which closed in later rounds.
The remaining 47 original rows and seven new rows give 54 open at
`4282e881`. The nine pending choices and ten deferred items did
not change. The separate [scheduler change](audit_todo_schedule_2026_12_31.md)
in `0b8ffc95` removed the eight-session ceiling at the owner's request.
That direct assignment accounts for the sixteenth substantive commit.
The earlier five Markdown commits, approval, handoffs and delivery
records did not count toward the batch thresholds.

| Batch | Task | Origin | Change | Review overlap (s) |
|---:|---|---|---|---:|
| 1 | [OCT-SHARD-HEADER](https://github.com/xud929/Octopus.jl/commit/a6190c5d7e846eccff958ec71e17d72453e8f4c1) | initial | Duplicate shard report headers | 30 |
| 1 | [OCT-MIGRATION-REPEATS](https://github.com/xud929/Octopus.jl/commit/4b71377831cc0c5fe5eeabf3495fa08edfb5a150) | initial | Repeat observations outside the step-9 comparison | 23 |
| 1 | [OCT-MIGRATION-ARITY](https://github.com/xud929/Octopus.jl/commit/7a01c9d1451c0db5cc74fa4a088046d1e19554d6) | initial | Attached migration return count | 4 |
| 1 | [OCT-FIXTURE-RANGE](https://github.com/xud929/Octopus.jl/commit/9ce676c172207c5ba755f674998d4694585a101d) | initial | Fixture stream search near the UInt64 limit | 99 |
| 2 | [71.3](https://github.com/xud929/Octopus.jl/commit/27c0d20356d9682e59feadc662cc32604487770b) | initial | Thick magnet named strengths | 74 |
| 2 | [71.6](https://github.com/xud929/Octopus.jl/commit/b299ecb86e26d072857bf493cebff44e3909adb3) | initial | Dual parameters in thin cavities | 342 |
| 2 | [OCT-RNG-TYPED-GLOBAL](https://github.com/xud929/Octopus.jl/commit/f8f83b40db29d1ae9ed4e8ae9babd3f999959bf7) | discovery | Typed global draws in the suite layout check | 27 |
| 2 | [OCT-MIGRATION-FORMAT](https://github.com/xud929/Octopus.jl/commit/9fbebd21597d302c783dc55224a38d65e21a0ac1) | discovery | Distinguish legacy and stripped migration controls | 33 |
| 3 | [68.4](https://github.com/xud929/Octopus.jl/commit/0006bb706e02de0d6200929845b9d810fbcfcc32) | initial | Mixed-precision bare CUDA tracking | 86 |
| 3 | [68.3](https://github.com/xud929/Octopus.jl/commit/ba3097e725c52963295a4dbda2a5ce83bc36cc9d) | initial | Float16 damping-only validation | 163 |
| 3 | [OCT-MIGRATION-COORDINATES](https://github.com/xud929/Octopus.jl/commit/8b3e54fa8f3e18a625572672a3be6d5f2b0b8d22) | discovery | Migration coordinate lengths against recorded particle counts | 56 |
| 3 | [60.4](https://github.com/xud929/Octopus.jl/commit/3b5d98dfecc5fd99b0ca6bad0bbb39b8b7233f7f) | initial | Translator dipole mismatch | 102 |
| 4 | [OCT-RADIATION-METHOD](https://github.com/xud929/Octopus.jl/commit/bd71f8d8a3e38c9a2ef189e2bdf2fd5752a48572) | discovery | Radiation method validation and stream assignment | 77 |
| 4 | [OCT-RNG-SIGNATURE](https://github.com/xud929/Octopus.jl/commit/d6967b4391b387207be7d8f594f1a058fa4ea75a) | discovery | Draws in method argument types | 44 |
| 4 | [OCT-RADIATION-SIGMA-HINT](https://github.com/xud929/Octopus.jl/commit/3259e5fa41452cf9b007c32aa3bed79cdaf1b37a) | discovery | Emittance hint for a removed radiation size | 53 |

The overlap is the intersection of the two reported work intervals
in each round. Fifteen coordinators included the initial session
and 14 fresh threads. The original writer returned for integration
and delivery. The four terminal queues contain 30 different review
assignments and 36 successful cumulative task checks. The queues recorded no failed
transfer check. No gate needed a retry. Independent reviewer reports
and contrary controls are linked in the individual audits.

## Deliveries

The gate and CI durations are in minutes. The local interval includes package setup.
The CI interval runs from the attempt start to GitHub's final update.
The four receipt records contain the commit, tree, process log digest,
per-job evidence, skipped checks and exact accounting on acnlinj4.

| Record | Commit | Substantive changes | Full gate | Passed assertions | Units | CI | CI time |
|---|---|---:|---:|---:|---:|---|---:|
| [Batch 1](todo_delivery_1_2027_01_01.md) | `9ce676c1` | 5 | 73.9 | 211514 | 1109 | [567](https://github.com/xud929/Octopus.jl/actions/runs/53094635893) | 124.7 |
| [Batch 2](todo_delivery_2_2027_01_01.md) | `24a168d4` | 4 | 73.3 | 211954 | 1113 | [568](https://github.com/xud929/Octopus.jl/actions/runs/53152622029) | 85.0 |
| [Batch 3](todo_delivery_3_2027_01_01.md) | `0e60388c` | 4 | 68.0 | 212077 | 1116 | [569](https://github.com/xud929/Octopus.jl/actions/runs/53182067157) | 75.2 |
| [Batch 4](todo_delivery_4_2027_01_01.md) | `4282e881` | 3 | 67.2 | 212257 | 1118 | [570](https://github.com/xud929/Octopus.jl/actions/runs/53202786592) | 94.4 |

Each four-thread gate used at most eight workers. Every unit ran
exactly once. The one existing skip in each full run is the
`@elements` line built separately at `test/suite/lattice_machine.jl:4598`.
The CUDA arm ran 30 scripts with 298 passes, the MPI seam passed 3086,
and the example scripts passed 29. CPU CI cannot verify GPU execution.
The individual task records distinguish extracted checks and skipped
dependencies from these full runs. No scientific tolerances changed.

| Earlier CI | Next plan's first claim, UTC | Earlier CI completed, UTC |
|---|---|---|
| 567 | 05:31:43 | 07:33:45 |
| 568 | 14:37:02 | 15:59:56 |
| 569 | 18:41:56 | 19:55:10 |

The last verified release at 20:16:04 UTC left less time than
the next task needed before the reserve. The fourth watch ran
during that reserve. There was
no further eligible transfer. All client identities were checked
against the local reservations and their actual claims. Monitoring of the first
and second gates was interrupted. They were reconciled
against the original processes and receipts. The gap between the
second gate and its publication consumed campaign time. The first
coordinator of batch 3 resumed in its existing client after a platform
interruption. Both review assignments and the active Julia test
survived. No extra session, review, gate or push was substituted.

## Remaining work and corrections

The new open entries are in the [live ledger](../todo.md).

- `OCT-DUAL-BEAM` — Dual coordinates in beam factors
- `OCT-DUAL-REFERENCE-CHAIN` — Dual fields in a cavity reference chain
- `OCT-SUITE-BINDINGS` — Cross-file references to typed suite bindings
- `OCT-FRAME-PRECISION` — Placement frame precision in the task check
- `OCT-RADIATION-EXCITATION-RANGE` — Vanishing radiation excitation from a small product
- `OCT-PARTICLE-TUNE-METHOD` — Particle-tune method validation and stream assignment
- `OCT-RADIATION-PLACEMENT-HINT` — Radiation size advice after a placement beta override

The last selection excluded OCT-SUITE-BINDINGS. Its estimate was
2280 seconds. The final queue had less than that before the
18000-second reserve. The parent initially attempted to open a
nonexistent verifier for this deferred task. After reconciling the
actual dispositions it reran all three completed checks successfully,
then ran the structural, layout, offline and full checks. A deferred
task receives no verification credit.

Two timing records, `first-start-weak-cuda` and `first-boundary-W-cuda`,
are still flagged because the strong-beam source gained two host
admission calls. These historical measurements were not rerun.
The live ledger also retains the separate OCT-LOOP plan. No standing
authority, client portability trial, service or scheduled job was enabled.

## Reproduce the counts

From the repository root, use the existing ledger parser to compare
the starting and delivered revisions. The intermediate revisions
reveal findings opened and closed during the same campaign.

```sh
python3 -B - <<'PYTHON'
import subprocess, sys
sys.path.insert(0, "tools/harness")
from routes import ledger
def git(*args):
    return subprocess.check_output(["git", *args], text=True)
def keys(sha):
    return {k for k, _, state, _ in ledger(git("show", sha + ":docs/todo.md"), named=True)
            if state.startswith("Open")}
first, last = "41ffa4aa", "4282e881"
start = current = keys(first)
new = set()
for sha in git("rev-list", "--reverse", first + ".." + last, "--", "docs/todo.md").split():
    after = keys(sha)
    new |= after - current
    current = after
print(len(start), len(start - current), len(new), len(new - current), len(new & current), len(current))
PYTHON
```

Expected values in order are 56, 9, 13, 6, 7 and 54. To check the
transfers, read the JSON in each delivery record. Compare each
report hash with the bytes at its round commit and verify that each
round's checks name all completed tasks in order. The private queue,
provider identifiers and raw logs are retained separately on the host.
The records identify the measured runs and do not authenticate the
provider independently.
