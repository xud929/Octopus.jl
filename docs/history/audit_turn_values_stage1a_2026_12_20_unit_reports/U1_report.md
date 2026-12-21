# Independent review of the turn-value and tracking boundary

The reviewer mapped the old behaviour at `159011ad` before implementation
and probed integrated snapshots in an isolated checkout. The implementation
owner checked the reports against the integrated source and added the
regressions named in the [audit](../audit_turn_values_stage1a_2026_12_20.md).
The reviewer implemented the four cavity builders, so the coordinator
reviewed those changes. Other units covered sources and optics.

| Area | Source and observation | Disposition |
|---|---|---|
| U14-7 | The old refusals in `lattice_machine.jl` covered both construction and conversion. The expression arm in `Contracts.jl` tests the element parameter boundary separately from public configuration. | Keep static numeric conversion refusals, exercise both arithmetic syntaxes and run all three effectiveness checks. |
| Cavity recurrence | A physical thin ring cavity reused on either side of acceleration read the exit reference for its first placement when matched by spec identity. The downstream-only control agreed. | Assign local references in the order of the compiled chain. Test both line shapes. |
| Reference guards | A bare pair with `gamma0=3.2` and `3.2+0.1*TURN` passed on turn 1. A dynamic declaration at the exit of an accelerating cavity was compared to the entrance. | Retain adjacent links without a beam and propagate each acceleration to subsequent declarations. |
| Admission | Replacing a valid energy program with a sub-rest energy gave a square-root error. Replacing it in a task action changed the beam energy behind the receipt. | Check a new program before reading its entry. Reject a different program in the stale-epoch branch. Keep recompilation for a static knob moved by a user hook. |
| Sources | Mutating a cached table or program left a stale digest. Two table projections went through TOML as independent sources. Arithmetic on all columns at once could write an unreadable snapshot. | Verify digests at window entry, preserve source references within a snapshot, reject whole-output arithmetic. |
| Construction | A typed Float32 PTC gamma input and a raw gamma input round at different steps. Saving the type alone loses that distinction. | Preserve the constructor marker and check the derived pair before and after a snapshot. |
| CUDA | A lifted frame containing a Gaussian and a changing cavity could track the cavity at nominal. A long line with an isolated beam could rebuild the whole host tuple. | Use the same boundaries as device preflight. Refresh the lifted frame and the fused parts in line order. |
| Loss of inputs | A precompiled wrapper passed into TrackingTask carried a cell without a plan. Without ownership checks it could track the nominal indefinitely. | Refuse a foreign cell through frames and composites. Keep nominal contextless tracking. |
| Slice validation | A zero active equal-width spacing gives a zero normalization and NaN weights. | Require finite, positive active spacing and normalization. Check live slice data after narrowing. |
| Measurement | A constant-program performance comparison cannot detect a frozen refresh. The task timer excludes tuple preparation. | Add changing-phase replay tests and record the inclusive host time separately from the receipt. |

The independent replay used mixed thin and finite RF and crab cavities,
placement frames, both precisions, a whole window, split windows and fresh
numeric construction. Its six comparisons agreed. The final suite supplies
the reproducible regression cases for the individual boundaries.
