# Fixture streams and storage replay

OCT-DEPLOY-STREAMS supplied a four-thread CPU witness and an independent
offline check for 57.8. All eight trial assignments reached distinct
draw streams. Both storage modes returned the same data in all eight
comparisons with matched inputs. The [measurements](deploy_streams_2026_12_30_evidence/witness.toml)
include individual draws, tune tables, coordinates, receipts, turn
series and observer columns. Only the preparation item closes here.
The original coordinator owns the supervised 57.8 repeat and delivery.

## Scope and coverage

Octopus tracks six-dimensional phase space on CPU and CUDA. This pass
covers two CPU fixtures from its public configuration contract at
`d2682059901ad2c83e197cbd5c29b2769a9e541b`. The question was whether
the counter-relative IDs identified by [F4](simplification_batch_s3_2026_12_12_evidence/F4/report.md#neighbour-audit-and-things-worth-knowing)
give separate stochastic trials and permit a meaningful storage comparison.
It is a reproducibility check. No tracking, RNG, storage or contract
implementation, threshold or scientific convention changed.

Two independent readers checked clean clones of that revision. Their
Unix work intervals overlap by 28 seconds, 1798676829 through 1798676857.
One coordinator wrote the candidate, repeated the static reproductions,
measured the Julia paths and checked the leads. The reports retain the
reviewers’ original predictions.

| Requirement | Review and test boundary |
|---|---|
| Explicit claims skip occupied IDs | Coordinator, targeted `src/math/counter_rng.jl:173–241,325–383` and `src/elements/particle_tunes.jl:217–231`. Check holders and counter before and after the fixtures. The verifier enumerates free IDs from the imposed initial claims. |
| Two independent histogram trials | [U5](audit_deploy_streams_2026_12_30_unit_reports/U5_report.md) and coordinator, line by line `src/contracts/Contracts.jl:1082–1195`. Coordinator followed [the key definition](../design/particle_tunes.md#rng-key-and-preparation-provenance) through `src/elements/particle_tunes.jl:110–120,255–289,487–508`, `src/tasks/ParticleTunes.jl:232–249,307–325` and `test/suite/beam_core.jl:1481–1570,2444–2512`. |
| Paired storage, continuation and save | [U6](audit_deploy_streams_2026_12_30_unit_reports/U6_report.md) and coordinator, line by line `src/contracts/Contracts.jl:1559–1711`. Coordinator checked the base at lines 1397–1403 and 3351–3367, [the reader](../public_api.md#build-and-execute-tracking-workflows) and targeted `src/tasks/RunArtifact.jl:5277–5301`, `src/tasks/BPMObserver.jl:141–179,216–256,365–383`, `src/knobs/turn_noise.jl:94–112,610–617,671–687` and `test/suite/artifact_observers.jl:1987–2049`. |
| Independent replay and repeat | Coordinator, full [Julia probe](deploy_streams_2026_12_30_evidence/probe.jl), [Python verifier](deploy_streams_2026_12_30_evidence/verify.py), [controls](deploy_streams_2026_12_30_evidence/contraries.py) and [JSON worker](deploy_streams_2026_12_30_evidence/worker.py). Checked the interfaces at `tools/harness/campaign.py:106–141` and `campaign_run.py:151–236` against the [worker guide](../guides/campaign.md#worker-interface). |

## What ran

Julia 1.12.4 in package mode on acnlinj4, four default threads,
Float64, seed zero and Philox. Each counter starts from a cleared
registry in the standalone process. The first three rows also ran
through the untouched helper before the probe was added. Their IDs,
coordinate errors and movement matched the repeat. At 65535 a beam
already holds 1065535, 1065537 and 1065540. The trials and artifact
constructors skip all three. No explicit assignment advanced the
counter. The two middle pairs below are the original assignments
in construction order, noise first and BPM second.

| Start | Trial IDs | File IDs | Memory IDs | Max trial change in x or px | Max snapshot px difference with unmatched inputs |
|---:|---|---|---|---:|---:|
| 0 | 1000000, 1000001 | 1000002, 1000003 | 1000004, 1000005 | 0.001060165611844073 | 7.570689028750164e-7 |
| 73 | 1000073, 1000074 | 1000075, 1000076 | 1000077, 1000078 | 0.0013741988934820842 | 7.689961650745865e-7 |
| 4294967296 | 4295967296, 4295967297 | 4295967298, 4295967299 | 4295967300, 4295967301 | 0.0020854096301354424 | 1.3750158982721934e-6 |
| 65535 | 1065536, 1065538 | 1065539, 1065541 | 1065542, 1065543 | 0.002329806956678224 | 1.1570549322818433e-6 |

The probe runs the original `_particle_tune_effectiveness` and resets
the same initial claims for observation. It reads the exact helper
body from the checked source and binds local callables for execution
and the histogram constructor. The forwarding RNG records the arguments
and result of each actual `rand` call. The task supplies its bound table
and the execution audit supplies the initialization receipt. All four
runs matched the original helper's stream IDs and maximum movement
exactly, with seven deterministic masks and nine receipts each.

For artifacts the probe runs the two tracking fixture bodies with their
contract inputs, excluding the intervening strong-strong task with its
own explicit beam IDs 105 and 106. The first pass uses the real registry
lookup. A second pass in the same experiment exchanges the assigned
noise and BPM pairs. Each direct file now has an independently executed
live image and a saved copy for the same draws. All use 256 input
particles, one logical worker, capacity two and two three-turn windows.
The probe reads storage and continuation at the consumer, checks that
no file or lock appeared for memory before saving, and checks all six
BPM receipts. The noiseless BPM reserves an ID and consumes no draw.

The verifier requires exact agreement for each matched triple, including
the execution windows, recorded white noise and phase, all six first
moments, both BPM columns and all six coordinates for snapshot particles
1 and 2. It checks the turn and particle order. The allowed numerical
difference between storages is zero. Paths, elapsed time and heartbeat
settings are outside the payload comparison. Each primary pair with
different noise IDs produced the nonzero differences above. Treating
those as storage errors would have compared different inputs.

## Independent calculation and controls

The verifier implements the counter mapping in Python integers against
`src/math/counter_rng.jl:593–647,663–670,711–714,793–795,862–883`
with the zero-vector known answer from lines 690–693. It checks
uniqueness of the mixed Philox key and the turn and particle counter
for 64 histogram uniforms and 96 noise uniforms. Intentional replays
use those same cells. The result covers these 160 cells only.

For global particle IDs 1 to 4 at epoch zero, the horizontal mask
gives components `0x8100000000000000` and the next integer.
Julia 1.12.4 `Random/src/generation.jl:32–35,114–125` uses the low
52 bits divided by 2^52. With masses 1 and 3 the first uniform
chooses the lower interval below 0.25. The second interpolates its
edges, 0.11 to 0.18 or 0.18 to 0.26. All 32 sampled tunes agreed
exactly. Unit optics give `(x + i px) exp(-2πi ν)`. The maximum
coordinate residual was 8.673617379884035e-19 against the contract’s
`256 eps(Float64) × 0.004` = 2.2737367544323206e-16.

For white noise the counter is the absolute turn 0 through 5 and
particle slot zero. Lane one selects the cosine in the Box–Muller
pair with components 1025 and 1026, using the high 52 bits with a
half-bin offset. Julia checks the recorded value against
`turn_value` and the phase against 0.1 plus that value exactly.
The separate Python replay permits eight ulps of the noise value
for library rounding through log, square root, cosine and scaling.
Of 48 values, 46 agreed exactly and two differed by one ulp.

- U5-1 is a confirmed limitation of the aggregate movement check.
  The reviewer’s midpoint model predicted 0.0005322556325862018 at
  zero. It used the noise conversion for the histogram. The measured
  value was 0.001060165611844073. Injecting first-trial draws for
  the first three particles in trial two left the receipts intact
  and the movement at 0.0006920285158853533, above 1e-8. Repeating
  all four yielded zero and the expected contract failure. The new
  verifier also checks each particle and ordinal.
- U5-2 reproduced at `typemax(UInt64) - 1_000_000`. The first claim
  uses the last ID and the second reports no unheld ID. This is an
  explicit refusal. Track the fixture search boundary separately
  as OCT-FIXTURE-RANGE in the [ledger](../todo.md). No production
  allocation or wraparound policy was changed.
- U6-1 confirmed a coverage gap. The original block makes four ID
  requests, two observer reads and zero direct file observer reads.
  Its memory check compares the live image with its own saved copy.
  The matched triples above exercise both writers.

## Supervised repeat

Run from the repository root on the same Julia build and CPU.
Use a fresh private first depot, no concurrent Julia suite and a
new temporary output. The script reads the source at the current
revision and exits after the measurement. Never overwrite the
committed result.

```sh
e=docs/history/deploy_streams_2026_12_30_evidence
tmp=$(mktemp -d)
CUDA_VISIBLE_DEVICES='' JULIA_DEPOT_PATH="$tmp/depot:$HOME/.julia:" \
  julia --startup-file=no --project=. --threads=4 "$e/probe.jl" > "$tmp/fresh.toml" &&
  python3 -B "$e/verify.py" "$tmp/fresh.toml"
python3 -B "$e/verify.py"
python3 -B "$e/contraries.py"
```

For the approved [standalone campaign](../guides/campaign.md#review-and-freeze)
use one 57.8 request with four threads, no GPU, no dependencies or
input files, and one new output such as
`validation/reference/fixture_streams.toml`. Allow for Julia compilation.
Use the absolute paths of Python, the committed worker in the approved
checkout and Julia in the worker argument array, in this order.

```text
["/absolute/python3", "-B", "/absolute/checkout/docs/history/deploy_streams_2026_12_30_evidence/worker.py", "/absolute/julia"]
["/absolute/python3", "-B", "docs/history/deploy_streams_2026_12_30_evidence/verify.py", "validation/reference/fixture_streams.toml"]
```

The second array is the independent check in the candidate clone.
Require exit zero and the exact stdout line `OCT-DEPLOY-STREAMS verified`.
Omitting the output argument checks the archived witness only.
The worker starts Julia in the approved checkout and returns the
result as text inside its JSON response. The verifier checks the data
and current sources before requiring the pinned measurement digest.
Repeating the same bytes alone does not prove that a worker ran.
Keep the scheduler’s process and attempt receipts separately.

## Test and neighbour report

The [baseline](deploy_streams_2026_12_30_evidence/baseline.txt) records
the original CPU helper. Reproduce its metrics with the following
standalone Julia body under the probe’s flags.

```julia
using Octopus
@show VERSION Threads.nthreads() global_rng_seed() global_rng_method()
for start in (0, 73, 4294967296)
    reset_rng_id_counter!(start)
    r = Octopus._particle_tune_effectiveness(CPUThreadsBackend)
    @show start r.passed r.message r.metrics Octopus._GLOBAL_RNG_ID_COUNTER[]
    @assert r.passed
end
```

The local worker preflight used the real 57.8 text and a synthetic
request ID outside the queue. It echoed the task and attempt,
returned a new session and one 148432-byte UTF-8 result. Both the
direct measurement and worker output had SHA-256
`8549aa996cd8cfb7e8f7838c34dacd89d08971c5364f2d53c48ea59c1375fdc2`.
The verifier accepted both. A different task, an existing parent,
no output or a different base each stopped the worker with exit one
before Julia started. Keep the authorized campaign repeat separate.

Python 3.13.14 ran [13 contrary inputs](deploy_streams_2026_12_30_evidence/contraries.txt)
through the verifier as subprocesses. Every mutation exited one with
empty stdout and the specified diagnostic on stderr before the final
digest check. The neighbour pass changed three continued noise values
and their computed fields identically in all three copies. Equality
alone would have accepted them. The independent keyed replay rejected
them. Removing the snapshot turn vector in all three also failed.
A development probe first read the ID on the turn expression instead
of its source. The final probe reads the source and checks its realized
series. A first mutation selector omitted `data` in the file BPM path.
The logged run uses the corrected path.

The [targeted CPU receipts](deploy_streams_2026_12_30_evidence/extracted.txt)
show two invocations of `test/run_extracted_testsets.jl` in the same
environment. The first exited one. Architecture integrity (including
the generated registry comparison), counter smoke, Philox known answers,
stream claims and memory storage passed 49, 9, 4, 43 and 90 assertions.
Two particle-tune blocks errored before testing because the extraction
omitted the helper included inside a different block at
`test/suite/beam_core.jl:1312`. Rerunning those two with that helper
passed 51 and 5 assertions. The registry warning arose on explicit
reuse of an automatically assigned particle-tune ID. The stream
test also triggered the existing diffusion-only identity warning.
Neither warning was hidden. The driver could not load ForwardDiff
or MPICH_jll in this environment. These blocks needed neither.

To run the seven named blocks together with their helper, use the
same private depot and CPU settings as above. The first extraction
in the receipts ran without the prelude.

```bash
mapfile -t names < <(sed -n 's/^=== extracted: \(.*\) ([^ ]*\.jl) ===$/\1/p' "$e/extracted.txt" | awk '!seen[$0]++')
test "${#names[@]}" = 7 &&
  OCTOPUS_EXTRACT_PRELUDE="$PWD/test/particle_tunes_probe.jl" \
  CUDA_VISIBLE_DEVICES='' JULIA_DEPOT_PATH="$tmp/depot:$HOME/.julia:" \
  julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${names[@]}"
```

The ledger coverage test passed with
`python3 -B tools/harness/test_workflow.py -v Records.test_declarations_and_item_coverage`.
The documentation check initially missed the unstaged history file.
After staging, `tools/agent doctor` reported zero unresolved references.
No performance change was proposed or benchmarked. No other suite
blocks, full public configuration contract, scientific validation
drivers, examples, CUDA or MPI tests ran in this round. The combined
full CUDA gate, supervised repeat, publication and CI remain due.

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Reproduce fixture stream assignments for deployment | Closed | Build and independently check the trial and artifact witness for 57.8. Demonstrate sensitivity to a repeated trial and mismatched storage. Leave the final repeat and publication to the supervised worker. | [OCT-DEPLOY approval](https://github.com/xud929/Octopus.jl/blob/00f2445b/docs/HANDOFF.md#8-approval) <!-- task: OCT-DEPLOY-STREAMS --> |
