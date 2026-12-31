# CI observations across handoffs

OCT-DEPLOY-CI adds a [read-only push monitor](../guides/campaign.md#observe-a-push-across-handoffs)
and verifies it with live evidence and offline counterexamples. It
does not change GitHub Actions, the Julia driver, acceptance thresholds
or publication authority. The supervised deployment still owes the
final GPU gate and the CI verdict on its delivered commit.

## Live observations

The execution host polled each run twice on 31 December UTC, the
evening of 30 December in New York. The last observations here
were at 00:20:34–39 UTC. These are point-in-time results. Follow the
same attempt for newer evidence. Open the linked JSON for the full
SHA, individual job IDs, timestamps, GitHub conclusions, checks,
artifact identities, raw log hashes and observation filenames.

| Push and saved evidence | Attempt | Observations |
|---|---|---|
| [565](https://github.com/xud929/Octopus.jl/actions/runs/52846178548) [ea66c1aa](deploy_ci_2026_12_30_evidence/ci565.json) | 1 | In progress. Harness passed 17 workflow and 83 campaign tests. Shards 2, 3, 6 verified first, then 5. Shards 1 and 4, MPI and join pending. |
| [564](https://github.com/xud929/Octopus.jl/actions/runs/52810264324) [f88d8a49](deploy_ci_2026_12_30_evidence/ci564.json) | 2 | In progress. Harness passed 17 and 43 tests. Shards 2, 4, 5 verified first. A missing log left shard 3 pending until the second poll. Shards 1 and 6, MPI and join pending. |
| [552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534) [ec4b8251](deploy_ci_2026_12_30_evidence/ci552.json) | 2 | Failed. The join names six violations. Shard 1 ended with a failed MPI worker and units 25 through 29 did not run. All six shards started on December 27 before the attempt start of December 30 at 18:48:56 UTC. None verifies a fresh shard execution. |
| [560](https://github.com/xud929/Octopus.jl/actions/runs/52547798531) [e0b80f53](deploy_ci_2026_12_30_evidence/ci560.json) | 1 | GitHub success. Verified all six CPU shards, five MPI launcher summaries with 3085, 16, 10, 25 and 12 passing assertions, and the join across 30 files and 1094 units. No offline harness job existed. Overall delivery evidence incomplete. |

The older runs predate the harness. Run 560 is a positive control for
the MPI and join readers. For 552 only the failed shard and join logs
were collected. The other five jobs predate the attempt. The first
assumption that filtering by attempt would identify fresh jobs was
wrong. The [failed worker](https://github.com/xud929/Octopus.jl/actions/runs/52051354534/job/163492121055)
and [join](https://github.com/xud929/Octopus.jl/actions/runs/52051354534/job/163492121013)
expose the time difference. The private observations retain the run
and jobs responses. Trusted GitHub connector downloads supplied the
logs. The record omits raw job logs, runner identities and API payloads.
Recheck with the guide while GitHub retains the logs. A missing log
leaves the corresponding check unverified. Only the synthetic control
covered the complete positive path with all current jobs.

## Coverage and findings

Octopus uses a sharded CPU suite for accelerator tracking and a
separate CUDA gate. This targeted neighbour audit covers the
reporting boundary, starting at `55fb0f11`. It changes no physical
model and makes no numerical or performance claim. No equation,
kernel, solver, scientific contract, example or benchmark was in scope.

| Reading and provenance | Cross-check |
|---|---|
| [U3](audit_deploy_ci_2026_12_30_unit_reports/U3_report.md) and coordinator, entire `.github/workflows/ci.yml` | U3-1 to U3-3 confirmed as monitor hazards. The coordinator repeated the workflow probes. Lines 18–36 define an independent harness. Lines 92–109 invoke a shard and warn on missing upload. Lines 125–146 join whatever reports were downloaded. No distinct MPI step exists. |
| [U4](audit_deploy_ci_2026_12_30_unit_reports/U4_report.md), entire `test/join_shard_reports.jl` and `test/parallel_driver.jl:892–1150` | Coordinator read the join and followed `pw_read_report`, `pw_read_shard_report`, `pw_write_shard_report` and `pw_join_shards`. U4-1 and U4-2 confirmed. Timings precede validation at join lines 77–91. Neither report writer nor join binds a GitHub attempt. U4-3 is below. |
| Coordinator, full `tools/harness/delivery_ci.py` and `DeliveryCI` in `test_campaign.py:34–257` | `workflow` and `contract` at lines 36–69 derive required jobs, named steps, files and MPI titles from the specified local Git commit. Checked the roster against `test/suite_minutes.tsv` and the launcher gates in `test/suite/mpi.jl:1496–3439`. `mpi_counts` rejects missing or broken launcher rows. |
| Coordinator, log and receipt boundaries | `delivery_ci.py:77–172` checks log identity, shard uploads, join downloads and worker totals. `inspect`, `consistent` and `observe` at 179–325 bind the attempt and recheck evidence. `checks.py:107–151` shares worker accounting between the two readers. Rechecked local gate scope via `gate_sections`, `read_gate`, `test/runtests.jl:436–455`, `test_workflow.py` receipt cases and `replay.py`. Local full-gate checks still reject shards. |

Only the coordinator wrote the candidate. The reviewers verified
the same revision in separate clones. Their Unix intervals overlap
for 25 seconds, from 1798675886 to 1798675911. The coordinator repeated
the three U4 static probes and obtained 1, 0 and `1 0` respectively.

## Duplicate shard headers

U4-3 is a confirmed minor parser issue outside this monitor.
`test/parallel_driver.jl:1078–1079` overwrites a previous header.
The [probe](deploy_ci_2026_12_30_evidence/header.jl) wrote conflicting
headers, observed both through the lower-level reader, then
[read only the last](deploy_ci_2026_12_30_evidence/header.txt)
through the shard parser. The probe did not show that a complete
invalid suite passed. Track rejection at the parser and join under
OCT-SHARD-HEADER in the [ledger](../todo.md). The monitor trusts
the join for report internals. Reproduce in a quiet checkout with
a fresh private first depot.

```sh
export PRIVATE_DEPOT="$(mktemp -d)"
JULIA_DEPOT_PATH="$PRIVATE_DEPOT:$HOME/.julia:" julia --startup-file=no --project=. --threads=4 --compiled-modules=no docs/history/deploy_ci_2026_12_30_evidence/header.jl
```

## Regression controls

Linux on acnlinj4, Python 3.13.14 and Julia 1.12.4. The standalone
parser probe asserted four threads and its private first depot.
The unit tests require no live API, Julia, GPU or client.

```sh
python3 -B tools/harness/test_campaign.py -v DeliveryCI
python3 -B docs/history/deploy_ci_2026_12_30_evidence/contraries.py
python3 -B tools/harness/test_campaign.py -v Queue.test_github_intake Recovery.test_gate_reader Schedule.test_verdict_stream Recovery.test_failed_proof Recovery.test_success_is_final
```

The [baseline and first draft](deploy_ci_2026_12_30_evidence/before.txt)
show the initially absent class and seven later assertion failures.
An extra worker, second job banner, conflicting lane, extra shard
banner, duplicate success or contradictory MPI worker could accompany
an accepted log. A log changed during the final request also escaped.
Require unique markers, count the joined worker rows, and reread
each digest before saving. The [nine targeted tests](deploy_ci_2026_12_30_evidence/targeted.txt)
and [five neighbours](deploy_ci_2026_12_30_evidence/neighbours.txt)
passed. The verdict appeared on stdout with empty stderr.

The [mutation probe](deploy_ci_2026_12_30_evidence/contraries.py)
weakens one condition at a time in memory. Its first age control
triggered a missing-key error in the test. Checking for the required
diagnostic explicitly turned it into an assertion failure. All seven
[controls](deploy_ci_2026_12_30_evidence/contraries.txt) now fail by
assertion with no errors. The observer never dispatches jobs. The
original coordinator owes the combined full four-thread CUDA gate,
the supervised repeat and attended delivery. No Julia suite or new
CI run was launched for this round.

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Monitor push runs across handoffs | Closed | Record SHA, run and attempt. Verify the offline harness, CPU shards, MPI and accounting join separately. Test incomplete, mixed and failed evidence and resume without dispatch. | [OCT-DEPLOY approval](https://github.com/xud929/Octopus.jl/blob/00f2445b/docs/HANDOFF.md#8-approval) <!-- task: OCT-DEPLOY-CI --> |
