# Deferred work

Check the trigger before resuming. A trigger permits reconsideration,
subject to the [standing decisions](experiences/decisions.md) and
[pending choices](decisions.md). Record the evidence when returning
work to the [software ledger](todo.md).

The first number in each source link is the line in the delivered ledger
at `157e1383`. A suffix preserves the original finding number.
Follow the link for the original title, qualifications and measurements.

| item | state | Reopening trigger and check | Source |
|---|---|---|---|
| Coupled optics beyond one station | Deferred | Reopen on a scope decision for lattice-wide mode propagation or a public joint-set interface. Validate continuation along a lattice separately from the existing common-station scan. | [48](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L48) [record](history/audit_coupled_6d_2026_12_25.md) |
| Quarter-turn G bound | Deferred | Retain the particle-count dependence. Before a change, repeat the N sweep and show coverage at every tested count. | [51.4](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L51) [record](history/simplification_batch_s1_2026_12_11.md) |
| Offset-only pitch in Float32 | Deferred | When axes or the 2^-15 guard change, recheck the harmless 7.45e−9 pitch sine and classification. | [57.18](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L57) [record](history/simplification_batch_s4_2026_12_13.md) |
| Pitched momentum beyond 10 mrad | Deferred | If extending the translation regime, recheck the 0.25 m sextupole at 50 mrad against 4096 envX. Both measured py readings exceed it. | [58.5](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L58) [record](history/faces_offset_horner_2026_12_13.md) |
| Production CUDA Green cache and coherent tune | Deferred | Only when a green_cache_growth default change is proposed, compare cached and matched cells at 2.56M / 1.02M and measure the kicked coherent tune. Retain CPU footprint and luminosity comparisons. | [64](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L64) [record](history/gpu_segments_2026_12_08.md) |
| Translators and multi-bunch support | Deferred | Follow decision 13 and D17 for translators (Xsuite next, Bmad when it enters validation). Reopen patterns and trains for a multi-bunch consumer under D18. Verify each against its consumer. | [67](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L67) [record](history/owner_decisions_2026_12_05.md) |
| Julia 1.12.4 hangs rendering a `missing`-callee `MethodError` inside its own `catch` | Deferred | On Julia upgrade run the bounded missing-callee reproducer before closure. Check the type or render outside catch. Audit sibling helpers if recursion recurs. | [73](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L73) [record](history/api_migration_stages1_2_2026_12_02.md) |
| Benchmark C reader names and sidecar | Deferred | At the next benchmark C regeneration correct both TSV reader names and regenerate and verify the SHA-pinned Xsuite sidecar together. | [74](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L74) [record](history/owner_decisions_2026_12_05.md) [2](history/hygiene_batch_2026_12_06.md) |
| Generator checkpoints and saved-state restart | Deferred | Reopen under D2 when a stage specifies the reserved state group, identity, delayed history, RNG and consistent task, beam and output checkpoints. Compare resumed and uninterrupted runs before lifting refusal. | [75](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L75) [record](history/turn_values_stage3_2026_12_21.md) [2](design/turn_values.md) |
| Bmad reference cases | Deferred | When Bmad enters validation compare the default misalignment point, rotation order and ref_tilt frame, ThinAcceleratingCavitySpec against lcavity, and a pure curved quadrupole (h ≠ 0, b0 = 0). Retain MAD-X PTC controls and the documented k0 limitation. | [81](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L81) [record](history/owner_decisions_2026_12_05.md) |
