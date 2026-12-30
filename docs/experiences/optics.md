# Optics, dispersion and conditioning

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0824 -->
## One quantity, one convention: the analysis owns the meaning of an optics parameter

The strong beam's `momentum_dispersion` (a 2026-09-11 lead, closed 2026-10-18)
was the slope `eta / h` of the physical longitudinal graph, while
`TwissDispersionAnalysis` reports the canonical `eta` of (D8); the two agree
only when `zeta' S_4 eta = 0`, and on the suite's own fixture they differed by
4.5 %. Both readings had arguments: Xsuite and MAD-X report the slope, a
fitted beam exhibits the slope, and the conversion is one scalar either way.
The owner decided on the principle, not the convenience: within Octopus a
parameter that carries the name of an optics quantity means what the analysis
reports, and a consumer that needs another form converts inside, through the
analysis's own function, with the derivation cited. Two layers that read one
name two ways are a defect waiting for the first user who feeds one into the
other.

How to apply:

- Before adding or renaming a parameter named for an optics quantity
  (dispersion, Twiss functions, emittances, tunes), read what the analysis
  reports under that name and use that meaning. If the kernel wants another
  form, convert in the consumer -- `_dispersion_graph` in
  `src/analysis/canonical_separation.jl` is the pattern -- and say so in the
  docstring.
- State in the docstring how the external codes' quantities map onto the
  parameter, with the conversion (Xsuite's `dx` is `eta / h`; (D8) recovers
  `eta`), so a user copying numbers from another code is told what to do.
- Tie the consumer to the analysis with a test that runs the analysis on a
  fixture with a known canonical triple and feeds its output straight into
  the consumer (the strong-beam testset of 2026-10-18 is the pattern): then
  the two layers cannot drift apart unnoticed.

<!-- L1159 -->
## A singular optics parameterization need not mean unstable motion

The Twiss/dispersion theory review (2026-09-08) supplies a concrete example:
at ideal GLSF compression the continuously labeled longitudinal mode has no
physical z projection, so its longitudinal 2x2 projection is singular while
the full symplectic basis and distinct stable tunes remain regular. Changing
from an iterative graph solve to a closed-form graph solve cannot repair a
missing coordinate chart. Retain the invariant basis and covariance, report
unavailable coefficients, and make any mode reassignment explicit. The
derivation and reproducible fixture are in
[the theory-review record](../history/audit_twiss_dispersion_theory_2026_09_08.md).

<!-- L1171 -->
## Translate references into one notation

The notation review of the first optics note (2026-09-09) found that correct
algebra was not enough to make a comparison usable: carrying source-paper
letters into each section made one quantity acquire several names and one
name acquire several dimensions. Translate references into the note's own
symbols, keep a source dictionary, and name intermediate quantities only
when they have a clear role and repeated use. Renaming also needs a neighbour
check: equation tags, function arguments, and LaTeX command boundaries can
change accidentally. The [notation-review record](../history/audit_twiss_dispersion_notation_2026_09_09.md)
keeps reproducible algebra and syntax checks, including failing injections.

<!-- L1183 -->
## A source's decoupling basis is not necessarily canonical

The optics literature review (2026-09-09) encountered three distinct
constructions: Glukhov's mode-adapted columns carry signed area factors,
Dieci–Friedman's continuation basis is orthogonal, and our normalizer is
symplectic. All isolate invariant subspaces, but their normalization metrics
are different. Verify the preserved form before substituting one basis for
another. A computational chart change also cannot restore dispersion over
a singular physical longitudinal projection. The
[literature-review record](../history/audit_twiss_dispersion_literature_2026_09_09.md)
keeps the matrix identities, source translations, and numerical controls.

<!-- L1261 -->
## The kappa in `c eps kappa` is the condition number of the quantity COMPARED

- A simple eigenvalue of a symplectic map with an (E3)-normalized eigenvector
  `u` has condition number `||u|| ||S u|| / |u' S u| = ||u||^2 / 2`, so a
  backward error `rho` moves the computed eigenvalue, its modulus and anything
  read off the restricted map by `rho ||u||^2 / 2`, not by `rho`. The same
  missing factor bit five times in one day of the Twiss stage 3 campaign
  (2026-09-12), in five places written by four agents: the design's chord
  sketch at unit kappa (2.5e-6 against the measured 2.96e-5: the FODO's Gram
  has minimum eigenvalue 0.084, kappa 11.9); a stability multiplier fitted to
  256 so that stable manufactured maps stayed stable (their departures were
  `rho kappa`, up to 21 rho); a recovered eigenvalue read from the N21
  restricted map (1766 eps ||M|| on one map against a 64 eps ||M|| pin); the
  complex Schur moduli of the same map (1268 eps); and a stable crab-cavity
  map near its Krein collision flagged unstable (departures `eps ||M|| kappa /
  2` with kappa up to 1.4e5). Every fix was the same and none was a larger
  `c`: put the conditioning of the compared quantity into the scale (`kappa_c`
  in the stability scale, the snap to the backward-stable Schur eigenvalue,
  `||u||^2` in the modulus pin). A multiplier that has to grow past about a
  hundred before a valid fixture is accepted is a kappa missing from the
  formula, and the measurement rule (accepted below one tenth, rejected above
  ten) is what exposes it: the 256 lay outside the window the corrected
  formula produced ([5.2, 189]).

<!-- L1285 -->
## A tolerance measured on one CPU is a hand-copy of that CPU's rounding

The stage 3-4 Twiss batch (2026-09-12) passed the full gate on the local
Sapphire Rapids host (AVX-512) and failed CI on an `ubuntu-latest` runner
(an AVX2 EPYC class machine) in one assertion of 11406: a test-side pin on
a worst ratio `residual / (eps kappa)` measured at 23.9 here, pinned at 64,
and pushed past 64 by the runner's LAPACK kernels and JIT vectorization.
Emulating the runner locally with `OPENBLAS_CORETYPE=Haswell julia -C
haswell` doubled that ratio (55.7), doubled a second one (88 to 178 against
256) and broke a third assertion outright (96 eps against 64 eps). Julia
1.12.6 and 1.12.7 with the native target were green: the version was not
the variable, the CPU was.

All three had a `kappa` that was not the condition number of the quantity
compared -- `||P||^2` for a projector's idempotency (the chord factor was
missing), a pin of 64 on the difference of two condition-number estimates that are
one quantity by two arithmetic chains (their relative roundoff is a
hardware-set chain constant, 24 ulps here and 56 there), `eps kappa` for the sum
of N5 projectors (the frame norm was missing) -- and a wrong kappa passes
on the machine that measured it because the constant absorbs that machine's
rounding. Two tells: a measured ratio far above 1 beside a claimed
`eps kappa` conditioning (88 is not roundoff), and a ratio that moves with
the CPU target (the corrected N5-sum normalization moved 88 to 10.7; the chain
constant is measured on both targets and the pin set above the larger).

Rules adopted: a `c eps kappa` row is measured in two CPU arms, native and
`-C haswell` with Haswell OpenBLAS kernels, before its constant is frozen;
the analysis extract and the pre-push gate run in both arms; a test-side
pin obeys the one-tenth / ten rule against the larger of the two arms. The
floating `'1.12'` pin resolved to 1.12.7 on 2026-09-13 UTC, so "1.12.6 is
the newest" in the CI segfault row is a fact that aged.

<!-- L1336 -->
## A headroom tripwire is a tolerance too, and CI is a CPU nobody measured

The stage 6 contract (2026-09-13) froze 57 multipliers by the rule adopted
after run 434: measured in two CPU arms, `c` at least ten times the larger
arm. The suite then PINNED that rule, `ratio <= 0.1` per row, and CI run 436
on `ubuntu-latest` was red on three rows at 0.154, 0.125 and 0.115 while both
arms put every row under 0.095; the contract itself passed there (its
threshold is 1). The pin re-measured the rule on a third CPU class that the
two arms only emulate, with the margin the rule had already spent: the
one-tenth rule guarantees headroom on the arms, not on the runner, and a pin
AT the rule's value has none left for the class-to-class swing (1.2 to 1.7
here; 2 to 2.3 between the arms after run 434). One row (`c_d8_round_trip`,
kappa 1, `c` 8) went from exactly half an ulp to exactly one ulp: a quantized
row does not swing by percent, it flips.

Rules adopted: a tripwire on a measured ratio sits at half the enforced
threshold, never at the measured arms' rule; a pinned table is PRINTED by the
testset that pins it, so the only channel an unmeasured class has (its CI
log) carries the measurement; a pin inside a loop names its row (`@testset
let slug = slug, ratio = ...`), because a bare `Evaluated: 0.1537 <= 0.1` on
an admin-walled runner is a number without a row. The review had recorded
the risk as R2 with "decide before CI shows it": a recorded risk with a
known fix is cheaper to close before the push than after. The fix that
adopted these rules applied them to the two pins it moved and not to a third
copy of the same pin in `Physics contracts`, which CI run 437 found the same
afternoon at the same 0.1537; the next lesson is that copy.

<!-- L1363 -->
## A moved pin has copies the fix did not move, and running a copy is not reading it

The run-436 fix (21bce7d) moved the stage 6 testset's two `<= 0.1` pins on
the identity contract's ratios to `st6_pin = 0.5`, each naming its row. The
same metric had a third pin, `@test idc.metrics[:worst_ratio] <= 0.1` in
`Physics contracts` (then line 22368, in a testset the fast lane skips), and
CI run 437 on ce43179 was red there at 17:34:59 EDT at `0.1537336459459216
<= 0.1`: run 436's worst row again, and again a bare number without its row.

The fix's own verification RAN that copy: `extract_main_ci.py` put the `idc`
lines of `Physics contracts` into the scratch `t3_identity.jl` (line 4 the
literal `<= 0.1`), and both arms passed it 3/3, as they had to: both put the
worst row at 0.0948, under any pin at or above 0.1. Running a neighbour on
the host whose rounding the constant absorbs cannot show the constant wrong;
reading it can. The invariant asks for both, re-run the property AND find
every test probing the old behavior; the first was done and felt like the
second, while a grep for `worst_ratio` returns the line at once.

The pin is now one source, `const _ST6_PIN = 0.5` above the stage 6 testset,
read by both testsets inside `@testset let` contexts naming the row, under a
tripwire: `_st6_pin_lines(src)` cuts the two blocks out by title and returns
their `@test ... ratio <= ` lines; the stage 6 testset asserts, last and on
the suite read by its package path (so an extract still audits the suite), in
a `@testset let` that prints the lines found, that exactly three exist and
each names `_ST6_PIN` (158 assertions, was 157). Both arms 170/170, worst row
`k_longitudinal_block_symplecticity` 0.09476, named in red by a pin at 0.01;
the literal restored (3 lines, one unnamed), the pin line deleted (2) and the
title renamed (2, no throw) all fail the tripwire, a regex: the grep is owed.

Rules adopted: a fix that moves a tolerance or a pin greps the tree for the
NUMBER and the METRIC it pins, reads every hit and names the hits read in its
commit message beside the blocks run; a value pinned in more than one testset
is one named constant under a tripwire that reads the file by its package
path, not the running file, counts the pin lines and sits where a structural
error in it cannot abort the assertions it guards; a neighbour that executed
green on the measuring host was run, not audited, and "green" names what ran.

<!-- L1400 -->
## A residual normalized by the quantity's own norms cannot be judged by a floor that grows with those norms

The dispersion route kernel `_route_from_graph` accepted a graph `D` when its
normalized (I1) invariance residual sat under `256 eps max(1, ||M||) max(1,
||D||)^2`. The residual is `||M_rr D + M_rl - D (M_lr D + M_ll)|| / max(1,
||M_rr D||, ||M_rl||, ||D (M_lr D + M_ll)||)`: dividing by the largest term
of the very sum it measures bounds it by 3 for every graph, and on a graph
that has diverged (`||D||` of order 1e11 to 1e20) it goes to 1. The floor,
meanwhile, grows with `||D||^2` and passes 3 near `||D|| = 7e6`. Above that
norm the acceptance test was a tautology: a fixed-point iteration that
stopped at its cap with `converged = false` and a garbage graph was reported
`:none` with Determined `zeta`, `eta`, `h`, and the analysis's route
agreement diagnostic dutifully paired the garbage with the three real routes
(`k_route_agreement` 1.29e32 on one contract map). The kernel had the
`converged` flag in hand and used it only to gate the branch test. The
docstring two lines up promised `:not_invariant` for an unconverged result;
the docstring on the function itself documented the tautology as intended
behaviour, so reading either alone confirmed whichever belief one came with.

Two things went wrong, and the second is the lesson. First, an iteration's
own verdict on itself (did it converge) was overruled by a downstream test
that could not see the difference between a converged and a diverged
iterate. Second, the floor and the residual scaled with the same quantity in
opposite directions: kappa in the floor's numerator, kappa's terms in the
residual's denominator. Such a pair has a crossover norm beyond which the
test accepts everything, and the crossover is a computable number (here
`sqrt(3 / (256 eps))` over `sqrt(max(1, ||M||))`), which nobody computed
when the floor was frozen because the freezing set (the 20 + 5 default maps
and the stage 4a probes) contained no iterate that had diverged that far;
the 200 + 20 family the validation script runs contained three. The stage 6
route census (400 fixed-point runs, every route's status and `converged`
printed) found them in one pass; the frozen multiplier table, which reports
ratios to the floor, could not, because a ratio of 1.000 to a floor of 4e9
looks like a comfortable pass.

Rules adopted: an iteration's convergence flag decides its status before any
residual floor is consulted; a residual that is normalized by the norms of
its own terms is bounded, and its floor must not grow with those norms (or
the floor's crossover norm is computed, written into the docstring and
covered by a fixture beyond it); a census that prints every status and
convergence flag over the LARGEST family the tree runs is part of freezing
any floor, since a ratio table cannot show a tautological pass.

<!-- L1443 -->
## A metric that is pinned but printed nowhere is measured only where the pin runs

The stage 6 identity contract (2026-09-13) computed two normalizer metrics
beside its identity rows, the analysis's U_6 residuals over `rho_M1`, and
the suite pinned them (`< 64`, `< 32`); the validation twin that runs the
same contract on 200 + 20 dense maps instead of the suite's 20 + 5 printed
neither. The stage 6 record therefore judged the carried item on the suite's
numbers (2.47 / 1.80 native, 3.30 / 1.49 haswell, "all below 6.4, nothing to
carry") while its own 200-map table already held the larger set's answer in
another guise: the `r_u6_reconstruction` row at 0.206 on map 42 is the same
residual over `64 rho_M1`, i.e. 13.2 over `rho_M1`, twice the closing
criterion. Nobody misread a number; the number the verdict needed was never
printed where the larger set ran, and a verdict about the larger set was
drawn from the smaller one.

Rules adopted (2026-09-14, the `TW-NORMALIZER` lines): every metric a
testset pins, the validation twin prints beside its rows and writes to its
TSV, with the pin as its `c`; a verdict about a fixture set is read from
that set's own printout, never carried over from the suite's; and a script
that runs a larger set than the one its tolerances were frozen on names both
sets in its header.

<!-- L1484 -->
## A floor's kappa belongs to the quantity the floor bounds, and a reported condition number is not an amplification factor until it is derived as one

The dispersion route kernel `_route_from_graph` accepted a formed graph `D`
when its normalized (I1) residual sat under `256 eps max(1, ||M||_F) max(1,
||D||_F)^2`. That kappa is the RAW residual's: the roundoff of forming `M_rr D
+ M_rl - D (M_lr D + M_ll)` is of order `eps ||M||_F max(1, ||D||_F)^2`. The
residual the floor judged is the raw one divided by `N(D) = max(1, ||M_rr
D||_F, ||M_rl||_F, ||D (M_lr D + M_ll)||_F)`, and its first-order roundoff is
`6 eps max(1, ||M||_F) max(1, ||D||_F^2 / N(D))`, whose bracket is bounded: on
the 805 accepted rows of each arm of the landed route dump it is 1 on 208 rows
and at most 5.93 on the rest, while `||D||_F^2` grows without bound, so a
graph scaled by 1e8 met a floor above 3 (every normalized residual is at most
3) and the test was vacuous exactly where it was needed (the M1 lesson above).
The (I1) rejection that had stood for two days, the weak cavity's polynomial
graph at 642 times `eps kappa`, was the other face of the same error: under
the RAW kappa a valid graph formed through an ill-conditioned solve reads as
642, because the kappa did not carry the route's amplification; under the
kappa of the quantity actually bounded it reads as 1.7e-3 in both arms.
Deriving the kappa for the normalized quantity, with the route's own
amplification factor as a third term, moved a rejected valid graph inside the
floor and a garbage graph outside it in the same stroke.

The second error hid inside the first. The routes reported a
`coefficient_condition` and the plan called it the route's amplification. It
was not: the polynomial route reported `cond(A_s)`, while its roundoff into
the graph is `||M||_F^2 / sigma_min(A_s)`, which on the witness of a synthetic
scan (31087 formed polynomial graphs) is 1.59e4 against `cond(A_s) = 1.318`,
the missing factor being `||M||_F^2 / ||A_s||_2` (a kappa built on `cond(A_s)`
leaves that exact graph at 134.8 times `eps kappa`, the derived one at 0.121);
the projector route reported the trace-separation condition, while the
roundoff of a FORMED projector graph is `max(1, cc)^2 max(1, ||P_s||_2 /
|h|)`: on 883 synthetic projector rows the reported `cc` leaves a multiplier-1
ratio of 5.6e3, the derived form 0.34. Only the eigenplane and the two
iterative routes reported the number that is their amplification. A condition
number is a property of a solve; an amplification factor is a property of the
route from the solve to the quantity bounded, and it has to be derived per
route from the first-order error of the graph formula, not read off the field
the route happened to report.

The two-arm corpus (201 fixtures, 1005 route rows per arm, `||M||_F` in
[2.470, 3.712], `||D||_F <= 0.9993` on every row whose `N(D) = 1`) could not
tell the derived kappa from the simpler hypothesis `max(1, ||M||_F) max(1,
cc)`: both accept and reject the same rows at c = 64 and at 256. Three
synthetic families (`M = blockdiag(R(a1), R(a2), R(a3)) exp(K(X))`, 120000
draws, 703 with `||D||_F > 30`; a generic family; a scaled-graph family)
separated them at once: on graphs of norm 30 to 3.3e4 the simpler hypothesis
puts exact graphs at 41.6, 80.9, 46.5 and 11.3 times `eps kappa` by decade of
`||D||_F` (the worst row `||M||_F` 2.450, `||D||_F` 235.7, cc 1.447,
normalized 6.366e-14), the derived kappa at 0.578, 0.385, 0.025 and 0.00034:
without the bracket the floor rejects exact graphs outside the corpus. A
corpus certifies a kappa on its own support; the exponent of `||M||_F` (1
against 2) is still undecided by any fixture the tree has, and the record says
so instead of choosing by taste.

The acceptance window is a measurement, not a freezing rule. Stage 4a prints
`[accepted extreme x10, rejected extreme / 10]` for `c_inv`, and on 2026-09-12
it was EMPTY (`[1519, 64.2]`): the largest accepted ratio, a valid graph at
151.9, sat within a factor 4.2 of the smallest rejected one, the weak cavity's
polynomial graph at 642. An empty window says the kappa is wrong, since a
valid graph cannot lose to roundoff by a factor 150; it does not say which way
to move the constant, and nobody moved it. H15 (`c = max(8, 2^ceil(log2(10
x)))` from the measured accepted extreme x) freezes an identity-contract row;
the kernel's acceptance constant 256 is frozen by the window rule and is the
owner's to move once the window under the derived kappa is measured in both
arms (measured accepted extreme 5.34 | 5.28, a converged fixed-point iterate,
so that H15 would say 64; the constant stays 256 in the commit that changes
the kappa, so that the two moves are never confounded).

A prediction is not a measurement, even the derivation's own. The derivation
predicted the weak cavity's polynomial amplification at 2.29e6 and the plan
wrote the acceptance ratio 0.0845 | 0.0804 into the pin's expected comment;
both numbers used `cond(A_s)` on the scaled matrix, the very field the
derivation had just shown to under-state the amplification. The landed
condition measured 1.107e8 in both arms (the missing `||M_s||_F^2 / ||A_s||_2`
is 48 here) and the ratio 1.75e-3 | 1.66e-3. The spec's "the landed form
exceeds the bounded one by at least s" was false at s = 1e2 (the quotient is
`N(sD)`, 33.5 on the fixture) and the test now asserts the exact bound `s
||M_rr D||_F`. Every number written into a pin, a contract row or a docstring
before its run is a bracketed placeholder naming its measurement, which the
fingerprint replaces; a predicted value never loses its brackets. Three more
predictions missed here: the c_d14 row's H15 (32 predicted, 16 measured), the
k_route_agreement row's (unchanged 32 predicted, 8 measured: its condition
maximum sees the extended amplification factors) and the census (a drop of
about 3 predicted; unchanged, because the census family has no weak cavity).

Rules adopted (2026-09-14, the kappa_route re-derivation): a floor's kappa is
derived from the first-order error of the QUANTITY the floor compares,
normalized or raw, and the derivation is recorded beside the constant; a
route's reported condition is called its amplification factor only after the
route's graph formula has been differentiated to show it, and a route whose
reported condition is not its amplification extends the field rather than
letting the floor guess; a kappa is tested on synthetic families outside the
corpus's support before it is frozen, and the record names the parameters the
corpus leaves undecided; an empty acceptance window sends the kappa back to
derivation and moves no constant, while the constant itself moves only from a
measured window, in a separate decision; a predicted number enters a pin, a
row or a docstring only inside a bracketed placeholder that names its
measurement, until the two-arm run replaces it.

<!-- L1656 -->
## A floor that can reach the residual's own bound is not a floor

The (I1) invariance acceptance of every dispersion route was `normalized
residual <= c_inv eps kappa_route`, with `kappa_route` carrying the route's
amplification, the reciprocal of the trace differences in its denominators.
The normalized residual is bounded by 3 (the triangle inequality; 2.19 is
the largest seen over 3000 random pairs), and nothing bounded the floor. A
map whose synchrotron trace lies 1e-7 from a betatron trace has
amplification 5e14 and a floor of 70.7: a garbage graph with residual 0.24
was certified. No fixture found it, because no benchmark fixture brings two
traces that close; the audit's floor-multiplier lens (S2) found it by asking,
for each floor, what the quantity it bounds can be at most.

The rule: every tolerance on a normalized residual is written beside the
residual's range, and when the floor can reach the top of that range the
acceptance refuses with the value reported instead of certifying
(`_INVARIANCE_RESIDUAL_CAP`, stage 9, 2026-09-16). The suite pins a fixture
that drives the floor past the cap. A floor in [1, 3) still admits the zero
graph (residual exactly 1); where the acceptance should stop below the cap
is a design question the record carries for the owner.

<!-- L2009 -->
## A convention stated once must be stated at every consumer

The 2026-10-18 lesson "one quantity, one convention" was paid for again
before it was a day old: the canonical-dispersion convention is stated on the
strong-beam builder and in the analysis, and nowhere on the element kinds
whose `zeta`/`eta`/`eta1..eta4` are the same canonical pair (F-99); a String
`convention` on a patch is read as `:bmad` by the survey and as `:madx` by the
tracked map (F-133); the MAD-X TOL-B rows compare canonical eta with a slope
and hold only because every fixture is coasting (F-143). State the
convention in the ParamMeta of every parameter that carries it, and make the
consumer that converts say which side of the (D8) factor it is on.

<!-- L2215 -->
## Declared uncertainty lives in the caller's coordinates

`map_uncertainty` and a finite-difference provenance's `step^2 ||J||_F` bound a perturbation
of the matrix the caller handed in; the analysis compares them with the SCALED matrix's
defect, where the similarity `E -> C E C^-1` amplifies a perturbation by up to
`max_ij C_ii / C_jj` (63 on the DBA ring, 1.5e3 at beta = 1000 m). Folding the declared
numbers unscaled under-asserted the resolution test by that factor (F-194). An uncertainty
crosses a change of coordinates multiplied by the transformation's gain, and the gain is
reported beside the arms so a reader can see which one won.

<!-- L2471 -->
## One name on six constructors is six conventions until one object carries it

Measured 2026-11-21 while designing the shared linear-optics object
([`design/linear_optics.md`](../design/linear_optics.md), record
[`history/linear_optics_2026_11_21.md`](../history/linear_optics_2026_11_21.md)):
the quintuple (beta, alpha, zeta, eta, R) was spelled on six constructors and
the symbol `R` meant two different matrices. `Linear6DSpec`'s `R1`/`R2` held
the Edwards-Teng BLOCK `C = adj(R) / sqrt(1 + det R)` with the normaliser
`sqrt(1 - det C)` (`_mR66`), while `XYCouplingSpec`, `Beam`,
`ChromaticityKickSpec` and `LumpedRadSpec` held the Edwards-Teng matrix R
itself, the latter two with form 1 hard-coded; no `ParamMeta` said which, no
test built a `Linear6DSpec` with a nonzero `R1`, and the `Beam` docstring
asserted that `R` was "the element specs' spelling". The same four numbers
given to two constructors built two different coupling maps. Nothing had
failed, because every lattice in the suite and in the owner's studies was
uncoupled: a convention mismatch is invisible until the parameter is
nonzero.

The remedy was structural, not editorial: a value type that carries the
convention once (`EdwardsTengTwiss` with R and its form in the theory note's
(T2)), consumers that FLATTEN it into their own stored parameters so that the
object form and the flat form are bitwise one spec (pinned per consumer), a
conversion inside the one consumer whose storage differs, and the convention
restated in every `ParamMeta` (the F-99 rule). A pre-edit fingerprint of
every flat path (14 SHA-256 hashes, CPU and CUDA) stayed identical through the
batch, which is what let the flattening be added without a tolerance.

Two rules adopted: when a name is reused across constructors, the first test
is a nonzero round trip between them, not the docstrings; and when the
analysis owns a quantity's meaning, the constructors' job is to convert into
it, never to define a second one.

<!-- L2503 -->
## A form-2 point is a form-1 point with its modes exchanged

Measured 2026-11-21 (same record): the Twiss analysis labels mode 1 as the
x-dominant mode, so under `preferred_form = :auto` it presents form 1
whenever that form is admissible, and a `LinearOptics` written in form 2 with
a y-dominant first mode returned from `linear_optics(analyze(...))` as the
form-1 point with beta and alpha exchanged and the same R -- the (T4)
identity, the rebuilt map equal to 1e-13. The first round-trip test compared
labels and failed on a correct result. Rule: a round trip through a
labelling-dependent representation compares the OBJECT the labels describe
(here the map) in every case and the labels only where the labelling is
canonical; a forced presentation (`preferred_form = 2`) round-trips under the
same request and is tested that way.

<!-- L3834 -->
## A bound derived by linearization is an estimate until its remainder is bounded

Unit QA reported a dispersion's stated error `floor N(D) / sigma_min(J_D)` and called it a bound; the
(I1) residual is exactly quadratic in the graph, and the neglected term is largest in the very band the
owner's answer concerned: a graph certified at 0.80 from every invariant graph carried a stated error of
0.66 (review lead R1-6). The suite's only witness had `M_lr = 0`, where the remainder vanishes, so no
test could go red. The Newton-Kantorovich radius, with its condition, is the bound; where the condition
fails the error is unavailable, not small (fix unit FX3). **How to apply:** a stated error lands with a
witness where its neglected term is non-zero and a check that it covers there; a guarantee that holds
only under a condition reports the condition's failure as "unavailable", never as a number.

<!-- L5188 -->
## A unique plane can survive a label tie (2026-12-25)

A 45° transverse roll with distinct phase advances gave an x-area margin
of 4.44e−16 and a z-area margin of 1. The combined tie flag nevertheless
described the longitudinal selection as ambiguous. Check the competing
assignments, the spectral group and the projection separately. An
independent eigensolve after canonical separation can also reverse the
transverse labels. Test the covariance with distinct mode emittances so
the exchange is observable. See the
[coupled optics study](../history/audit_coupled_6d_2026_12_25.md).

<!-- L5199 -->
## Reconstruct against the input before blaming the eigenvectors (2026-12-25)

In the [mode exchange scan](../theory/coupled_6d_continuation.md) the
continued longitudinal plane stayed isolated as its projected area
approached zero. Conjugating the separated map back to obtain a reference
for the full normalizer amplified roundoff twice. Use the stored input
matrix for the residual. The selected 6D vectors can also recover a poorly
scaled transverse frame through the inverse separation. Applying this
last step unconditionally lost symplectic accuracy on a close doublet.
Keep the independent solve and test both regimes against the same
residual limits.
