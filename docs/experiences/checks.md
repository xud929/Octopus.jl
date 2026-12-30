# Test design and coverage

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0014 -->
## A check must be able to fail

- A lesson can still apply long after its heading was written. On
  2026-12-29 the [compiler probe](../history/audit_cuda_device_2026_12_29.md#smaller-call-boundaries)
  exited successfully with four of 28 expected rows. Its reader caught
  the omission. The [agent harness plan](../history/agent_harness_plan_2026_12_29.md)
  uses that case to check whether a future agent finds and applies this
  lesson. Preserve the evidence when moving a lesson or revising its scope.
- The effectiveness contract's original success message counted 353 checked
  while 112 declared parameters were dropped by two `continue`s with no trace —
  an unrun check reported as a pass, in the file whose job is to forbid that
  (U4-2). Every verdict the contract does not reach is now a counted metric.
- The aperture half could not fail at all: the probe killed its particle,
  `NaN <= atol` is false, and all 11 aperture parameters fell through both
  comparisons into "checked" whatever the map did (U4-1, closed 2026-08-16
  with the NaN-aware comparator and the survivable corner probe).
- The element metadata validator caught 1 of 13 injected defects because its
  checks compared values that route through the same object — `x == x` in
  three different costumes (U12-8; its two successor rows closed 2026-09-07,
  `history/todo_ledger_archive.md`).
- Every can-fail control the suite carries exists because an earlier control
  could not fail: `status in (:passed, :failed)` asserts nothing (U16-2).
  Corollary learned twice since: the control's exemplar must be chosen so no
  probe improvement can un-inert it — `drift.nst` stopped serving when the
  drift probe gained kick content, and `marker.x_offset` never could serve
  because its exemption exists precisely for last-bit hair the sweep counts as
  consumed.
- The field named after an option carries what the consumer DID with it,
  never a copy of the field. The effectiveness contract certifies an option
  by finding that field in a receipt with the requested value, so a receipt
  that echoes the field certifies a loop that never read it (U4-6, and nearly
  again on 2026-09-04: a draft of the pair-schedule receipts put the request
  in `batch_mode` and what ran in a sibling field, and an adversarial review
  of the plan caught it before the gate did). Write the literal in the branch
  that executed; put the request beside it under another name.
- A rejected fixture must be one the defect can reach. Measuring the
  rejected side of the stage 2 Twiss tolerances (2026-09-11), the wrong
  formulas were fed the suite's own fixtures and three of them scored a
  rejected ratio of 0 instead of the required 10: on an uncoupled cell
  `R = 0` has no sign to drop, and on every plane with `kappa^2 = 1` the
  wrong gamma `(1 + alpha^2)/beta` IS the (M1) gamma, including the
  `kappa = -1` plane that the design row `det R = -0.5` produces by algebra
  (`u = 1/(1 + det R) = 2`). The fixture was not rejected because the
  defect had nothing to act on there, not because the check was weak. Pick
  the witness fixtures where the wrong and the right formula differ by
  O(1), state that condition in the script, and count the fixtures it
  excludes.

<!-- L0062 -->
## A filter keyed on a proxy stops checking when the proxy moves

- `SolverOptionEffectivenessContract` chose what the DEVICE must honour with
  `!(CPUThreadsBackend in meta.supported_backends)` — a stand-in for "only CUDA
  reads this". Teaching the CPU soft-Gaussian to read `batch_mode` (2026-09-04)
  therefore removed the option from the device half silently: nothing went red,
  because a check that stops running is not a failing check. The CPU half
  gained a case and the CUDA half lost one, and the net assertion count barely
  moved.
- Ask the question you mean. The filter now says "CUDA reads it, and either the
  CPU cannot see it or it is an execution choice", which is the actual
  precondition for the assertion that follows ("the result must not move").
- Enumerate before widening a filter: printing exactly which options the new
  predicate admits that the old one did not turned an unbounded-feeling change
  into a one-line risk (it admitted exactly the option that had just fallen
  out).

<!-- L0129 -->
## Derive, don't hand-copy — and give every derived list a tripwire

- The one-place fold-site table fell behind twice in two days (U11-3, U15-7),
  each miss turning a placement override into a written-reported-never-read
  no-op; fold sites are now declared BESIDE each fold and verified at every
  construction.
- An unread duplicate WILL drift: the PTC generator once carried its own copy
  of each case's Octopus spec that nothing read, and it had already drifted
  (U21-6). The spec table lives in exactly one place now.
- `_LATTICE_BODY_KEYS` is `keys(_LATTICE_BODY_PARAMS)` — the list cannot
  disagree with the table it indexes (U9-2). The curved-frame symplecticity
  sweep DERIVES the set of kinds carrying both curvature and field, and that
  tripwire fired correctly the moment the U9-2 schemas landed, demanding the
  five new routing cases on the spot.
- The registry snapshot is regenerated, never hand-edited; a stale snapshot
  aborts the suite loudly.
- The LABEL beside a derived number is a hand-copy too. The stage 1 Twiss
  measurement (2026-09-11) computed every extreme from its fixture set and
  typed the name of the extreme fixture by hand; twice in one session the
  name was wrong ("the TBA+sext finite-difference matrix" for a value that
  belonged to a 1e-10 entry perturbation), while the number beside it was
  right. Carry the name with the value and print the argmax's own name.
- A derivation by regex is a hand-copy of the grammar, and a tripwire that
  shares its blindness cannot fire. API migration stage 7 (2026-12-03) made
  the existing-driver wrapper derive its recorded symbols from the driver's
  text, `^\s*const NAME =`, with a parser-based tripwire that kept only
  `inner.args[1] isa Symbol`; the drivers' `const BENCH_RANK, BENCH_RANKS =
  let ... end` is an `Expr(:tuple)` on the left, so the derivation dropped
  both names and the tripwire, blind to the same form, passed (the stage-7
  review's lead U4-1, measured on the live tree). Derive through the parser,
  keep the regex as the lower bound the parser must contain, and make the
  tripwire compare the recorded set with the parsed set, so a dropped name
  fails whatever form declared it.

### A RULE gets hand-copied too, and the missing copy is the last one written

The hand-copy lesson was learned on lists — case tables, spec tables, fold
sites. The 2026-09-06 neighbour audit found the same failure in a one-line
RULE. "A decision that gates a collective must be broadcast" was written three
times, once per solver that divides, each with a comment explaining why:
`pic_cpu.jl`, and both spectral routes. Gaussian-PIC, the fourth solver and the
last divided, rides the identical slice-aligned transport and did not have it —
so a `PredicateSchedule` answering differently on two ranks skipped sends its
pair coordinator was already blocked on. A deadlock, in a public option, with
no error.

Three tells, each of which is cheap to look for and any one of which would have
caught it:

- The rule was stated in the design note as a general requirement and nowhere
  as a mechanism. Prose that says "must" with no single place that makes it so
  is a list of future omissions.
- The comment was copied with the code. Three sites carrying the same sentence
  is the signature of a rule that wants to be a function.
- The omission was in the LAST sibling to be written. A rule established while
  implementing N-1 of something is at its weakest when N arrives, because by
  then it reads as settled.

The repair for a copied rule is the same as for a copied list — one source and
a tripwire — but the source is a function every consumer must route through,
not a table they read. Where that function already exists, as it did here (one
memoized schedule consult shared by all four solvers), the copies are pure
liability.

<!-- L0193 -->
## Loud beats silent — and loud-but-wrong is worse than silent

- A typo'd physics key stored as silent metadata is silent wrong physics; the
  unknown-key warning exists for that. But before the schemas told the truth,
  that warning claimed keys the runtime READS were "NOT being tracked" —
  measured shifts up to 5.8e-2 — loud AND wrong (U9-2). A warning that lies is
  worse than none.
- Count tripwires catch what silence hides: the dropped-charge tripwire caught
  83% of a slice silently discarded the day it landed; the accelerating-cavity
  count tripwire caught a kept-whole hidden cavity that compiled and ran
  multi-turn.
- Fast-lane skips print a banner naming every skipped gate: a checkpoint that
  looks like a finish line is how coverage quietly narrows.

<!-- L0207 -->
## Exemptions and allowlists age

- An exemption for a parameter that has become effective excuses it forever,
  silently — the direction that matters. The stale-exemption tripwire (U4-17)
  catches entries the sweep never reaches; nothing mechanical catches a wrong
  one, so retiring exemptions beats accumulating them (drift.nst and
  drift.integrator_order were retired the day a loaded drift genuinely split).
- Thirty copies of one reason is worse than one: kind-independent facts
  (`name` is carried, never consumed) get one entry, not per-kind copies each
  needing its own staleness bookkeeping.

<!-- L0218 -->
## A probe must put the parameter where it can act

- `highest_fringe` at a pure-k1 quadrupole capped nothing; `fringe` at
  highest_fringe=1 compiled four bitwise-identical maps (U4-4). The probe
  table's own rule: conditional parameters sit in a configuration where they
  can act.
- The misalignment CONVENTION is observable only with all six placement
  degrees of freedom nonzero — measured 0.0 at single offsets, 1.294e-4 at the
  full shape (U4-12). One central merge enriches every probe identically.
- The curved-frame truncation taught the two-sided version: a normal K_n needs
  `curved_order >= n+1` to reach the curved body at all, while the truncation
  STEP is invisible without high-order content to correct — the multipole
  probe needed its own working point where both are simultaneously visible
  (U9-2).
- An aperture's map is the identity for survivors, so its only strong
  observable is the alive/dead flip — which requires a baseline that LIVES,
  and shrinking-limit alternatives, because the generic perturbation only ever
  grows a value (U4-1).

<!-- L0401 -->
## A predicted metric is a hand-copy of the future

- A ledger row said the device-side effectiveness count "must rise, not stay
  put" when the PIC solvers' `batch_mode` widened to both backends. It stayed
  at 10 while the CUDA-only count fell from 9 to 7: the two options changed
  bucket rather than being added, and the filter that was fixed the evening
  before had already kept them checked (2026-09-04). The direction was a
  guess dressed as a requirement; the suite now asserts the identity the
  metrics actually satisfy -- device checks equal the CUDA-only options plus
  the both-backend execution options derived from the schemas -- which
  cannot be satisfied by a filter that silently drops either bucket.

<!-- L1195 -->
## A substring match over type names is not a set

The Twiss-analysis design review (2026-09-11) needed "every element kind
whose tracking methods contain `Symplectic6DMap`". A grep counted 27 kinds;
the exact-identity test the symplecticity contract already uses counts 22,
because `Symplectic6DMap` is a substring of `NonSymplectic6DMap`. The 27 would
have declared a symplectic optics analysis on the aperture and both Lorentz
boosts, which the analysis's own symplectic check would then reject. Derive
membership by `===` on the type, never by substring, and tripwire the derived
set against the declared set in both directions. The
[design note](../design/twiss_dispersion_analysis.md) records the episode and
the rule it adopted.

<!-- L1235 -->
## Code that runs only on the failure path is the least-tested code

The one-turn-matrix helper's relabelling guard (2026-09-11) read `err.val` on
an `InexactError`, whose fields on Julia 1.12.4 are `(:func, :args)`. Every
green run had taken the success path; the first genuine `InexactError` from a
user map made the guard itself throw a `FieldError`, replacing the map's own
error with one from inside the helper, under both differentiation methods. A
review found it, not a test: the fixtures covered the error classes the guard
was designed around and none of the class it also claimed to handle. A
`catch` branch is exercised only when something is already wrong, so it needs
one fixture per error class it names, plus a pin on the fields it reads
(`hasfield(InexactError, :args) && !hasfield(InexactError, :val)`), so that a
Julia release moving a field is loud instead of a second silent relabelling.

Rendering an error is failure-path code too, Julia's own included. On Julia
1.12.4, Base's `nonsetable_type_hint_handler` evaluates `if ex.f ==
setindex!`, which for a `missing` callee is `if missing`; `show_error_hints`
catches the `TypeError` and logs it with `current_exceptions()`, and inside
the `catch` of the `MethodError` being rendered that stack holds the
`MethodError` itself, so the log renders it again, without end. Two red runs
of API migration stage 2 hung for minutes in a message helper before the
mechanism was found (the open `docs/todo.md` row holds the bare repro). A
suite message helper renders inside its `catch` by construction, so an error
whose rendering is not known to return is asserted by type
(`@test_throws`), or bound in the `catch` and rendered after it.

<!-- L1465 -->
## A "carries every option" fixture must leave no option at its default, and say so

The `_with_longitudinal_mode` testset (2026-09-14) rebuilt an analysis and
compared every field with the original; its fixture set four of the thirteen
carried options, so for the other nine a rebuild that reset the option to its
default would have compared equal, exactly the regression the testset was
written to catch, and the record said "every option away from its default"
of a fixture that was not. A review found it; the fixture now sets all
thirteen and the loop asserts each differs from the default before asserting
it is carried. The same review found four line anchors in the batch's
sections read on the wrong tree or two lines off, and one commit body that
claimed more than its test pinned.

Rules adopted (2026-09-14): a fixture that proves "every field is carried"
asserts every field away from its default inside the same loop; a record's
line numbers are read on the tree the record declares, by `git show
<sha>:<path>`, not from the editor; and the strength a commit message claims
for a pin is the strength the assertion has (`== declaring`, not `>= 1`).

<!-- L1695 -->
## A red check is test code, and it must be red for the defect's reason

Three of the batch's red checks failed for their own reasons, not the
defect's: `[[true, 6]]` promotes to `Vector{Int}` and raises nothing, so the
"Bool stand-in" case passed on the unfixed tree for the wrong reason; a
`Vector` handed as `dispersion_routes` reaches the "must be a tuple" check
before the unknown-route check, so the expected message never appeared; and
the moderates mirror built its clusters on a different matrix than it passed
to `_dispersion_routes`, so its one "fail" was an `ArgumentError` of the
mirror, not of the code. Each was caught only because the check ran on both
trees and its failure text was read, not counted.

The rule: a regression test is run red on the unfixed tree and green on the
fixed one, and the red failure text is read to confirm it fails for the
defect (the message the defect produces), not for the test. A red count
alone certifies nothing.

<!-- L1911 -->
## A structural pin over the subtype tree sees the suite's fixtures too

A pin that enumerates `_subtypes_recursive(AbstractTrackOp)` and compares the
result with the package's kinds is true in a process that loaded Octopus
alone and false in the suite, which defines synthetic subtypes of the same
roots for its own tripwires (the ownership tripwire's three fixture ops,
2026-10-16). The second fix batch of the crab-noise audit met it when two
units' testsets, each green in its own worktree and under the stage runner's
per-block process, ran together in one fast lane: unit H's "typeless ops are
exactly the marker and the two containers" grew unit G's `_FixG*` fixtures.
Enumerate package-defined types through `_concrete_octopus_subtypes`, as the
analysis and linearization derivations do, and treat the stage runner's green
as what it is: one block in one process. Only the lane runs the suite as the
one process it is.

<!-- L1974 -->
## A contract whose override and fallback coincide verifies nothing

The public-configuration contract built its CUDA PIC launch-family overrides
and the policy's own launch config from one `contract.cuda_threads`, so the
receipts read the same number whether the override reached the consumer or
the fallback did; the predicate was true with no override at all (F-10). The
Twiss effectiveness contract's `longitudinal_mode` alternative equalled the
heuristic's own choice on its fixture (F-140). A contract's alternative must
differ from every value the code could have used instead, and the contract
should prove it by showing the fallback value fail.

<!-- L2110 -->
## An instrument is finished when it has been shown failing

Batch 2 of the audit's fix campaign repaired 37 suite checks, nine contracts, two
validators and a dozen scripts whose common defect was that they could not fail:
tautologies, pins derived from the quantity they pinned, gates with no `else`,
override values equal to the fallback they displaced, a validator that compared
only what the example happened to set (77 of 608 declared defaults), scripts
whose verdict was print-only. The rule that closed every one: inject the
regression the check exists to catch and watch it go red, then watch it go green
on the real tree; quote both. The batch's units ran 112 such runner invocations
for the suite alone and four of their own first drafts were caught by it. A check
without a red run on record is a claim, not a check.

<!-- L2205 -->
## A check's precondition is part of the check

A luminosity-schedule memo keyed on the schedule and the turn passed every multi-turn test
and returned the previous run's value on a one-turn run (F-6); a sliced pair's non-finite
verdict taken by one owner passed at two ranks, where a mismatch is mutual by arithmetic,
and split at three (F-11); a positivity test with `> 0` admitted a 1.65e-24 rounding residue
(F-125). Each check was green on the cases it was written for and red on the case it
existed for. The regression test states the precondition -- one-turn runs, both directions,
the rounding floor -- and the fix keys on it: the run epoch, the joint verdict, the floor.

<!-- L3495 -->
## A removed check takes its side effects with it

Decision 4 removed the thin cavities' `beta0`/`gamma0` pair check, and the batch kept the one value check
the decision named, `gamma0 >= 1`. The removed check had also refused, as a side effect, a reference at rest
(`beta0 = 0` gave a NaN residual) and a non-finite energy; without it `ThinRFCavitySpec(f; voltage, e0 = mc2,
mc2)` compiled to an infinite strength and tracked every particle to NaN (review lead R2-3). **How to
apply:** before deleting a consistency check, list the inputs it refused (run it on the edge values: zero,
one, infinity, NaN, overflow), and give each one that is still wrong a refusal of its own; the decision's
statement of what stays is the minimum, not an inventory.

<!-- L3505 -->
## A pin re-pointed off a removed spelling can lose the path it was written for

The backend-tag `track!` was the one public spelling that launched a strong beam's CUDA kernel with `turns =
3` in one launch. A pin from 2026-08 ("CUDA last_luminosity is the final turn's value") existed to catch an
accumulation inside that in-kernel turn loop; when the spelling was removed, the pin moved to the keyword
route, which walks a bare strong beam one turn per launch, and the pin could no longer fail for its defect
(review lead R1-13). **How to apply:** when a removal moves a test to the replacement spelling, re-read what
the test was written to catch and check that the replacement reaches the same code path; if it does not,
point the test at the internal route that does, as the radiation testset beside it already did.

<!-- L3619 -->
## A census over the fixture lists missed the one case the decision moved

Decision 14 moved the Twiss invariance cap from 3 to 1 after "measuring how many valid cases have a
floor in [1, 3)". Every fixture family and both contracts' `validate` (1621 rows) had none; the one
valid case was built on the fly by a negative probe inside a suite testset (a symplectic perturbation
of a coasting map), found only by recording at the kernel while the suite's blocks ran (12,691 rows).
**How to apply:** measure a constant's blast radius at its consumer (a recording method around the
function that reads it), over the suite's blocks as well as the named fixtures, each row carrying its
case's name.

<!-- L3764 -->
## A check that runs only when its script runs is not a gate's check

The Twiss census checks its by-title suite selection against the parser before it runs (plan step 5b,
item (i)). A suite block the same batch added called a route without being listed; the census would
have stopped at once, and every gate stayed green, because no gate runs the census (review lead R2-5).
**How to apply:** a tripwire written inside a validation or profiling script also runs in the suite,
from the script's own definitions (here parsed from the file into a sandbox module, since loading the
script installs its recorder), so the gate fails where the script would.

<!-- L3773 -->
## A derivation keyed on the feature a fix removes goes blind to the fix

The Bool-keyword tripwire derived its rows from "the default is a Bool, or the annotation names Bool".
Unit F removed the `Union{Nothing,Bool}` annotation of `StrongStrongTask`'s `record_turn_times` (its
default is `nothing`), and the row vanished from the derivation with nothing failing: 80 rows became
79. **How to apply:** when a fix removes what a tripwire derives from, add the fix's own marker as a
second source (here: the keywords a body hands to `_require_bool`) and compare the derived count before
and after the fix.

<!-- L5356 -->
## A maximum needs a complete comparison set (2026-12-27)

The [reader injections](../history/audit_trajectory_2026_12_27.md#reader-defects-confirmed-outside-the-experiment)
lost a beam comparison before taking a maximum with default zero,
and lost one measured repeat when its length mismatch became an
infinite distance. Check the expected beam, stage and turn identities
before taking a maximum. For a split execution verify each window
before the next one replaces it.

<!-- L5365 -->
## A payload cannot also be the only evidence that a record exists (2026-12-27)

In the [reader review](../history/audit_closure_2026_12_27.md#comparison-readers)
both roots lost the same two digest lists. The directory scanner reported
one exact comparison instead of two. Look for the accompanying beam states
as well. A final missing repeat leaves no gap in the numbering, so check
the requested count in the environment. The split output belongs to the
last window even though its endpoint covers the full trajectory.
