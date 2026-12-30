# Agent harness and software ledger plan, 2026-12-29

The owner selected the **agent workflow** for the next round. The aim is
for a new contributor, Codex or Claude Code to find the same governing
rules, resume the same work and verify the same evidence. The owner
wants a single terminal command for closeout and a way to improve
guidance after a mistake. The design below is a plan. No commands,
indexes, adapters or hooks described here have been installed.

## Baseline and closure accounting

Use the [delivered ledger at `157e1383`](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md)
for the original titles and numbers. Its table has **36 open rows**.
None directly requests this refactor. The handoff adds **one** project
row, “Agent harness and software ledger”. Its five acceptance checks
below are parts of the same deliverable. Closing it is the planned
outcome. No closure among the original 36 is promised.

Reconcile the original rows and numbered subitems against their
destinations. Count genuine closures, moves, splits, merges and newly
found work separately. A move to a decision queue or a change of title
does not settle the underlying question. The final table size depends
on the review. Material outside the table was never in its count.

## Five acceptance checks

### 1. Account for the ledger and isolate private work

Keep concrete defects, features, tooling and software validation in
`docs/todo.md`. Give each an actionable next step and completion test.
Separate pending owner decisions from accepted decisions, with their
scope, sources, blocked work and reopening conditions visible. Keep
deferred items discoverable by their trigger. Use the following cases
as tests of the classification, with line numbers fixed at the baseline.

| Baseline lines | What a correct review preserves |
|---|---|
| 50–51, 57–58, 60, 68, 71 | Split unrelated findings while preserving original subitem numbers and evidence. |
| 56, 65, 69 | Expose the owner choice or fact to verify. Do not imply approval. |
| 64, 67, 73–74, 81 | Keep the specific condition that reopens the work, such as a proposed default change or an available external tool. |
| 63 | Keep the numerical validation question in the project. Separate any research interpretation. |
| 49, 52–55 | Preserve exact open titles. The [rounding reader](../../src/contracts/rounding_reader.jl#L972-L1018) checks them as keys. Derive the protected set from the declarations and verify both precisions before and after. |

Establish a root-level Git ignore rule for `/local/` **before** writing
private material. Verify it with a synthetic note, `git check-ignore`
and a staged-file inspection. Keep a local index and notes under
`local/physics/`. Account for the existing study section there before
removing it from the live ledger. Exclude private topics, paths,
contents and backlinks from public search results, exports, receipts,
commits and handoffs. Use a synthetic marker to test these boundaries.
Public workflows must also work with no local directory. Ignoring files
does not provide a backup or erase previously published history.
No history rewrite or external backup transfer is authorized here.

### 2. Make every lesson and document findable

Inventory the current documents, headings, incoming references and
standing decisions. At the baseline, `git show 157e1383:docs/experiences.md`
has 5,592 lines and 330 second-level headings. Recount at implementation
time. A heading may contain several lessons. Preserve the full content
and original evidence through the first move. Review duplicates in a
separate pass with an explicit old-to-new mapping.

Keep `docs/experiences.md` as the short shared entry point. Put detail
in linked topic files under `docs/experiences/`. Keep decisions visible
from the entry point, with a single authoritative record for each.
Preserve old anchors or provide compatible lookup paths, including
references in frozen records. Index the new files in `docs/README.md`.
Test exact title, symbol and task lookups and report orphaned lessons,
missing evidence, duplicate IDs and broken links. Distinguish complete
document discovery from the smaller set of curated scientific claims.

After the owner approves the precise `AGENTS.md` changes, route from
the short common reading to the matching topic files. Keep invariants,
authorization and the verification matrix in force. Until then the
current whole-file reading rule applies. No time decay in the first
version. Mark a lesson for review when its assumptions change. Keep
superseded guidance searchable with a link to its replacement.

### 3. Demonstrate the knowledge and argument graph

Use the existing [element metadata](../../src/knowledge/Knowledge.jl#L881)
and [reflection registry](../../src/registry/Registry.jl) for software
relationships. Derive links from source, documentation and execution
receipts where possible. Give authored knowledge stable IDs and typed
relations. Record why a claim holds, its domain, supporting and contrary
evidence, the decision and its provenance. Distinguish observed calls
from inferred dependencies and a declared contract from a recorded run.

Start with the Gaussian beam–beam implementation. A query on
`GaussianStrongBeamSpec` should reach its physics, method, runtime,
contract, consumers and checks. A query about the
[rejected compact call](audit_cuda_device_2026_12_29.md#12-the-standard-flat-w-lens)
should recover both the flat gain and the round penalty, the tested
conditions and the decision. Removing contrary evidence from a test
fixture must be detected. A changed source or environment should flag
affected measurements for review without rewriting the original run.

Use Markdown for explanations and small TOML records for authored
relationships. Build a disposable SQLite index with text search and
graph traversal. Keep the optional private index separate, with
references flowing only from private records to public IDs. Verify a
clean rebuild and a public JSON-LD export on the pilot. Keep the graph
out of the Julia tracking runtime. Defer richer ontologies, a graph
server and repository-wide manual annotation until the pilot is useful.

### 4. Support portable preparation, recovery and closeout

Put the shared operations in a client-independent command-line tool.
The proposed commands are `prepare`, `status`, `resume`, `doctor` and
`closeout`. Preparation explains the selected reading, decisions,
checks and remaining permissions. Diagnostics default to read-only.
The same commands must work from a terminal without either agent.
Codex and Claude Code integrations should only translate events and
commands. Keep client configuration local and opt-in.

Record minimal local session state, including the starting revision,
pending review and identities of running checks. Recover by verifying
the actual checkout, processes and receipts. Repeated calls must not
start duplicate jobs, duplicate lessons or reuse a gate from another
tree. An incomplete gate remains incomplete. Never assume that a
terminal disconnect means a process has died.

One explicit closeout command should run the review while the agent
still has context. Require answers to these questions.

1. What did the agent miss?
2. Why did the existing guidance fail, or why was it hard to find?
3. What is the smallest change that would prevent a recurrence?
4. How will the next session show that the change works?

Accept a justified finding that no change is needed. Otherwise route
the proposed correction to the existing lesson, guide, check, software
ledger or owner decision. A completed review and an accepted change are
separate outcomes. Leave missing reviews pending and surface them at the
next start. Shutdown hooks can record unfinished work but cannot assure
reflection after a crash. No unattended changes to shared history,
permission changes or automatic pushes.

### 5. Test the harness against actual mistakes

Compare the current and proposed workflows on the same tasks. Measure
missed mandatory guidance, unnecessary reading, broken evidence paths,
repeated errors and recovery after interruption. Check the resulting
actions and files. A shorter reading list alone is insufficient.

* Replay a benchmark whose process succeeds with four of 28 expected
  cases, a dirty source reported as clean, an unavailable GPU and a
  gate that ends before its accounting. See the
  [device audit](audit_cuda_device_2026_12_29.md).
* Exercise an owner-blocked task, an attempted rename of a protected
  TODO, a private marker in a public export, a repeated closeout and
  a crash followed by resumption from another client.
* Demonstrate that the checks catch injected mistakes and accept the
  corrected fixtures. Compare the plain terminal path with each available
  client adapter. Report unavailable integrations explicitly. Preserve
  reproducible public fixtures, results and limitations with the changes.

Keep the Julia test runners, scientific kernels, tolerances, defaults,
and profiling drivers outside the refactor. Run the existing verification
matrix against the resulting tree. The implementation includes code and
ignore rules, so its release gate is the full four-thread suite.

## Delivery baseline

The previous [CI 561 push](https://github.com/xud929/Octopus.jl/actions/runs/52657005946)
on `157e138387393d3856429f158133a22b75fbce03` succeeded. The
[join](https://github.com/xud929/Octopus.jl/actions/runs/52657005946/job/163008345464)
verified six CPU shards, 30 files and 1,102 units exactly once.
The [MPI job](https://github.com/xud929/Octopus.jl/actions/runs/52657005946/job/162955780244)
passed 3,085 seam assertions, including five supported launches and
the expected refusal at three ranks with default partitioning. PIC
passed at one and two ranks and at one and three with balanced
partitioning. The local CUDA gate and its exclusions are recorded in
the message of `6f677d4c`. These results cover the delivered code only.
