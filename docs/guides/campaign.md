# Running a supervised campaign

Octopus owns the queue, schedule, checks and published evidence. An
agent proposes files over [a JSON interface](#worker-interface). It
does not need to understand SQLite or manage a Git branch. See the
[design](../design/campaign.md), [trial](../history/audit_campaign_2026_12_30.md)
and [single-session workflow](agent_workflow.md).

## Start from a coding session

Open the Octopus checkout and give the coding agent one request.
The owner need not repeat the launch instructions or write a queue plan.

| Request | What the coordinator proposes |
|---|---|
| **Start the handoff** | Continue the plan in the [latest handoff](../HANDOFF.md), keeping its scope, order, outstanding work and acceptance criteria. |
| **Start the TODO closure loop** | Reconcile carry-over and apply the [priority guide](todo_prioritization.md) to the entire [engineering backlog](../todo.md). Propose the most significant objective that can advance. |

Treat capitalization and a final period as immaterial in conversation.
Quoting or discussing a prompt does not start work. For either request,
read [AGENTS.md](../../AGENTS.md) and the handoff first. Follow the
[startup procedure](session_handoff.md#how-the-next-session-starts).
If a campaign is already active, reconcile its owner and scope before
doing anything else. Never replace the active plan or start a second
writer because the other prompt was used.

For an **awaiting approval** handoff, verify the checkout, earlier
results, live work and resources read-only. Present discrepancies and
one proposal with all permissions, including any automatic launches,
batch size, delivery limits and CI watch. Wait for the answer, then
record it in section 8 before other edits. The short prompt grants
no execution or publication authority.

For an **approved** transfer, verify the unexpired scope, expected
revision, reservation and existing claims. Resume identifiable work
first. A valid successor covered by the recorded approval continues
without another interview. Stop on ambiguous ownership or a spent
handoff. An expired approval cannot start another campaign.

### Running the TODO closure loop

After reading the handoff, read the [ledger](../todo.md) and
[lessons](../experiences.md) in full. Apply the [priority guide](todo_prioritization.md)
at startup and every batch boundary. Every successor reads it and the
current assessment. Carry unfinished significant work forward. A prior
deferral or a recent discovery confers no special rank. Keep unrelated
plans intact.

Present the [ranked proposal](todo_prioritization.md#propose-the-campaign-once)
and all permissions in **one interview**. Include these questions with
proposed defaults that the owner can accept or amend together.

- How long should the campaign run, including verification, CI and
  closeout? Give the proposed start, time zone, absolute expiry and
  protected reserve. If the clock starts at approval, record both
  timestamps immediately upon approval.
- Should there also be a maximum number of coordinator sessions,
  including this one? Offer a specific count or no additional cap.
  A one-session run has zero successors. Reviewers are counted separately.
- May the client launch fresh coordinators automatically? Specify zero,
  a maximum, or successive authorized launches within the agreed time,
  scope and session limits. Ask separately about recovery, pause and
  revocation. An unlimited count does not imply launch permission.
- Which objectives, milestones, discovery exceptions and engineering
  time shares are approved? Include roles, input and edit boundaries,
  isolation, host, backups, compute, retry and stop rules, checks,
  local commits, attended publication, branch, batch thresholds, push
  limits, CI monitoring and unfinished work.

Apply the earliest stop across the whole campaign. Enter the answer
in the handoff before any other edit. After approval, commit the dated
assessment with its opening revision and link it in the next handoff.
Do not reopen the interview on a covered transfer.

Apply the [round procedure](../design/campaign.md#one-round)
to each selected item. Reproduce the issue, design and implement the
change, test it, audit neighbours, and commit evidence, the ledger
disposition and lessons. Close a row only when its completion test is
met. Re-read the ledger after every round. Check the remaining
allocation and dependencies, [triage discoveries](todo_prioritization.md#handle-discoveries)
and explain any lower-priority selection. Reassess the full ledger
before freezing another pool. Group substantive commits under the
agreed [batch rules](../design/campaign.md#batches-and-ci).
Only an authorized attended writer may push the exact passing tree.

Carry the [assessment, milestone and remaining limits](todo_prioritization.md#keep-the-choice-auditable)
into each handoff. Report impact, time by priority and open risks
alongside ledger changes. Use a fresh coordinator only when the
client supports it and the approval covers that launch. Stop when
the owner requests it, ownership is uncertain, a limit is exhausted
or no eligible work fits. Leave an awaiting handoff with
results, open rows and outstanding checks. The [OCT-LOOP design](../design/campaign.md#oct-loop)
includes capabilities still to implement. Use the existing supervised
commands below, disclose gaps and keep frozen plans intact.

The [three-session trial](../history/audit_chat_delivery_2026_12_30.md)
shows how an interrupted client resumed its original assignments.
The standalone scheduler runs one executable worker at a time. The
[chat route](#a-bounded-sequence-of-coordinators) binds parallel
reviews and a chain of fresh coordinators to one approved plan.

### Instructions for the coordinating agent

1. Read AGENTS.md and the [handoff](../HANDOFF.md). Verify the checkout
   and active jobs. Bring the owner one proposal covering scope,
   subagents, checks, limits, authorized edits and delivery. Record
   the decision before edits. Submission alone grants no permission.
2. Keep one owner for the queue and shared checkout. Give independent
   jobs to subagents in parallel when permitted, with separate inputs,
   workspace boundaries, completion conditions and resource budgets.
   Keep dependent work ordered. Reserve the shared GPU and Julia suite
   separately. Do not start a second orchestrator.
3. For example, one reviewer can examine failed-gate recovery while
   another builds independent evidence against accepting stale results.
   Collect their findings, reproduce them and integrate approved fixes
   serially. Keep reviewers read-only under the audit protocol.
4. Verify each proposal and then the assembled candidate. Show any
   conflicts or missing evidence. Keep ledger edits, the release gate
   and delivery under the coordinator's control. State which workers
   actually ran and which checks were excluded. Complete closeout
   and preserve a verifiable handoff.

### A bounded sequence of coordinators

For a live cross-session trial include the eligible ledger items,
duration, any coordinator cap, explicit automatic launch allowance,
host and checkout, recovery and stop rules, permitted inputs, edits,
checks and delivery in the startup interview. Record the answer
in the handoff. A single approval only covers later sessions when the
owner explicitly includes them. Keep the approval in each intermediate
handoff. An awaiting handoff blocks execution. Defer work that needs
an owner decision. Stop the sequence if the decision blocks safe
continuation or a launch remains uncertain. Do not give the queue
permission to publish. Keep one writer throughout.

The [chat commands](../../tools/harness/campaign_chat.py) provide a
durable record for clients that can launch native subagents and start
a fresh coordinator thread. A client without these capabilities can
use the standalone executable route below. Only the client can report
that a native session actually ran. Octopus reserves the launch and
validates the returned evidence. After a lost response, inspect the
existing session and the reservation. Never infer permission to
launch a replacement from a missing reply.

Use a private local clone without a push remote and the state setup
below. Run the following commands through the coordinator. The operator
reviews the plan before starting it. Reuse the ledger IDs and digests
from the inbox. The JSON plan has four fields. Set `goal` to the approved goal,
`head` to the full commit ID of a clean approved checkout, `seconds` to
the remaining whole seconds and `tasks` to a nonempty ordered list. Each task has the following fields.

| Field | Meaning |
|---|---|
| `id`, `digest` | One eligible open ledger item with unchanged title and completion condition |
| `reviews` | Two unit names mapped to distinct new Markdown report paths under `docs/history/` |
| `check`, `expect` | Operator-approved absolute command and arguments, and its required exact stdout line after a zero exit |

Both plan readers reject duplicate JSON fields, including nested ones.
Use unit names without surrounding whitespace. Reserve regular files
with distinct paths. A report cannot be another report's directory.
Leave later rounds' paths free.

The [offline tests](../../tools/harness/test_campaign.py) build small
plans and try to invalidate an earlier check. Select a real independent
verifier for each task. Its command must fail on a contrary control.
Test it with stdout and stderr captured separately. The campaign
test script sends its unittest transcript to stdout. A verdict
visible only on stderr cannot satisfy the plan.
The coordinator runs all prior checks again after each integration.
This route reserves a single CPU slot for that foreground verification.
Run GPU and Julia suite checks separately under the project rules.

```sh
campaign chat start PLAN.json
campaign chat take BATCH COORDINATOR TICKET
campaign chat send BATCH COORDINATOR ATTEMPT UNIT
campaign chat attach BATCH COORDINATOR ATTEMPT UNIT JOB CLIENT
campaign chat status BATCH
campaign chat report BATCH COORDINATOR ATTEMPT UNIT JOB CLIENT
campaign chat finish BATCH COORDINATOR ATTEMPT
```

- Start once on the correct machine. Give the first ticket to the
  first coordinator. Verify the base, handoff, ledger and prior checks.
  Resolve pending reviews first. Take one ticket, then run
  `tools/agent prepare` with the applicable task phrases. Include
  `"Start the TODO closure loop"` on each backlog transfer so the
  current priority guide accompanies the task. Use `--item TASK_ID`
  and `--begin COORDINATOR` at the claimed revision.
  Use a fresh local session name. Keep reviewer and coordinator
  identities distinct across all rounds.
- For each unit reserve with `send` before spawning. Give that reviewer
  the returned clone, revision, unit, job ID and read-only scope. Attach
  the client identity immediately. Use distinct identities. Record real
  start and end times to measure overlap. A sent timestamp by itself
  does not establish that a worker ran. If monitoring stops, use
  `status` and the client's live job list to continue with those jobs.
- The reviewer replies to the coordinator. Only the coordinator writes
  the approved report path. Include the job ID alone on a line, then
  register with `report`. Reproduce the leads before integrating fixes.
  Close the matching local review and preserve the consumed handoff.
  Move the completed item out of the live ledger and into its dated
  record. Keep later tasks eligible with their approved text.
  Commit the evidence and next handoff with the work.
- Finish only from a clean descendant commit. The final handoff must
  await approval. An intermediate one must carry the explicit remaining
  approval. A failed check with a known outcome allows one reviewed
  retry within budget. Two consecutive failures stop the round.
  A verifier registered without an exit result keeps its claim.
  Inspect `campaign status BATCH` for the attempt and process identity.
  Reconcile the outcome before taking any further action.
  A successful finish relinquishes the writer and returns either a
  single new ticket with the next eligible task, or no successor.
  For [scheduled selection](#selecting-work-within-a-shared-deadline)
  reserve the launch first. Launch exactly one new client thread for
  that ticket. Pass the state
  and checkout locations, approved scope, deadline, expected commit
  and ticket privately. An inherited working directory may differ.
  The prior coordinator remains read-only. A lost ticket or uncertain
  launch requires operator reconciliation. No background service runs.
- Preserve the private evidence. The `take` command checks earlier
  receipts and logs. The `finish` command rechecks the committed reports and all completed checks'
  logs, including those just produced. It also checks the remaining
  reservations and source status. The last round ends in review.
  Use a dedicated state directory for this bounded sequence. The
  approved integration writer checks the combined result against the
  public checkout, runs the required gate and handles any separately
  authorized delivery. The chat path cannot stage or confirm a release
  through the standalone publisher.

### Selecting work within a shared deadline

A fixed plan follows its listed order. If the owner authorized dynamic
selection, keep the same plan and first item. Before the first transfer,
its coordinator can add restrictions **once** with
`campaign chat schedule BATCH COORDINATOR ATTEMPT BUDGET.json`. Keep
the budget beside the private plan. Here an initial OCT-PLAN task
has two approved successors.

```json
{
  "sessions": 3,
  "reserve": 7200,
  "tasks": {
    "OCT-A": {"priority": 90, "seconds": 1200, "needs": ["OCT-PLAN"]},
    "OCT-B": {"priority": 50, "seconds": 600, "needs": []}
  }
}
```

List each successor exactly once. Count the first coordinator in
`sessions`. Each task can consume one coordinator session. Set
`sessions` to the number of tasks in the plan, capped by the remaining
owner allowance, including the first coordinator of this plan.
For example, with six sessions approved and four already spent, a new
nine-task plan can use at most two sessions. With no additional cap
it can use nine if time and launch authority permit. A fresh coordinator
starting a later plan also consumes a session and, when automatic, a
launch. Keep these campaign totals in the handoff. The scheduler
checks one plan at a time. Preserve the deadline and reserve on
transfer.

Use positive whole seconds, priorities from 0 to 100, and acyclic
dependencies within the approved pool. Deduct startup time **before**
setting the original plan duration. The schedule cannot extend that deadline.
Reserve time for final checks, publication, CI and closeout. Estimate
a round including its repeated checks and transfer overhead. An
estimate controls admission. The reserve also bounds the verifier.
The coordinator must watch its own clock between commands.

Run `campaign chat recover BATCH` at startup and before committing a
handoff. It reads a single queue snapshot and verifies earlier check
logs. Reconcile the current attempt, client and checkout first. Jobs
marked `collect` have clients. A sent job missing a client requires
reconciliation. Neither may be relaunched. A completed clone left by
an interrupted, **unsent** preparation must match the original base
before `send` can return it. When a monitor stops between checks, the
same owner can use `campaign chat continue BATCH COORDINATOR ATTEMPT`
after verifying the checkpoint, original commit and lack of a running
owner. A registered verifier without an exit retains the claim even
after its process exits. A live checkout lock still excludes a second
consumer.

The forecast assumes that the active task finishes successfully.
To set aside untouched work use
`campaign chat defer BATCH COORDINATOR ATTEMPT TASK "reason"`.
Keep its row open and record the reason in the handoff. After each
successful round, `finish` chooses the highest priority ready task
that fits, breaking ties by ID. A dependent waits for every prerequisite.
Use the **returned** selection and commit. The forecast can change as
time passes. If no candidate fits or the session cap is reached,
the handoff must await approval, remaining items stay open, and no
ticket is issued.

For a scheduled successor, the outgoing coordinator must run
`campaign chat launch BATCH NEXT_COORDINATOR TICKET` **before** calling
the client. This records a single reservation for that name. It starts
no process. Only on success ask the client for one fresh thread, then
verify the actual provider identity and claim. The incoming coordinator
uses the same name and ticket with `take`. Both steps recheck the
reserve. After a lost reply inspect the existing reservation and actual
client. No replacement is implicit. On recovery, compare the schedule
digest, original plan, deadline, prior outcomes and session number with
the private records. The fixed route without a schedule keeps the
original transfer commands.

The remaining sections are the operator reference for the existing
executable-worker path.

## Operating boundary

Use a trusted Linux host, Git, Python 3.11 or later, procfs and GNU
stat. Use one designated execution checkout and one private state
directory per project. Keep the state on persistent **local** storage
outside the repository. The local SQLite rollback journal uses short
immediate transactions. The per-worktree review database under Git
and the disposable knowledge index are separate. The host directory
holds potentially private requests, outputs, logs and clones. Back it
up with the coordinator stopped. Check available space and local
retention policy. A scratch directory is appropriate for a trial.

Other sessions can submit while a check runs. Neither intake command
changes the checkout. Always use the same absolute state directory.
For a durable deployment replace the example location with one approved
for that host. Initialize the directory once.

```sh
state="/var/tmp/octopus-$(id -u)-inbox"
campaign() { tools/agent campaign --state "$state" "$@"; }
campaign init --checkout "$PWD"
campaign ledger
campaign status
```

The locks coordinate participating processes on **one machine under
one user**. They do not stop a shell, different host or different
user from writing directly. Keep discussion clients read-only on the
execution checkout. Enforce stronger boundaries with separate accounts
or an intake service. Workers and verifiers are trusted executables.
A clone and a path list protect against accidental changes. Neither
provides an OS sandbox for a malicious program. Inspect the executable,
configuration, data disclosure and verification command before approval.

## Propose work

Use a stable producer key for repeat delivery. Matching submissions
return the same ID. A changed local payload under the same key fails.
Titles and conditions must be nonempty single lines. The CLI bridges
`tools/client codex campaign` and `tools/client claude campaign` forward
the same arguments. Other clients call `tools/agent campaign` directly.

```sh
campaign submit --key optics-2026-12-30-01 \
  --title "Compare the two stored dispersion measurements" \
  --completion "From the two named input tables report the common rows and reject any missing coordinate"
campaign issues --repo xud929/Octopus.jl
campaign status
```

The [public issue form](../../.github/ISSUE_TEMPLATE/octopus_task.yml)
uses the title prefix `[octopus-task]`. The importer also recognizes
the `octopus-task` label. It uses unauthenticated GitHub GET requests,
skips pull requests and requires a section headed `### Completion condition`.
It imports the title and condition. No comments, arbitrary commands,
automatic issue closures, outbound status updates or subscriptions
are involved. A subsequent import updates an unapproved proposal
under its original ID. An observed edit during a reviewed batch flags
the source for review and preserves the frozen inputs. Recheck the
original issue before approving. Deleted, hidden or unlabelled
issues may no longer appear in the selected results. Import cannot
establish that a task was withdrawn, completed or authorized.
Keep private research in the local inbox.

The ledger importer preserves numeric source keys and recognizes
`<!-- task: OCT-... -->` in the Source cell of a new row. It reports
decisions and deferred items separately. If a condition in the live
ledger changes, a stale digest needs explicit reconciliation. Never
edit the database to force an approval.

## Review and freeze

The operator works under the [session guide](session_handoff.md).
A committed, approved handoff and clean base are required to start
execution. Intake is deliberately independent. An operator may stage
one reviewed proposal as an open row with
`campaign admit ID --digest DIGEST --head SHA`. Inspect the public
text first. That operation stages the ledger only. Follow the usual
record, gate, commit and delivery rules before a new batch.

Write the approved JSON plan outside Git. The following shape illustrates
one generic worker invocation. Substitute the actual full
revision, ID, submission digest, existing inputs, verifier and absolute
program paths. For a runnable two-task example see
[the trial driver](../../tools/harness/campaign_trial.py).

```json
{
  "goal": "Reconcile the stored exit counts",
  "head": "FULL_APPROVED_COMMIT",
  "seconds": 1800,
  "max_attempts": 3,
  "no_progress": 2,
  "retries": 1,
  "threads": 2,
  "resources": [],
  "worker": ["/absolute/path/to/my-adapter"],
  "tasks": [
    {
      "id": "OCT-EXIT",
      "digest": "SUBMISSION_DIGEST",
      "priority": 5,
      "needs": [],
      "threads": 1,
      "resources": [],
      "timeout": 300,
      "inputs": ["exits.txt"],
      "outputs": ["loss.json"],
      "check": ["/usr/bin/python3", "-B", "verify.py", "loss.json"],
      "expect": "verified loss.json"
    }
  ]
}
```

- An optional boolean `close_handoff` on the standalone plan defaults
  to false. To end a time-limited approval with the delivered commit,
  prepare the next handoff on the approved base and set it to true.
  Keep the approval record accessible in Git. Only the publisher
  changes the status from approved to awaiting approval, inside the
  exported candidate. Examine that change before staging. It is part
  of the assembled checks and the bound gate. A worker still cannot
  propose any change to the handoff. This option grants no authority.
- Pick independent verifiers that read the result and fail on a contrary
  control. They run in the clone. Do not use a command that simply
  prints the expected text. Pin the executable and script arguments
  to trusted files. Review imported modules and interpreters too.
- `needs` lists other IDs in the same acyclic plan. Among eligible
  tasks the highest priority (0–100) wins, with task ID breaking ties.
  Disjoint output paths are required. Use explicit input paths for
  dependency outputs. The host reserves CPU affinity and sets Julia,
  OpenMP and OpenBLAS thread counts. Request `gpu` or `suite` in both
  resource lists where needed. A GPU request needs a visible idle
  device. Suite work checks for live Julia test drivers. Cooperative
  locks are held through the attempt. Agent calls hide CUDA by default.
- The wall budget starts at approval. An attempt includes the worker
  and its check. No-progress counts consecutive unsuccessful attempts.
  Exit 75 from a worker alone requests retry with bounded backoff.
  Red verifiers and malformed results block that task. Independent
  work can continue within the remaining limits. Any unfinished
  required task prevents publication of the batch.

```sh
campaign approve /absolute/path/plan.json
campaign run BATCH
campaign status BATCH
campaign resume BATCH
```

An alternative foreground command, `campaign watch --seconds 300`,
waits for the next approved batch or available resources. It drains
one approved batch under its own wall limit and exits. It never turns
unreviewed submissions into work. It installs no service. Read the
returned status. A waiting, stopped or uncertain campaign earns no
verification credit.

## Worker interface

Give the command in `worker` as an argument array. No shell parses
proposals. The worker runs outside the execution checkout. Standard
input is one JSON object with `version` 1, `task_id`, `attempt_id`,
`head`, `title`, `completion`, `inputs` (path to UTF-8 text), `outputs`
(list of permitted paths) and `prior` (verified attempt IDs, tasks,
trees and summaries). The coordinator replays prior patches and checks
their trees before making inputs available. The worker must return a
fresh session ID and echo both IDs. Standard output contains one object.

```json
{
  "task_id": "OCT-EXIT",
  "attempt_id": "ID_FROM_REQUEST",
  "session": "UNIQUE_CLIENT_INVOCATION_ID",
  "summary": "Extracted two counts from the supplied exit trace.",
  "files": {"loss.json": "{\"corrector\": 259, \"aperture\": 636}\n"}
}
```

All requested files must be present as complete text, at most one MiB
each. Omitted, extra, escaping, hidden and protected paths are refused.
Worker outputs cannot replace `AGENTS.md` or `CLAUDE.md` at any depth.
Send diagnostics to stderr. Private logs can contain sensitive data.
Use a foreground command without daemonized descendants. For the bundled
[adapters](../../tools/worker) set `worker` to either
`["/absolute/path/tools/worker","codex","--binary","/path/to/codex"]`
or the equivalent with `claude`. Each requires its own login. The
[Codex noninteractive interface](https://developers.openai.com/codex/noninteractive/)
uses a new ephemeral read-only session and JSON events. The
[Claude Code print interface](https://code.claude.com/docs/en/headless)
uses JSON, no tools and no session persistence. Approval or authentication
problems must be resolved by the operator. Any other agent can implement
the same one-request, one-response process interface. Client names,
transcripts and provider sessions do not control scheduling or closure.

## Recovery and delivery

`resume` waits for the active owner within the batch deadline. A
disconnected monitor can be restarted. Each attempt registers its
runner and child identity before executing and records progress in
SQLite. Lost ownership without a durable outcome is uncertain. Do
not infer termination from age or start a replacement by hand.
`campaign retire BATCH` explicitly abandons an unstaged stopped or
reviewed plan after checking process identity and a clean base. It
retains the attempts, releases the tasks for fresh review and publishes
nothing. Unknown processes require investigation. Preserve any
partially staged work for the owner.

1. `campaign export BATCH` replays verified changes, prepares an indexed
   history report and ledger diff, and runs all completion checks on
   that assembled candidate. Inspect the private patch and its tree.
   Review the scientific claims, scope, negative controls, neighbour
   audit, ledger and all evidence the publication will disclose.
2. With explicit staging authority, `campaign stage BATCH --tree TREE`
   verifies the reviewed candidate and applies the exact patch to
   the index and worktree. Repeating after an interrupted Git apply
   recognizes an already matching tree. A changed tree stops delivery.
3. Use a new receipt in the checkout's ignored `result/` directory.
   In the parent shell that will run the full gate, record
   `tools/agent identity "$$"` in the receipt and bind it with
   `campaign bind BATCH --pid "$$" --receipt PATH` before opening the
   log or starting the gate. See [receipt requirements](agent_workflow.md#recover-a-session).
   Preserve the staged tree throughout the run. The bound shell
   must finish before confirmation.
4. Under the existing [commit rules](development_workflow.md#committing)
   commit the exact tested tree as one child of the approved base.
   `campaign confirm BATCH --receipt PATH --commit SHA` checks the
   process-bound parallel full gate and Git tree and records the
   commit exactly once. Repeat after a crash between commit and
   confirmation. This records local publication. Remote push and
   CI remain independent, explicitly authorized steps.

The campaign accepts only the parallel full receipt format, even for
a documentation change. An ordinary Octopus edit outside the campaign
continues to follow the normal verification matrix. A negative gate or
an ambiguous staged checkout requires operator review. No campaign
command commits to the execution branch, pushes or grants permission.

### Retry a failed staged gate

After reviewing a failure, keep the original receipt and log in place.
For an authorized retry on the same staged candidate, start a **new**
parent shell with a new receipt name. In that shell use the existing
`campaign` helper and the batch ID. Run these commands before opening
the new log.

```sh
set -o noclobber
tools/agent identity "$$" > result/retry.receipt || exit 1
campaign rebind "$batch" --failed result/full.receipt \
  --pid "$$" --receipt result/retry.receipt || exit 1
```

Only after a successful response, run the authorized full gate in that
shell. Append the [receipt fields](agent_workflow.md#recover-a-session)
and use the new receipt for confirmation after the shell exits.
`rebind` records the replacement. The operator still runs the gate.
If a reply is lost, check `campaign status "$batch"` for the last
`gate bound` path and inspect the corresponding process. Stop when
the outcome is uncertain.

The failed shell must be known to have ended. Its bound receipt must
record one nonzero shell exit, matching trees, the final worktree
assertion and the sibling log's SHA-256. The log must show a full
parallel run with consistent worker limits, a summary and one
`ERROR: Package Octopus errored during testing` after that summary.
A success marker, a truncated log or a missing receipt needs operator
reconciliation. Keep the approved base, index, worktree, task inputs,
worker evidence and combined checks intact. Use regular files without
aliases under `result/`.

The private event history records the failed binding, exit, tree and
both file digests in the same transaction as the new binding. It
leaves the original files in place. Competing requests must still
name the current failed receipt. No worker is rerun and the batch
remains staged. This operation belongs only to the standalone
publisher. A chat coordinator cannot publish through it.

### Observe a push across handoffs

Use the [CI observer](../../tools/harness/delivery_ci.py) after an
authorized push to `main` in `xud929/Octopus.jl`. Identify the CI push
run for the **delivered full SHA** and its numeric attempt on GitHub.
Use a checkout containing that commit and a private local directory
outside Git. The monitor does one foreground poll. It only reads GitHub.
It cannot dispatch, rerun, cancel or publish.

```sh
umask 077
python3 -B tools/harness/delivery_ci.py "$evidence" "$sha" "$run_id" "$attempt"
```

1. The first read lists job IDs under `jobs`. Fetch the full log of
   each completed job from the GitHub connector by ID. Use
   `github_fetch_workflow_job_logs` for this repository and the exact
   numeric `job_id`. Save its decoded content as UTF-8, with timestamps
   and line breaks intact, in `$evidence/JOB_ID.log`. Stage the copy
   under a temporary name and rename it when complete. Logs and API
   responses can include private information. Keep them outside Git.
2. Repeat the same command after new evidence arrives. Keep the log
   files and the entire `RUN_ID-ATTEMPT` subdirectory across handoffs.
   Each poll adds a numbered JSON observation named with its SHA-256.
   Compare the last filename with the one recorded at transfer.
   The observer checks the saved sequence, completed jobs and log
   hashes. A different current attempt invalidates the old watch.
   If already authorized to monitor the new attempt, use its number
   explicitly and preserve the earlier history. Investigate contradictions
   before continuing. Never replace an observed log in place.
3. Exit 0 requires `verdict` equal to `passed`. Exit 1 reports a failure.
   Exit 2 means pending or unverified. Read `checks`, `issues` and
   `details` or the error on stderr. A missing log, unexpected workflow
   format, unavailable API or changed identity earns no credit.
   The one-page job query refuses a truncated result. Allow for the
   unauthenticated API quota and respect the campaign deadline.

The observer uses the workflow, suite minutes and MPI launcher
testsets at the delivered commit. It requires the harness, each
full CPU shard with its accounting, the MPI worker's launcher rows
and a successful join. It compares report upload IDs and digests with
the join downloads. A job starting before the attempt cannot verify
it, even if GitHub labels the job with that attempt. Historical
workflows without the harness cannot earn an overall pass. A trusted
download by exact ID is essential. A log file alone cannot authenticate
its origin. This observer checks the job outputs and trusts the Julia
join for the contents of each report. CI does not cover CUDA.
See the [live controls](../history/audit_deploy_ci_2026_12_30.md).
