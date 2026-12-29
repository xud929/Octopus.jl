# CUDA profiling and host preparation, 2026-12-29

The owner approved these twelve investigations and requested a fresh
session. The [opening ledger](https://github.com/xud929/Octopus.jl/blob/e0b80f5353ee013d86808d028fe54507db5df9d2/docs/todo.md)
at `e0b80f53` contains 40 open rows and three separate slicing questions.
All line numbers below refer to that revision. The first five targets
come from the [previous plan](gaussian_standard_plan_2026_12_29.md#subsequent-cuda-campaign).
The six additions from the ledger and the flat W regression complete
the scope. This records decisions and prior observations. Each target
still needs a baseline on this checkout.

## Scope

| ID | Opening line | Investigation and criterion for a decision |
|---|---|---|
| 1 | 48(3) | Revisit the intermittent roughly 3 ms host delay. Compare public calls, native replay and waits with and without per-turn events. Separate the [one-slice observation from the five-slice spread](audit_gaussian_selection_2026_12_28.md#the-separate-host-delay). Record a non-reproduction as open. |
| 2 | 63 | Reproduce [moving Float32 placements](turn_values_stage4_2026_12_21.md#moving-placements) in one- and six-turn CUDA calls. Compare static and moving frames, including the nested girder, with the same numeric map. Separate launch cost from registers, occupancy and device time. Check active and disabled faces. |
| 3 | 65 | Measure warm short-window CUDA setup, conversion and launch costs across input counts, nesting and window lengths. Test any prepared-segment reuse against beam swaps, record ownership, preflight, knob changes and invalidation. |
| 4 | 61(1) | Attribute the [Float32 PIC gaps](float32_solver_on_float64_beams_2026_12_24.md) at one million particles. Measure host work and device idle intervals between launches with the same mesh, slices, solver precision and beam precision. Compare both beams and luminosity. |
| 5 | 50, watchdog only | Measure the tracking validation's margin under observed shared load. Record worker placement, sibling use, GPU clients and the actual child wall time. Preserve the full check. A longer timeout alone does not establish the cause. |
| 6 | 56 | **P0.** Repeat the GPU element survey's patch spills and the identity and variant Linear6D costs against the drift control. Confirm the cost in real tracking, including fused neighbors. Keep a before/after numerical fingerprint. |
| 7 | 62(4) | **P0.** Locate the repeated CPU type check above the host fusion limit. Compare static and programmed lines around the limit plus 130 and 300 entries. Measure allocation and time per turn, preserving mixed-type fallback and invalidation. [U7-6](audit_turn_values_2026_12_22_unit_reports/U7_report.md#leads). |
| 8 | 62(9) | **P0.** Measure ring-cavity refresh and Linear6D with all optics inputs live versus single inputs. Separate row filling, refresh and tracking. Check both precisions and the recorded program. [U10-9](audit_turn_values_2026_12_22_unit_reports/U10_report.md). |
| 9 | 68 | **P1.** Attribute [native ESR preparation](audit_madx_runtime_2026_11_30.md) on first execution, cache miss and warm reuse. Separate compilation. Retain endpoint and matrix digests, callback and ID order, refusals and the small-line control. |
| 10 | 40(3) | **P1.** Compare the gate worker default with CPUs available under affinity restrictions. Test narrowed and unrestricted masks, explicit overrides and accounting. Keep the printed rule and testing guide consistent with any change. MPI launch weighting stays separate. |
| 11 | 64 | **P1.** Compare repeated and unseen dipole fields during [turn refresh](turn_values_stage1b_2026_12_21.md#precision-and-allocation-limits). Price reusable scratch for 256-bit formation. Preserve bitwise design identity, derivatives, survival checks, warnings and zero lookahead. |
| 12 | New regression | Investigate the [standard Float64 flat W cost](audit_gaussian_standard_2026_12_29.md#weak-strong-tracking). Isolated mixed CUDA rose from 38.50 to 42.76 ns per particle-turn, with 171 to 206 lens registers. Compare against the opening inputs from `29a16a53` and the repaired field at `e0b80f53`. Check sorted and mixed inputs, round and flat controls, both precisions and all three Gaussian consumers. |

Five existing whole rows, six parts of other rows and one newly logged
regression make twelve targets. The ledger now has 41 rows. Count whole
rows and subitems separately. A measurement on one part of a grouped
row does not close its siblings.

## Execution and acceptance

Begin with the [turn refresh driver](../../profiling/turn_value_refresh.jl),
[placement controls](turn_values_stage4_2026_12_21.md#host-and-complete-window-costs),
[GPU survey](../../profiling/gpu_element_survey.jl),
[PIC harness](../../profiling/benchmark_strong_strong_pic.jl) and
[Gaussian reproduction guide](gaussian_standard_2026_12_29_evidence/README.md).
Group 2, 3, 7 and 8 around matched 40-, 130- and 300-entry controls.
Use 1 and 4 to distinguish host gaps from actual device work. Compare
6 and 12 at the kernel and full-window levels. Keep 5 and 10 together
for load measurements. Separate initial preparation in 9 from per-turn
design work in 11.

Capture inputs, actual execution receipts, versions, placement, warm-up,
sample order, spread, allocations and digests before edits. Alternate
matched arms. Separate setup, compilation, GC, launch, device work and
waits. Time one GPU workload at a time. Test one-, six- and longer
windows where applicable. Replay the seven-slice, three-turn W fixture,
its 128-turn control and the two 64-turn live cases. Retain unsuccessful
experiments. Avoid attributing a cost from register counts alone.

Accuracy and speed carry equal weight. Preserve the default field,
tolerances, rounding guards, slicing, mesh, observer history and ownership.
Keep the 400- and 2,000-particle Gaussian witnesses, pre-storage impulses,
AD and BigFloat controls. Recheck symplecticity, tunes, emittances,
luminosities, losses and the existing [trajectory screens](gaussian_selection_2026_12_28_evidence/scope.txt).
Measure and report regressions. Reproduce defects before fixing them,
then test the regression and its neighbors. Record any unresolved choice
and continue independent work.

The round excludes numerical kernel rewrites, PIC potential cancellation
in 61(2), MPI optimization, moving survey geometry, changed defaults and
the three slicing studies. Keep unrelated work and the paper checkouts
intact. Finish with the targeted neighbor audit, reproducible evidence,
ledger and lesson updates, and the full four-thread CUDA gate on the
final staged tree.
