# Supervised Octopus campaigns

The [owner's original plan](../history/campaign_orchestration_2026_12_30.md)
and [survival trial](../history/audit_survival_2026_12_30.md#lessons-for-orchestration)
motivate a single consumer. On 2026-12-30 the owner asked to combine
that plan with concurrent task submission and a client-independent
worker interface. The design separates accepting a suggestion, running
a reviewed experiment, and publishing an established result.

## Responsibilities

| Layer | Authority | State |
|---|---|---|
| Incoming proposals | Many discussion sessions and read-only GitHub intake | Private SQLite inbox with stable IDs, source keys, titles and explicit completion conditions |
| Execution | One coordinator for a designated checkout | Private SQLite plans, dependencies, attempts, deadlines, progress and evidence references, plus local artifacts |
| Published record | One coordinator prepares the ledger. The owner controls delivery | Reviewed open rows in docs/todo.md and closure evidence under docs/history/ in Git |

The first two layers share a database on persistent local disk on a
single Linux host. The machine's repository lives on NFS. Never put
the shared database under that checkout or open it over NFS. Use
GitHub for public submissions from other hosts. Private material stays
off the public tracker. A host-local service for remote private intake
is a possible later project.

Discussion sessions may submit during a gate. Neither inserting a
proposal nor editing a GitHub issue can change a frozen batch. Each
published task retains its inherited key or a stable OCT identifier,
independent of title and file location. Each completed task must have
a test an independent verifier can reject. Missing evidence, an open
owner choice and an unmet trigger are distinct from a passing result.

## Decisions

- Keep scheduling, ownership and verification in the existing Python
  harness. Use the [Symphony specification](https://github.com/openai/symphony/blob/main/SPEC.md)
  as a reference for bounded dispatch and isolated workspaces. Persist
  attempt identity and progress across process restarts. Do not require
  a specific tracker, language runtime for workers or agent service.
- An operator reviews and freezes a goal, checkout revision, task digests,
  allowed inputs and outputs, executable argument lists, independent
  checks, retry and resource limits. No executable instructions are
  taken from a proposal. A worker receives a JSON request and proposes
  files in its reply. The coordinator applies them in a disposable clone.
  Codex and Claude Code are optional adapters. Any trusted executable
  speaking the same protocol can participate.
- Use short immediate transactions for claims, an exclusive checkout
  lock for the consumer and separate resource locks for suites and GPUs.
  Priorities apply among eligible tasks. Independent work may continue
  after a failure until a bounded stop. Retry only transient failures.
  Quarantine an interrupted attempt when its outcome is uncertain.
  A heartbeat is progress information, never proof of death.
- A fresh worker receives the prior verified handoff and selected inputs.
  The coordinator checks task, attempt, session, source, trees, actual
  verdicts and artifacts. Recheck completion on the assembled candidate.
  Preserve contrary evidence. Never let a model verdict certify a task.
  Reconcile publication from Git after a crash. A second confirmation
  must not add a second closure.
- The owner controls publication. Generate a private candidate for
  review before staging. Keep the gate and explicit commit and push
  decisions in the [development workflow](../guides/development_workflow.md).
  Publication of a batch requires the matching tree and a verified
  receipt. Never weaken a tolerance, choose a physics convention, grant
  permission or start a permanent service from the queue.

## Acceptance and rollout

Exercise concurrent intake with 100 submissions and two competing
consumers. Interrupt a monitor during a real check and recover it once,
including after the check exits. Test exhausted limits, a failed verifier,
stale and unrelated receipts, a changed tree and a broken dependency.
Repeat through a generic executable and both client protocols. Distinguish
live authenticated runs from fixtures. Use two fresh sessions on the
survival trial's exit attribution and coordinate-count evidence. Keep
the trial inside disposable repositories, 30 minutes, one retry and
two attempts without progress. Item 69 remains blocked.

The first deployment is supervised. The project currently forbids
unattended shared-history writes. Future standing authorization would
need explicit scope, expiration, compute and retry ceilings, a stop
mechanism and host permission. Permission to read, run a check, edit a
private candidate and deliver to the shared branch are separate decisions.

## OCT-LOOP

The owner chose a repeatable development cycle for the
[next campaign](../history/oct_loop_plan_2026_12_31.md). The design
below is work to implement and test. The existing
[chat scheduler](../guides/campaign.md#selecting-work-within-a-shared-deadline)
selects within a frozen pool. The [CI observer](../guides/campaign.md#observe-a-push-across-handoffs)
reads one attempt at a time. Neither grants standing authority.

### One round

1. Verify the handoff, authority, checkout, deadline and task, attempt
   and assignment IDs. Reconcile the actual clients, verifier, suite,
   GPU and CI jobs. Resume unfinished work before selecting a new task.
2. Choose the highest-value eligible item that fits the remaining
   budget. State the hypothesis, baseline, design, measurable acceptance
   criteria and negative controls before implementing.
3. Delegate independent investigations and reviews in isolated clones.
   One writer reproduces leads, implements, tests and performs the
   [targeted neighbour audit](../comprehensive_audit.md#the-targeted-neighbour-audit-the-post-campaign-standard).
   Record owner questions and continue independent eligible work.
4. Review the workflow itself. Commit the task, evidence, ledger and
   reusable lessons together. Verify the assembled result, including
   earlier predicates. Preserve failures, skipped checks and obligations.
5. Draft the next handoff with remaining permissions, time, outstanding
   checks, release state and recommended work. Verify the committed
   handoff and release the writer. When authorized and eligible, reserve
   and launch exactly one fresh coordinator. Confirm the actual claim.
   A missing reply requires reconciliation. Reviewers do not consume
   coordinator slots. End with an awaiting handoff when the cycle stops.

### Lesson persistence

Implement this first. [Local closeout](../guides/agent_workflow.md#close-out-once)
captures a proposal. The release check should verify the disposition
against the task's committed change and its indexed evidence. Record
what was missed, why, what will prevent recurrence and how the next
session can verify it. Point to a dated lesson in
[`docs/experiences.md`](../experiences.md) and the relevant history,
check or procedure. If no new lesson emerged, require an explicit,
reviewable reason in the committed record. This cannot waive required
ledger updates, hide a known defect or substitute for a regression test.

Bind the decision to the task, attempt, base and reviewed result.
Before releasing the writer or accepting a delivery candidate, reject
missing or unrelated evidence, an unchanged old lesson offered as new,
an empty reason and a private review with no committed disposition.
Test both valid outcomes, changes after review, and interrupted recovery.

### Batches and CI

Propose **three to five substantive commits** per batch. At three,
consider delivery at a clean milestone. At five, review the batch
before taking on more work. Count independently evidenced development
changes. Exclude administrative handoffs, ledger-only updates and
artificial splits. Carry a short batch forward locally. Reaching a
threshold or a deadline cannot authorize a push.

Freeze the candidate and record the upstream base, included commits
and tree. Derive the gate from the entire diff using the
[verification matrix](../../AGENTS.md#verification-matrix). Run the
targeted checks, then the required gate on that tree. Only the
authorized attended writer may fast-forward the unchanged remote
after verifying the successful receipt. Reconcile an uncertain push
by SHA. A changed tree requires a new gate. A failed gate stays local.

Track each delivery by SHA, run and attempt through the offline job,
all shards, MPI and the join. During CI the writer may work on
independent items in the next batch. Keep the delivered revision
immutable. Reconcile the preceding CI verdict before publishing again.
Prioritize any failure. Never relaunch a queued or uncertain attempt.

### Budget, intake and reporting

Use recorded task, compilation, verification, gate and CI times to
revise estimates. Reserve time for rechecks, CI delays and closeout.
Carry one absolute deadline, retry counts and stop conditions across
sessions. When time runs short, leave the remaining work and its
evidence in the handoff.

New discoveries receive stable ledger IDs. Admit them to a later
plan only within explicit owner-approved bounds, after checking
dependencies, task digests, allowed paths, resources and independent
verifiers. Keep frozen plans intact. Leave unresolved choices,
protected declarations and deferred work subject to their existing
rules. Never execute instructions from incoming proposals.

Generate the handoff and campaign totals from actual claims, releases,
Git transitions, checks and CI receipts. Separate original backlog
closures, tasks created and completed during the campaign, and new
open findings. Include skipped checks, recoveries, elapsed time and
remaining obligations. Have the coordinator verify the report before
transfer.
