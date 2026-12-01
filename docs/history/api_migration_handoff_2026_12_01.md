# Octopus API migration handoff for Claude Code

Status and Claude Code restart instructions checked on 2026-12-01 UTC.
The owner has replaced the future model assignments with the Claude models
below. This changes the continuation plan, not the provenance of completed
Codex work. The campaign stopped at the workspace spend
cap during **stage 0**. Baseline execution and evidence collection are saved,
but the stage-0 fast lane **failed**, the independent audit has not run, and
stage 0 has not been accepted or committed. **Stages 1–7 have not started.**
No API/runtime implementation changes, campaign commits or pushes were made.

This handoff supplies the current restart status and model assignments. It
supersedes stale active-job, pending-fast-lane and future Astra/Sol assignments
in `result/api_migration_2026_12_01/checkpoint.md`, the recovery JSON and the
archived execution-state files. Those files remain useful for commands and
earlier receipts. The pending review scaffold also names the former reviewer;
the outstanding review now belongs to a separate Fable agent. Preserve the
actual model attribution of completed work. No agent, test suite or
implementation was restarted while updating this handoff.

**Repository and starting state**

- Repository: `/cfs/ad/dxu/Library/Julia/Octopus`.
- Branch at the final check: `main`, tracking `origin/main`.
- HEAD: `7e0b74a7ae34df7b37de01f72410b231a8fd0009`.
- The working tree was clean before this campaign. It now contains the
  uncommitted campaign files listed below. Preserve them and any subsequent
  user work; do not reset, discard changes or assume this revision remains HEAD.
- `src/`, `ext/`, `Project.toml` and `Manifest.toml` are unchanged.
- Specification: [agreed design](../design/api_reference_and_task_interfaces.md)
  and [frozen design investigation](audit_api_reference_and_task_design_2026_11_30.md).
  The latter is a source of requirements, not a file to rewrite.

**Owner requirements for resumption**

The owner authorized implementation of stages 0–7, verification, local commits
and a push of the completed, verified batch, and chose Claude Code for the next
session. This edit prepares that transfer only. Resume implementation in
response to the next session's instruction to continue.

Read `AGENTS.md` first, inspect current branch/worktree and `docs/todo.md`, and
follow its applicable routing rows. Read `docs/experiences.md` before editing
and `docs/comprehensive_audit.md` before auditing. Apply the design's stage
acceptance requirements rather than inventing a smaller migration.

The owner-requested assignments for the next Claude Code session are:

| Role | Required model ID | Required effort |
|---|---|---|
| Coordinator | `claude-fable-5-1` | `max` |
| Implementation stages 0, 1, 2, 3, 4 and 5 | separate `claude-opus-5-5` agent | `max` |
| Implementation stages 6 and 7 | separate `claude-fable-5-1` agent | `max` |
| Independent neighbour reviewer for each stage | separate `claude-fable-5-1` agent | `max` |

In the previous Codex work, the only delegated agent was the coordinator
`/root/api_migration_coordinator`, running `gpt-6-astra` at `max`; it stopped at
the spend cap. No Sol worker or independent reviewer was launched. Root's
source inspections and Python instrument controls do not satisfy the pending
independent review. These are historical facts, not instructions to spawn
Astra or Sol in Claude Code.

Before substantive work, report the installed Claude Code version, available
model IDs and effort levels, and the resolved configuration for every role.
The table is an owner requirement, not evidence that a model was selected or
that the account can access it. Report any unavailable model, capped effort,
fallback or unverifiable configuration before substituting a configuration.
Do not infer identity from an agent's self-description or merely write
"max reasoning" in its prompt.

Give each agent a concrete scope, applicable repository instructions, the
design, relevant changes, previous verification and open findings. Require
source inspection and verification of important claims. Execute dependent
stages sequentially, with one implementation owner per area. The coordinator
owns integration, acceptance decisions, commits and pushing.

The coordinator delegates remaining stage-0 implementation and corrections to
the Opus worker; this means finishing acceptance of the saved baseline, not
automatically rerunning it. Stages 6 and 7 have a separate Fable implementation
worker. A reviewer must be a distinct agent/context from the implementation
worker and coordinator, even when all use Fable. Reviewers do not edit runtime
or test code, commit, or push. They return source anchors and reproductions;
the coordinator verifies findings and assigns corrections to the stage owner.

For every stage: implementation/focused checks/documentation, then fast lane,
then independent neighbour audit, corrections and required rechecks, then a
local commit with evidence and ledger updates. Use `git commit -F <file>`.
Run one top-level Julia suite at a time. Do not run independent Julia jobs
that could replace package images while a suite or launcher is active.
Plan documentation before long checks and use commit messages for receipts
where appropriate; do not rerun checks merely to add receipt prose.

Preserve conversions, RNG streams, losses, luminosity, normalization,
continuation and performance. Live-energy collision scaling and cavity-local
reference changes remain separate physics decisions. Do not relax tolerances
or remove guards to obtain a pass. After all stages, repeat required numerical
and performance comparisons, complete the final audit, run the required full
gate on the final implementation tree with CUDA/backend checks, and only then
push. No incomplete campaign may be published without authorization.

**Start the next Claude Code session**

The local executable `/home/cfsd/dxu/.local/bin/claude` reported Claude Code
`2.1.332`. Its help accepts `--model` and `--effort` with `max`. Only version
and help queries were run for this update; no Claude API session, model-access
probe or subagent was launched. Recheck the installation and account in the
next session.

Start a fresh session in the existing checkout so its uncommitted evidence is
available:

```bash
cd /cfs/ad/dxu/Library/Julia/Octopus
CLAUDE_CODE_EFFORT_LEVEL=max claude --model claude-fable-5-1 --effort max
```

The official model documentation lists Fable 5.1, Opus 5.5 and `max` effort.
Full IDs avoid moving aliases; environment effort takes precedence over the
launch flag, while organization caps can still constrain it. Check `/model`
and `/effort status` in the new session and report any mismatch. The command
sets effort for that invocation; it does not edit persistent settings.
Ordinary `effortLevel`/`modelSettings` settings keys do not accept `max`.
[Claude Code model configuration](https://code.claude.com/docs/en/model-config#adjust-effort-level).

Explicitly read `AGENTS.md` and this handoff. Instruction auto-loading depends
on Claude Code settings and other `CLAUDE.md` files, so do not assume the
repository rules loaded. Honor applicable Claude instructions too, without
copying the repository rules into a second maintained file.
[Claude Code project instructions](https://code.claude.com/docs/en/memory#agentsmd).

Configure named custom agents with full IDs in their definitions and explicit
`effort: max`. The Agent tool's model override accepts aliases and takes
precedence over a definition; invoke the named agent without that override.
Check `/tasks` or platform task metadata for its reported model and effort.
Inspect conflicting forced-subagent settings and report substitutions.
[Claude Code subagent configuration](https://code.claude.com/docs/en/sub-agents#choose-a-model).

For example, the early-stage worker definition can start as follows. This is
a setup example for the next session; no agent configuration file was created
by this documentation edit.

```yaml
---
name: octopus-api-early
description: Implements the coordinator-assigned Octopus migration stage from 0 through 5.
model: claude-opus-5-5
effort: max
---
```

Give `octopus-api-late` and `octopus-api-review` separate definitions using
`claude-fable-5-1` and `effort: max`. Append each role's instructions and the
stage-specific brief after its frontmatter. The late worker owns stages 6–7;
the reviewer owns independent audits. Use neither a built-in helper's default
model nor inherited effort as a substitute for the required configuration.
Subagents on another model need explicit effort selection.
[Claude Code subagent effort](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level).

Do not attempt to resume the Codex agent ID or use its exec-session numbers
with Claude tools. Recreate roles and recover filesystem artifacts through
Claude's available tools. A fresh checkout/worktree will not automatically
contain these uncommitted files; if isolation is needed, the coordinator must
preserve and transfer the relevant working state before delegation.

The first session message can be:

> Read AGENTS.md first, then
> docs/history/api_migration_handoff_2026_12_01.md. Continue the saved Octopus
> API migration in this checkout. First report the actual available models,
> resolved model IDs and effort settings, then follow the owner-assigned
> Claude roles in the handoff. Recheck Git, TODO, evidence and host processes;
> preserve existing work. Finish stage 0 from its saved results: repair the
> narrow evidence-index failure, run the required fast lane, obtain the
> independent Fable review, correct findings and commit locally. Then proceed
> through stages 1–7 in order. Do not repeat valid completed baselines without
> a concrete reason. I authorize implementation, verification, local commits
> and pushing only the completed batch after its required final gate. Keep
> integration, acceptance, commits and pushing with the coordinator. Proceed
> beyond planning; ask only for a new design decision, unavailable required
> configuration, destructive action or genuine external blocker.

**Completed stage-0 execution**

The [stage-0 report](audit_api_migration_stage0_2026_12_01.md) describes the
instruments and qualifications. The [evidence directory](audit_api_migration_stage0_2026_12_01_evidence/)
contains 31 archives, per-member hashes, exact driver versions and logs.
(Correction, 2026-12-01: the 31 archives were moved out of git into the
evidence store `result/evidence_store/api_migration_stage0_2026_12_01/` of this
checkout by the owner's decision; the committed manifest verifies them, see
the evidence README.)
The previous Astra coordinator checked every archived member against
[`archive_manifest.json`](audit_api_migration_stage0_2026_12_01_evidence/archive_manifest.json).

| Run | Executed result |
|---|---|
| CPU four-thread numerical matrix | 40 records, exit 0; three unchanged controls per record |
| CPU one-worker/four-thread control | 40 records, exit 0; retained as a policy control, not the single-thread process arm |
| CPU true one-thread numerical matrix | 40 records, exit 0; exact comparison with CPU4 for coordinates, physical state, losses, artifact observables and scales |
| CUDA numerical matrix | 40 records, exit 0; seven unchanged controls per record; deterministic weak-strong controls exact |
| MPI two ranks, chunk aligned | 80 records, exit 0; actual rank/alignment receipts checked |
| MPI three ranks, balanced and unaligned | 120 records, exit 0; actual `chunk_aligned=false` verified |
| CPU and CUDA ramp controls | Each exited 0 with 16 accepted whole/split comparisons and four explicit starting-tree two-cavity refusals |
| Stable compiled-operation captures | 40 CPU and 40 CUDA cases, exit 0; each matched a separately constructed task; MPI records also retain this projection |
| Acceleration compatibility witness | Both precisions executed; frozen scales and missing strong-strong repeated-pass rejection reproduced |
| Paired CPU1 and CPU4 timing arms | Each arm: 20 fixtures, 21 fresh-preparation and 21 restored warm samples per fixture |
| Paired CUDA timing arms | Each completed arm: 18 measured fixtures and two explicit 1024-operation refusals; untimed CUPTI traces retained |

CPU/MPI repeats within the same configuration were exact. Do not describe this
as exact agreement between serial and MPI endpoints: cross-rank differences
are recorded separately. The largest ordinary CUDA unchanged-coordinate
spread was `1.862645149230957e-09`; this is an observation, not a new acceptance
tolerance. No old/new implementation preservation comparison has run yet.

The existing drivers also executed at explicitly recorded iteration points:

- Machine-description parity: 8192 particles, three-turn windows, seven
  repeats. Weak-strong tuple/control/Lattice/Machine routes and strong-strong
  tuple/control/Machine routes agreed exactly in every run.
- Weak-strong benchmark: 32768 particles, 49 timed turns and 51 total turns.
  Output-free and artifact routes had the same final fingerprint.
- Collision benchmark: all four solver branches, 16384/8192 particles, five
  slices, grid 64 where applicable, seven repeats. Repeated coordinates were
  exact in each solver branch.
- Original 10000-turn ramp validator: exit 0. Worst tune and bucket-centre
  relative errors were 0.00696 and 0.00411 against unchanged 0.01 bounds.
  Synchronous-particle maximum `|z|=4.165e-12 m` and final
  `|delta|=1.064e-15` were below `1e-9`.

**Performance evidence requires careful use**

Construction, compile/bind, first execution including remaining JIT, and warm
execution are separate records. Quiet timing fixtures omit aperture/cache
printing; loss and output routes have separate numerical/driver coverage.
CUPTI traces were collected outside timing windows.

Original tiny CPU4 controls were noisy: the Float64 eight-operation median
shifted about 81% on unchanged source. Verified per-thread affinity alone did
not resolve it. Controls averaging 32 independently restored seven-turn calls
per sample retained every subwindow and gave warm resolution bands of about
5.9%/9.3% for the Float32/Float64 short-line point. These are limited-resolution
measurements, not proof that a similar slowdown is acceptable.

The timing CLI initially falsely accepted a reproducible 20% slowdown under a
30% historical control band. That defect and missing calibration-setting/
actual-placement checks were reproduced and fixed. Its self-test now checks
identity, clear slowdown, broad historical noise, wrong thread settings and
wrong placement. A contemporaneous interval wholly above one remains
unresolved even inside the historical band. Use balanced old/new process
order, matching consumed settings and the documented sampling protocol;
diagnose unresolved shifts. Do not mix a calibration with another placement
or sampling scheme, or rerun valid numerical baselines just to repair prose.

**Open findings and compatibility boundaries**

| Finding | Starting-tree evidence and disposition |
|---|---|
| Two RF cavities with knob references fail before tracking | `src/tasks/Tasks.jl:2703`, `_validate_reference_chain`, eagerly converts a `KnobCall` to `Float64`. CPU/CUDA refusal controls preserve coordinates/turn/reference knob. Stage 6 owns the regression and correction. |
| Collision factors remain at construction energy after reference evolution | Flat-turn ramps and accepted single-pass accelerating lines both expose this. A gain from 2.5 to 2.6 GeV leaves weak-strong and strong-strong scales about 4% larger than the live-energy expression. Preserve the legacy behavior visibly; a correction needs its separate physics decision. |
| Strong-strong lacks the accelerating single-pass guard | A two-pass run succeeds while the TrackingTask twin refuses. The acceleration witness is the red baseline for stage 6. This does not validate a repeated accelerating model. |
| CUDA 1024-operation heterogeneous line exceeds kernel-parameter limits | Float32 requests 35.242 KiB and Float64 66.242 KiB against 31.996 KiB. Both refusals leave coordinates and `next_turn` unchanged. No successful old timing exists for this route; retain the limitation or separately validate a correction. |

Fixture/instrument mistakes already corrected include a missing optics frame,
the mistaken Lattice keyword `numeric_type` (the existing keyword is `eltype`),
loss handling passed as a solver keyword instead of the existing scope,
default Float64 solvers in Float32 fixtures, a missing chromaticity beta,
mislabelled one-worker versus one-thread runs, and unstable raw observer-buffer
dumps. Keep their failed records; do not mistake them for runtime regressions.

**Exact stop point and immediate repair**

Fast lane launched with four threads and CUDA available on the host:

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["lane=fast"], julia_args=["--threads=4"])'
```

Log: `result/api_migration_2026_12_01/stage0_fast.log`; historical exec session
`63065`. The saved log contains these results:

| Testset | Result |
|---|---|
| Suite layout | 6 passed |
| CUDA coverage status | 3 passed |
| Architecture integrity | 49 passed, 1 failed |

The failure is `test/suite/core.jl:122`, `@test isempty(unindexed)`: all **138
files** in the new evidence directory lack index coverage. The test covers
every file type under `docs/`, not just Markdown. A report link alone does not
cover its adjacent evidence directory. The existing mechanism in
`test/suite/core.jl:90–130` supports a narrow directory marker in
`docs/README.md`, together with a readable link:

```markdown
<!-- indexed-wholesale: history/audit_api_migration_stage0_2026_12_01_evidence -->
```

This repair is **not applied by the handoff**. Use the established mechanism;
do not weaken the index test or exempt all of `history/`. All subsequent suite
testsets are unrun. There is no passing fast lane, full gate or independent
audit. The [review file](audit_api_migration_stage0_review_2026_12_01.md) is only
an indexed pending scaffold.

The previous Codex coordinator errored at the spend cap. Automatic approval review also
could not complete a host-inspection request because of that cap; it was not
an unsafe-action determination. Host process liveness and the final process
exit code were not independently recovered afterward. **Before launching any
Julia process, check for a surviving suite/launcher on the host.** Inspect
process state explicitly so old zombie Julia processes are not counted as
live. Do not infer process termination solely from the stopped agent.

That failure belonged to the previous Codex environment. Determine the actual
Claude Code account, budget, tool permissions and host access before reporting
a present blocker; do not assume the old spend cap or sandbox is Claude's
current restriction. Preserve this failed-gate receipt regardless of whether
the new environment can run commands.

**Files to retain and read**

Modified existing files: `docs/README.md`, `docs/experiences.md`, `docs/todo.md`
and `validation/README.md`. New campaign files include this handoff, the two
stage-0 reports, the evidence directory, and these six instruments:

| Instrument | Purpose |
|---|---|
| `validation/api_migration_preservation.jl` | Numerical matrices, stable runtime projection, preparation/warm timing and CUPTI |
| `validation/api_migration_ramp_preservation.jl` | Flat-turn compatibility and whole/split controls |
| `validation/api_migration_acceleration_baseline.jl` | Accepted acceleration, frozen scales and repeated-pass witness |
| `validation/api_migration_existing_driver.jl` | Frozen driver execution and raw/configuration capture |
| `validation/api_migration_compare.py` | Independent numerical/artifact comparison and failing controls |
| `validation/api_migration_timing.py` | Timing calibration, settings matching and conservative comparison |

Use the evidence directory's `execution_commands.json`, `starting_manifest.json`,
`drivers/` and `archive_manifest.json` to reproduce exact runs. The command and
live-state files were captured before the fast-lane failure; this handoff owns
the later status. Every driver version is keyed by its recorded hash. (Correction, 2026-12-01: every file in `drivers/` is named by its own SHA-256, but the stage-0 records name only 14 of the 30, 15 with the smoke records the corrections batch added; the others are retained unnamed, as the evidence README states.)

`result/api_migration_2026_12_01/` retains working logs, the chronological
`checkpoint.md`, `update_checkpoint.py`, and `spend_cap_recovery_status.json`.
It is git-ignored: keep claim-bearing evidence in the commit-visible directory.
**Never commit or archive raw `baseline_mpi2.log`**: a failed launcher printed
environment data there. The evidence designated for commit uses a redacted excerpt.

Create a fresh latest-status section for Claude before its first long job.
Record the source revision/diff, stage, agent roles and resolved models,
file ownership, commands, OS PIDs, log paths, start/completion times, actual
exit results, findings and remaining work. Treat old session IDs as provenance
only. Inspect `update_checkpoint.py` before reusing it: its Codex-specific
labels and earlier state must not overwrite the newer failure or model
assignments. Confirm completion from process/log evidence before marking a
check passed, and preserve a recovery record again if interrupted.

The old source export `/tmp/octopus_api_baseline_7e0b74a` and MPI environment
`/tmp/octopus_api_mpi_env` may need reconstruction in another session. The
source git object and archived environment/driver files are authoritative.
The initial copied MPI environment omitted TOML; only the refreshed environment
successfully ran MPI. Do not revive that setup failure as a runtime finding.

**Host access and delivery**

Measurements used Julia 1.12.4 on `acnlinj4.pbn.bnl.gov`, two Xeon Gold 6430
sockets and an RTX 4500 Ada GPU with driver 580.119.02. The previous Codex
sandbox hid GPU device nodes and made Git metadata read-only; approved host
Julia runs reported `CUDA.functional() == true`. Check Claude Code's actual
environment and use its permission flow when host access is needed. Do not
bypass an approval failure or infer host GPU absence from a restricted probe.

The remote was `git@github-dxu:xud929/Octopus.jl.git`. Host `ps` located existing
user-owned SSH agents; public identities were inspected and
`/tmp/ssh-XXXXXXnOY9uZ/agent.1896992` authenticated as `xud929`. Its ED25519
fingerprint was `SHA256:aFR4TtqoOewbV7kUNK1wwmXmtkrmblNYPw8+aIHRuss`.
This is historical discovery, not a guarantee that the socket survives. Before
pushing, repeat the owner-requested process/public-identity discovery and
GitHub authentication check, then explicitly supply the selected
`SSH_AUTH_SOCK`. Do not assume the shell has an agent. Remote `main` was checked
at the starting revision earlier; recheck it before integration/delivery.

**Resume sequence**

1. Start the configured Fable coordinator in Claude Code. Read AGENTS and this
   handoff; verify actual model/effort availability, Git, TODO, preserved files
   and host Julia process state. Resolve any current access/budget blocker;
   do not confuse the old Codex failure with a newly verified Claude blocker.
2. Correct the narrow evidence-index coverage. Check the affected index rule,
   then rerun the required stage-0 fast lane on the corrected tree. Do not
   repeat the completed baseline campaign unless a concrete change/finding
   invalidates a measurement.
3. Run a separate `claude-fable-5-1`/`max` neighbour audit of the stage-0
   instruments and actual consumers. Give it the completed receipts, failed
   controls, runtime findings and performance limits. Assign confirmed
   corrections to the Opus stage-0 owner and perform the required rechecks
   before the coordinator accepts the stage.
4. Commit stage 0 locally with evidence and ledger updates using
   `git commit -F <message-file>`. No stage-0 closing commit exists yet.
5. Continue the agreed order: stage 1 constructors; 2 composition/lattice
   identity; 3 emittance; 4 reference ownership; 5 attached beams and explicit
   task selection; 6 reference-aware preparation; 7 integration and final
   comparisons. Use the assigned models and an independent reviewer per stage.
6. Run the final required full gate with CUDA and other required backends on
   the completed implementation tree. Push only after acceptance; verify remote
   delivery. Preserve all unresolved limitations and every unrun check in the
   final report.

This handoff received factual, file-presence, CLI-help and link checks only.
The owner's model table was preserved and Claude restart guidance was added.
No Julia test, new audit, Claude model session, commit or push was performed
for this update. The evidence-index repair remains for the resumed campaign.
