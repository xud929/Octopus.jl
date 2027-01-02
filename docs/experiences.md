# Experiences

The recurring lessons this project has paid for, distilled from the completed
work now frozen in
[`history/todo_ledger_archive.md`](history/todo_ledger_archive.md) and the
audit records beside it. AGENTS.md states the working rules; this file is the
evidence base — each lesson names the incidents that taught it, so a future
session can weigh the rule against what actually happened. When new work
teaches something reusable, it lands here (dated), and the full record goes to
`history/`. A number quoted in a lesson with no record pointer beside it was
measured in that session's scratch and is recorded only here (stated
2026-10-22, comprehensive audit F-235, U55-7).

## How to use the lessons

Read the [standing decisions](experiences/decisions.md) and check the
[pending choices](decisions.md) before acting on an older plan.
[Process habits](experiences/workflow.md#process-habits-that-earned-their-place)
cover one interview at startup, the neighbour audit and the gate before
push. Keep corrections beside their original evidence.

Use every matching task below and add the topics for the components
you touch. The exact task names, required guides, permissions and checks
come from [AGENTS.md](../AGENTS.md). See the [terminal guide](guides/agent_workflow.md)
for preparation, lookup, recovery and closeout. A missing route calls for
a [search by symbol and task](history/harness_field_trial_2026_12_30.md#what-was-measured-in-preparation) in these files.

| Topic | Task phrase | Also read when working on |
|---|---|---|
| [Test design and coverage](experiences/checks.md) | Audit, Diagnose, Benchmark, scientific validation, contract or analysis | coverage, refusal paths or proof of effectiveness |
| [Measurements and controls](experiences/benchmark.md) | Benchmark | timing, allocation or source provenance |
| [Gaussian beam–beam tracking](experiences/gaussian.md) | component | weak–strong tracking, Gaussian fields or shared kick code |
| [Metadata, defaults and options](experiences/configuration.md) | solver, an element, documentation | metadata, constructor defaults or public options |
| [External codes and lattice translation](experiences/interoperability.md) | component | foreign reference data and converters |
| [Planning, reviews and evidence](experiences/workflow.md) | Understand, Start, Audit, documentation, Finish | coordination, migrations and evidence |
| [MPI ranks, collectives and schedules](experiences/mpi.md) | component | distributed execution and collectives |
| [GPU kernels and backend checks](experiences/cuda.md) | CUDA-reachable | kernel launches, device conversion or GPU parity |
| [Error scales and reference arithmetic](experiences/precision.md) | scientific validation | tolerances or changed numerical formulas |
| [Optics, dispersion and conditioning](experiences/optics.md) | component | Twiss, stability or linear analysis |
| [Dispatch, inference and allocation](experiences/julia.md) | tracking method, concurrent code | dispatch, allocations and caches |
| [Test drivers and gate accounting](experiences/gates.md) | Finish, Start | suite infrastructure, CI or interpreting logs |
| [RNG keys, claims and test isolation](experiences/rng.md) | component | stream IDs, random draws or seeding |
| [Run artifacts, admission and observers](experiences/artifacts.md) | Run an example, modify an example | files, loss recording or observer state |
| [Beam state and ownership](experiences/beam.md) | component | particle storage, labels, loss and ownership |
| [Public names, migrations and snapshots](experiences/api.md) | documentation | removals, serialization and compatibility |
| [Turn values, references and live inputs](experiences/turns.md) | component | turn-dependent values, live knobs or reference changes |
| [Processes, locks and recovery](experiences/recovery.md) | Start | interruption, process identity and locks |
| [Field solvers, caches and mesh](experiences/solvers.md) | solver | mesh, field or cache comparisons |
| [Magnet kernels and derivatives](experiences/magnets.md) | component | bends, fringe fields and automatic differentiation |
| [Rounding declarations and witnesses](experiences/rounding.md) | component | declarations, precision guards and exact-reference witnesses |
| [Standing decisions and reopening conditions](experiences/decisions.md) | all | scope, adopted rules and explicit reopening triggers |

## Following an old reference

Use `tools/agent find "A check must be able to fail"`, an old heading
fragment, or a symbol. Each original section carries a stable L number
from its opening line at `9276e119`. For a historical line citation use
`git show <audited-commit>:docs/experiences.md | nl -ba` first. For
“above” or “below” across topics, use that order. Recheck a lesson
when its assumptions change. Keep a replacement link on superseded
advice. Age alone says nothing about validity.

## Recovery needs the identity of the run (2026-12-29)

A successful log in the expected location can belong to an earlier
process. The [workflow review](history/audit_agent_harness_2026_12_29.md)
also found a source edit that ordinary Git status hid. Match the process
identity as well as the tree and log, and refuse a coverage claim when
Git suppresses file checks. Test a [stale receipt](history/campaign_orchestration_2026_12_30.md#proposed-acceptance-checks)
with a live, unrelated process and repeat after that process exits.

## Losses and empty comparisons (2026-12-30)

The [survival trial](history/audit_survival_2026_12_30.md) corrected the
aperture attribution in [L4472](experiences/rounding.md#small-lessons-of-the-rounding-simplification-batchs-first-session).
Trace the first nonfinite exit by particle and turn before assigning a
cause. Count particle IDs separately from NaN coordinates. Check a
placed assembly as well as its magnets. Opposite kicks can cancel at
the exit. A reference comparison requires the same nonempty survivor
set at both precisions. Skipping every nonfinite pair once produced a
zero gap without comparing any surviving particle.

## A later task can invalidate an earlier result (2026-12-30)

In the [campaign trial](history/audit_campaign_2026_12_30.md), the
first check required a file to be absent. The second task created it.
Each passed in its own workspace. Rerun every completion predicate on
the assembled candidate, including the ledger and history changes.
Keep the process identity of the actual verifier when a monitor is
interrupted. A worker session remains spent even when its verifier
fails. See [recovery and delivery](guides/campaign.md#recovery-and-delivery).

## Distinguish the coordinator from the workers (2026-12-30)

The [campaign trial](history/audit_campaign_2026_12_30.md) used two
sequential worker processes. The owner wants to start in one chat and
delegate independent jobs to subagents. Count queue owners separately
from workers. Record actual overlap, each attempt's identity and the
one writer that integrated the results when testing
[delegation](history/chat_campaign_start_2026_12_30.md).

## A reserved job can outlive its monitor (2026-12-30)

The [first coordinator](history/audit_chat_transfer_2026_12_30.md)
interrupted its status poller while two native reviewers continued.
Persist the assignment before launch and reconcile its client identity
before acting on a retry. Measure overlap with the agents' actual work
intervals. Keep one writer across the entire transfer and rerun earlier
conditions on each combined commit.

## A failed gate needs its own evidence (2026-12-30)

The [recovery trial](history/audit_chat_recovery_2026_12_30.md)
found that an exited parent and a nonzero status could accompany a
passing log. Require a matching failure before replacing a binding.
Compare every process field and worker limit, and check CUDA messages
inside the gate in execution order. Keep the old files, record their
digests and replace only the binding the operator reviewed. Exercise a
second request after a competing writer has already won.

## Verify what crosses a session boundary (2026-12-30)

The [third coordinator](history/audit_chat_audit_2026_12_30.md)
reused a closed review from a different task in a disposable checkout.
A second check also changed a log that the first check had already
hashed. Both checks ran, yet the receipt was stale at issue. Tie a
review to a fresh session, its base and its task. Verify earlier
receipts before claiming work and compare every log again after the
last check. If a verifier started and its outcome is missing,
preserve the claim for reconciliation.

## Recover the same coordinator when the client stops (2026-12-30)

In the [live three-session trial](history/audit_chat_delivery_2026_12_30.md)
the client stopped during the final review. Its thread, task claim and
two review assignments were still identifiable. Continue that thread
when the owner permits recovery. Compare the actual sessions with the
queue events before counting a launch. A returned ticket alone cannot
establish that another session started.

## Recover between verifiers as well as during them (2026-12-30)

An interruption after one successful check left only its process
identity on disk. A retry that stopped before launching the next
check even showed the preceding failure's process. The
[deployment audit](history/audit_deploy_plan_2026_12_30.md) reproduced
both. Record the candidate and each verified result before starting
another check. On recovery, match the commit and re-read the logs
before using the saved results. A registered process with no exit
still needs investigation. Derive the order of completed work from
its actual transfers when the remaining priorities can change.

## Exercise the same output channel as the reader (2026-12-30)

A development run captured both streams in one file, while the
[transfer verifier](history/audit_deploy_output_2026_12_30.md)
captured stdout alone. The tests passed but the queue correctly
refused the empty receipt. Exercise a real subprocess with the
consumer's stream separation and check failure as well as success.

## A job can predate its reported attempt (2026-12-30)

In [CI 552](history/audit_deploy_ci_2026_12_30.md#live-observations),
GitHub returned six shard jobs as attempt 2. Each started three days
before the new join. Compare the job times with the attempt start,
and match the uploaded artifact IDs and digests to the join downloads.
Inspect the MPI launcher rows and the final accounting verdict.
The join prints timings even when it later reports missing units.
Preserve every observation when the watch changes hands.

## Check each particle and pair the same draws (2026-12-30)

The [fixture replay](history/audit_deploy_streams_2026_12_30.md)
gave trial two the first trial’s draws for three of four particles.
The fourth still moved enough to pass the maximum-motion check.
Trace the uniforms as well as the IDs. Julia’s histogram uses the
low 52 bits of a random word and the normal sampler uses the upper
52 with a half-bin offset. Replaying the wrong conversion predicted
the wrong motion despite using the right stream. For storage comparisons,
replay each assigned stream on the other storage and compare the
continued rows too. A saved memory image can agree with its own live
rows while leaving the independent file writer untested.

## Copy a task across a cache miss (2026-12-30)

The [generator audit](history/audit_deploy_generator_2026_12_30.md)
found that two tasks gave identical kicks and had separate iterator
states while each appeared to own the same declaration. A static gain
change rebuilt the copy’s line. Only then did it lose its position.
Check the declaration in the spec, the bare input in the cached plan
and the key in the committed table. Reverse which task runs first
and verify the actual plan replacement. A refused call must leave
the owner able to advance, including through its delayed history.

## Read the remedy separately from the loss pass (2026-12-30)

In the [rectangular bend sweep](history/audit_deploy_step_2026_12_30.md)
the old 1 m rule lost the probe on pass 3 and recommended 14 steps.
A timing label gave 3 as the recommendation. Read both fields from
the warning, then track the candidates independently. Under the
0.1 m rule 62 steps first kept the probe through pass 30, but it
crossed on pass 31. Check at least one pass beyond the window.
A fresh logger per compile distinguishes silence from an earlier
warning consuming the same logger's message allowance.

## Compare the two revisions that bracket the change (2026-12-30)

The [step-9 replay](history/audit_deploy_migration_2026_12_30.md)
found the same three luminosity values on the frozen and current
Float64 runs, while seven moment values and the final particle
digest differed. The initial particles matched. Compare the parent
and the first writer of the new fields, then try later versions.
Even the next lock receipt added a field with the value `"nothing"`.
Keep the old probe position in the comparison when adding the new
channel position. Change a single unrelated value in each window
to make sure the reader reaches it.

## Retire release authority on the reviewed tree (2026-12-30)

The [deployment trial](history/audit_deploy_release_2026_12_30.md)
needed an approved base to run its worker and an awaiting handoff
after delivery. Editing the status after the gate changes the tested
tree. Put that transition in the operator's plan and recheck it with
the assembled change. A crash after Git applies the patch must be
recoverable with the outgoing status. Keep the worker unable to
write the handoff.

## An older summary can follow a newer job status (2026-12-31)

The [CI 566 watch](history/audit_deploy_delivery_2026_12_31.md#ci-observation) received a
queued summary with an earlier update time after seeing active
jobs. The job IDs and attempt were unchanged. Keep the observations,
match the delivered SHA, and inspect the completed logs and join.
A stale summary cannot authorize another run.

## Check what survives the next session (2026-12-31)

The [OCT-LOOP planning review](history/oct_loop_plan_2026_12_31.md#why-this-order)
found that a completed local review can coexist with no committed
lesson. Verify what a fresh checkout can recover from the task's
commit, including the evidence and how to repeat the check. Keep the
startup instructions in the handoff so the next coordinator can
work without access to the conversation that chose the plan.

## Put startup requests in the routing table (2026-12-31)

The [startup check](history/startup_requests_2026_12_31.md) found
that the guide described a handoff prompt that the task reader could
not resolve. Put stable requests in the root routing table so a new
handoff can replace the plan without losing the entry points. Verify
each request reaches its intended guide and still respects approval.

## Test a limit with enough eligible work to reach it (2026-12-31)

The [scheduler review](history/audit_todo_schedule_2026_12_31.md)
found that requesting nine sessions for two tasks exercised both
the plan length and the old ceiling. The refusal could survive either
rule. Freeze a nine-task plan, test one session above its size, and
check what the recovered schedule selects for the ninth round with
and without a lower owner limit.

## Check multiplicity before reducing a report (2026-12-31)

In the [shard review](history/audit_todo_shard_header_2026_12_31.md)
a diagnostic header disappeared under a later full header. Both
joins saw exactly one file per shard. Duplicate settings disappeared
the same way when converted to dictionaries. Keep the writer's
cardinality and ordering checks at the reader. Change one row in
a valid report with a matching digest and require a specific refusal
through every join mode.

## Pair repeat observations by window (2026-12-31)

The [migration reader](history/audit_todo_migration_repeats_2026_12_31.md)
accepted a one-step change in either repeat while the primary record
and final coordinates matched. A split execution reached the same
endpoint as a whole run but saved only turns 1 and 2. Compare the two
split suffixes directly, and test the whole run separately. A suffix
can prove a difference even when it cannot supply a whole-run noise
floor. Report how many windows each side actually saved.

## Count the returned beams before pairing them (2026-12-31)

The [migration driver](history/audit_todo_migration_arity_2026_12_31.md)
counted the source lattices before execution. Its return check then
accepted an empty tuple because `zip` yielded no pairs. Check the
result's length independently, then compare each object in order.
Try a wrong count with a wrong first object to prove which check ran
first. An equal-valued copy at the right length tests identity.

## Count surviving claims after a range refusal (2026-12-31)

The [fixture review](history/audit_todo_fixture_range_2026_12_31.md)
found that a second lookup could correctly report exhaustion while
the first histogram trial still owned the last ID. Moving the counter
two places higher made both trials pass on IDs 1 and 2. Widen the
initial offset and the successor before adding, check the entire
group and keep the registry locked through the claims. Test a
successful exact fit beside a one-short request. Read the counter,
holder classes and actual receipts on both sides. Include a positive
wrapped result as well as zero.

## Keep a placement change independent of a strength edit (2027-01-01)

In the [thick magnet review](history/audit_todo_magnet_strengths_2027_01_01.md)
a fixed offset of 0.1 mm and a one-row table with the same offset
gave different kicks. Rebuilding the moving body folded a stored
`k1s` into `ks[2]`. The static path never read the name.
Before accepting a post-construction write, check what the
numeric map and the live binding each read. Compare both with a
fresh numeric map at the same offset. A rejected write must leave
the cached task usable. Test thin magnets separately because they
read integrated names again when they compile.

## A promoted field can change the survey input (2027-01-01)

In the [thin cavity review](history/audit_todo_dual_cavities_2027_01_01.md)
a strength derivative made the default length a dual number with
zero partials. The bare kick worked. The task failed while counting
accelerating cavities, even on a line with only a ring cavity.
Change just the stored length to a plain number to isolate that
conversion. Check the same arc on the spec and compiled map.
Before extracting a value for a fixed survey, seed the length
itself and try a nested dual with zero outer partials. A silent
conversion would lose the derivative of the RF slip distance.

## Check when a typed expression runs (2027-01-01)

The [suite RNG review](history/audit_todo_typed_rng_2027_01_01.md)
found the same outer `::` on a global binding and a method with a
return type. Only the binding consumed a draw when Julia loaded the
file. Peel the signature down to its call before treating an assignment
as a method. Check the next RNG state in a fresh module for each
form. Include a stored closure and the same closure called immediately.
A macro's last argument can also be a definition while an earlier
argument draws. Inspect each argument separately.

## Date a missing observation by its writer (2027-01-01)

Two writers saved the same primary `turn_modulation` group. Only
one saved repeat observations. In the [migration comparison](history/audit_todo_migration_format_2027_01_01.md),
removing both repeat outputs from that writer left exactly the
keys of a genuine older control. Check the driver digest in the
rank's environment and match the request to the record before
allowing missing observations. Repeat the deletion on the device
archive alone. Two intact comparison inputs can hide a damaged
archive even when the endpoint floor is zero.

## A draw check cannot establish matching precision (2027-01-01)

The [CUDA precision review](history/audit_todo_cuda_precision_preflight_2027_01_01.md)
replayed a Float64 noisy RF cavity on Float16 coordinates. An older
build failed at device compilation. This one changed two momenta.
The bare call uses the nominal map, which draws nothing. Check the
map's type independently of the draw type and stop a matched control
at the planner to prove where a refusal occurs. Try an empty beam
too. A strong beam can reset its stored luminosity without ever
launching a kernel.

## Replay the enclosing validator as well as its comparisons (2027-01-01)

The [Float16 damping review](history/audit_todo_float16_damping_2027_01_01.md)
found three negative values on every revision. The old validator
nevertheless rejected the triple after checking the finiteness of
several tuples of different lengths. Restoring that one function
reproduced the failure on the current source. Test the isolated
predicate, the full validator and the public compile in the same
process. Try both zero and a positive middle entry between negative
values. The old validator correctly rejected zero there and silently
accepted the positive value. The retired `sigma` keyword would have
stopped at its own error before reaching the validator.

## Count local particles before comparing coordinates (2027-01-01)

The [migration reader](history/audit_todo_migration_coordinates_2027_01_01.md)
reported an exact match for two sets of six empty arrays when both
records described 257 particles. The file digests matched. On two MPI
ranks the same beam occupied 128 and 129 slots, of which 117 and 119
were live. Check each component against the local slot count saved
for that beam and endpoint. A genuinely empty shard has six zero
lengths. To exercise the count check, refresh every matching digest
after shortening a single vector. Try the archive alone too. A device
floor can affect the verdict even when the two compared files are intact.

## Record the exit state of an inherited task (2027-01-01)

Two reports recorded `Open` under `State on entry` and described
the closure in prose. The [ledger check](history/todo_precision_closures_2027_01_01.md)
could recover neither item. Under `## Ledger archive`, use the
`Item | State` header with `Closed` in the row. Stage the report
before running `Records.test_declarations_and_item_coverage` so the
reader sees it with the matching removal from the live ledger.

## Replay a retired threshold on the last reader that used it (2027-01-01)

The [translated bend check](history/audit_todo_translator_dipole_2027_01_01.md)
found a row still named for a 0.1% mismatch after the reader had
dropped that cutoff. The former reader divided in the magnet's
precision and compared with a Float64 constant. Even when the
stored fields differed by exactly one part in a thousand, Float32
rounded the ratio above that constant. Choose exactly representable
fields, check the side by cross multiplication and step one float
each way. Replay the old decision at its last revision. On the
current tree check the judged turns, survivors and reference
directly. An empty list of special declarations alone cannot
establish that the reader made a comparison.

## Check the method before assigning its stream (2027-01-01)

The [radiation review](history/audit_todo_radiation_method_2027_01_01.md)
found that a runtime check for unsupported maps could never stop a
stream claim. With an integer, conversion failed before the check.
With a different map, lookup failed first. Both the friendly constructor
and the raw spec had already claimed their IDs. A derived placement
could claim a third one. Test each route with an unrelated holder
immediately ahead of the counter, then inspect both holders and the
next assignment. Keep omission, a stored `nothing` and an explicit
compile argument separate. Only the first two select the default.

## Count type evaluations separately from statements (2027-01-01)

In the [signature review](history/audit_todo_rng_signature_2027_01_01.md)
one positional type contained a single `rand()`. Defining the method
used one draw. Adding a second argument with a default raised that
count to two. Making the second argument a keyword raised it to
three. The default itself drew only on invocation. Match the RNG
and task seed against a sequence of known states at both boundaries.
Count the scanner’s reports separately. One statement can evaluate
a type several times and still warrant one diagnostic.

## Read the numbers in a migration message (2027-01-01)

The [radiation size review](history/audit_todo_radiation_hint_2027_01_01.md)
found that a refusal named the correct replacement and printed
`(Inf, 0.0, 3.0)` for three representable emittances. Parse the
suggested numbers and compare them with the quotient evaluated
in wider arithmetic. Equal size and beta give a simple reference.
Move beta one float each way to catch a shortcut that echoes the
size. Check the placement’s own beta separately when an override
is present.

## Recheck the tasks actually released (2027-01-01)

The [fourth delivery](history/todo_delivery_4_2027_01_01.md) had
four proposals and three completed rounds. The assembly check tried
to open a verifier for the time-deferred task. Derive the list and
order from verified releases. Reconcile it with the frozen plan and
require an explicit disposition for every task left over. Test the
reader with a shorter successful sequence and a missing release
that has no deferral. The first is valid. The second must fail.

## Reconsider significance when the next batch starts (2027-01-01)

All three tasks of [delivery 4](history/todo_delivery_4_2027_01_01.md)
came from reviews during the campaign. The next handoff then proposed
a deferred discovery first because it had run out of time. Assess each
finding against the entire eligible ledger before giving it a place
in a later batch. Preserve the opening IDs and price a verifiable step
of the strongest objective before choosing a shorter task.
The [Stage 1 record](history/todo_prioritization_2027_01_01.md) shows
how to reproduce the time split and check both prompt routes.

## Forgiving roundoff can hide a real derivative (2027-01-02)

In the [cavity chain review](history/audit_todo_dual_chain_2027_01_02.md)
two energies agreed while their derivatives did not. The check was the
only place that saw both numbers. Move one finite step along the seed
and ask whether the numeric check still accepts the line before taking
the value of a dual.

Three rules then tried to excuse the roundoff of a derivative that
cancels, by its terms, by 16 units of their roundoff, and by a running
error bound. [Each accepted a derivative that was wrong](history/audit_todo_chain_rule_2027_01_02.md)
by 17% to 99.9%. A seed in seconds multiplies the terms by `2 pi f`, and
their roundoff then exceeds the real derivative. A refusal with a remedy
that works costs the user one edit. A false acceptance costs the result.
Choose the strict side when no bound separates the two, and say so in
the message. Have a reviewer attack the last version of a rule as well
as the first, in seeds of natural units.

## Follow a remedy past the element that printed it (2027-01-02)

In the [dual beam review](history/audit_todo_dual_beam_2027_01_02.md)
a refusal protected the derivative of a cavity's exit energy. Its
remedy worked on every line with one cavity. With a strong beam behind
it, the remedy met a second refusal and then a third, which advised a
plain kick scale. The values were right and the derivative was 400 times
too small, with the wrong sign. Follow each remedy on a line that holds
every consumer of the protected number, and in each kind of task that can
print it. Keep the plain version as the control. It must match the values
and miss the derivative.
The first repair of that text misled twice more. It left out a charge that
has a default, and it spoke only of what lies behind the cavity. Have a
second reader write lines from the text alone. Keep the rule in the message
and the formulas in one section of the documentation.

After removing one failing conversion, run the same input to the end. Two
more sat behind the first. Ask of each whether its source is already plain
or whether it stores a result.

## Ask who requests the collection (2027-01-02)

In the [PIC host study](history/audit_todo_pic_host_time_2027_01_02.md)
a turn allocated 45 MB and collected once. Less allocation looked like the
remedy, and switching the collector off made the turns slower. CUDA.jl's
cache of FFT handles had asked for every one of the collections. Count
collections inside the call you suspect and outside it before reducing
garbage. Then repair the request and the garbage together, since either
one kept the collector running.

Look for what that collection also cleaned up. With it gone, the scratch
of the slicing filled half the card, in a place that the repair never touched.
Record device memory over a thousand turns beside the time.

The first test of the repair counted FFT handles over one turn of a warm
task and found none taken. It would have passed if they were never given
back, because the warm turns already held them. Count on a fresh task, and
require that the work ran. Make the same count after a call that throws.

## Fit growth after the beams have settled (2027-01-02)

The [mesh scan](history/emittance_growth_mesh_2027_01_02.md) repeated a fit
that began at turn 300. Its constant agreed between three meshes within
4% and was still no constant of the run. Over successive windows the
proton slowed from 2.3e-6 to 0.7e-6 per turn by turn 1500, and after turn
3000 almost nothing was left. An earlier study had varied the start of
the window for the electron alone. Split every growth window and fit each
beam before naming a floor. Fix the decision rule before the runs, keep
it, and report the windows beside it when they contradict its premise.
