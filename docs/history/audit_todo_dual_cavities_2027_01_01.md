# Fixed lengths in dual cavity maps

Task 71.6 closes the survey failure in
[U4-6](audit_turn_values_2026_12_22_unit_reports/U4_report.md).
A single thin ring or accelerating cavity now tracks a dual
`Phase6DRep` through a `TrackingTask` with a static strength and
either a numeric phase or a phase table. A derivative in the
surveyed length itself raises an error naming `L`. Two other
conversions remain open [below](#beam-factors).

## Scope and traceability

Octopus compiles element specs into numeric maps and binds the
line's arc distances when constructing and preparing a task.
This targeted review followed a promoted length from the two thin
constructors to the bare map, survey, turn binding and particle exit.
It covered fixed geometry. It made no change to the reference energy
model, turn-dependent geometry policy, tracking formulas or tolerances.

The base was `27c0d20356d9682e59feadc662cc32604487770b`.
Two independent readers worked in clean clones with one CPU thread
each. Their reported Unix intervals overlapped for 342 seconds
from 1798784043 to 1798784385. The coordinator checked the following
paths directly and replayed the leads. Locations use the base except
where labeled as new.

| Requirement | Source and coverage |
|---|---|
| A static dual field survives a dynamic neighbour, [D8(3)](../design/turn_values.md) | [U3](audit_todo_dual_cavities_2027_01_01_unit_reports/U3_report.md) read both constructor regions. Coordinator checked `src/elements/rf_cavity.jl:387–417,620–657,1031–1080,1161–1182,1263–1382,1488–1554,1665–1709`, `src/knowledge/Knowledge.jl:1558–1569,1629–1640,1719–1721` and `src/knobs/turn_values.jl:453–465`. |
| Arc length agrees between placements and maps | [U4](audit_todo_dual_cavities_2027_01_01_unit_reports/U4_report.md) read the spec walks and extension entry point. Coordinator checked `src/elements/beam_line.jl:935–1019,1323–1329,1394–1415`, `runtime_arc_length.jl:1–82`, `floor_plan.jl:46,70–83,145–194` and the recursive partial check in `ext/OctopusForwardDiffRules.jl:178–189`. |
| The task sees the same arc and the right kick | Coordinator checked `src/tasks/Tasks.jl:404–411,746–870,2748–2773,3010–3027,3177–3251,3266–3311,3863–3867`, the strong-strong caller at `src/tasks/strongstrong/interface.jl:5982–5997`, and `rf_cavity.jl:146–202,1727–1757,1779–1798`. |
| Distinguish survey conversion from reference handling | Coordinator traced `Tasks.jl:1340–1368,1490–1514,3326–3388,3510–3610` and `src/tasks/turn_plan.jl:106–112,552–641,663–695`. Sibling checks covered the constructor in `src/elements/crab_cavity.jl:226–274` and finite maps in `ptc_finite_length.jl:438,615–668`. |
| Existing checks | Coordinator searched `src/`, `ext/`, contracts, suite, validation and profiling callers for the length accessors, dual and cavity cases. Targeted reads included `test/suite/turn_modulation.jl:3658–3678,3798–3820,5326–5372`, `elements_tracking.jl:11270–11322`, `reference_preparation.jl:2104–2116`, `src/contracts/Contracts.jl:4427–4429,4472–4509` and `test/suite/core.jl:40–80`. The crab derivative test has no length. The runtime arc census compares ordinary values. |

## Findings and correction

**U3-1 and U4-1, confirmed, minor.** The storage fold
`_cavity_eltype` promotes the length together with other numeric
fields. A strength seed of `Dual(0.01,1)` promotes even the default
length to `Dual(0,0)`. All eight cases in the
[baseline](todo_dual_cavities_2027_01_01_evidence/before.txt)
compiled bare. All eight failed the conversion to `Float64` at
`beam_line.jl:951`. The first failing walk counts accelerating
stations during task construction. It visits even a ring cavity.
Overriding only the spec's `L` with its ordinary value, labeled
`raw L` in the fingerprint, restored all eight results.

U3's 48 cases cross both kinds, typed and inferred type, strength,
voltage alone and voltage with a reference, two phases and two lengths.
The [extended replay](todo_dual_cavities_2027_01_01_evidence/neighbours.jl)
found [48 failures on each walk](todo_dual_cavities_2027_01_01_evidence/neighbours_before.txt).
The independent runtime reader at `runtime_arc_length.jl:61` had
the same conversion. Eight raw specs and 24 ordinary inputs passed.
All 24 deliberately differentiated lengths failed with the same
`MethodError`.

**Probe corrections.** The coordinator's initial live probe omitted
the required table name and stopped after the first static case.
The recorded driver names the table. U4's published snippet makes
the task outside its exception handler. On this base the first
promoted length stops that snippet before its four operations.
The replay below moves task construction into the fourth closure
to measure each operation independently. The two U4 plain and two
placement-override results reproduced exactly.

## Repair and formula check

The spec reader, the resolved knob reader and the runtime reader
now use `_survey_length`. Its ordinary path retains `Float64(L)`.
The shared ForwardDiff method at `ext/OctopusForwardDiffRules.jl:194–198`
checks every partial recursively and then descends the value. A
nonzero partial at any depth raises `ArgumentError`. Both load
modes use this method. No change to `Float64` conversion for any
other purpose was needed.

Two identical placements of length `L` give a second entrance at
`L` and a total of `2L`. Their length derivatives are 1 and 2.
Discarding those derivatives would give zero. In the
[RF slip formula](../theory/arc_survey_and_velocity_slip.md#3-the-correct-form-a-symplectic-z-shift)
a single station has `Δs = L`, so at fixed incoming momentum the
length derivative of the slip contribution alone is `β/β₀ − 1`.
A strength seed at fixed length contributes zero to the length
derivative. The map still needs its original strength partial.
The tests distinguish these cases and exercise both the sine kick
and the accelerating cosine kick with reference subtraction.
No independent rederivation of either complete map is claimed.

## Negative controls

On the base, the new four-thread survey test had 6 passes, 7 failed
message checks and 17 errors. The task test passed 13 assertions
before its first seeded task raised the same conversion error.
The separate one-thread verifier exited 1 on the first block,
without a success line. These are the signatures of the old
conversion on fixed and active lengths. The [two new testsets](../../test/suite/turn_modulation.jl)
include a nonzero second partial, a nested seed with zero outer
partial, and a mixed derivative with zero value. A wrong phase
control must move the final relative momentum by more than 0.0001
and the magnitude of its derivative with respect to strength must
exceed 0.1 at the chosen input.

## Beam factors

**U4-2, confirmed, minor.** Wrapping the same coordinates in a
referenced `Beam` fails in `_strong_beam_factors` at `Tasks.jl:1511`
before any cavity can track. The plain U4 runs gave
`pz = 0.022282179629190966` and `0.013736136845717143`. Both dual
placement overrides failed. This conversion serves the factors
and cache key even outside cavity lines. OCT-DUAL-BEAM retains
the work to test their meaning and coverage separately.

## Reference chain

**Coordinator, confirmed, minor.** With the length override, using
the same ring spec twice failed in `_validate_reference_chain` at
`Tasks.jl:3556` in all four trials. A single cavity on bare
coordinates has no adjacent pair and bypasses this check at
line 3519. The chain converts the compiled `gamma0` to `Float64`
and computes an exit for accelerating links. This requires its
own sensitivity checks before changing admission or propagation.
OCT-DUAL-REFERENCE-CHAIN retains that work.

## Reproduction

Use Julia 1.12 with the project instantiated and a private first
depot. The package tests use the project's test dependencies.
For the selected blocks here, I put ForwardDiff 1.5.1 and MPICH_jll
5.0.4+0 in a temporary environment. The following commands assume
the packages and registry are available locally.

```bash
e=docs/history/todo_dual_cavities_2027_01_01_evidence
env=$(mktemp -d)
julia --startup-file=no --project="$env" -e 'using Pkg
    Pkg.offline(true)
    Pkg.add([PackageSpec(name="ForwardDiff",version="1"),PackageSpec(name="MPICH_jll")])'
export JULIA_LOAD_PATH="$PWD:$env:@stdlib"
for probe in fingerprint neighbours review
do
    CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. --threads=4 "$e/$probe.jl" after
done
julia --startup-file=no --project=. --threads=4 "$e/differences.jl"
OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate julia --startup-file=no --project=. --threads=4 "$e/backend.jl"
```

For the [fingerprint](todo_dual_cavities_2027_01_01_evidence/fingerprint.jl),
[neighbours](todo_dual_cavities_2027_01_01_evidence/neighbours.jl)
and [review replay](todo_dual_cavities_2027_01_01_evidence/review.jl)
on the base, point `e` at the evidence on the corrected tree and
run from the clean base checkout, changing `after` to `before`.
Keep the reviewer directory beside the evidence directory.
The base neighbour run printed counts and sibling lengths.
The replay also asserts those counts and lengths. An active
length in either cavity must fail on all four operations.

For the regression control use the current suite file with the
base sources and run the first command below. Compare the
[test summaries](todo_dual_cavities_2027_01_01_evidence/testsets.txt)
on the repaired tree. Each section contains the exact titles used.

```bash
titles() {
    awk -F ' [|] ' -v section="$1" '/^## /{take=($0 == "## " section)}
        take && $2 ~ /^[0-9]/{print $1}' "$e/testsets.txt"
}
mapfile -t tests < <(titles Regression)
CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${tests[@]}"
mapfile -t tests < <(titles Neighbours)
OCTOPUS_EXTRACT_PRELUDE="$PWD/$e/contracts.jl" julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${tests[@]}"
mapfile -t tests < <(titles Structural)
OCTOPUS_EXTRACT_PRELUDE="$PWD/$e/knob.jl" julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${tests[@]}"
julia --startup-file=no --project=. --threads=4 docs/history/todo_shard_header_2026_12_31_evidence/layout.jl lane=fast parallel=off
unset JULIA_LOAD_PATH
JULIA_NUM_THREADS=1 CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. "$e/verify.jl"
```

The [verifier](todo_dual_cavities_2027_01_01_evidence/verify.jl)
uses the suite parser and runs the two regression blocks with the
ForwardDiff extension loaded. If the main project cannot load this
test dependency directly, the script resolves it offline into a
temporary environment in the first depot. It requires a local
registry and cached packages. No user environment or project
dependency list changes.

## Neighbour audit and results

Julia 1.12.4 ran on acnlinj4 with four threads, CUDA.jl 6.3.1,
the locally selected 13.0 runtime and an RTX 4500 Ada Generation.
The coordinator used package mode for the probes and extractions.
The isolated reviewers reported the runtime 13.3 versus compiler
13.0 warning in their CPU-only clones. The extraction load path
lacked Symbolics. Neither new test uses it. The neighbour run
warned that the example with no enabled radiation operation compiles
to the identity.

The [repaired fingerprint](todo_dual_cavities_2027_01_01_evidence/after.txt)
matched the plain-`L` override on all six values and all six
partials for each of eight cases. The after run used a separate
Julia module for the probe so its eight constructor labels gained
an `Octopus.` prefix. Accounting for that prefix, the 48 rows
outside the seeded task results were unchanged, including the
bare maps, numeric controls and two separate failure paths.
The [before](todo_dual_cavities_2027_01_01_evidence/review_before.txt)
and [after](todo_dual_cavities_2027_01_01_evidence/review_after.txt)
review replays group U3's repeated lines by count and retain U4's
individual outcomes. With no placement override the single task
recovered the same strength derivatives as the working controls,
0.5600472138280133 for ring and −0.09595663106482497 for accelerating.
The active lengths stopped at the survey on all 16 attempts across
the two invocations of U4's four operations per kind.

In the [neighbour grid](todo_dual_cavities_2027_01_01_evidence/neighbours_after.txt)
the spec and compiled walks each returned the expected length in
all 48 cases. Both now give 0.25 m for a typed dual drift, solenoid
and finite RF cavity. The thin crab cavity kept its zero length.
The 24 seeded length trials now have named refusals. Numeric and
raw controls were unchanged. The existing fixed-geometry test and
a separate refusal of a turn-dependent `L` still ran. The change
keeps the spec's stored length distinct from the runtime's own
precision and preserves the rule for an operation of unknown length.

The [response probe](todo_dual_cavities_2027_01_01_evidence/differences.jl)
read the backend and circumference from the line binding and checked
that each live case read one phase at turn zero. It compared each
seeded exit to a newly constructed numeric task on the same backend.
The phase table supplied 0.31 radians against a nominal 0.19.
For the derivative of each coordinate with respect to dimensionless
strength, the control was `(x(s+h) − x(s−h))/(2h)` at `s = 0.01`,
`h = 2^-18`. The symmetric difference cancels the even Taylor terms.
The new absolute test limits were 16 times Float64 epsilon for
values and 1e−10 for derivatives, with zero relative allowance.
The latter allows for subtraction of nearly equal exit coordinates
at this step and is over nine orders below the probed momentum
response. No existing tolerance changed.

[All 16 rows](todo_dual_cavities_2027_01_01_evidence/differences.txt)
passed across the two kinds, static and live phase, zero and 0.625 m
length, CPU and CUDA.

| Backend | Largest absolute coordinate difference | Largest absolute derivative difference |
|---|---:|---:|
| CPU | 8.673617379884035e−19 | 2.703393064962256e−12 |
| CUDA | 0 | 2.781580521471483e−12 |

The regression extraction passed 206 assertions. Fifteen more
blocks passed 985 assertions, including both ordinary task types
and the CUDA slip comparison. The
[contract run](todo_dual_cavities_2027_01_01_evidence/contracts.jl)
reported zero element metadata errors. Help by kind and constructor
worked for the line and both cavities. A regenerated registry
matched the tracked file. `validate(SymplecticityContract())`
passed and reported a thin RF residual of 4.884981308350689e−14
against the case's 1e−11. The accelerating map changes the
reference. Its separate Scope B block passed 17 assertions.

## Backend verification

The [script-mode probe](todo_dual_cavities_2027_01_01_evidence/backend.jl)
loaded the shared ForwardDiff rules and checked both spec and
compiled lengths. It then ran `validation/tracking_backend_consistency.jl`
with the GPU required. The [recorded settings and results](todo_dual_cavities_2027_01_01_evidence/backend.txt)
include the line arms, selected cavity rows, six bend integration
warnings and the final counts. The script read 2,000 particles,
Philox seed 123456789, two turns with one for the single-pass
and aperture arms, and absolute and relative thresholds of 1e−10.
The cross-backend rule G also compares each coordinate with 32
times the greater of one and its measured perturbation envelope
in ulps of scale. The repeated CPU arms were bitwise equal.
G applies to the CPU versus CUDA pairs only.

Each of the four pairs passed. The maximum absolute differences
were 1.3183898417423734e−16 for the composed line and
3.577867169202165e−18 for the accelerating station. The phase
reset and aperture controls had zero differences. Aperture losses
matched on 1,370 particles and 3,780 coordinates from the remaining
630 particles were compared. There were 311 judged instances per
precision in Float64 and Float32 with zero unjudged on either.
The separate CPU-only 8-cell and 32-cell BBSCL case L instances
in each precision (`src/contracts/rounding_reader.jl:1807,1834`)
are excluded by this script. Their 256-bit comparisons belong to
the full suite.

## Structural checks and limits

Ten further blocks passed 281 assertions including
`validate(MADXSurveyConsistencyContract())` at
`test/suite/lattice_machine.jl:12–20`, the nested and knob cases,
the dynamic-expression refusal, CUDA availability, architecture,
exports, documentation and text checks. The [typed length knob](todo_dual_cavities_2027_01_01_evidence/knob.jl)
read 0.375 m for each cavity before and after a seeded length
was refused. The layout check passed eight assertions and printed
its synthetic fast-lane skip for `shard control`. The separate
one-thread check with CUDA hidden passed 30 and 176 assertions,
exited zero and printed `71.6 verified` last on stdout. Offline
package setup and precompilation were on stderr.

This was a targeted review. It did not run the complete fast
or full lane, MPI, a timing benchmark, a reference program with
duals or dual strong-strong tracking. The change is confined to
the host arc conversion. It adds no per-particle arithmetic or
storage. The full four-thread gate with CUDA active on the
assembled batch, publication and CI remain with the original
attended coordinator.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Dual parameters in thin cavities | Closed | Compile thin RF and accelerating cavities from dual inputs and verify stored length and task result or a targeted refusal (U4). | [71.6](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L71) [record](audit_turn_values_2026_12_22.md) [2](audit_turn_values_2026_12_22_unit_reports/U4_report.md) |
