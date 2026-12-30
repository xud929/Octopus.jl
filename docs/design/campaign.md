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
