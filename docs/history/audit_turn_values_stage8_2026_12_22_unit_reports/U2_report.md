# U2. Turn plans, buffering and measurement

Independent static review at b0d11cf0 and on the [review patch](../turn_values_stage8_2026_12_22_evidence/review.patch.gz)
over 1b326b20. I read src/tasks/turn_plan.jl, turn_buffer.jl and
ExecutionMeasurement.jl completely and checked compilation, admission,
rebind and cleanup in Tasks.jl and strongstrong/interface.jl.
I compared spectral keys, sharing and relevant tests. These leads
required separate execution by the coordinator.

### LEAD U2-1 [Minor, confidence high] src/tasks/ExecutionMeasurement.jl:887

Claim: The measurement report described only the reference spread.

Mechanism: _measure_judgement uses the larger of both spreads.

Repro: Compare the wording pinned by test/suite/task_selection.jl at line 1071 with the synthetic eight-ulp comparison against zero and two-ulp spreads in that file.

### LEAD U2-2 [Moderate, confidence high] src/tasks/turn_buffer.jl:83

Claim: Two new delays could fabricate missing history.

Mechanism: Growth for the first delay padded storage that the second delay counted as a valid sample.

Repro: After three undelayed generator rows, bind lags 1 and 2 together. Expect acceptance in one order at baseline and refusal in the other. See “A generator rebind cannot manufacture missing delay history”.

### LEAD U2-3 [Major, confidence high] src/knobs/turn_noise.jl:360

Claim: Two different preset functions under the same custom label can resolve to one table.

Mechanism: Preset detection omitted sampled fingerprints for both functions. The positive-band cache key then contained no distinguishing shape.

Repro: “Spectral cache and admission distinguish shape and storage” uses the label custom with _spectral_flat and _spectral_pink. Predict one synthesis on the review patch. Two are required.

### LEAD U2-4 [Moderate, confidence high] src/tasks/Tasks.jl:1618

Claim: Rejected admission can evict an accepted task’s spectral table.

Mechanism: Rollback restores the loss owner and runtime entries while leaving the candidate spectrum dictionary installed.

Repro: The same test switches seeds for a rejected replacement beam. Predict a changed dictionary entry and an extra synthesis when the original seed returns.

### LEAD U2-5 [Moderate, confidence high] src/tasks/strongstrong/interface.jl:5155

Claim: A refused beam 2 rebind can leave beam 1’s replacement holding stale rows and generator state.

Mechanism: _continue_turn_window! transfers handles before both rebinds succeed. Cleanup still points to the old plans.

Repro: In the paired fixture of test/suite/reference_preparation.jl use width 1. Replace beam 2’s program from a turn-1 hook. Request three turns, then retry one turn from the entrance. Predict that beam 1’s buffer starts at 1 and retry reports turn 0 outside the prepared window.

## Other checks

Both task constructors own separate streams and caches. Measurement
creates a fresh cache for each call. Preview copies history and deep
copies iterator state before advancing. The plan drops the temporary
build reference. Active strong-strong reports bypass cache publication.
Normal compilation replaces one dictionary per beam and preserves
separate declaration identities on hits. No Julia execution by this unit.
