# Turn-value design approval, 2026-12-20

## Decisions and authorization

In the attended review of the handoff at `ce34c831`, the owner answered
each [design question](../design/turn_values.md#11-the-owners-answers-2026-12-20)
and approved the sequence in section 9. The approval commit preserves the
interview in section 8 of its copy of `docs/HANDOFF.md`. The original
[proposal and measurements](turn_modulation_redesign_note_2026_12_13.md)
remain the evidence for the alternatives. No runtime API changes in this batch.

The main departures from the proposal are deferred arithmetic for both
knob references and turn values, zero default lookahead, separate reporting
of total modulation overhead, versioned records with compatible unrelated
products still readable, table precision in provenance and the 1a/1b split.
The owner kept the host-only rebuild and chose a compile-time error for
missing realisers. The 1% target concerns host refresh on production CUDA
turns. It does not bound total overhead.

The owner chose to amend the design and record stage 0 together on the
unchanged runtime. The Perlmutter heartbeat measurement remains open.
The owner authorized local CPU and GPU work, isolated worktrees, independent
review, commits with evidence, and automatic pushes to `main` after the
applicable gate passes on the final tree. Resolve failures within scope
and carry unresolved decisions. Never push a failing tree.

For the next session the owner explicitly requested **“start the handoff”**
as approval of the written stage 1a plan and this workflow. On that request,
verify the state, report differences and record the request as approval in
the handoff before implementation. Do not repeat settled questions. The
same workflow applies to subsequent approved handoffs. This does not
authorize unrelated changes, overwriting user work, rewriting history,
or unattended writes to shared history.

## CPU CI since the last handoff

The checkout and GitHub `main` both resolved to `ce34c831`. Both pushes
below changed only documentation. Each had six successful Julia 1.12 CPU
shards and a successful accounting job. The table uses GitHub Actions
`created_at` to `updated_at` and the jobs' start and completion timestamps.
Per-file minutes come from each join's “Suite minutes per file” annotation.
The joins also warned about actions targeting Node 20 running under Node 24.
These runs provide no CUDA evidence.

| Run | Commit | Start UTC on 2026-12-14 | Finish UTC | Wall | Shards 1–6, min:s | Join | MPI, min | Rounding 32 / 64, min |
|---|---|---|---|---|---|---|---|---|
| [534](https://github.com/xud929/Octopus.jl/actions/runs/49195737385) | `776a6b95` | 02:02:56 | 03:03:58 | 61:02 | 41:12, 26:59, 54:14, 59:25, 60:38, 35:22 | [0:18](https://github.com/xud929/Octopus.jl/actions/runs/49195737385/job/151363546343) | 39.6 | 15.9 / 26.2 |
| [535](https://github.com/xud929/Octopus.jl/actions/runs/49210228700) | `ce34c831` | 04:09:09 | 05:01:05 | 51:56 | 50:54, 33:39, 42:13, 41:21, 36:02, 51:25 | [0:24](https://github.com/xud929/Octopus.jl/actions/runs/49210228700/job/151407238769) | 42.4 | 21.4 / 21.0 |
