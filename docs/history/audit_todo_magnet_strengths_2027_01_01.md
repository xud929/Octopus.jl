# Updating thick magnet strengths

Task 71.3 closes the [U7-4 lead](audit_turn_values_2026_12_22_unit_reports/U7_report.md).
`set_param!` used to store a name that the magnet constructor
had already converted to a tuple slot. A static quadrupole ignored
the write. Supplying the offset as a turn value could make the
same write reach the particle. The setter now refuses the name
and identifies the stored field before changing the spec or its
recompile epoch.

## Scope and traceability

Octopus compiles an element description into a tracking map.
A task can reuse that map until a setting changes. This targeted audit
followed the named input through storage, nominal reconstruction,
placement, live binding and the next tracking call. It covered the
host setter and its existing guard. It left numerical tracking,
geometry conversions and tolerances unchanged.

Two independent readers worked on clean copies of
`442414bce41ba36edb250eaa6cc06a4ff4754375`. Their reported Unix
intervals overlapped for 74 seconds, from 1798781574 to 1798781648.
The coordinator replayed both Julia probes on that revision and
checked the following paths directly. Locations refer to the intake
unless marked otherwise.

| Region | Depth and evidence |
|---|---|
| Spec writes | [U1](audit_todo_magnet_strengths_2027_01_01_unit_reports/U1_report.md) read `src/knowledge/Knowledge.jl:1–445` and `src/elements/lattice_magnets.jl:3620–3810`. The coordinator checked the constructor, property assignment and setter at `Knowledge.jl:40–90,351–438`, the fold at `lattice_magnets.jl:3624–3655,3706–3801` and the guard at `src/elements/beam_line.jl:214–262,351–354`. |
| Live placement | [U2](audit_todo_magnet_strengths_2027_01_01_unit_reports/U2_report.md) read `src/tasks/turn_placement.jl` and `Knowledge.jl:3400–3510`. The coordinator traced `compile_runtime` at 3419–3477, `_bind_moving_placement` at 57–71, `src/tasks/turn_plan.jl:9–21,508–538,643–659`, `src/tasks/turn_record.jl:1–37,76–110`, `src/elements/templates.jl:229–259` and the cache key at `src/tasks/Tasks.jl:2703–2762`. |
| Consumers and siblings | Coordinator, targeted reads of `lattice_magnets.jl:3384–3404,3895–3950,4361–4378`, `src/elements/solenoid.jl:549–577,623–628,740–764` and `src/elements/thin_elements.jl:135–189,597–607`. Searched `src/`, contracts and suite callers for the setter, fold tables and guard. |
| Existing checks | Coordinator, targeted reads of `test/suite/turn_modulation.jl:3123–3126,3370–3395,3468–3481,3540–3601,3681–3706,5127–5151`, `test/suite/lattice_machine.jl:84–105,4731–4744,4879–4906,5155–5198,5268–5290`, `test/suite/elements_tracking.jl:2565–2615` and `test/suite/contracts_metadata.jl:11–68`. The effectiveness check exercises declared parameters at construction. The thin setter has its own live replay. Neither proves thick assignment works. |

## Findings and controls

**U1-1 and U2-1, confirmed, moderate.** The property writer already
refused a second spelling. The setter stored it and advanced the
epoch. Recompiling could not help a numeric map that reads only
`kn` and `ks`. All 22 aliases for the five lattice magnet kinds
in U1's probe left the runtime unchanged. All 22 tuple writes
changed it and reproduced their respective constructors exactly.

In U2's one-turn Float64 replay, the particle started at
`x=0.001`, `y=-0.002` with zero momenta. The offset was 0.0001 m
on both paths. A fixed `k1s=-0.5` through the setter gave
`px=0` at fixed placement and `px=0.0004` at live placement.
A live gradient at fixed placement raised “no realiser reading
its turn value”. With live placement it gave `px=0.0004`.
All four `ks=(0.,g)` controls gave `px=0.0004`.
The [two-turn fingerprint](todo_magnet_strengths_2027_01_01_evidence/before.txt)
independently reproduced the split for normal and skew inputs
using a sign-changing live gradient.

The dynamic nominal constructor rebuilds an `ElementSpec`, folding
aliases. With a fixed placement the realiser still binds the
original spec and finds no slot for the live alias. A moving
placement rebuilds the body too, so the actual binding sees the
tuple. This explains why testing just the nominal map misses the
difference.

[Multipole convention §4](../theory/lattice_hamiltonian_and_conventions.md)
numbers the dipole from zero. Julia tuple indices start at one,
so order n belongs at n + 1. In particular the skew gradient is
`ks[2]`, or `kskew[2]` on a solenoid where `ks` is the longitudinal
field strength. No field formula or independent integrator was
derived in this assignment check.

## Repair and neighbour audit

At `src/knowledge/Knowledge.jl:427–430` on the repaired tree,
`set_param!` runs the same fold guard as property assignment and
placement overrides. The guard at `src/elements/beam_line.jl:225–258`
reads the constructors' registered names, tuple keys and order.
The setter alone preserves integrated thin aliases. Both the
numeric and live thin paths call `_thin_strengths`. The
[public guide](../public_api.md#turn-values-and-reference-programs) shows whole-tuple
replacement. Unrelated metadata still works.

**Adjacent cases, confirmed.** The solenoid's `k1s` also left
tracking unchanged. Its twelve names use the same rule. On a
0.4 m sector bend, the old setter stored `angle=0.1` or
`chord=0.5` without changing any of the six coordinates. The flexible constructor in a
live rebuild also folds the angle, as [U5-1](audit_turn_values_2026_12_22_unit_reports/U5_report.md)
had suggested. The shared guard now directs these writes to
`h` and `b0`, or arc length `L`. This does not address the open
subnormal chord conversion in OCT-RBEND-CHORD.

The placement test in `test/suite/lattice_machine.jl:5275–5290`
checks the exact set of spec writers calling this guard outside
the placement adapters. The old test exempted property assignment
from the five guards in its scan. The new rule allows only the fold guard at both
spec writers. The original placement routes must still call the
full guard list.

## Negative controls

- The [transfer verifier](todo_magnet_strengths_2027_01_01_evidence/verify.jl)
  runs the actual suite block in `test/suite/turn_modulation.jl:5127–5173`.
  At intake 53 assertions passed and 148 failed with zero errors.
  Each of 74 writes failed both the refusal and the unchanged-state
  check. They cover 34 thick aliases with numeric and live values,
  four writes beside a moving placement and two bend inputs.
- The placement block passed 92 assertions and failed one on the
  original implementation. Only `setproperty!` called the guard.
- The valid tuple replay passed 32 assertions before the repair.
  The [stale-cache control](todo_magnet_strengths_2027_01_01_evidence/stale.jl)
  changed the setter call in memory to a raw dictionary write.
  All 16 finiteness checks passed and all 16 comparisons failed.
  It exercises 17 particles, two turns, both gradient directions,
  fixed and live strengths and offsets, Float32 and Float64. Each
  updated line must reproduce a fresh numeric constructor per turn
  exactly and differ from the unpowered case.

## Replaying the checks

Use Julia 1.12.4 in the manifest environment with a private first
depot. Run one command at a time from the project root. To reproduce
the original behaviour, use a clean checkout of `442414bc` with
the new test files and evidence scripts copied in, leaving its
`src/` intact. At that revision the verifier and placement block
must fail. The stale-cache command must fail on both revisions.
The [control summaries](todo_magnet_strengths_2027_01_01_evidence/controls.txt)
retain the failing expressions and counts.

```bash
e=docs/history/todo_magnet_strengths_2027_01_01_evidence
julia --startup-file=no --project=. --threads=4 "$e/fingerprint.jl"
JULIA_NUM_THREADS=1 CUDA_VISIBLE_DEVICES='' julia --startup-file=no --project=. "$e/verify.jl"
julia --startup-file=no --project=. --threads=4 "$e/stale.jl"
```

On the repaired revision the [metadata checks](todo_magnet_strengths_2027_01_01_evidence/metadata.jl)
and [receipt replay](todo_magnet_strengths_2027_01_01_evidence/receipts.jl)
require CUDA. The [extracted summaries](todo_magnet_strengths_2027_01_01_evidence/testsets.txt)
list the two groups in execution order. Pass each group's titles
to the extracted runner. For example, these commands replay the
targeted checks, followed by the structural checks.

```bash
mapfile -t tests < <(awk -F ' [|] ' '/^Targeted checks/{g=1} /^Structural checks/{g=0} g && $2 ~ /^[0-9]/{print $1}' "$e/testsets.txt")
OCTOPUS_EXTRACT_PRELUDE="$PWD/$e/metadata.jl" julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${tests[@]}"
julia --startup-file=no --project=. --threads=4 "$e/receipts.jl"
mapfile -t structural < <(awk -F ' [|] ' '/^Structural checks/{g=1} /^Metadata and transfer/{g=0} g && $2 ~ /^[0-9]/{print $1}' "$e/testsets.txt")
julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${structural[@]}"
julia --startup-file=no --project=. --threads=4 docs/history/todo_shard_header_2026_12_31_evidence/layout.jl lane=fast parallel=off
```

## Results and limits

On acnlinj4, Julia 1.12.4 with four threads and an RTX 4500 Ada
ran 15 selected blocks with 3,533 passing assertions. The element
parameter effectiveness block, including
`validate(ElementParameterEffectivenessContract())` at
`test/suite/contracts_metadata.jl:17`, passed 121. The contract
exercises friendly construction at `src/contracts/Contracts.jl:6534–6544`.
The turn realiser sweep passed 2,345. Metadata validation reported
no errors. Help by kind and constructor succeeded on all ten folding
kinds, and the generated registry snapshot matched the tracked file.
The extracted environment lacked ForwardDiff and MPICH_jll.
The selected blocks required neither. Warnings covered inactive
radiation, duplicate turn tables, ignored curvature, an aperture
predicate replacing geometry and explicit stream reuse at 2 and 3.

The [review replay](todo_magnet_strengths_2027_01_01_evidence/replay.txt)
records U2's twelve cases after U1's assertions, executed in order
from the Julia blocks in both reports. The
[fingerprint driver](todo_magnet_strengths_2027_01_01_evidence/fingerprint.jl)
compares constructor and positional effects. Its
[repaired output](todo_magnet_strengths_2027_01_01_evidence/after.txt)
preserved all eight zero-field and powered control pairs and the
thin quadrupole result exactly. All eight named thick writes now
failed at the setter with a slot and a replacement. The solenoid
refusal specified `kskew[2]`.

In the [receipt replay](todo_magnet_strengths_2027_01_01_evidence/receipts.txt)
the variable offset was present in every run. Only live gradients
added `kn[2]` or `ks[2]`. The sixteen cases cover both precisions,
both directions, each with a static or changing gradient, on CPU
and CUDA. The probe read the backend, start turn, two turns and two
fills from `execution_receipts`. Every update matched construction on
that backend exactly in all six finite coordinates and differed from
the unpowered result. A later refused write left both the cache and
the repeated result unchanged. Cross-backend equality was outside
this check. For example, the fixed skew Float32 case returned
`px=0.00081440003` on CPU and `0.0008144001` on CUDA.
No tolerance changed.

A second extraction passed 84 assertions across six structural
blocks, including architecture, documentation, exported names,
the snapshot, text integrity and CUDA availability. The separate
layout replay passed eight assertions and printed its one synthetic
fast-lane skip, `shard control`. No complete fast or full lane ran
in this round.

The verifier returned 201 passes with CUDA hidden and a single CPU
thread. It emitted `71.3 verified` as its last stdout line with empty
stderr. The broader tracking tests remain separate from this repeat
check. No performance estimate, numerical study or MPI comparison
was made for this host-side change. Direct mutation of the raw
dictionary still bypasses setter checks. The full four-thread CUDA
gate on the assembled batch, publication and CI remain with the
original attended coordinator.

## Ledger archive

| Item | State | Evidence | Source |
|---|---|---|---|
| Thick magnet named strengths | Closed | Static and live writes refuse the constructor input before mutation. The stored normal and skew tuples reach tracking with fixed and moving placements. | [71.3](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L71) [U7-4](audit_turn_values_2026_12_22_unit_reports/U7_report.md) |
