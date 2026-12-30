# Rounding declarations and witnesses

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

**Correction to L4472, 2026-12-30.** On the third pass, 259 of the 895
particles first became nonfinite at the corrector. The final aperture
stopped 636. The first 16 survived. See the
[particle traces](../history/audit_survival_2026_12_30.md#where-the-losses-occurred)
before using the original attribution below.

<!-- L3894 -->
## A bound in ulps of the output's scale does not compose over a line

The rounding-class line rule took the largest member's bound, then the sum of the members' bounds (plan step
7, unit RC, after the first judged lattice cell broke the max), then exempted a line with one rounding member
(fix unit FXB). The review broke each with a two-element line: a thin lens of k1l = 100 imaging x onto a large
px, then a short drift or an opposite lens bringing it back to a small scale, measured 512 to 768 ulps against
a derived 16 or 24 (leads R1-1, R1-7). Ulps are counted in units of the output's scale, and a line can carry a
large intermediate scale onto a small output, so no rule over the members' bounds is a bound. **How to apply:**
a line of several members that is not all bitwise is judged only where a measured row covers it (matched by its
compiled values and its frames), everything else NOT JUDGED; before declaring a composition rule for a
normalized error, try the member order that collapses the scale.

<!-- L4197 -->
## A triage judges only the instances it runs

The rounding triage's B list named the weak sector bend's `dphi / b0`; the same 1/b0 loss sat at 500 to 1400 ulps of
z's scale in every STRAIGHT magnet with a dipole component (quadrupole, sextupole, multipole with b0 0.01 to 0.02),
where the base even violated its class (CPU-CUDA z 687 against 128), because no regime row or backlog instance had one.
Unit WB's rewrite fixed it in passing; the fingerprint, which has such cases, showed it; review lead R1-3 added the
rows. **How to apply:** when a B signal is a formula's, list every route through the formula (every kind that reaches
it with the term active) and measure each against the exact result, not only the instance that found it.

<!-- L4216 -->
## A regime's bound is read from a grid of the regime, below the first dead instance

The review measured the order-4 drift-kick body at 355 ulps CPU against CUDA at its instance; fix unit FXR's grid over
the turn per step and the gradient found 4980 elsewhere, non-monotonic in both (the point's scale moves with the
optics), and found that beyond a design term of 0.25 rad per step the point's beam dies within three turns on the old
and the new body alike, which a rounding class then reads as every coordinate violated. **How to apply:** before a
bound is set for a new regime, scan its parameters on a grid, check survival first, put the edge below the first dead
instance, and read the bound from the surviving grid's worst at every count.

<!-- L4421 -->
## Small lessons of the simplification note's session

- **One algorithm on both backends fixes their agreement, not their accuracy.** The device's Weideman form run on both
  backends brought CPU against CUDA on the elliptic beams from 228 to 1332 ulps of scale down to 2 to 10, and moved
  neither arm's distance from exact (229 to 1345): "A comparison between backends is blind to an error they share",
  seen from the other side.
- **A "no route" list is a list of untried seams.** The triage's rows with no 256-bit reference (the strong beams, the
  drawing kinds, the turn-table cavity, the runtime rf rows, the particle tunes) were all routed by probe-only methods
  in one unit's session: three seams for the strong beam, one for every draw (the arm's own draws widened exactly),
  two for the turn table.
- **A design note's measurements and its review run in parallel with the writing, not after it.** The author drafted
  every section that did not need the measuring unit's numbers with marked placeholders while the unit measured; the
  coordinator extended the unit's brief mid-run when the draft's proposal (lazy envelopes) needed a number the brief
  had not asked for.

<!-- L4472 -->
## Small lessons of the rounding simplification batch's first session

- **A generic interface resolves to one procedure: cite the one that runs.** Unit UF read PTC's face map through the
  generic `FACE`, which resolves to `NEWFACER` (an exact-form map that also moves x and z), not to `FACER`, which the
  design note cited; the dipole the faces read was the same, the map was not (a row of its own).
- **A wait loop whose pattern is in its own command line never ends.** `until ! pgrep -f "probes/lattices.jl"; do
  sleep 15; done` matches the shell running it, so a unit's watchers outlived the unit (stopped by hand). Use a pattern
  the loop's own text cannot match (`pgrep -f "[p]robes/lattices.jl"`) or wait on a pid.
- **A Major read in one metric is closed by the census in the next.** R2-14 (plan step 9d's `:exact` body with a
  gradient, 66 to 8660 ulps at 3 turns) read 0 of 35 B in the element-boundary scale on both arms, the CUDA arm's
  distance included for the first time: the earlier lesson's "re-read every witness under a new metric" bought a unit
  of work (U5's rewrite) back.
- **A stopping rule relative to the sum never holds when the sum is zero.** The 256-bit w(z)'s Dawson form stopped
  when a term fell below 2^-(p+20) |sum|; at z = 0 every term and the sum are 0, so `<` never held and the validation
  script sat in the loop for 21 minutes. A relative test needs an absolute floor or an exact-zero exit.
- **A probe of 16 particles loses none.** The census verified every reference on 16 particles; the composed line loses
  895 of 2000 to its aperture, and the first BigFloat w(z) threw on the lost particles' NaN. A check of a route's
  arithmetic runs at least once on a beam that loses particles.

<!-- L4505 -->
## A unit that removes one of two merged causes re-reads the declaration that remains

Unit U1a derived the near-round strong beam's declared bound (8192) from 1029 ulps read while the device algorithm's
declaration was merged into the same op; unit U3 then replaced the device's w(z) and removed that declaration, and the
near-round bound stayed, eight times what the rule gives on the new tree (worst 145.6 ulps, rule 1024), its witness at
1.03 of the exact bound (lead RV-3). A bound measured with two causes acting is the larger cause's. **How to apply:** a
unit whose change removes a cause, or moves a kernel a declaration reaches, re-reads every declaration on the ops it
touches by the declarations' own rule, and its report lists each with its old and new bound.

<!-- L4535 -->
## Small lessons of the rounding simplification batch's second session

- **A subagent's report is its final message.** The harness refuses a subagent's write of a report file under `/tmp`;
  the coordinator saves the final message beside the unit's evidence.
- **A wait loop for a run the unit later stopped never ends.** Unit U3 stopped a suite run to rebase and left three
  shells polling its log for the run's last line; as with the first session's U6, the coordinator stopped them.
- **A tree copied under the main checkout reads the main repository's git.** Unit U5 ran suites from copies under
  `result/`; when `main` moved mid-run the suite's accounting reported a commit mismatch with every row green.
- **`muladd` folded at compile and fused at run time can differ by one ulp.** Unit U3's literal-argument test of the
  Horner steps read one ulp off the run-time value; `fma` gives one result in every context.
- **A top-level `for` loop runs in the world age it started in.** Unit U3's first cost probes redefined a method inside
  such a loop and measured the original under every variant's name (equal hashes): `@eval` and `invokelatest`, or one
  process per variant.
- **Accuracy in Float32 bought with Float64 arithmetic costs several times on a consumer GPU.** Unit U3's Float32 w(z)
  evaluated in Float64 kept Float32 within the exact check and made a Float32 strong-beam turn 4.3 times slower on the RTX
  4500 Ada (Float64 unchanged): measure each precision's device cost before choosing the evaluation precision, and give
  the owner the trade.
- **`only=` names a suite file without `.jl`, and a suite run reads the working tree.** The coordinator's first check of
  the rounding files exited at once on `only=rounding_float64.jl`; an unindexed document added to `docs/` while a suite
  runs turns its architecture check red, and a commit mid-run its accounting: draft in scratch, commit between runs.

<!-- L4556 -->
## An edge read off a few scan points is not an onset

Unit F2 of the simplification batch's third session moved five declared guards to the first B its scans read (a pitch of
0.1 mrad, an offset of 0.5 mm, skew content of 0.03, eta 0.08, 64 steps). The second review pass found a B undeclared just
beyond each, on magnets the scans did not use (a 3 m quadrupole pitched by 1e-7 already reads 5.3 times the bound) and
between the scan's own points (the 1 m body at 50 to 62 steps: B at five of seven counts, A at the two between): the B is
not monotonic in the guard's quantity, and its size grows with length and strength. Instances the base declared read red.
Unit F7 returned the edges to the base's with the factor between the bound and the inside readings stated, keeping a
narrower edge only where a dense scan of long and strong magnets read every instance beyond it at most about 0.8.
**How to apply:** narrowing a guard is a claim about every instance beyond the edge; it needs a dense scan over the
longest and strongest magnets of the regime, not the scan that found the B; by default keep the wider edge and state the
factor.

<!-- L4640 -->
## A bound taken from the worst instance of a cause applies to its best

Four times in the fourth session a declared bound, correct by the census's rule for the instance that set it, held
instances of the same cause that read far less, so a defect there passed: the pitched frame's CPU-against-CUDA 16384 at
any pitch (a planted 4096-ulp device defect at 1e-6 rad passed; the base caught 256), its exact 32768 at any pitch
(slightly pitched magnets reading 1.6 to 64 ulps held at 32768), the near-round cause widened to x, y and pz at 2048 for
one wide beam (21 rows reading 1 to 4 ulps there), and the solenoid band's 16384 from a 0.1 m magnet (long solenoids
reading at most 465). Each was split on the quantity its reading follows: the pitch's quantum, the beam's core radius,
|ks|. **How to apply:** a new or widened bound is read against the best instances it covers, not only the worst; when
they differ by more than the rule's factor of four, find the quantity the reading follows and split the cause on it, or
scale the bound by it.

<!-- L4652 -->
## A declaration on an element changes how every line holding it is judged

Unit D declared a CPU-against-CUDA bound for the pitched frame from a pitch of 6.1e-5. The reader's member rule, written
when only the quarter turn declared one, turns G NOT JUDGED on any line holding a member with such a bound, so every
misaligned lattice with a typical pitch would have lost G on every element; no row of the set is such a line, and the
suite stayed green. The reviewer's planted defect on a pitched FODO cell found it. A floor (the line's G bounded by the
larger of its own envelope and the members' declared bounds) kept the base's sensitivity. **How to apply:** a
declaration that adds a CPU-against-CUDA bound, or any member-level verdict, is checked on a line holding the member, with
a planted defect, before it lands; a member rule written for a rare cause is re-read when the cause becomes common.

<!-- L4662 -->
## A survival check on the bare element misses what its placement does

F7's translated strong quadrupole, the third session's witness for a declaration stricter than X, was a dying beam: the
survival check tracked the bare magnet while the offset pushed the beam into it, so the row was read at 2 turns while
298 of 400 particles were lost at turn 2, and its "envX about 400" was the blow-up. Read on the magnet as tracked, the
same instance reads 6.68 ulps at its one turn. **How to apply:** a check that decides which turns or which instances are
judged runs on the element exactly as the line tracks it (misalignment, tilt and any wrap), and a probe that prints "ok"
from the violations alone also reads the losses check.

<!-- L4671 -->
## Small lessons of the rounding simplification batch's fourth session

- **A warp that straddles a branch pays for both sides.** W's Maclaurin series below |z| = 1 made the elliptic Float64
  GPU kick 40% slower (4.41 against 3.15 ns); the reviewer sorted the particles by side and read 2.94 against 3.21: the
  series alone is cheaper. Time a device branch on unsorted and sorted inputs before reading its cost as arithmetic.
- **`Base.tail` of a long tuple compiles to a dynamic call on the device.** A 39-coefficient tuple walked by `Base.tail`
  failed `@cuda`'s IR check (`argtail`); a loop over the whole tuple from index one compiles.
- **A reviewer reading a unit's working tree shortens the loop.** Two of the four Majors were sent to their units from a
  preview of uncommitted work, while the units still held the context to fix them; every Major and Minor was fixed before
  its unit landed.
- **A unit that knows both intents resolves the conflict.** D and S edited the same docstring list and witness table;
  rebasing each onto `main` by itself, after the coordinator's trial cherry-pick named the conflicts, cost the
  coordinator no hand merge.
- **A suite run's tree goes outside any checkout.** The reviewer's preview tree under `result/` read the main checkout's
  HEAD in the driver's recorded-commit check, and a unit landed mid-run: one false red. (The second session's lesson,
  met again by a reviewer.)

<!-- L4688 -->
## A cause that one member of a line declares can hide what no cause names

The faces' offset session (2026-12-13, record [`history/faces_offset_horner_2026_12_13.md`](../history/faces_offset_horner_2026_12_13.md)) set out to remove a cause that bounded z
alone (a pitched frame's faces' offset), its B gone once the offsets were formed from small quantities. The reviewer
read the instances the cause reached as the suite reads them and found misaligned beam lines holding bends whose x and
px read up to 47 of X with no cause naming them (lead RV4-4): Float32 read them RED already, Float64 read "ok" only
because the z-only cause, fired by any pitch and by the rounding-noise pitch sine of an offset-only girder, made the
girder a line with a declared member, and the reader's member rule turns X off on every coordinate of such a line. The
removal would have turned them RED; no row of the instance set was such a line, so the suite would have stayed green
either way. Unit F gave those lines a cause of their own before the removal. **How to apply:** before removing (or
narrowing) a cause, read every instance it reaches with the cause gone, lines holding the element included, and give a
B the member rule was hiding a cause of its own first; a line whose only declared op is its wrap is judged by the
member rule on every coordinate, not only the ones its cause names (the row "A misaligned line's declared wrap silences
X on all its coordinates").

<!-- L4713 -->
## Small lessons of the faces' offset session

- **A 256-bit reference computed through the code under test checks its rounding, not its algebra.** F's first red-first
  test compared the new delta's frames with the same delta in BigFloat; a delta composed in the wrong order passed 4074
  of 4075 assertions and one without its cross term all of them (lead RV4-1). Its references now avoid the delta: the
  rotation matrix minus the identity in 256 bits, and the base's difference of the faces.
- **Removing a cause's B moves the beyond rows too.** Two rows asserting an undeclared B beyond the pitched frame's 10
  mrad edge had read z, the faces' offset; with z fixed they read no violation and the declared-classes testsets went red
  (unit F's first run). A beyond row is re-read with the cause it borders.
- **A helper that reads a declaration meets `nothing` once a cause can disappear.** The pitched frame's CPU-against-CUDA
  helper took a removed cause's declaration as given and threw a MethodError that stopped `rounding_float64.jl` with 9
  units unrun (unit F's second run): every reader of a declaration takes "none declared" as a value.
- **A bound narrowed to the worst instance of one cause can fall under the rule where causes merge.** Unit F's Float32
  curved bound 65536 -> 32768 left a pitched curved frame's px, where two causes merge, 3.1 times inside the bound
  instead of the rule's four (lead RV4-10); the merged coordinate is read as its own instance set.
