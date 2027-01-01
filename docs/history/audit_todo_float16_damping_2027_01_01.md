# Float16 damping and the internal size check

**68.3 closed on 2027-01-01.** The old validator rejected three
negative Float16 sizes on acnlinj4. It could also accept a positive
size between two negative sizes. The change to tuple traversal in
`022c8ade` already corrected both results on this host. This review
adds a regression and clarifies the constructor documentation. It
leaves the validator, tracking methods, numerical formulas, tolerances
and random streams unchanged.

## Scope and coverage

Octopus stores accelerator element inputs in a spec and compiles a
map in the selected precision. This pass covers admission and one
uncoupled damping turn. It follows the TODO closure and handoff
guides, the targeted audit and defect routes, the element, CUDA and
validation checks, and the documentation and commit workflow.
Line references below use `0006bb706e02de0d6200929845b9d810fbcfcc32`
unless a revision is given.

| Question | Coordinator coverage |
|---|---|
| How should a caller request damping? | Checked `src/elements/radiation.jl:5–255` against `docs/public_api.md:621–625,1563–1575,1756–1772` and D11–12 in `docs/design/linear_optics.md`. Compared the typed input path in `src/elements/chromaticity_kick.jl:60–81` and the method reader in `src/knowledge/Knowledge.jl:3340–3355`. |
| Where does validation run? | Read the radiation constructor and coefficient path, `radiation.jl:265–516`, including both callers at 345 and 439. Compared the historical validator bodies and inspected the mixed-length tuple walk. Searched `src/` and the tests for callers, diagnostics and Float16 probes. |
| What consumes the result? | Traced the draw rule, both particle call forms and the amplitude builder at `radiation.jl:518–713`, plus `src/track/phase6d_track.jl:30–39,512–555`. Compared the declared backend contract with the coverage described in `validation/README.md:859–877` and the separately exempted stochastic fields at `src/contracts/Contracts.jl:5728–5732`. |
| Which existing checks cover the boundary? | Inspected `test/suite/emittance_interface.jl:1–30,48–59,206–211,485–532,663–710,826–933` and surveyed the radiation, precision and draw test titles in `elements_tracking.jl`, `beam_core.jl`, `turn_modulation.jl` and `cuda.jl`. |

Two independent reviewers used read-only clones at the same base.
[U3](audit_todo_float16_damping_2027_01_01_unit_reports/U3_report.md)
read the first 264 lines of `radiation.jl` and
[U4](audit_todo_float16_damping_2027_01_01_unit_reports/U4_report.md)
read lines 265–684. Their reported work overlapped for 163 seconds
from Unix 1798818581 to 1798818744. I repeated both reports' Julia
blocks at one thread with CUDA hidden. U3 gave `(1, 2, 3, 12, 0)`.
Twelve constructor refusals consumed no automatic ID. U4 returned
8 disabled, 64 enabled, 657 refused and zero discrepancies in each
of Float16, Float32 and Float64.

## Historical replay

The [original report](plan_step9c_2026_12_09_evidence/reports/AP_report.md#L130-L136)
places the failure at compilation. A [later summary](machine_description_items_2026_12_09.md#9-not-verified)
places it at construction. The [four-revision replay](todo_float16_damping_2027_01_01_evidence/replay.txt)
settles that distinction. It used the recorded internal sentinel
`(-1, -1, -1)`, unit beta, zero alpha and dispersion, and damping
times `(4, 8, 16)`. The original report does not specify the times.
Each revision used its own source in script mode with the same
project environment, Julia 1.12.4, LLVM 18.1.7, native `sapphirerapids`,
`-O2`, four threads and CUDA hidden.

| Source | All three negative in isolation | Spec construction | Direct validator | `compile_runtime` |
|---|---|---|---|---|
| `362b5f27` from the report | true | accepted | sign error at 434 | same error via 357 |
| `308afd66`, parent of the change | true | accepted | sign error at 424 | same error via 347 |
| `022c8ade` | true | accepted | false | damping on, excitation off |
| `0006bb70` | true | accepted | false | damping on, excitation off |

Here `false` means the validator successfully classified excitation
as unavailable. The public `sigma` keyword has its own removal error,
even for this tuple. Omitting `emit` reaches the internal size check.
Giving negative `emit` fails the emittance check. Giving zero `emit`
requests excitation with zero amplitude and still requires a draw.

The old finiteness loop iterated over pairs holding triples and
quadruples. The new `map` visits each tuple at its own length.
This is the only change within the validator between the parent
and the reviewed base. The sign tests are identical. The refactor
also moved the coefficient builder, so a revision comparison alone
could not assign the cause.

The [isolated comparison](todo_float16_damping_2027_01_01_evidence/isolated.txt)
loads just the two validator definitions in separate Julia modules.
It classifies the Cartesian cube of nine entries, including both
signed zeros, two negative and two positive finite values, both
infinities and NaN. The reference checks finiteness and the extremal
values widened exactly to Float64. At native `-O2` the earlier
Float16 function disagreed in 16 of 729 cases, with and without
bounds checks forced on. It refused all eight negative triples
and returned disabled for eight mixed triples, including
`(-1, 1, -1)`. At `-O0` and `-O2 -Cgeneric` it agreed on all 729.
The newer function agreed in every configuration, as did Float32
and Float64 on both versions. This isolates a target- and
optimization-sensitive failure in the earlier function. No specific
compiler pass or hardware fault was established. The first isolation
driver read a newly defined module binding too early and Julia
warned about world age. The recorded driver takes the function
returned by `Core.eval` and invokes the sweep in the latest world.
The final four runs produced no warning.

## Method selection

**U3-1 and U3-2.** For integer turns the default and explicitly
typed Float64 forms both stored Float64 times. Only the latter
stored `numeric_type`. I also reproduced `tracking_method=0`
taking one automatic stream and then causing a `MethodError` on
`compile_runtime`. The docstring now distinguishes the stored
precision from the inferred one and names the checks that precede
assignment. Changing method acceptance reaches beyond damping.
OCT-RADIATION-METHOD tracks the separate validation and stream issue.

## Size conversion advice

**U3-3.** The removed-key diagnostic at `radiation.jl:139` prints
`emit = (Inf, 0.0, 3.0)` for equal size and beta tuples
`(1e160, 1e-200, 3.0)`. Widening the square and quotient to BigFloat
before rounding back gave the original values. The intermediate
square exceeds the Float64 range in one direction and rounds to
zero in the other. OCT-RADIATION-SIGMA-HINT tracks this separate
migration message.

## Excitation range

**U4-1.** With equal positive beta and emittance `b`, the size is
`sqrt(b*b) = b` mathematically. At zero alpha the momentum factor
divides the size by beta and retains the excitation scale.
For unit damping time this is `sqrt(-expm1(-2))`, approximately
0.9298734950321937. I reproduced a zero product and zero first
momentum coefficient with excitation enabled at `b = 2^-13`,
`2^-76` and `2^-540` in Float16, Float32 and Float64 respectively.
The calculation at `radiation.jl:392,668–680` forms the product
before taking its square root. OCT-RADIATION-EXCITATION-RANGE
tracks this separate numerical question. The successful damping
case needs no excitation and provides no evidence for changing
the formula.

## Regression and neighbour checks

The [standalone verifier](todo_float16_damping_2027_01_01_evidence/verify.jl)
and the suite test at `test/suite/emittance_interface.jl:685` each
exercise both directions of the sign error. The [negative control](todo_float16_damping_2027_01_01_evidence/negative.jl)
evaluates the old validator alone in a fresh process on current
source. The [results](todo_float16_damping_2027_01_01_evidence/checks.txt)
show a missing exception for `(-1, 1, -1)` and two unexpected exceptions
for the internal all-negative tuple, directly and at compilation.
The standalone control reached 17 passes, one failure and two errors.
The extracted control reached five passes, one failure and two errors.
The current code passed 33 of 33 and 14 of 14 respectively.
The first test draft used a zero middle value. The earlier validator
correctly refused that input. The isolated sweep revealed the need
for a strictly positive middle value as a separate test.

The no-emittance map has no random term. With zero dispersion and
coupling, each canonical pair is multiplied by `exp(-1/tau)`.
The reference evaluates this expression in Float64 for power-of-two
times and rounds to Float16. Signed power-of-two initial coordinates
keep the scaled results normal with no additional rounding. The
three factors are exactly 0.77880859375, 0.88232421875 and 0.939453125.
This exact test is confined to these inputs. It does not set a new
rounding tolerance or exercise the separate dispersion cancellation
declaration at `radiation.jl:291–302`.

The [neighbour probe](todo_float16_damping_2027_01_01_evidence/neighbours.jl)
passed [44 checks](todo_float16_damping_2027_01_01_evidence/neighbours.txt).
For both `Damping6DMap` and `Radiation6DMap` the bare and task paths
matched all six coordinates of three particles on both backends.
The CPU policy resolved to four threads. Each successful device call
recorded one block with 64 threads on device 0, an NVIDIA RTX 4500 Ada
with CUDA.jl 6.3.1 and runtime 13.0. With an additional zero-emittance
element both paths reported the unsupported counter draw, retained
the input exactly and recorded no fused launch. This checks the actual
device execution for damping and the host refusal for excitation.
It makes no claim about Float16 random sampling.

`validate_element_metadata(; throw_on_error=true)` passed. Both
`element_help(:lumped_radiation)` and `element_help(LumpedRadSpec)`
included the type, emittance, damping times and damping-only form.
`registry_snapshot_markdown()` matched the tracked snapshot exactly.
The existing warning for diffusion without emittance appeared.
The extracted runner could not load ForwardDiff or MPICH_jll.
Neither was used by the extracted block.

## Reproduction

Use the tracked project and Git history at the repository root.
The observation drivers print results for comparison. The two
negative commands should each exit 1 on the native host above.
Run each command in its own process. Capture stdout and stderr
separately for the verifier. The final line on success is
`68.3 verified`.

```bash
e=docs/history/todo_float16_damping_2027_01_01_evidence
title='Float16 radiation accepts the damping sentinel and distinguishes a zero emittance'
export OPENBLAS_NUM_THREADS=1
for rev in 362b5f275e 308afd6651 022c8aded2 0006bb706e; do
    tree=$(mktemp -d)
    git archive "$rev" src ext Project.toml | tar -x -C "$tree"
    git rev-parse "$rev"
    CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. --threads=4 "$e/replay.jl" "$tree"
done
for flags in "-O2" "-O0" "-O2 --check-bounds=yes" "-O2 -Cgeneric"; do
    echo "flags=$flags"
    julia --startup-file=no --project=. --threads=4 $flags "$e/isolated.jl"
done
CUDA_VISIBLE_DEVICES="" JULIA_NUM_THREADS=1 julia --startup-file=no --project=. "$e/verify.jl"
CUDA_VISIBLE_DEVICES="" JULIA_NUM_THREADS=1 julia --startup-file=no --project=. -L "$e/negative.jl" "$e/verify.jl"
CUDA_VISIBLE_DEVICES="" OCTOPUS_EXTRACT_PRELUDE="$PWD/$e/negative.jl" julia --threads=4 --startup-file=no --project=. test/run_extracted_testsets.jl "$title"
CUDA_VISIBLE_DEVICES="" julia --threads=4 --startup-file=no --project=. test/run_extracted_testsets.jl "$title"
julia --startup-file=no --project=. --threads=4 "$e/neighbours.jl"
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=emittance_interface","parallel=2"],julia_args=["--threads=4"])'
```

## Validation and limits

The [targeted package run](todo_float16_damping_2027_01_01_evidence/checks.txt)
used four Julia threads, two workers and CUDA active. The layout
check passed 8 of 8, the core passed 431 checks in 26 units, and
`emittance_interface.jl` passed 450 in 20. All 46 units ran exactly
once, zero skipped, accounting 10 of 10. This includes 14 checks
in the new block, 20 in the existing CUDA emittance test, 73 for
live radiation and 16 for invalid moving inputs. The identity-map
warning recurred. The last two package image checks passed.

Before transfer the [earlier check](todo_cuda_precision_preflight_2027_01_01_evidence/verify.jl)
passed 24 assertions and the damping check passed 33 in separate
one-thread processes with CUDA hidden. Both verdicts appeared on
stdout. Standard error was empty.

The selected run excludes 28 files, all named in the result.
The full four-thread gate with CUDA active remains due before
delivery on the assembled batch. This round ran no separate
backend contract sweep, MPI launcher, full suite, examples,
performance benchmark or independent equilibrium study.
The kernel and its acceptance rules are unchanged. The probe
does not certify coupled optics, a general Float16 error bound
or a compiler fix on other machines.

## Ledger archive

The incoming row closed on 2027-01-01. The three separate issues
above remain open.

| Item | State on entry | Completion test | Source |
|---|---|---|---|
| Float16 damping-only validation | Open | Reproduce the LumpedRadSpec sigma = (−1, −1, −1) refusal and compare isolated and compiled validation on this host. | [68.3](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L68) [record](machine_description_items_2026_12_09.md) |
