# Magnet kernels and derivatives

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L4163 -->
## A cancellation between two maps is cured by a design they share, not by reordering their sums

Plan step 9b (2026-12-09/10, record [`history/design_signals_2026_12_10.md`](../history/design_signals_2026_12_10.md))
rewrote the drift-kick body, where the curved drift turns px by sin(h d) and the dipole kick takes it back. No
reordering of the sums could fix it: any form that still multiplies the rounded `sin(fl(h d))` against an O(1)
momentum carries eps(sin(h d)) into px. What fixed it (unit DK) was carrying the particle as its departure from an
exactly defined design (the on-momentum particle entering the step on the axis) and forming the design's end from its
identities, so the rounded rotation only ever multiplies small quantities: px 2440 -> 5 ulps of scale from the 256-bit
result. Two things followed. x, which the brief and the triage had read as px's error propagated, was a cancellation of
its own (the design's excursion h d^2/2 against a beam of 1e-4: 70 to 450 ulps with px alone fixed). And where a
design is only the constant part of a kick, the kick's linear part at the design's stations stays in the departure:
under the order-4 integrator with a gradient the remainder is 400 to 5000 ulps (review lead R1-2; fix unit FXR measured
that composing it in the kernel only moves the rounding, the substep terms' net being the integrator's own quadrature
error with no closed form). **How to apply:** when one map takes back what another gave, write both as departures from
the trajectory the large terms describe and form that trajectory analytically; after each rewrite re-run the exact
reference on EVERY coordinate before calling the rest propagation; and say which part of the field the design carries.

<!-- L4189 -->
## A kernel identity derived for a forward step is probed at a backward one

Unit WB's chord form (the arc is its chord times (theta/2)/sin(theta/2)) assumed a positive step; the order-4
integrator's Forest-Ruth substeps are negative, and the first fingerprint moved z by 2e5 to 3e12 ulps of scale on every
order-4 body with a dipole. Every probe the unit had run used L > 0. **How to apply:** a body-step rewrite is probed at
L < 0 and at every integrator order before its first fingerprint; the fingerprint, which runs order 4, is the net that
caught it, not the plan.

<!-- L4206 -->
## A compile decision read in a dual type reads the partials at a tie

Unit DK's route decision called `Float64(real(x))`, which has no method for a ForwardDiff dual: every curved magnet
with b0 = 0 stopped compiling under a parameter derivative (review lead R1-1, a regression no suite test covered).
Deciding "in the element's own real type" would not have been right either: ForwardDiff 1.x orders `<=` and `==` by
the partials where the values tie, and the route window has binary-exact ends, so a dual of partial +1 would take
another kernel than its primal. Fix unit FXR reads the primal (`_primal`, one method in the ForwardDiff extension).
**How to apply:** a compile decision that must follow the primal reads the primal; its test differentiates through
every route, AT a tie, with both signs of the partial, against a central difference and a complex step.

<!-- L4254 -->
## Small lessons of plan step 9b

- **A run reads the checkout it was started in.** The coordinator cherry-picked a unit's commit into the main checkout
  while a suite run launched from it was starting; the run's MPI children would have compiled the new tree into the
  same depot. It was stopped within seconds and restarted from a detached worktree of its own. A reproduction or a gate
  runs from a tree nothing else will change (a worktree, a depot of its own); integration waits for it.
- **A `pgrep -f` wait loop matches its own command line.** Five of a unit's `until ! pgrep -f "<pattern>"; do sleep 5;
  done` loops ran for two hours after the unit finished, each matching the shell that ran it. Wait on a pid, or on the
  run's notification.
- **Naming a condition is not arithmetic-neutral on the device either** (beside "Removing an untaken branch ..."): unit
  WB's `cfree = <the branch condition>; if cfree`, tested again after the branches, moved CUDA's x and px by up to 11
  ulps of scale with the CPU bitwise, and a second use of `h * x` turned off the device's fma for `q = 1 + h x`. New
  work goes inside the branch that needs it; a reused operand product is spelled (`_mul_rn`) and A/B'd in the real
  kernel.
- **A silent testset is bounded by the sum of its bounds.** The seam testset waited on six launches and four contract
  legs of 1800 s each, more than the parallel driver's two-hour idle limit with no hang at all; it now prints a line as
  each launch and each contract check ends.

<!-- L4272 -->
## A design formed at compile is the exact design, not the kernel's rounded one

Plan step 9d (2026-12-10, record [`history/designs_at_compile_2026_12_10.md`](../history/designs_at_compile_2026_12_10.md))
moved the bends' design orbits out of the kernel and formed them once at compile in 256 bits. Unit SD tried a variant
whose design followed the kernel's own rounded step lengths and turns (so the design would be "the kernel's" design)
and measured it far worse: a sector drift-kick body at nst 3 read px 157 ulps of scale from the 256-bit result over 3
turns, at order 4 2580, against 6.0 and 8.1 for the design formed from the exact lengths and turns (the base 6.9 and
8.2). A design that follows the rounded steps IS the rounded map, and its error accumulates over the steps and the
turns exactly as the cancellation it was meant to remove. **How to apply:** form a stored design from the element's
stored parameters with exact lengths and turns, round each number once, and let the kernel carry only the particle's
departure from it.

<!-- L4284 -->
## Reading the primal can delete a derivative

Plan step 9b's small observation (2) proposed reading `bend = !(b0 == 0)` on the primal, as the drift-kick route had
been taught to, so a dual b0 of value 0 would take its primal's arm. Unit SD measured that first: on the primal's arm
(the drift, which does not read b0) every derivative in b0 at b0 = 0 is zero (dx/db0 -0.124 and dpx/db0 -0.494 against
0.0, a central difference and a complex step agreeing with the bend's), while the bend's value is within 7e-18 of the
drift's. The rule was kept and the defect underneath fixed instead (the bend's own regime test, read in the dual at a
tie, sent a partial of +1 to a 1/b0 form: z's derivative NaN). **How to apply:** a compile decision reads the primal
where both arms carry the derivative and only the route must agree; where one arm does not depend on the parameter at
all, the arm that does is the one a derivative needs: measure the derivative on both before choosing.

<!-- L4306 -->
## A cost moved to compile is paid on every route that recompiles

Plan step 9d moved the design formation from the kernel (per particle per turn) to the compile (once per element),
which recovered the GPU's per-turn cost (the drift-kick ring's Float32 turn 3.60 -> 1.02 ms), and the review found the
price where nobody had measured it: every route that RECOMPILES pays the 256-bit formation again (a task recompile of a
192-element arc 4.2 -> 10.6 ms, a reference ramp +30 ms per turn, a parameter gradient x7.5 and a Hessian x18.5:
every dual evaluation recompiles). Fix unit FX2 memoized the formed designs on their exact inputs (a ring's identical
bends form once; a scan revisiting values reuses them) and took a dual's value from its primal's memoized design: back
within 7 % of the base wherever values repeat; a never-seen value still costs 2.5 to 15 times the base's compile.
**How to apply:** when work moves from the kernel to the compile, measure the compile on every route that repeats it
(knob scans, ramps, derivatives, MPI ranks, a precision conversion), not only the first compile.

<!-- L4318 -->
## A memo keys a function, not its methods, and a dual is not a key

Fix unit FX2's memo keys a design on the element type, the formation and the exact argument values. Review lead R2-10:
redefining a formation or one of its helpers in a live session (an `@eval` A/B, a Revise edit) leaves the designs
already memoized formed by the old definition, silently; keying on the world age would empty the memo on every
recompile (a `compile_runtime(line)` advances the world counter by 1). And a ForwardDiff dual cannot be a key at all:
its `isequal` and `hash` read only the value, so two seeds would share an entry. **How to apply:** state what a memo's
key does not see beside the memo, give the reset its name, and never key on a type whose equality ignores part of it.

<!-- L4327 -->
## A warning's trigger borrowed from a rounding class is not a survival criterion

The owner's answer at plan step 9d's interview put the large-step warning on the drift-kick body's design-term edge (q
= 0.25 per body step, where plan step 9b's class point lost its beam). Review lead R1-1 ran 280 bends 100 passes each:
q misses losses where the kick's gradient on the design vanishes (q = 0 at 1.0 rad in one step) and inside the edge
(0.6 rad in one step, q 0.216), fires on beams that live 1000 passes, and the nst it names can bring q inside while the
beam still dies. The message was rewritten to claim only the measured range, and a survival criterion became an owner
question. Lead R2-3 then found the first widening (any kick dipole) warning on a 1e-6 dipole field error of an `:exact`
bend, and its correction (|K0| >= h/2) silenced split dipoles that lose their beam (lead R2-11: 21 silent losses on the
reviewer's grid against 10): the term that separates them is the design's excursion from the curvature the exact map
does not carry, |h - b0|. **How to apply:** a trigger taken from a rounding class's edge is labelled as such; every
change to a trigger is re-run on the grid that found the previous defect, in both directions (silent losses and false
alarms); and a single element repeated many passes is its own optics: an `:exact` bend with a gradient is lost there
too, so a "lost after 100 passes" verdict needs the `:exact` twin as its control.

<!-- L4342 -->
## A cheaper derivative route is checked on second derivatives too

Fix unit FX2 formed a dual's partials with the kernel's forms in the dual type: first derivatives within 6e-16 of the
256-bit dual's, a Hessian 1.5e-12 off at a weak bend near b0 = 2h, where the exact forms in the dual type give 1.9e-16;
the drift-kick body's partials in a Float64 dual read 1.4e-13 (its drift's turn against the kick's design term) and
needed a 128-bit dual. **How to apply:** a cheaper route to a derivative is measured against the exact one on the
Hessian and at the regime ties, not only on the gradient.

<!-- L4350 -->
## Small lessons of plan step 9d

- **A subagent's report file may be refused; the coordinator saves it.** Four of the session's units and the review had
  their Write of a report refused by the harness and returned the report as their final message; the coordinator wrote
  each to the scratch directory the evidence is assembled from. A brief says where the report goes AND that the final
  message carries it in full if the file cannot be written.
- **The worktree guard's "git" check matches inside words.** A unit's heredoc containing `sigdigits` or `digits` was
  refused as a git command outside its worktree. Write such probe files with the Write tool.
- **A same-anchor merge took a shared `end` again** ("A same-anchor merge can take a shared `end` as context"): two
  units' testsets added at one anchor; the resolution kept both and re-added the lost `end`; the top-level testset count
  of both parents was compared to the merge's (113 + 1 + 3 = 117).
- **A unit's renamed helper breaks a sibling's caller** ("Two fixes that are each green alone can leave a seam between
  them"): unit SD replaced `_dk_dipole(elem)` by `_dk_dipole(kn, psi)` while the coordinator's warning, written on the
  base beside it, called the old method; a grep of the helpers both commits use, at integration, caught it before any
  run.
- **A log a spawned child writes is read after the child writes it, not after the spawn returns.** The heartbeat
  testset's spy `sh` logs each watcher start from the child; the fast lane under eight workers read the log empty right
  after the spawn (a flake the full gate had passed 33 minutes before), and a one-turn run's watcher can be killed at its
  release before its spy logs. A positive read waits, bounded, for the count it expects, and a short-lived child is held
  alive until it has written; forcing the race (a delay in the spy) is the red check.
- **The extracted runner does not load ForwardDiff.** A block that differentiates errors extracted on every tree; load
  it from a scratch environment through `LOAD_PATH` (`push!(LOAD_PATH, <env>); using ForwardDiff`) before including
  `test/run_extracted_testsets.jl`.

<!-- L4451 -->
## A survival verdict at compile keeps its own memo

Unit U6 of the same session put the large-step warning on a survival criterion that tracks a probe through the magnet
and through twins built only to judge it (the `:exact` twin, the remedy's step counts). Forming those twins' designs
in the shared design memo moved the hit and miss counts plan step 9d's memo testset pins (four failures in
`only=elements_tracking`); forming them unmemoized doubled a warned magnet's compile. A private memo for the judging
magnets (`_DK_SURVIVAL_DESIGNS`, selected by a scoped value) kept both: the public memo still means "the designs of
compiled elements". **How to apply:** an auxiliary computation at compile that builds objects of the same kind as the
compile's own gets a memo of its own (same lock, same bound), so a pinned count of the public one keeps its meaning.

<!-- L4514 -->
## A stored design is of the design's size: an eps change in its integrator shows whole

Unit U5 made the Float32 order-4 integrator's Forest-Ruth coefficients consistent in T. Forming the bends' stored
designs with the element's own rounded set made the Float32 drift-kick pins three to five times worse in one pass (k1
1.0 at nst 3: 41.5 ulps of scale against 7.82): the design orbit is of order the bend angle while the beam is of order
1e-4, so an eps(Float32) change in the design's step lengths lands on the beam undivided. Forming the design with the
working type's consistent set in 256 bits gave 7.64. **How to apply:** a quantity computed once at compile and
subtracted from a small beam is judged at the beam's scale: form it exactly (in 256 bits, with the coefficients the
kernel will use) and measure a change to it on the beam's coordinates, not on the design's.

<!-- L5347 -->
## A symplectic map can still have the wrong derivative (2026-12-27)

In the [sector control](../history/audit_trajectory_2026_12_27.md#compensated-momentum-in-the-eight-cell-reference)
reversing the skew sign kept the kick canonical and passed the
symplecticity rule in all 12 cases. A Jacobian entry missed by at
least 0.12470 in each. Check a derivative against independent dynamics
as well as the symplectic form. Compensation lowered a scaled residual
while increasing an entry error even without a planted defect.
