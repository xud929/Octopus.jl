# Stream ranges for effectiveness fixtures

OCT-FIXTURE-RANGE closes the [U5-2 follow-up](audit_deploy_streams_2026_12_30.md#independent-calculation-and-controls).
A lookup could refuse after the first trial or after part of the artifact
group. At higher counters the fixture could even pass using small IDs.
The contract now checks capacity for the complete request before the
first claim. The production stream policy and numerical tolerances stay
unchanged.

## Coverage and traceability

Octopus tracks six-dimensional beams on CPU and CUDA. A stochastic
particle tune uses a [stream per assignment](../design/particle_tunes.md#rng-key-and-preparation-provenance).
The output check builds two modulated lines with independent noise
and BPM observers, one for each artifact storage. This pass covers
their host-side stream selection and a neighbouring beam fixture.
It leaves the counter generator, accelerator maps, kernels, artifact
format, schedules and physics acceptance rules alone.

Two independent readers used clean clones of `7a01c9d1451c0db5cc74fa4a088046d1e19554d6`.
Their reported Unix work intervals overlap for 99 seconds, from
1798773136 to 1798773235. The coordinator checked both regions, traced
the consumers below and reproduced the leads with the
[baseline driver](todo_fixture_range_2026_12_31_evidence/baseline.jl).
Locations in this table refer to the intake revision.

| Region | Depth, evidence and disposition |
|---|---|
| Trial group | [U7](audit_todo_fixture_range_2026_12_31_unit_reports/U7_report.md) and coordinator, line by line in `src/contracts/Contracts.jl:1082–1195`. U7-1 confirmed, minor. One trial could complete before exhaustion. U7-2 confirmed, moderate. Wrapped positive IDs could pass the receipt and movement checks. |
| File and memory group | [U8](audit_todo_fixture_range_2026_12_31_unit_reports/U8_report.md) and coordinator, constructors and execution at `src/contracts/Contracts.jl:1397–1403,1559–1635`, coordinator also followed output checks at 1640–1730. U8-1 and U8-2 confirmed, minor. A partial group survived refusal. Small wrapped IDs could meet the intervening beams. |
| Registry and construction | Coordinator, targeted `src/math/counter_rng.jl:49–241,306–407`, `src/elements/linear6d.jl:215–246,708–730`, `src/elements/particle_tunes.jl:217–231,274–289`, `src/knobs/turn_noise.jl:70–112,608–617`, `src/tasks/BPMObserver.jl:148–179,234–254`. Explicit claims persist without advancing the sequence. Zero has a different meaning for a stochastic tune and a noise rule. |
| Callers and neighbour | Coordinator, targeted `src/contracts/Contracts.jl:778–924,970–1015,1344–1404,1844–1855,6557–6584`, `src/beam/Beam.jl:327–336`, `src/tasks/strongstrong/interface.jl:2985–3005,3281`. F1 confirmed, moderate. The beam fixture could pass with wrapped IDs before the public contract reached either group. |
| Existing checks | Coordinator, targeted `test/suite/beam_core.jl:1124–1167,2444–2465,2510–2610`, `test/suite/contracts_metadata.jl:1406–1496`, [historical probe](deploy_streams_2026_12_30_evidence/probe.jl) in full and [reader](deploy_streams_2026_12_30_evidence/verify.py) through its source, draw and digest checks. The registry test already checked automatic exhaustion. The probe checked a refusal but did not count surviving claims. |

## Reproduction

Let M be 18446744073709551615 and B be M minus 1000000. The
[four-thread CPU trace](todo_fixture_range_2026_12_31_evidence/baseline.txt)
reports 15 cases per group with Julia 1.12.4, Float64, Philox seed
zero. It runs the actual trial and beam helpers. The artifact arm
uses the source expressions for the four constructors and both
intervening beams, omitting tracking and output. The
[controls](todo_fixture_range_2026_12_31_evidence/controls.txt)
include the two sharing warnings. A shared ID alone says nothing
about whether a draw coincided.

| Initial counter | Observed at intake |
|---|---|
| B, last ID free | Eight tune receipts. The first histogram ran and M stayed claimed. The artifact arm left one noise claim. |
| B−1, M occupied | The trials refused after claiming M−1. The beam holder of M survived. |
| B−3, M−2 occupied | Three artifact claims survived the refusal, two noise streams and one BPM. |
| B+1 | The first trial requested zero. The automatic counter advanced once. The trial check failed after nine receipts. The noise constructor rejected zero. |
| B+2 | The trials passed with 1 and 2. The output constructors claimed 1 through 4. |
| B+105 and B+106 | A BPM shared 105 or 106 with an intervening beam. |
| M | The trials passed with 999999 and 1000000. |

**F1.** The beam helper started one step later because it first
requested an automatic ID. At B−1 its second explicit request
wrapped from M to zero. At B it used zero for the baseline and
moved the counter nine times. At B+1 the helper passed all 15
receipt checks with IDs 1 and 2. The same repair covers this
neighbour because both public backend paths use it immediately
before the trial fixture.

## Range and claim rule

A free ID must lie in the closed interval from counter plus 1000000
through M. With no holes, the interval has
`max(0, M - counter - 1000000 + 1)` members. Removing occupied
members and taking the first requested count gives the unique
ordered result of repeated first-free queries. The test enumerates
that prefix with `BigInt`. For N requests and K occupied IDs,
at most N + K positions need inspection.

In the repaired `src/contracts/Contracts.jl:768–797`,
`_fixture_streams` widens both the initial sum and the next
candidate to UInt128. It bounds each conversion and asks the
registry for the next free ID. M is usable as the last selection.
Holding the registry's reentrant lock until the fixed constructors
finish prevents a competing request from taking one of the selected
IDs between lookup and claim. Range refusal invokes no builder.
Tracking, injected transforms and I/O run outside that lock.
This guarantee concerns stream exhaustion and overflow. It does
not roll back unrelated earlier fixtures or arbitrary failures
in a constructor.

- The beam path at lines 844, 958 and 1005 includes the next
  unheld automatic ID in its calculation. Only a successful search
  commits that one automatic advance and the two explicit claims.
- The builders at lines 1116–1128 feed standalone trial pairs
  at line 1201 and the combined public request at lines 1435–1443.
  The public CPU path fits both trials and both output pairs in
  one request. The line builders at 1615–1618 and 1652–1655 use the
  resulting noise sources and BPM observers. CUDA and the element
  parameter contract still request only the two trials at lines
  1893 and 6611.

## Verification and contrary controls

The initial regression at `test/suite/contracts_metadata.jl` failed
20 of 38 assertions on the intake source. The first two short
requests reported eight receipts instead of seven and left one
unexpected claim each. A wrapped zero moved the counter. The
beam test saw 15 receipts on requests that should have stopped
before measurement. All 38 passed after the change.

[The one-thread verifier](todo_fixture_range_2026_12_31_evidence/verify.jl)
executes the suite's group check directly. It passed 130 assertions.
The check compares the exact ordered IDs, every holder class and
the counter with the independent enumeration. It covers pairs,
four artifacts and all six together. With space for one group,
two tasks produced one whole group and one refusal. The four-thread
run also submits both tasks. The check does not require overlap
or establish that every scheduling order was observed.

The [contrary](todo_fixture_range_2026_12_31_evidence/contrary.jl)
restores the old four-constructor lookup in a separate process.
It exited 1 with 120 passes and 10 failures. Four cases retained
partial claims. Three others each missed both a refusal and the
expected registry state. The verifier emitted no success line.

## Neighbour audit

The repo-wide source search found the two beam queries, the
trial lookup and four artifact requests in the contract file.
`src/contracts/rounding_reader.jl:1183` describes an earlier
implementation in prose. The rounding rows now use their own
fixed table. Production `next_rng_id!`, `_unheld_rng_id` and the
notes on their semantics remain intact. The tests also run the
beam option injections, stream-policy checks and the thread-count
comparison on a stochastic line.

The [GPU-required validation](todo_fixture_range_2026_12_31_evidence/configuration.txt)
passed in script mode on acnlinj4 with four threads and an NVIDIA
RTX 4500 Ada Generation, driver 580.119.02. Both backends recorded
seven masks and nine tune receipts. CPU recorded streams 1000006
and 1000007, CUDA 1000014 and 1000015. Each maximum coordinate
residual was 8.673617379884035e-19 against 2.2737367544323206e-16.
The CPU worker sweep recorded 1, 2 and 4 workers. The output
boundary checked 65 option pairs with no gaps.

The script also printed the [known ID 1 warning](../../validation/README.md).
`validation/public_configuration_effectiveness.jl:31–32` runs
metadata validation before the contract. That builds a default
BPM at `src/tasks/strongstrong/interface.jl:3281`, before the
explicit beam at `src/contracts/Contracts.jl:3514`. The contract's
own metadata check follows its base beams. This warning precedes
the high-ID searches. The script and the registry's sharing rule
are unchanged.

## Replaying the measurements

The intake [probe](deploy_streams_2026_12_30_evidence/probe.jl)
reproduced the 148432-byte `validation/reference/fixture_streams.toml`
with SHA-256 `8549aa996cd8cfb7e8f7838c34dacd89d08971c5364f2d53c48ea59c1375fdc2`.
Its original verifier passed at `7a01c9d1` and exited 1 on this tree
with `witness rejected: changed source src/contracts/Contracts.jl`.
Keep the frozen probe and its verifier on the recorded sources.

The [new replay](todo_fixture_range_2026_12_31_evidence/replay.jl)
reuses the archived observation code with the constructor bindings
at their new locations. It reads the fingerprinted witness,
compares all four runs exactly, including individual draws, windows,
receipts, coordinates and saved images, and repeats both partial and
complete draw reuse. It checks the new boundary error separately.
The [results](todo_fixture_range_2026_12_31_evidence/replay.txt)
show the sole changed source and its digest. In a fifth run with
M−8, M−6 and M−1 occupied, the two trials used M−7 and M−5.
Noise and BPM used M−4 and M−3, then M−2 and M. The two
matched file, memory and saved triples agreed exactly across both
windows, including the persisted UInt64 IDs.

To repeat, use a private first Julia depot, one command at a time
from the project root. For the intake, run the baseline driver
from this record in a checkout of `7a01c9d1` and use the
[original repeat commands](audit_deploy_streams_2026_12_30.md#supervised-repeat).
On the repaired tree use Julia 1.12.4. The contrary command should
exit 1 and print no success line.

```sh
e=docs/history/todo_fixture_range_2026_12_31_evidence
JULIA_NUM_THREADS=1 CUDA_VISIBLE_DEVICES='' julia --startup-file=no --project=. "$e/verify.jl"
JULIA_NUM_THREADS=1 CUDA_VISIBLE_DEVICES='' julia --startup-file=no --project=. "$e/contrary.jl"
CUDA_VISIBLE_DEVICES='' julia --startup-file=no --project=. --threads=4 "$e/replay.jl"
OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --startup-file=no --project=. --threads=4 validation/public_configuration_effectiveness.jl
```

## Targeted checks and limits

The [four-thread CPU extraction](todo_fixture_range_2026_12_31_evidence/testsets.txt)
ran 15 blocks with CUDA hidden. It recorded 679 passes and two
explicit skips in the contract coverage block. These are the CUDA
part of the public configuration contract and the GPU backend
comparisons for PIC and Gaussian collisions. The separate CUDA
run above covers public configuration. The full GPU contract
coverage block remains for the batch gate. The extracted runner
could not import ForwardDiff or MPICH_jll. These blocks did not
require them. Warnings covered explicit stream reuse at 1, 2
and 37, inactive radiation, ignored curvature and a custom
aperture predicate overriding built-in limits.

The new checks in `test/suite/contracts_metadata.jl` at lines
1220–1235, 1462–1476 and 2551–2660 save and restore the registry, including its
automatic class window. With seven high IDs free, the public call
completed the beam probe's 15 receipts, then refused the six-stream
request. All five remaining candidates stayed free. The direct
probe also exercised a beam advance past an occupied automatic
candidate and an exact fit at M. The element parameter contract,
`Core.Box` guard and stochastic line invariance block passed.

A separate CPU extraction passed 49 architecture assertions,
17 export checks against the snapshot and three text checks. It
warned about an inactive diffusion map. The [layout replay](todo_shard_header_2026_12_31_evidence/layout.jl)
at `lane=fast parallel=off` passed eight assertions and named its
one synthetic skip, `shard control`. Each of the four planned
commands reproduced its expected stdout line with empty stderr.
The ledger coverage check passed and all 54 other open software
rows retained their original text and order.

To repeat the first extraction on a CPU, derive the titles from
its log.

```bash
mapfile -t names < <(sed -n '/^Structural checks/q; s/^=== extracted: \(.*\) ([^ ]*\.jl) ===$/\1/p' "$e/testsets.txt")
test "${#names[@]}" = 15 &&
  OCTOPUS_EXTRACT_PRELUDE="$PWD/test/particle_tunes_probe.jl" CUDA_VISIBLE_DEVICES='' \
  julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${names[@]}"
```

The [particle-tune consistency run](todo_fixture_range_2026_12_31_evidence/particle_tunes.txt)
passed all 50 Float64 and Float32 cases with CUDA active. It used
17 particles and 24 response turns, CPU policies with 1, 2 and 4
workers and CUDA policies with 64 and 256 threads. The worst ratio
to the script's bound was 0.011829078612328323. The existing
`128 eps(T) × turns` scale factors and covariance bound of
`256 eps(T) × turns × 0.01²` were unchanged.

```sh
OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_TUNES_N=17 OCTOPUS_TUNES_TURNS=24 \
  julia --startup-file=no --project=. --threads=4 validation/particle_tunes_consistency.jl
OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate \
  julia --startup-file=no --project=. --threads=4 validation/tracking_backend_consistency.jl
```

The [tracking check](todo_fixture_range_2026_12_31_evidence/tracking.txt)
used 2000 particles and seed 123456789 with Philox. All eight line
checks passed at atol = rtol = 1e-10. The aperture test lost 1370
particles on both backends and compared 3780 surviving coordinate
slots. The CPU repeats matched bitwise. The CPU/CUDA comparison
used the existing G bound of 32 × max(envT, 1) ulps of scale.
All 311 shared instances in each precision were judged within G.
The 8-cell and 32-cell case L rings in both precisions are CPU-only
rows for the suite's X check, outside this script's comparison
(`src/contracts/rounding_reader.jl:1807,1834`). Seven sector-bend
warnings reported the large-step survival criterion.

The standalone script's stdout file spanned 1363.5 seconds from
creation to last write, including a reported 1132.0 seconds for
the individual instances. Allow for the 1800-second watchdog at
`test/suite/cuda_validation.jl:201`. The gate preloads the package
and inherits the parent's bounds checks. Its timing can differ.

No kernel, production claim policy or precision declaration changed.
No performance comparison, MPI run, complete suite lane, publication
or CI run took place in this round. The full four-thread CUDA gate
on the assembled batch and delivery remain with the original
attended coordinator.

## Ledger archive

| Item | State | Evidence | Source |
|---|---|---|---|
| Fixture stream search near the UInt64 limit | Closed | Two trials, four artifact streams and the combined six accept exact fits with holes. Exhaustion and offset overflow leave no partial group. The beam neighbour checks both IDs before its automatic advance. | [U5-2](audit_deploy_streams_2026_12_30.md#independent-calculation-and-controls) <!-- task: OCT-FIXTURE-RANGE --> |
