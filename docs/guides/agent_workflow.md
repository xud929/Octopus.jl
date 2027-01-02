# Agent workflow

From the repository root run `tools/agent tasks`. The commands need
Git and Python 3.11+ with SQLite FTS5 and JSON support. Use a POSIX
shell for the optional client bridge. Process identity checks use
Linux procfs. No server, client installation or hook is required.

For concurrent submissions, use the [campaign inbox](campaign.md).
A queue proposal does not start a checkout session. The optional
Codex and Claude adapters use the same worker contract as an external
executable.

## Start a task

The [two conversational prompts](campaign.md#start-from-a-coding-session)
are also task labels. To inspect either route without opening a session,
use the exact label in quotes.

```sh
tools/agent prepare "Start the handoff"
tools/agent prepare "Start the TODO closure loop"
```

These commands print the selected instructions. The TODO route
includes the full [priority guide](todo_prioritization.md) in
`routes[].required_guides`. This field comes from Markdown links to
guides in the selected row’s **Read first** cell. The ordinary
handoff keeps its recorded plan. Exit 2 is expected when approval
is pending. The coding agent handles the interview.
Use a specific phrase since `Start` alone matches several tasks.
For other tasks, select a route and any applicable topic or item.

```sh
tools/agent status
tools/agent prepare Benchmark CUDA-reachable --topic gaussian --item 47
tools/agent prepare "Start or end" --begin my-session
```

Pass a unique phrase from each applicable [task row](../../AGENTS.md)
and add each affected component with `--topic`. The plan prints the
matching reads, guides and checks, common rules, related lesson files,
scope and current handoff. The [lesson table](../experiences.md) explains
each selection. Always verify actual permissions from the request and
[handoff](../HANDOFF.md). Preparation cannot grant them.
An inherited item number resolves to its action and disposition. A
pending owner decision, deferred trigger or awaiting handoff returns
exit 2 and blocks opening that work. Follow the [session guide](session_handoff.md)
at a handoff. Ordinary preparation, status, resume and diagnostics
do not write session state.

Only `--begin` opens a named session. Use a unique name per round.
A repeat with the same request resumes it. Review the previous session
before opening another. Local state lives under the worktree's Git
directory, separate from both published content and the rebuildable
search index. No transcript or prompt is required.

## Find a lesson or follow a claim

```sh
tools/agent index
tools/agent find "A check must be able to fail"
tools/agent find L5571
tools/agent find GaussianStrongBeamSpec
tools/agent graph GaussianStrongBeamSpec
tools/agent graph "rejected compact call"
mkdir -p result
tools/agent export > result/gaussian.jsonld
```

Indexing is optional. A query without a current index builds in memory.
`index` replaces the public SQLite cache after validation. `find` looks
up a title, old heading fragment, L number or literal phrase. The search
covers tracked Markdown and the names of other files in the documentation
index. Paths are relative to the repository. Follow an old heading with
`tools/agent find 'docs/experiences.md#a-check-must-be-able-to-fail'`.
For a historical line use the audited revision. Some frozen archive
and audit links still assume a base of `docs/`. The index records that
resolution separately as `legacy`. It cannot repair a browser link in a
frozen record.

The graph covers the Gaussian pilot. The [registry](../registry_snapshot.md)
supplies methods, runtimes, contracts and catalogued examples. An
inferred consumer is a static source match. A compilation record proves
specialization. A recorded run has its own output and scope. None by
itself proves execution of every branch. The [argument](../../tools/harness/gaussian.toml)
connects the compact-call proposal to both the gains and the penalties
in the [device study](../history/audit_cuda_device_2026_12_29.md#12-the-standard-flat-w-lens).
The reader checks the measured inputs, outputs and sample medians.
The kernel and manifest fingerprints mark measurements for review if
they change. To compare a proposed environment explicitly, pass
`--environment` with the complete settings string shown by the graph.
Without it the hardware and runtime environment are unknown. A flag
preserves the original measurement. Export emits only this public
graph in JSON-LD. Keep personal notes and their index separate.
Only personal notes may refer to public IDs. Ignoring notes provides
neither a backup nor removal from earlier history.

## Recover a session

```sh
tools/agent doctor
tools/agent observe "$pid" --receipt result/run/full.receipt
tools/agent resume
tools/agent gate result/run/full.receipt --gpu
```

Use the PID of an existing check and an optional receipt inside the
checkout. To bind the receipt to the check, have the parent shell running
the gate append `tools/agent identity "$$" >> result/run/full.receipt`
before the check and observe that shell. Until that process ends and
its matching receipt is complete, resume reports an unverified gate.
Older receipts without that line are available only to the standalone
reader. The command starts nothing. A disconnect says nothing about
the process. Verify the host, boot, PID namespace and start time.
Unknown identity means wait and inspect. Compare the start and current
revision, working changes, active checks and any pending review. A
stale or incomplete receipt stays unverified even if the process exited.

The optional reader accepts the existing parallel full-lane receipt
format only. The sibling log has the same stem and a `.log` suffix.
It checks the four-thread lane declaration, process exit, SHA-256,
matching start and finish trees, current checkout, worker identities,
counts, final accounting and package test result. `--gpu` additionally
requires the completed CUDA script arm. The start and completion
messages must occur in order between the gate header and summary,
with matching script counts and concurrency. Read all skipped
assertions and the invocation yourself.

Use one line per receipt field. After the optional process stamp, record
`full lane, four threads, parallel=N` and `tree TREE` with the actual
worker limit and Git tree ID. After the run append `exit CODE`, the
output of `sha256sum` on the sibling log, `tree after TREE` and a final
`worktree equals index` only after checking that equality. The checksum
may name the sibling by basename, path from the checkout or absolute
path. Use a unique process stamp for an observed or campaign gate.
Conflicting identities or lane declarations invalidate the receipt.
For an authorized repeat see [failed campaign gates](campaign.md#retry-a-failed-staged-gate).
The [verification matrix](../../AGENTS.md#verification-matrix)
and [gate procedure](development_workflow.md) remain authoritative.
For a compiler matrix, `tools/agent evidence FILE.tsv 28` compares unique
fixture identities with output rows and the sibling process receipt.
Use the campaign reader for numerical checks. The `survey` mode checks
a claim of clean source against the accompanying diff receipt.

## Close out once

```sh
tools/agent closeout
```

While the context is available, explain what was missed, why the
guidance failed, the smallest preventive change and how the next
session will test it. Choose a lesson, guide, check, ledger or decision
and name its target. A completed review is a proposal. Adopting it
requires the usual authority, evidence and verification. If no change
is warranted, supply a reason. For scripted input use `--no-change
"reason"` or `--answers -` with a JSON object on stdin containing
`miss`, `cause`, `change`, `verify`, `route` and `target`. Answers stay
in local state. Interrupted or incomplete reviews remain pending.
Repeating the command returns the same outcome. A different answer
cannot silently replace the saved one. This command never commits,
pushes, changes permissions or accepts a proposal.

## Optional client bridge

Use `tools/client codex` or `tools/client claude` in place of
`tools/agent` for the same workflow commands. For example, a session
opened from the terminal can continue with `tools/client claude resume`
and finish with `tools/client codex closeout`. These are command adapters
for local use. The bridge maps `SessionStart` to resume and `Stop` or
`SessionEnd` to status. Events never perform the review, and an abrupt
shutdown can omit an event entirely. Keep any native bindings opt-in
and machine-local. No client configuration ships enabled.

[CLAUDE.md](../../CLAUDE.md) contains a single [Claude Code import](https://code.claude.com/docs/en/memory#share-one-file-with-other-coding-tools)
of [AGENTS.md](../../AGENTS.md). This keeps both prompts and the
routing table in one file. At the start of a live comparison check
that the client actually loaded the project instructions. Read
`AGENTS.md` directly if needed and record that fallback. Running
`tools/client claude prepare` tests the repository adapter only.
A live trial must report the actual client capabilities, approvals,
sessions and results separately.

## Check a change to the workflow

Run `python3 -B tools/harness/test_workflow.py -v` and
`python3 -B tools/harness/replay.py` on the staged file set. The tests
include disposable Git fixtures and deliberate omissions. Use
`OCTOPUS_AGENT_CANARY` with a synthetic marker to test public output.
The migration checks below require history through the two baselines
and describe the first move. Reproduce them on the migration revision
when later lessons or ledger entries have changed.

```sh
python3 -B tools/harness/reconcile.py
mkdir -p result
julia --project=. --threads=4 tools/harness/verify.jl > result/protected.tsv
cmp result/protected.tsv tools/harness/protected.tsv
```

The Julia command reads the registered metadata and the rounding
suite's own witnesses in both precisions. If declarations change,
review the difference and regenerate the manifest from this command.
The [audit](../history/audit_agent_harness_2026_12_29.md) records the
first migration and limits of the replay. These checks supplement the
ordinary Julia gate.
