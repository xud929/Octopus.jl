# Evidence of the turn-value design note's session (2026-12-13)

The record: [`../turn_modulation_redesign_note_2026_12_13.md`](../turn_modulation_redesign_note_2026_12_13.md). The
note: [`../../design/turn_values.md`](../../design/turn_values.md). Every file here is markdown, so the session's tree
stayed markdown-only (its gate the fast lane); the scripts are reproduced inside the markdown and kept as `.jl` in the
untracked `result/turn_values_2026_12_13/`.

- [`explorers/E1_turn_modulation_runtime.md`](explorers/E1_turn_modulation_runtime.md) — the survey of the
  turn-modulation runtime at `3d68b15f`: the wrapper, the rules, the keys, the per-turn path, the recorder, the
  interplay with the ramp, knobs, MPI and strong-strong, the options, the seams (anchors drift with later commits).
- [`explorers/E2_knobs_ramp_strong_beam.md`](explorers/E2_knobs_ramp_strong_beam.md) — the knob system, the reference
  ramp and its two routes, the strong beams' derived scales, the RF cavity.
- [`explorers/E3_loop_policies_artifact_tests.md`](explorers/E3_loop_policies_artifact_tests.md) — the turn loop and
  its order, the execution policies and the effectiveness pattern, the strong-strong loop, the run artifact, the tests
  and baselines, MPI.
- [`probe_costs.md`](probe_costs.md) — the cost probes M1, M2, M4 (the source and its two outputs, the second the one
  the note quotes) and L (long lines with no wrapper, after the review); then, after the owner's decision that elements
  are rebuilt on the host, R (one element's rebuild by kind and route), T (real turns, CUDA Float64 and Float32 at 10^6,
  CPU at 10^4, modulated against plain) and A (the launch's argument conversion, where the Float32 overhead goes).
- [`review/RV5_report.md`](review/RV5_report.md) — the independent review of the draft (xhigh): 20 leads, 1 Critical,
  12 Major, 6 Minor, 1 Note, every one folded into the note before the handoff (the record's section 3).
- [`review/probe_rv5.md`](review/probe_rv5.md) — the reviewer's probe (the RF voltage route, the crab cavity's
  bitwise equivalence, a long line with no wrapper, a beam on a knob-given reference).
