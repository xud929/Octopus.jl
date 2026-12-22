# Turn values, stage 7

**Status: approved, 2026-12-22.**

The [standing instruction](history/turn_value_decisions_2026_12_20.md)
makes the owner's “Start the handoff” approval to begin this stage.
Verify section 1, report differences and the plan, then record the
instruction and any changes in section 8 before implementation.
Two stages remain including this one.

## 1. State and verification

Expect main at the commit carrying this handoff, plus the owner's
paper-cpc worktree. Preserve both and any subsequent work. Use the
owner's existing SSH agent for the live ref if necessary.

```bash
git status -sb
git worktree list
git log --oneline 0c1ce2a0..HEAD
git log -2 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
sha256sum result/tv6/full01.log
tail -n 44 result/tv6/full01.log
(cd result/evidence_store/turn_values_stage6_2026_12_22 && sha256sum -c --quiet ../../../docs/history/turn_values_stage6_2026_12_22_evidence/SHA256SUMS)
```

Compare the actual gate, tree, log digest and result with the carrying
commit. The final gate is owed before push if missing or failed. Verify
the CPU push on GitHub by full SHA on main, six successful shards, the
join, the suite digest and each file's minutes. Keep the CI receipt
separate from local GPU results. No stage 6 job should still be running.

## 2. Completed work and evidence

Approval 5ba0316f and implementation fb974d21 cover the divided
TrackingTask. See the [record](history/turn_values_stage6_2026_12_22.md),
[neighbour audit](history/audit_turn_values_stage6_2026_12_22.md) and
[evidence guide](history/turn_values_stage6_2026_12_22_evidence/README.md).
The carrying commit gives the full four-thread CUDA gate receipt.
[CPU run 542](https://github.com/xud929/Octopus.jl/actions/runs/50990167433)
belongs to stage 5.

All 865 repeatable keys matched stage 5 and every migration endpoint
met its original criterion. Both auxiliary comparisons returned 1.
Keep the final stage 6 archive above for preservation. Check repeatable
keys directly and variable endpoints against the measured spreads of
their own runs. Retain the existing mesh and moment bounds, the
same-source controls and the separate historical comparison. Keep
diagnostic misses visible in the next record.

## 3. Next task

Implement only plan [step 10](todo.md), [stage 7](design/turn_values.md#9-staging).
Give StrongStrongTask two reference programs as in D7 and D16. Start
with T6 and demonstrate the current refusal. Compare a programmed
collision against a reference built anew for each turn. Test each
beam at its own local energy at the collision. The solvers' derived
kick scales must follow the live references. Check explicit scales,
a switched-off collision, unequal beams and reuse of a solver. Keep
the record and receipts tied to what the physics actually consumed.
Respect the existing conventions for lost particles and normalisation.

Check the external boundary and local station models, the first and
last steps, split and zero-turn windows, a failing second beam and
the committed positions of both beams and their generators. Admit
both plans before either beam moves. Verify output and rank agreement
on the supported MPI paths, including empty shards where applicable.
Keep the tracking-task and solver neighbours. Cover both precisions
and backends, each solver's routes and the applicable T1–12 and T14–17.
Run the configuration and numerical contracts, examples, backend
scripts, timing grid and preservation controls. Record intentional
changes separately from the stage 6 baseline. Do the targeted
neighbour audit and independent review, keep evidence, update the
index and ledger and write a successor handoff. Run the affected
CPU-only files and the CUDA-active full gate on the final tree.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Apply the AGENTS.md rows for multi-session work, configuration and
contracts, concurrency and CUDA, scientific validation, examples,
performance, documentation, audit and committing. Apply the element
row for any map changes. Leave spectral caching, the DC decision,
multi-channel spectral noise and the wider closing audit for stage 8.

## 4. Recommended setup

Use a high-effort reasoning model for the coordinator and focused
independent review units. Use Julia 1.12 on the GPU host, MPI.jl with MPICH in package mode
and the existing CUDA preferences. Budget a working day. Separate
development runs with isolated worktrees and independent first depots.
Use independent source reviewers. Run one suite at a time, reserve
quiet cores and the GPU for costs, and run the gate alone.

## 5. Reading order

Read AGENTS.md, the [session guide](guides/session_handoff.md), this
handoff, relevant [ledger rows](todo.md) and [experiences](experiences.md)
in full before edits. Read the approval record, the design sections
11, 9, 3–6 and 8, the stage 6 record, audit and applicable guides.
Consult the [programmed ring](theory/programmed_ring.md),
[external step](theory/reference_ramp.md), [MPI design](design/multi_process_policy.md),
[public API](public_api.md#turn-values-and-reference-programs) and
solver theory indexed in [README](README.md).

Start in src/tasks/strongstrong/interface.jl with task options, the
current refusal, both compile walks, preflight, scale resolution,
the turn loop and reference transitions. Trace the scales into the
solver implementations. Follow the two-plan calls through the
turn plan, buffer, segments, recorder and run artifact. Compare
the single-beam program in src/tasks/Tasks.jl and reference_program.jl.
Start tests at the paired task, reference preparation, turn modulation
and MPI fixtures, including test/mpi_program_check.jl.

## 6. Decisions and open questions

The standing workflow covers local CPU, MPI and GPU work, isolated
worktrees, independent review, evidence, commits and automatic push
to main once the final gate passes. CI follows. Never push a failing
tree, alter frozen records, rewrite history or overwrite owner work.
Keep the [survey restrictions](history/turn_values_stage4_2026_12_21.md#what-the-existing-rebind-costs)
until the owner decides. The 1% target applies only to host refresh
on production CUDA turns. Generator checkpoint restart and the
Perlmutter study remain separate.

## 7. Risks

One rank's refusal can strand a peer, including when only one of
two plans fails or the root writer fails after the last gather.
A matched exit energy can hide distinct momenta or opposite RF phases.
The boundary after the last turn is outside the filled input rows.
Avoid applying its scale twice. A generator may be shared across
two plans. A failed call may leave a tracked prefix without committing
either position. A compile or receipt at nominal energy cannot prove
the collision consumed the correct per-turn values. Compare launch
flags and actual runtime settings before reading particle digests.

## 8. Approval

The owner said “Start the hand off.” Under the standing instruction
this approves stage 7 as written, including isolated development,
independent review, CPU, MPI and CUDA runs, evidence, local commits
and the push to main after the final gate passes. No scope changes.
The survey decision stays open.

Both worktrees were clean. Local, tracking and live main agreed at
714f4e0df7bf6db4e528ba6d710fb9454a784f57 using the existing SSH agent.
The tree, log hash and gate result matched the carrying commit. All
1,220 archive checks passed. No launcher, suite or GPU client remained.
[CPU run 543](https://github.com/xud929/Octopus.jl/actions/runs/51083209891)
passed all six shards and the join. The checkout reproduced the suite
digest and 1,008 units, and the join listed times for all 30 files.
