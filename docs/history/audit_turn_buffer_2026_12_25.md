# Concurrent automatic turn buffers, 2026-12-25

The owner chose to let a second task run when another task holds the
automatic buffer budget. This closes [U3-2](audit_turn_values_2026_12_22_unit_reports/U3_report.md)
from the turn-value audit. It changes admission under contention. It leaves
the default, explicit sizes and the single-window rule intact.

## Rule and coverage

I traced both task entry points through `_start_turn_plans!`, read
`src/tasks/turn_buffer.jl` in full, and checked the following neighbours
against [D9](../design/turn_values.md) and the [public API](../public_api.md).

| Boundary | Check |
|---|---|
| `src/policies/Policies.jl`, `_TURN_VALUE_BUFFER_MEANING` | CPU, CUDA and MPI policies use one request and one host budget. |
| `src/tasks/turn_buffer.jl:190`, `_reserve_turn_buffer!` | With R free bytes and B bytes per row summed over the active beam plans, at most floor(R/B) complete rows fit. Limit by the turns left. Only a lone window can exceed the budget for one oversized row. |
| `_agree_turn_window!` and `_start_turn_plans!` in the same file | Compare admission fields, including the requested policy, across ranks. Reduce local capacities to their minimum. Return excess reservations before allocating. All ranks vote on allocation success before tracking. |
| `_load_turn!` and `src/tasks/turn_plan.jl`, `_record_turn_plan!` | Zero lookahead executes the current row in place. A receipt counts that row and reports the original `:auto` request. |
| `_discard_turn_streams!`, `src/tasks/Tasks.jl`, `src/tasks/strongstrong/interface.jl` | Release only the current window's reservation on success and on error. A refused generator claim leaves its owner intact. |

For signed Int64 admission fields, complement reverses order, including
at the endpoints. One minimum reduction over each value and its complement
therefore detects every unequal pair. The final capacity has only a minimum.
This keeps fill boundaries identical even with different local reservations.
No rank waits for another while holding the process lock.

## Reproduction and results

On `0fa7b482` an 8-byte row over 8,388,613 turns reserved all 67,108,864
bytes. A second 10-turn request raised `insufficient space for one row`.
The new suite case failed on the same refusal, after 56 assertions. Run
the following from the project root with Julia 1.12.4.

```bash
julia --project=. --threads=4 test/run_extracted_testsets.jl \
    "Automatic turn buffers shrink to available rows and fall back to live registers" \
    "Generator validation, delayed history and buffer reservations respect ownership" \
    "Scheduled segments share one generator and concurrent tasks admit one owner" \
    "No method grows a Core.Box outside the argued allowlist"
```

The CPU run passed 763, 20, 5 and 5 assertions respectively. It used
0, 1 and 256 bytes free, both task types, delayed shared generators and
recorded rows. All coordinates, generator values and fields matched the
unbuffered run bitwise. The focused run used CPU only. It did not exercise
the CUDA or MPI legs.

The [overlap probe](turn_buffer_overlap_2026_12_25.jl) holds an actual
window open on a second Julia task. Run it with
`julia --project=. --threads=4 docs/history/turn_buffer_overlap_2026_12_25.jl`.
The other task executed two 10-turn windows. The first used zero lookahead,
one 24-byte working row and ten fills. After the holder failed deliberately
and released its reservation, the second used ten rows, 240 bytes and one
fill. The final horizontal momentum equalled the exact sum of the kicks.

The two-rank MPICH check in `test/mpi_seam_check.jl` (the automatic
capacity cases following `window`) held memory on the last rank only.
Before the change both ranks refused the window. After it, both selected
five, zero and two rows of lookahead respectively for five-turn runs.
Particle coordinates matched bitwise and each rank released only its
own reservation. The vote counts matched the number of fills per plan.

## Limits

The budget covers automatic lookahead only. It excludes working registers,
generator history and explicitly sized buffers. A window never resizes
mid-run. The checks establish admission, storage and numerical equivalence.
They do not measure throughput or guarantee fairness between tasks.

## Rounding state in measurement copies

The [slow-ramp work](audit_float32_ramps_2026_12_25.md) introduced
committed particle corrections at the same boundary as the generator
state. I tested `_measure_call` in `src/tasks/ExecutionMeasurement.jl`
after the first step of a 29 keV per turn proton ramp starting at 1 TeV.
At initial px = 0.0013, the preview lost the first step's correction.
Its second result was 0.0013 while the live continuation gave 0.0012999999
(one Float32 ulp). An independent beam with identical initial coordinates
must still start without the previous particle's rounding error.

The preview now checks ownership against the input arrays, transfers the
corrections to the variant's backend, then assigns ownership to the private
copies outside the timed region. Actual window admission still checks the
program and turn. Run the following regression with the same extracted
runner. It failed two assertions before the change and passed all six
on the combined CPU and CUDA check. Neither the caller's position nor
its committed rounding correction moved during the measurement.

```bash
julia --project=. --threads=4 test/run_extracted_testsets.jl \
    "Execution measurement continues the live Float32 ramp on private coordinates"
```

## Replacement and failure boundaries

A second reader traced the ramp state through the preview, tracking,
collision and swap paths. I reproduced two further problems on the
combined implementation before the repairs.

- `src/tasks/BeamObservers.jl`, `apply_action!(::BeamSwapAction, ...)`
  overwrites the coordinate arrays. A storage identity check alone
  attributed the old particles' errors to their replacements. With the
  same 29 keV step, six assertions failed on CPU and CUDA across task
  actions, line actions and one beam of a two-beam task. The tracking
  and strong-strong executors now put the pending ramp states in scope.
  After the copy, `_reset_swapped_ramp!` clears the matching state.
  The companion beam still receives its own one-ulp correction.
- `src/tasks/turn_plan.jl`, `_restore_plan!` left a failed continuation's
  private copy reachable through the cached plan after the streams
  discarded it. The new control observed a retained three-Float32 tuple
  for one particle. The plan now releases its reference in teardown.
  The streams keep the last successful position and rounding history.

With bounds checks enabled the following two blocks passed 10 and 5
assertions respectively. In the same process the preview (6), slow
ramps across windows (144), larger steps (8) and Core.Box sweep (5)
all passed. No test was skipped in those six blocks.

```bash
julia --project=. --threads=4 --check-bounds=yes test/run_extracted_testsets.jl \
    "Replacing a beam discards only its own Float32 ramp corrections" \
    "A refused ramp continuation releases its uncommitted particle corrections"
```
