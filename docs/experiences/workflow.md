# Planning, reviews and evidence

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0316 -->
## Mechanics that bit more than once

- `Core.Box` closure captures broke performance or correctness THREE times in
  one campaign (reused variable names, both-branch assignment); the tripwire
  that hunts it earns its keep.
- A docstring is detached by any expression inserted between it and its
  target: the tripwire caught the same mistake twice in two days
  (`_PLACEMENT_PROBE_DOF`, `_LATTICE_BODY_PROBE`). Put new consts ABOVE the
  docstring block.
- Backticks in `git commit -m` are command-substituted by the shell; commit
  messages go through `git commit -F <file>`.
- Test pins must use representable arithmetic: `(1.0 + 1e-9) - 1.0` is not
  1e-9, and `isapprox` at tiny magnitudes fails on the representation error of
  the pin itself.
- A NamedTuple iterates VALUES; iterate `pairs(...)` for key-value loops.
- Generated artifacts are written to a temp file and renamed on success —
  truncating the committed reference before the first of 55 jobs runs leaves a
  partial artifact on any mid-run failure (U24-10).
- Warnings that fire per compile need `maxlog` and a content-keyed `_id`: a
  knob sweep recompiles thousands of times, and a warning that repeats
  thousands of times is silence with extra steps.
- Marker-span deletion scripts overshoot: deleting `LuminosityObserver`
  (2026-08-18) by from-marker-to-marker cuts also swallowed the neighbouring
  `observer_option_schema` stub, two other observers' schemas, and the
  snapshot prepare/discard machinery — and the module still LOADED, because
  Julia only misses a method at call time. After any type-level deletion, run
  a survival probe of the neighbours' surface (their schemas, constructors,
  reports), and recover swallowed text from `git diff`, which still holds it
  verbatim.
- A mutable object built per particle inside a hot loop and handed to a
  non-inlined callee escapes to the heap, one pool allocation per copy: the
  sliced strong beam did this per slice per particle -- 7 x 192 B = 1344 B per
  particle per turn, all but the per-call constants of the weak-strong line's
  1.282 GiB/turn (1344 B x 1,024,000 is the whole figure) and the
  whole reason its thread scaling capped with half of wall in GC (multi-process
  step 1, 2026-09-04). The fix-1 shape again: an isbits carrier, the
  arithmetic untouched, the digest unmoved. Two habits sharpened: divide a
  per-turn allocation by the particle count before reading it (the Phase 0
  record's "1.25 KB" was the decimal reading of the same 1344 B), and check
  the sibling copy of the loop -- the elementwise luminosity path every
  observer and artifact run takes had the same site, and the benchmark
  exercised only the fused copy.
- A refusal's blast radius includes the validation scripts that construct
  what it refuses: the accelerating cavity's single-pass refusal (2026-08-14)
  broke `validation/tracking_backend_consistency.jl` at its two-turn default
  the same day the cavity joined that script's line, and nothing ran the
  script for three weeks -- found 2026-09-04 when multi-process step 1 ran it
  as the matrix's targeted check. Second time for this script (the U14-4
  reference-pair invariant did the same for three days). A targeted check is
  only a check while something runs it; a change to acceptance or rejection
  semantics re-walks the validations, not only the suite.
- A sweep that covers the file you are editing and not its sibling: U3-2
  capped 4 of 12 kick launches (3a395ae); U1-6 updated 8 call sites in
  `pic_cuda.jl` and missed 4 in `gaussian_pic_cuda.jl` (81430eb). Both were
  caught by the full gate, not the edit. Grep the whole `src/` tree for the
  old name or arity (Measured Lesson 12 in `comprehensive_audit.md`).

<!-- L1123 -->
## Process habits that earned their place

- The full-suite gate runs before every PUSH, on the final tree of the batch
  being pushed (owner decision 2026-09-04, superseding "before every commit").
  Measured, on the change that prompted it: the gate is 24.5 minutes of which
  0.8 is setup, so the cost is what it covers and not overhead -- the three
  heaviest testsets (every example script, solver-option effectiveness,
  physics contracts) are 39% of it and are already the ones the fast lane
  skips. A batch of four commits therefore cost four gates and 100 minutes to
  buy per-commit bisectability that a single-owner history rarely spends. The
  trade accepted: an intermediate commit is not individually gated, so a
  bisect can land on one that was never run alone; nothing reaches `origin`
  ungated. The fast lane remains a checkpoint, never a finish line. One
  derived exception since 2026-09-03: a diff that `git diff --name-only` shows
  to be markdown-only (no `.jl`, no `.toml`, no `.yml`, not the registry
  snapshot) finishes with the fast lane on the final tree, because the fast
  lane already runs every docs check the suite has.
- A neighbour audit follows every campaign; each one so far has found and
  fixed a real gap the campaign itself missed.
- A recorded claim can be wrong: the curved-frame solenoid was closed on a
  wrong argument, reopened, and implemented — the withdrawn closure is kept
  readable so the mistake stays visible. Corrections live BESIDE originals,
  never replacing them.
- Decisions outrank stale plans: a phase list written before a decision does
  not override it — check the decision items before implementing a
  predecessor's sub-item.
- One interview per session (owner rule, 2026-12-05): a session asks every
  approval its plan will need -- the handoff's questions, the push after the
  gate, any foreseeable irreversible step -- in one interview at its start,
  then runs to its end without stopping to ask. A question that arises later
  and needs the owner is recorded in `todo.md` or the next handoff and asked
  at the next session's start, while the work it does not block goes on.
  Prompted by the parallel gate's stage-1 session, which stopped twice
  mid-way (the `AGENTS.md` text, the push word). Procedure:
  [`guides/session_handoff.md`](../guides/session_handoff.md).

<!-- L1633 -->
## A subagent inherits its parent's working directory, not its prompt's

The stage 9 neighbour audit's first workflow run (2026-09-16) lost 15 of its
18 agents to the same refusal: the session's shell had been pinned outside
the worktree by one `cd` into the shared checkout's `result/` directory, and
every agent spawned after that inherited the pinned directory. Their prompts
began every command with `cd <worktree> && ...`, and the isolation hook
judged the process's working directory, not the command text, so the prefix
changed nothing; the three agents that recovered were the ones that found
the re-entry tool on their own. The run was stopped, the partial output moved
aside, one ground rule added ("if refused with 'resolved to the shared
checkout', call EnterWorktree once with the worktree path, then continue"),
and the relaunch had zero refusals.

Rules adopted: an orchestrator never changes the shell's directory out of the
worktree, not even for a read-only command on an absolute path (address
outside files by absolute path from inside the worktree); before launching a
workflow it runs one trivial command and checks that it was not refused; a
workflow's ground rules name the recovery tool for the one refusal its agents
can meet, because an agent that cannot run any command produces a report
that says "unchecked" or nothing at all, and a sweep that ran no command is
not coverage.

<!-- L1677 -->
## The workflow's synthesis is code, and a lead's Repro is a command

Two things failed the same way in the stage 9 audit workflow. The
ledger-scribe agent, handed 220 leads with their three verdicts, died twice
with "Prompt is too long"; the ledger was regenerated in minutes by a script
over the workflow's returned result object. And the completeness critic
found eight leads whose Repro field was a pointer to a log column or a
paraphrase of the claim; their L1 skeptics could not run anything and had to
construct a reproduction before judging.

The rules: a workflow returns structured results and the orchestrator
writes the ledger, the coverage table and the totals in code, never through
an agent whose prompt would have to hold everything (the same lesson as the
watchdog-sized reading lists, one level up). And a sweep prompt demands that
Repro be a runnable command or an exact text quote, with the critic
rejecting a lead that has neither; a lead nobody can re-run is a claim, not a
finding.

<!-- L1926 -->
## A fix's neighbours include the walker and the twin that did not change

The 2026-10-18 comprehensive audit found the three largest correctness
defects exactly one step from a closed fix: the strong-strong line compile
never calls the three binding steps (`_bind_apertures`, `_bind_survey`,
`_validate_reference_chain`) the TrackingTask compile gained one by one
(F-4; a cavity in a `StrongStrongTask` line tracks `ds_turn = NaN`, max|dz|
0.199 at sigma_z 1e-2); the F16 closure added the survey z-shift to `_rf_kick`
BELOW the older `iszero(strength) && return`, so a switched-off cavity drops
its slip share (F-91, nu_s off by 31 % and 63 %); the `BeamLine` probe walk
never reached the `LineEntry` arm the 2026-10-18 batch taught the aperture
walk (F-75). Each fix had a neighbour audit that re-read the file it changed
and not the twin that consumes the same object. Re-walk the other task type,
the other container form and the early returns above the new branch.

A static blast-radius scan is a neighbour too, and it misses what only a run reaches. API migration
stage 6 changed two things with wide probe sets: a voltage-only cavity became a form that constructs
and takes its reference at compile, and every run artifact gained a group. The stage's grep for the old
behaviour's pins found the literal spellings; six pins in four testsets survived it, one asserting the
old construction-time refusal and five asserting an artifact's group list, three of those through a
helper (`group_names(f)`) a literal pattern cannot see. They surfaced one per `only=` run, each costing
an hour or two, because the earlier runs had aborted before reaching them. Before the first run after a
change of acceptance or of a product's shape, scan for the OLD fact (the refused spelling, the old
list) through helpers and bindings as well as literals, and run the files that hold the probes first.

<!-- L2047 -->
## Two fixes that are each green alone can leave a seam between them

The 2026-10-19 fix batch's units R (one loss record per strong-strong beam,
`/losses/beam_<i>`) and S (the artifact's `/losses` under the replay rule)
each passed their regression tests on their own branch; merged, S's merge read
the earlier rows from `/losses` while R wrote `/losses/beam_1`, and the
prepare's new aperture check did not know the per-beam layout. Neither unit's
tests could see it. When two units touch one function, the integration is a
unit of its own: read both diffs against each other before the merge, write
the joined behaviour's test (block 3d of unit R's testset), and run both
units' tests on the merged tree, not one after the other on their branches.

<!-- L2059 -->
## A same-anchor merge can take a shared `end` as context

Two branches that each append a testset at the same place conflict as two
insertions whose last line, `end`, git treats as common context; keeping both
sides verbatim leaves the first testset unclosed. `Meta.parseall` returned no
`:error` for the file, because a premature end of input is an `:incomplete`
expression, and the stage runner's cut by title exposed it as a `ParseError`
at 0.0 s. Check for `:incomplete` as well as `:error` after every hand-resolved
conflict in a test file, and treat the title cut as the structural tripwire it
is.

<!-- L2158 -->
## Two units that raise one ratchet add; measure the sum on the merged tree

Units A and C each raised the element-parameter effectiveness floor from 530 (to
542 and 537) by independent repairs; the merge conflicted on the number and the
right value was neither: 549, measured on the merged tree, because the two sets of
newly checked parameters were disjoint. A ratchet resolved by taking the larger
side would have passed and under-asserted. Resolve a numeric conflict by running
the measurement on the result of the merge, never by choosing a side.

<!-- L2245 -->
## Never edit a running shell script

Bash reads a script incrementally by byte offset. The verify scripts of batch 3 were
edited (an override for the red worktree, another for the runner) while three runs were
inside their `julia` line; when the child exited, bash resumed mid-line in the edited file
and executed a fragment (`--threads=4: command not found`, `stage3_run_testsets.jl:
Permission denied`), leaving exit codes 126 and 127 after the runner's own `TESTSETS-DONE`
marker. The verdict lines and the restore steps survived; the exit codes did not. A script
in use is frozen: write the new behaviour to a new file and switch the next launch to it.

<!-- L2313 -->
## A status banner is a dated claim

"Written before the implementation", "remains future work", "question 3 remains open", "does not exist
yet", "remains design only": the 2026-10-18 audit's documentation-drift row (F-208, F-230 to F-242) was
mostly banners true the day they were written and false by the audit, none saying when it was written or
what would retire it. Fix batch 4a made each a dated statement naming what landed and the record that
holds the measurement; a banner that cannot name its retirement condition is a pointer to a `todo.md`
row, or it is not written. Its sibling: a count the suite derives (heavyweight sections, findings, Major
rows) is stated by its derivation or dropped -- three hand-copied counts disagreed with the tree by two
to four, and two had been copied from each other.

<!-- L2324 -->
## The suite pins documentation text: grep before the sweep, change pin and text together

Batch 4a's fast lane went red once, at a testset of batch 3b's unit H that pins two formula strings of
the conventions note: a sweep unit had corrected the symbol in exactly those strings (the kernel's field
`b`, not the curvature `h`), and the pin, written days earlier from the note's own text, still said `h`.
Fourteen suite sites read a document and `occursin` its sentences. A documentation change is therefore a
coupled change whenever a pin exists: grep `test/runtests.jl` for every `read(joinpath(` of the file and
for the strings you touch, and change the pin and the text in one commit (batch 4b's unit TR did, D18).
The static check that found no second collision -- every pin re-evaluated against the edited tree -- is
the five-line script a sweep runs before its gate, not after.

<!-- L2586 -->
## A gate-record commit message is filled from the log

The shard option batch's gate record (`78a7d47`, 2026-11-23) reached `origin`
with its body still a template: `(TIP)`, `NATIVE_LINE` and `AVX2_LINE` stand
where the tree and the two arms' summary lines belong, while the record it
announces ([`history/multi_process_shard_option_2026_11_23.md`](../history/multi_process_shard_option_2026_11_23.md),
section 6) holds every number. The gate-record commit one batch earlier
(`d89dee0`) was filled in; the in-memory artifact batch's addendum (`1194818`,
2026-11-04) misstated its lane clock and was corrected beside it in the next
commit. Both have the shape of a predicted number entering a pin without its
brackets ("A floor's kappa belongs to the quantity the floor bounds", above):
the message was written before the measurement it names existed, and nothing
read it back. Found 2026-11-24 by the ledger touch, which read the commit
messages for the gates they name. The message cannot be amended (history is
not rewritten), so the correction sits beside it, in the multi-process row of
`todo.md` and here.

Rule: a gate-record commit's message is written AFTER the gate from the log's
own lines (exit code, summaries, failures, clocks), never from a template to
be filled later; `git log -1 --format=%B` is read back for placeholders and
against the record's gate section before the push; and a message that went
out wrong is corrected beside it in the next commit that touches the ledger,
as a frozen record would be.

<!-- L3238 -->
## Bulk evidence is regenerable; the repository keeps the manifest

Stage 0 of the API migration (2026-12-01) first committed 212 evidence files,
41 MB of them binary run archives of coordinate bytes, because the rule "the
numbers behind a claim land with the claim" was applied without a size
judgement; the largest earlier evidence directory was 8 MB, and a binary
archive stays in the history forever. The owner's ruling the same day: the
archives are campaign data, not Octopus. The frozen revision plus the
committed drivers regenerate them (the review's phase 2 reproduced the
archived digests bit for bit), so they live in the git-ignored
`result/evidence_store/`, verified by the committed per-member manifest, and
the repository keeps the record, the manifest, the summaries and the small
receipts. **How to apply:** before committing an evidence directory, list its
size by group; anything large and regenerable goes to the store with a
manifest beside the record; a reader verifies the store against the manifest
before trusting an archive, and a record that cites an archive says where it
lives.

<!-- L3286 -->
## A census is a snapshot of one tree; the edits it drives must land on that tree

API migration stage 7 (2026-12-03) built its `sigma` round-trip table from a static census of every call
site, then edited the test suite for another item (the Machine-taking task forms) before the table drove the
mover. The census had been taken forty minutes earlier; the test edits added eighteen net lines to
`test/suite/legacy.jl` above most of the sites, and the mover, addressing calls by `file:line`, found no
`sigma` keyword at 109 of them (and, once it searched forward for nested calls, would have claimed the wrong
ones). Nothing was moved: the dry run is what showed it, and its skip count was the tripwire. The census was
retaken on the tree as it stood and the table rebuilt before the apply.

How to apply: a table that names lines is valid for the tree it was computed on and no other; re-derive it
after any edit of the files it names, however unrelated, and make the mover refuse (not guess) when a line
holds no call of the expected shape. Keep the dry run between the table and the apply, and read its skip
count as a verdict on the table, not on the sites.

<!-- L3329 -->
## A mover's report is derived from the edits it made, not from the decisions it took

Stage 7's `sigma` mover decided per census statement and reported one line per decision; its first
application also rewrote a call the report never named, a `sigma`-beside-`emit` refusal probe that fell
between one statement's census line and the next because rows of the untouched class were no boundary, and
the result (`emit = ..., emit = ...`) would not even have parsed. The dry run was clean by construction, since
it printed the decisions. The discrepancy showed in the kept list, which lacked a row the table held; the
plain-copy backup taken before the apply made the undo a file copy.

How to apply: let a rewriting tool report every edit from the edit list itself (file, line, old text, new
text), never from the plan that produced it; bound a statement by every census line of the file, the
untouched classes included; take a copy of each file before applying, outside git, so an undo needs no
history command; and diff the first and second application against each other when a tool is corrected
mid-batch, so the record can say the two differ in the one repaired site alone.

<!-- L3572 -->
## A carried audit item is re-measured on today's tree before it is worked

Plan step 4 (2026-12-06, record [`history/hygiene_batch_2026_12_06.md`](../history/hygiene_batch_2026_12_06.md))
worked items the 2026-10-18 audit and its fix batches had priced six to seven weeks earlier. Two were
already fixed by campaigns that never named the row: the crab-noise driver's exit status (`21d2cc2`,
two days after the audit) and the knob-valued `ref_tilt` (`72ecc84`, the MAD-X translator, which needed
live geometry knobs). Every count the ledger carried had drifted upward: five hand-written registry
restores were eight, fifteen hand-encoded deposit ids were eighteen, three spectral mesh copies were
six. Each unit found it by probing or parsing the current tree first; none was surprised mid-fix.
**How to apply:** a carried item starts with its probe on today's tree (a green probe is the closure,
with the commit that fixed it named), and an item that names a count of sites is re-counted through
the parser before it is worked; a campaign that fixes a defect it did not set out to fix names the row
in its record.

<!-- L3586 -->
## A shared rule decided before a fan-out still needs its mechanism decided

The 2026-12-05 lesson ("Units removing spellings in parallel decide the stored form each their own
way") was applied: the coordinator wrote the owner's rule (refuse every stored key of a removed
spelling, on every route) into every brief. It was not enough. Unit B2 built one table that every
route reads; unit B1, removing the PTC cavities' `beta0` at the same time, gave its kinds four guards
of their own and a compile check, each correct. Merged, the tree held two mechanisms for one rule
until the integration folded B1's rows into B2's table (`b89cbb6`), and the review then found the
asymmetry the fold left in the runtime constructors (R1-10). **How to apply:** when two units will
enforce one rule, the brief names the mechanism too (here: "register your key in the one table"), or
the units are sequenced so the second builds on the first's source.

<!-- L3651 -->
## An agent worktree starts at the remote's main, not at the commit the brief names

Plan step 5 (2026-12-06) landed its stage A as a local commit (`552e3a0`) and then started two units in
agent worktrees whose briefs said "your base is 552e3a0". Both worktrees were created at `a637957`,
`origin/main`: the tooling branches from the remote's default branch, not from the coordinator's local
HEAD. Unit N1 applied stage A to its working tree as a diff; unit N2 fast-forwarded its own branch; both
said so, and the coordinator integrated each as its diff over `552e3a0`. **How to apply:** a brief that
names an unpushed base also says how to reach it (`git diff a637957 <base> | git apply`, or the patch
file), every unit checks `git rev-parse HEAD` first, and the coordinator integrates `git diff <base>`,
never `git diff HEAD`.

<!-- L3950 -->
## A record's "taken" is checked against the code before the owner approves it

Plan step 7's record said two lines' solvers were "compared after resolution (R2-10)"; the owner kept it "as
taken" at plan step 8's interview. The code compared them before resolution: R2-10's fix had changed only a
message, the comparison after resolution being a reviewer's optional suggestion (unit SS, plan step 8). The owner
had approved a behaviour that did not exist; it was implemented as approved. **How to apply:** a question that
tells the owner something is already done quotes the commit and the test that show it; when a record's claim and
the code disagree, the record is corrected beside it and the owner's approved reading is what gets built.

Second instance (plan step 9, 2026-12-08): the coordinator's own design addendum said a lock refusal "reaches every
rank by the prepare's existing collective"; the review found no such collective (`prepare_run_artifact!` returns at
once on the other ranks). A design note's sentence about code that already exists is a claim like a record's, and is
read against the code before it is committed; corrected beside it, the hazard ledgered.

Third instance (plan step 9's part (c), 2026-12-09): the coordinator's addendum (v) said a CUDA beam is the CPU beam
of its seed and stream "(F-189)"; unit BR measured that it holds only without the coupling, dispersion and offset
maps, which run on the device (a `beam_core` testset already said so). A cited audit id is a claim about the code
too; the addendum's "as landed" note corrects it.

<!-- L4055 -->
## An evidence directory is a document: its index marker lands in the same commit

The rounding triage committed its evidence directory before its gate (so the gate would cover the `.jl` probes in it)
and started the gate; `core.jl`'s index tripwire walks every file under `docs/` and requires a link or an
`indexed-wholesale` marker in `docs/README.md`, and the commit had neither. The coordinator caught it three minutes
in and restarted on a tree with the marker, which cost the minutes, not a red gate. **How to apply:** a commit that
adds any file under `docs/` adds its index entry or the directory's marker in the same commit, and "Architecture
integrity" runs extracted on that tree before the gate.

<!-- L4729 -->
## A "recorded" baseline is a file someone can open

The faces' offset session's handoff named the crab-noise example and validation as the turn-value redesign's bitwise
preservation baseline and said "the crab-noise baseline's digests are recorded". The turn-value note's survey (the
session of 2026-12-13, record [`history/turn_modulation_redesign_note_2026_12_13.md`](../history/turn_modulation_redesign_note_2026_12_13.md))
looked for them: `validation/crab_cavity_noise_response.jl` computes its FNV digests at run time and compares within
the run, the example's suite lane runs the script with no digest check, and the only committed bitwise digests of
modulated runs were the API migration preservation instrument's white-noise fixtures. A redesign started on the
handoff's word would have had nothing to compare its pink, table and spectral runs against once the old code was
gone. **How to apply:** before a plan names a baseline, open the committed file of its numbers and the harness that
regenerates them; a check computed and compared inside one run is a property test, not a baseline. If the file does
not exist, recording it on the tree before the change is the plan's first stage.

<!-- L5258 -->
## A shell can miss a running SSH agent (2026-12-26)

During [delivery of the artifact and MPI batch](../history/numerical_validation_plan_2026_12_26.md)
the shell lacked both SSH agent variables. The owner already had a running
agent. Its PID identifies the process, while SSH connects through
`SSH_AUTH_SOCK`. Verify the owner's socket against the configured public
key and check the remote tip with `git ls-remote`. Agent PIDs and socket
paths can change between sessions.

<!-- L5480 -->
## Pin a CI watch to the delivered commit (2026-12-28)

The [Gaussian study](../history/gaussian_accuracy_speed_plan_2026_12_28.md)
begins with a local handoff above the beam campaign. The running
[CI 558](https://github.com/xud929/Octopus.jl/actions/runs/52364494131)
belongs to the push of `377fe2e1`. Follow its run ID and delivered SHA
across a session boundary. Verify the MPI verdicts and the join separately.
A partial set of successful shards cannot certify the push.
