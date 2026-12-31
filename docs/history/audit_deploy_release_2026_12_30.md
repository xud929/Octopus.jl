# From six verified handoffs to an attended deployment

The [one-time approval](https://github.com/xud929/Octopus.jl/blob/00f2445b/docs/HANDOFF.md#8-approval)
authorized six hours on one host and up to eight coordinators. Six
sessions ran. Five fresh Codex threads started after distinct launch
reservations. Each took one ticket and returned a verified Git
revision. The sixth returned no ticket. This record covers the
transfers, recovery and release controls. The supervised 57.8 worker,
gate, publication and new CI result need their own evidence.

## What changed

Octopus uses CPU and CUDA tracking and checks physics with executable
contracts. The campaign changed the workflow, generator ownership,
a description of a bend warning, regression tests and a migration
comparator. It left the numerical thresholds and the physics
conventions unchanged. Follow each audit for the exact checks,
adverse observations and exclusions. The last column gives measured
reviewer overlap in seconds, at whole-second resolution.

| Round | Task and record | Result | Overlap |
|---|---|---|---:|
| 1 | [Scheduling and recovery](audit_deploy_plan_2026_12_30.md) and [verifier stream](audit_deploy_output_2026_12_30.md) | `55fb0f11` | 107 |
| 2 | [CI monitor](audit_deploy_ci_2026_12_30.md) | `d2682059` | 25 |
| 3 | [57.8 instrument](audit_deploy_streams_2026_12_30.md) | `43fc9b6b` | 28 |
| 4 | [71.8 generator ownership](audit_deploy_generator_2026_12_30.md) | `0b058ae3` | 7 |
| 5 | [57.5 rectangular bend warning](audit_deploy_step_2026_12_30.md) | `b60760fa` | 32 |
| 6 | [68.6 migration comparison](audit_deploy_migration_2026_12_30.md) | `e31ad4ec` | 78 |

The first release failed with an empty stdout receipt. Its corrected
command passed ten scheduling tests on the same attempt. The other
five releases needed no retry. The coordinator checked all five
returned thread identities, completed client turns, six claims and
releases, twelve job and report hashes and 21 successful verifier
logs. Each release reran every earlier condition. The queue deadline
was Unix 1798696166.6762338. The last transfer at 1798682246.5121844
left 13920 seconds, including the reserved 13700. The last two rounds
ran past their individual estimates. Estimates controlled admission
and the shared clock still covered the release.

## Recovery and provenance

The [public record](deploy_release_2026_12_30_evidence/rounds.json)
contains only client digests, Git transitions, assigned reports,
times, the failed observation and the successful check transcripts.
It omits credentials, tickets and private intake. It does not
authenticate the client. The [reader](deploy_release_2026_12_30_evidence/verify.py)
requires Git history. The first command below checked the table.
The [second](deploy_release_2026_12_30_evidence/contraries.py)
rejected a duplicated thread, a dropped check, a missing reviewer,
an altered log and an out-of-order claim.

```sh
e=docs/history/deploy_release_2026_12_30_evidence
python3 -B "$e/verify.py"
python3 -B "$e/contraries.py"
```

After the [initial restore](audit_deploy_plan_2026_12_30.md#recovery-on-the-host)
the original coordinator exercised the completed queue too. The
SQLite backup and restored copy matched the original logical dump
and schema, passed integrity and foreign-key checks, and held 51
inbox entries. The 22 retained verifier files matched the originals.
Run the reader with the private restore directory containing
`restored.sqlite` and the sibling verifier logs as its argument.
All checks matched. Altering one nonempty log in a disposable second
copy raised `different restored check`. The review clones remain
available on the host. This drill did not simulate hardware loss.

## Results of the inherited watches

The original coordinator resumed both saved watches using the
[observer](../guides/campaign.md#observe-a-push-across-handoffs)
and the GitHub connector's exact job logs. The job identities, hashes,
unit counts and observation filenames are in the two receipts.

| Run | Attempt and commit | Workflow and campaign tests | Join |
|---|---|---|---|
| [564](https://github.com/xud929/Octopus.jl/actions/runs/52810264324) | [2 at f88d8a49](deploy_release_2026_12_30_evidence/ci564.json) | 17 and 43 | [30 files, 1104 units](https://github.com/xud929/Octopus.jl/actions/runs/52810264324/job/163688758293) |
| [565](https://github.com/xud929/Octopus.jl/actions/runs/52846178548) | [1 at ea66c1aa](deploy_release_2026_12_30_evidence/ci565.json) | 17 and 83 | [30 files, 1104 units](https://github.com/xud929/Octopus.jl/actions/runs/52846178548/job/163695730121) |

Each run matched all six CPU shards to the join downloads and
passed the MPI launcher rows with 3085, 16, 10, 25 and 12 assertions.
Both PIC configurations passed. Neither CI run tested CUDA.
[Run 552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534)
retains its unsuccessful second attempt. The balanced two-rank
launch reached its watchdog, and MPI units 25 through 29 did not
run. No run was cancelled or relaunched.

## Attended closeout and neighbour audit

The original coordinator resumed under the recorded approval at
`c0869673`. A standalone worker needs an approved clean base and
cannot write the handoff. The publisher previously kept that status
when preparing the candidate. A later edit to retire it would
invalidate the gate. The new opt-in `close_handoff` field binds
that decision to the operator's plan before execution. Only the
publisher changes the status. Review the patch before staging.

| Boundary | Coordinator inspection and proof |
|---|---|
| Approval | `tools/harness/campaign.py` lines 94–128, standalone plan fields, checkout, freeze, protected output names. Reject non-booleans and a worker request for the handoff. Missing or false keeps the old behaviour. |
| Replay and receipt | `tools/harness/campaign_publish.py` lines 119–189, `candidate`, `recheck` and `validate_final`. A probe accepting only the initial approval passed on the worker tree and failed on the assembled tree. |
| Interrupted staging | `publish` and `staged`, `campaign_store.py` checkout and `routes.py` handoff. After interruption between applying the patch and updating SQLite, the exact outgoing tree recovered without a second application. |
| Transfer and validation | The coordinator read the scheduled releases, checked adjacent validators and status readers, replayed the evidence and reviewed the generator, warning and comparator changes with their regression and control records. See each linked audit for independent coverage. |

The three new cases were rejected at the plan boundary before
implementation. After implementation [nine tests](deploy_release_2026_12_30_evidence/closeout.txt)
passed under Python 3.13.14, including the unchanged approval, bad
plan, stale evidence, idempotent publication and ambiguous handoff
controls. Reproduce the new cases with
`python3 -B tools/harness/test_campaign.py -v CloseHandoff`.
No performance claim or new physical derivation arises from this
publisher change.

## Delivery boundary

The standalone plan runs one [supervised repeat](audit_deploy_streams_2026_12_30.md#supervised-repeat)
with its own worker and verifier in a new private state directory.
The chat plan remains in review. Its commands cannot publish.
The operator must verify the staged candidate, bind the gate, retain
any failed receipt and independently verify the final gate before
confirming the exact child commit. Look up that commit with
`git log -1 --format=%B -- validation/reference/fixture_streams.toml`.
Use its SHA for the CI watch. Only a successful join on the delivered
revision can complete OCT-DEPLOY. Preserve the five follow-up rows
in the [software ledger](../todo.md).
