# Scheduling and recovering a deployment trial

The [approved campaign](https://github.com/xud929/Octopus.jl/blob/00f2445b/docs/HANDOFF.md#8-approval)
began on 30 December 2026. The first coordinator verified the previous
delivery, acquired a new private checkout and tested restoration on
the execution host. The [operator procedure](../guides/campaign.md#selecting-work-within-a-shared-deadline)
now bounds a pool of approved tasks and records one launch reservation
before the client starts each successor. An interrupted check can
continue from its last verified result. An unresolved exit retains
the exclusive claim. Publication and remote CI remain separate.

## Scope and traceability

Octopus tests accelerator tracking on CPU and CUDA. This targeted
neighbour audit covers how the Python tools choose work and preserve
evidence across sessions. It changes no physics equations, runtime
kernels, performance options or tolerances. There was no formula
derivation or performance study. The following locations refer to
`7ad26e31` for the initial inspection and the source delivered with
this record for new functions.

| Scope | Reading and independent evidence |
|---|---|
| Chat claims, assignment and retry | [U1](audit_deploy_plan_2026_12_30_unit_reports/U1_report.md) read all of `tools/harness/campaign_chat.py`. The coordinator inspected the file and reproduced its three leads in `test_campaign.py`, class `Interrupted`. |
| Intake, dependency and executable controls | [U2](audit_deploy_plan_2026_12_30_unit_reports/U2_report.md) read `campaign.py` and `campaign_store.py` in full. The coordinator followed `approve`, `freeze`, `claim`, `dispatch`, `import_issues`, `submission` and the database constraints. Class `Admission` reproduces all three leads. |
| Task choice and launch | Coordinator read `campaign_schedule.py` in full and traced `campaign.py:358` through `campaign_chat.py` functions `active`, `recover`, `take` and `finish`. Class `Schedule` uses the CLI with disposable commits. The standalone validator and chat schedule use the same acyclic dependency check. |
| Evidence and delivery | Coordinator checked the adjacent `campaign_run.py` clone, invoke, environment, execute and receipt reader, `campaign_publish.py` candidate, gate binding and confirmation, `session.py` review, `routes.py` ledger and handoff reader, and the `tools/agent` dispatch. The chat path retains its publication refusal. No external client worker ran in this round. |

The two native reviewers ran in separate clones of the same commit.
The intersection of their recorded Unix intervals was 107 seconds
at one-second resolution. Each checked the clone revision. The
coordinator alone saved their reports and changed the private branch.

## Findings and repairs

1. **Moderate, U1-1.** At `campaign_chat.py:159`, interruption after
   clone left an occupied unsent workspace. The next clone failed
   with exit 128. Prepare a temporary clone, rename the completed
   directory and require a matching clean local base before recording
   dispatch. A sent assignment remains spent.
2. **Moderate, U1-2 and U1-3.** Lines 232–248 retained the previous
   verifier on retry and lost the first successful exit between two
   checks. Record the initial empty checkpoint and clear the former
   verifier in the claim transaction. After each success persist the
   log name, exit, hash, identity and candidate before the next
   invocation. A resumed second check preserves the first receipt
   exactly. A changed log, different commit or unresolved process
   prevents that continuation.
3. **Moderate, U2-1.** At `campaign.py:183` the claim spent an attempt
   for an issue already marked stale. Recheck the approved submissions
   inside the writer transaction before consuming an attempt. The
   negative control now leaves zero attempts.
4. **Major, U2-2.** The suffix filter at line 129 admitted a worker
   output named like the extensionless or uppercase Python verifier.
   Protect the interpreter's first operand and compare recognized
   suffixes without case sensitivity. This is a guard for direct
   invocations. Wrappers, imported modules and interpreter options
   still require trusted operator review.
5. **Minor, U2-3.** Line 123 accepted an output file and its child
   as separate files. Refuse both insertion orders.

## Controls and results

Use Python 3.11 or later from the repository root. These runs used
Python 3.13.14 on Linux. The [checkpoint summary](deploy_plan_2026_12_30_evidence/checkpoints.txt)
distinguishes baseline, negative runs and the first correction.
The 83 campaign tests and 17 workflow tests passed on the base.
All six defect controls failed before correction. The first seven
new scheduling tests encountered the absent command or module. A
separate deferral control also failed before implementation. The
first integrated selection run failed because the test expected
the word “identity” where a reused coordinator was already refused
by the earlier fresh-session check. The corrected test verifies that
specific refusal and then exercises the real out-of-order transfer.

```sh
python3 -B tools/harness/test_campaign.py -v Schedule Admission Interrupted
python3 -B tools/harness/test_campaign.py -v
python3 -B tools/harness/test_workflow.py -v
```

[All 15 targeted tests](deploy_plan_2026_12_30_evidence/targeted.txt)
passed. A 30-second estimate fit at 30 seconds and lost priority at
29 seconds. The dependency and tie controls held. A higher-priority
third item ran second and the two-session cap left the displaced
item open. A second launch reservation, a changed schedule and a
claim that crossed the reserve were refused. The exercise used
disposable clients. Count actual successor sessions only after
checking their provider identities and claims.

## Recovery on the host

With the queue idle run the [restore check](deploy_plan_2026_12_30_evidence/restore.py)
against the private SQLite file and a fresh local directory.

```sh
python3 -B docs/history/deploy_plan_2026_12_30_evidence/restore.py "$state/campaign.sqlite" "$fresh"
```

The original inbox had 49 rows and the execution queue had 51.
For each, SQLite backup to a new file and a second restore from that
file preserved the logical dump digest and schema version 1. Integrity
and foreign-key checks passed on all copies. The [recovery snapshot](deploy_plan_2026_12_30_evidence/recovery.json)
records the actual batch, attempt and assignments. The live and restored
`chat recover` reports matched except for remaining seconds. Private
client names are omitted here. This proves the queue restore before
the first transfer. After verification, recovery also needs the
separate log files, checkout and private review state. A database
copy alone cannot replace them.

The [frozen budget](deploy_plan_2026_12_30_evidence/budget.json)
prices five possible successors within the owner's limit of seven.
The approval ends at Unix 1798696169. Whole-second conversion and
startup allowance put the queue deadline at 1798696166.6762338.
The last 13700 seconds are reserved for the supervised repeat, gate,
delivery, CI watch and closeout. The first forecast selected
OCT-DEPLOY-CI. No publication or full Julia gate is claimed by this
round. The combined batch owes the four-thread full CUDA gate.

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Bounded selection and recovery for chat campaigns | Closed | Select among approved items by dependencies, priority and available time. Preserve one deadline and session cap. Recover the actual assigned work and reject duplicate or uncertain transfers. | [OCT-DEPLOY approval](https://github.com/xud929/Octopus.jl/blob/00f2445b/docs/HANDOFF.md#8-approval) <!-- task: OCT-DEPLOY-PLAN --> |
