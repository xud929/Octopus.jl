# Recovery of a failed campaign gate, 2026-12-30

The second coordinator of the
[three-session trial](https://github.com/xud929/Octopus.jl/blob/0a7bad93/docs/HANDOFF.md#8-approval)
reproduced the [first round's findings](audit_chat_transfer_2026_12_30.md#verification-and-open-findings).
A standalone campaign can now replace a gate binding after an operator
reviews a documented failure. The successful fixture used one task
attempt, two bindings and one publication. The failed files remained
byte-for-byte intact. A second confirmation returned the same commit.
All gate output here is synthetic. The live work was the delegation,
transfer and execution of Python checks.

## Scope and ownership

Octopus runs accelerator tracking on CPU and CUDA. This targeted audit
covers the engineering harness that decides which verification belongs
to a staged Git tree. It covers no scientific equation, physics contract,
kernel, benchmark or numerical tolerance. The verification matrix still
applies to the original coordinator's final batch.

The designated host had the expected clean detached checkout
`61138cc06b72723b8c5d6ca30ae3e3aa6c9bb553` with no remote. The
coordinator compared section 8 and the consumed handoff against
`0a7bad93`, ran `tools/agent resume` and `tools/agent doctor`, and
matched the frozen plan, unused claim and the two committed report
digests to the private state. The first coordinator's four Chat checks
had exit zero and log SHA-256
`721008a4bc68c6652057a524f8b452653ff4ce70847c092fb31b58cf6fcec3fb`.
The new attempt was `51c23ed24426429ba87941d8166cabe4`. It claimed
OCT-CHAT-RECOVERY once and assigned the following isolated reviews.

| Client and assignment | First shell time | Last shell time |
|---|---:|---:|
| [publisher_review](audit_chat_recovery_2026_12_30_unit_reports/U3_report.md) `e094dddc25204fb8baff4ddcabdf080c` | 1798658666.526715784 | 1798658737.769200153 |
| [evidence_review](audit_chat_recovery_2026_12_30_unit_reports/U4_report.md) `ddf89478f43049f2b952391053aac44d` | 1798658690.416587814 | 1798658825.878798304 |

The measured interval overlap was 47.352612339 s, subtracting the
later start from the earlier end. This measures elapsed intervals.
U3's end includes a follow-up for timing and scope after its first
reply was interrupted. Both clients were listed as running immediately
before and after a status monitor was stopped at 1798658698.4379635.
It exited by SIGTERM (−15). A fresh status read at 1798658698.6985736
returned the same records with both clients attached and neither
report filed. No second dispatch occurred. The coordinator reproduced
the leads, wrote the two reports and registered their hashes.

## Coverage and verification

Locations below are in `tools/harness/` on the final recovery tree
unless marked as baseline. The coordinator read the changed functions,
their tests and the listed control paths directly. The two independent
reports specify their full line reads on the baseline. The CLI and
Julia references below were read at the named boundaries.

| Rule | Producer and consumer | Executable controls |
|---|---|---|
| One binding for an unchanged staged candidate | `campaign.py:319–332` parser and `main` at 334, `campaign_publish.py:179–278` paths, finished gate, bind and publish, `campaign_store.py:80–132` lock and transaction | `test_campaign.py:157–206,274–304` retry, rollback, successful run, competing CLI processes, receipt alias |
| Preserve worker and final evidence | `campaign_run.py:29–65` tree and checked_runs, `campaign_publish.py:108–117` validate_final, `campaign.py:38–67` programs and submission, `campaign_store.py:206–224` stale intake | `test_campaign.py:207–273,316–329` changed base, worktree, combined log, worker log, source or pinned executable |
| One process from observation until completion | `checks.py:33–86` process, liveness and require_stamp, `session.py:78–127` observe and status, `../agent:100–119` identity and gate | `test_workflow.py:325–352` old and bound receipts, `test_campaign.py:305–315,372–378` identity and namespace failures |
| Reconcile the receipt with the run | `test/runtests.jl:342–407` header, worker limit, summary and counts, `test/parallel_driver.jl:615` minutes, `test/suite/cuda_validation.jl:174,234–239` CUDA markers, `checks.py:87–208` reader | `test_campaign.py:207–241,330–371` malformed receipts, widths, counter shape and marker order, `test_workflow.py:96–134` existing checkout controls |

The coordinator also followed the chat refusal in the standalone
publisher and the dispatch and retirement paths in `campaign.py`.
The [operator guide](../guides/campaign.md#retry-a-failed-staged-gate)
and [receipt format](../guides/agent_workflow.md#recover-a-session)
describe the CLI. The gate reader is independent of the Julia registry.

## Findings and corrections

- **U1-1, Major.** Running the prior U1 shell block on the baseline
  printed `1 exited`, `retry gate already bound`, `staged 1 1`.
  The proof of the dead end used an exit of 1 with a passing log.
  Such a contradiction cannot authorize a retry. The positive case
  uses a failing worker and an explicit package test error after the
  summary. `rebind` checks the bound shell, exact receipt, header,
  staged base and tree, current submissions and executable hashes.
  It preserves worker checks and the assembled verdicts and records
  the failed binding, code and both digests alongside the new binding in
  one transaction. Normal binding still refuses an occupied slot.
- **U2-1 and U2-2, Moderate.** The U2 shell block returned 2 units,
  7 passes and 1 broken for a valid receipt, a contradictory PID
  and worker limits of 1 and 42. Absent and doubled stamps were
  refused. The shared stamp reader now rejects duplicate fields and
  noninteger identities. The receipt, driver request when present,
  header and summary must agree on one worker limit.
- **U3-1, Major.** A pre-existing log beside a receipt alias was
  accepted when no log existed beside the bound file. The coordinator
  used the unaliased path at binding to isolate the confirmation
  defect. Both operations now require a regular local receipt and the
  same sibling log path. The new log must be absent at binding.
- **U4-1 and U4-2, Major.** The U4 identity probe returned unknown
  then exited after an injected failure reading the observer identity.
  The reader now stops at unknown before probing the PID. The CUDA
  cases returned true, false, true, true for valid, missing, stale and
  reversed output. Only the first qualifies now. The producer prints
  both messages inside the worker log with matching counts.
- **U4-3 and U4-4, Moderate.** All three negated or contradictory
  receipts returned 2 units. The broken counts were 1, 1 and −1 for
  valid, extra and negative counters. The new checks require a single
  lane, exact footer and seven nonnegative counters after the driver
  columns. Only the valid worker row passes.
- **Neighbour checks.** The first revision still accepted a negated
  package success, another directory's same-named log, a second
  worktree verdict and a false optional base. The unbound reader also
  accepted a doubled stamp or duplicate PID, returning two units for
  each. The revised tests reproduce these cases and reject them.
  A historical standalone receipt without a stamp remains readable.

## Negative controls

Use `python3 -B tools/harness/test_campaign.py -v Recovery` and
`python3 -B tools/harness/test_workflow.py -v Clients.test_bound_receipt`.
On the old implementation the initial six Recovery tests produced
15 failed assertions and one error (`already staged or published`).
Separate controls confirmed the alias with a pre-existing log and
accepted changed program and stale submission. Observation returned
exit zero for the duplicate PID where the test required refusal.
The coordinator also exercised individual changes to a disposable
copy of the repaired code. Each named test failed on its injection.

| Recovery test | Injected change | Observation |
|---|---|---|
| test_live_uncertain_interrupted | Remove the prior liveness guard | A live gate could be replaced |
| test_success_is_final | Read a success as the required prior outcome | A passing gate could be replaced |
| test_failed_proof | Ignore the package failure marker count | A repeated failure was admitted and the event list changed |
| test_stale_candidate | Drop the approved base check | An extra commit with the identical tree was accepted |
| test_competing_replacements | Trust the supplied old path and stamp in place of the current binding and omit its liveness guard | Replaying the losing request returned success |

The race uses two CLI processes with separate live parents. The normal
implementation admits exactly one. Interrupting the transaction at
event insertion rolls back both the binding and history. The retry
then succeeds. A failed or incomplete proof keeps the previous
assignment. An operator must still inspect resources and authorize
the launch. A cooperative lock cannot stop unrelated shell writes.

## Test report and limits

On Linux with Python 3.13.14, from this private checkout the
coordinator ran the following offline commands. No tests reported a
skip. The full Python suites ran sequentially.

| Command | Observation |
|---|---|
| `python3 -B tools/harness/test_campaign.py -v Recovery Chat` | 13 recovery and four chat tests passed together |
| `python3 -B tools/harness/test_campaign.py -v` | 47 tests passed before the change and 60 afterward, including ordinary publication, earlier-condition invalidation, held verifier and worker controls |
| `python3 -B tools/harness/test_workflow.py -v` | 17 tests passed before and after, including direct, Codex and Claude CLI bridge fixtures and the ledger and protected-title checks |
| `python3 -B tools/harness/replay.py` | Six rows, each with zero missed sections in both readers, including the interrupted gate and live or unknown process controls |
| `python3 -B tools/harness/campaign_trial.py` | Fixture adapter, 100 concurrent submissions, competing consumer refused, same running verifier after interruption, two task attempts, 895 particles, 5,370 coordinates, staged without publication |

The documentation check found zero unresolved references. The
registry snapshot, protected inputs, standing policy and pending parent
and final-round ledger entries matched the incoming revision.
The final combined check after this commit uses the frozen Python
3.11.5 interpreter and must still pass before transfer. The original
session retains the full four-thread CUDA gate, registry regeneration
comparison, covered backend checks and any authorized push and CI
watch. No Julia, GPU, MPI, physics validation, performance study,
remote CI or external client trial ran here. A missing package failure
marker, uncertain termination or lost launch response still requires
manual reconciliation. OCT-AUTH remains pending.

### Check the operator commands

This separate disposable probe uses two Bash parent processes and a
synthetic child command. Both shells wrote the complete receipt before
exiting. It printed `full 1 staged True`, `retry 0 staged True` and one
worker attempt with events gate bound, gate failed, gate bound and
published after two confirmations. Run from the project root.

```bash
PYTHONPATH=tools/harness python3 -B - <<'PY'
from test_campaign import *
q = Recovery()
q.setUp()
try:
    q.stage()
    logs = [LOG.replace("sample.jl ok", "sample.jl failed").replace(
            "2 0 0 7 0 0 1", "1 0 1 6 1 0 1").split("Parallel gate:")[0] +
            "ERROR: Package Octopus errored during testing\n", LOG]
    for n, name in enumerate(("full", "retry")):
        script = r'''
set -eu -o noclobber
agent=$1 state=$2 batch=$3 run=result/$4
function campaign { "$agent" campaign --state "$state" "$@"; }
"$agent" identity "$$" > "$run.receipt"
if [ "$4" = full ]; then
    campaign bind "$batch" --pid "$$" --receipt "$run.receipt"
else
    campaign rebind "$batch" --failed result/full.receipt --pid "$$" --receipt "$run.receipt"
fi
echo 'full lane, four threads, parallel=1' >> "$run.receipt"
echo head "$(git rev-parse HEAD)" >> "$run.receipt"
echo tree "$(git write-tree)" >> "$run.receipt"
rc=0
"$5" -B -c 'import sys; print(sys.stdin.read(),end=""); sys.exit(int(sys.argv[1]))' "$6" > "$run.log" || rc=$?
echo exit "$rc" >> "$run.receipt"
sha256sum "$run.log" >> "$run.receipt"
echo tree after "$(git write-tree)" >> "$run.receipt"
git diff --quiet
echo worktree equals index >> "$run.receipt"
exit "$rc"
'''
        r = subprocess.run(["bash", "-c", script, "synthetic", ROOT / "tools/agent", q.state, q.batch,
                            name, PYTHON, str(1-n)], cwd=q.root, input=logs[n], capture_output=True,text=True)
        assert r.returncode == 1-n, (r.returncode,r.stderr)
        assert json.loads(r.stdout)["batch"]==q.batch
        print(name, r.returncode, q.info()["status"], publication.tree(q.root)==q.target)
    head=q.commit()
    for i in range(2):
        result = subprocess.check_output([ROOT / "tools/agent","campaign","--state",q.state,"confirm",
                                  q.batch,"--receipt","result/retry.receipt","--commit",head], cwd=q.root)
        assert json.loads(result)["published"]==head
    print(len(q.info()["attempts"]), [e["event"] for e in q.info()["events"] if e["event"].startswith("gate ") or e["event"]=="published"])
finally:
    q.doCleanups()
PY
```

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Recover a failed campaign gate | Closed | Preserve a failed receipt, reject stale, ambiguous and unrelated evidence, and prove a fresh gate can run safely on the same staged candidate. | [OCT-CHAT scope](chat_campaign_start_2026_12_30.md) <!-- task: OCT-CHAT-RECOVERY --> |
