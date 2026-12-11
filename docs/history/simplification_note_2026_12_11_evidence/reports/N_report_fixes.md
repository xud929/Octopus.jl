# Author N: the fix pass on the independent review (2026-12-11), as returned to the coordinator

Saved by the coordinator from the author's final message (the harness refused the author's write of this file). The
note: `docs/design/rounding_simplification.md`, 848 lines (703 before this pass). New evidence in `probes/N/`:
`line_scale.jl` / `.out` (the element-boundary scale on lines, CPU, pinned 40-47) and `line_scale_first_attempt.out`
(its first run, stopped when its case-L rows showed z drifting: it tracked the 256-bit reference element by element,
and on case L, which holds an rf cavity, that reference drifts in z; the note cites it as the reason the scale is
recorded inside the reference's own run; it ends with the kill trace). The reviewer's files cited `R/<file>`, merged
flat.

## Each lead's disposition

**Majors.**

- R-1, fixed (sections 1, 2, 4.1, 11, Q12): in the new metric both lens rows read 1.0 to 3.6 ulps on the CPU arm, both
  precisions (`N/line_scale.out`); R1-1 was the scale dip, R1-7 py ending about 400 times below the value it passes
  through between the lenses. Both become the metric's witnesses (red in today's metric, A in the new one). X's red
  witnesses are the declared classes' inside instances plus a synthetic pair; a new tripwire: a declaration none of
  whose inside instances is still beyond C_A(P) is red. The policy's item 7 (line cancellations NOT JUDGED) closes.
- R-2, fixed (sections 4.1, 4.2 rewritten by mechanism with the reviewer's eta data, 2, 11, Q13): the Float64
  near-round B declared on the kernel's own eta (the smallest over the op's slices), guard at 0.2 (the host arm 0.52 of
  the bound there), an exact bound on both arms, CPU against CUDA left to G, outliving U3; rows at eta 0.005, 0.02,
  0.05, 0.1, 0.2, an elliptic beam at 0.8 and a flat beam; Float32 "both arms fit as run" (the device arm's margin 1.1
  at eta 0.05; the host-run Weideman form 1.13 / 1.07 at eta 0.05 / 0.07); U3 done when every instance from eta 0.2 up
  passes G and X with no class, the two `cuda.jl` lines judged by G again, the near-round rows inside their
  declaration.
- R-3, fixed (section 1 item 5, section 5, Q15 new): on a line holding a member whose declaration bounds CPU against
  CUDA in that precision, G is NOT JUDGED and named with the member and its row, in the suite and the contract alike
  (the contract's metrics name the member); no line-level or composed bound returns. Until U3 lands it names the two
  `cuda.jl` lines and any user's Float64 line holding an elliptic strong beam.
- R-4, fixed (sections 1, 5, Q12, U0 / U1): the metric becomes the element-boundary scale (the largest |c| of the
  256-bit reference over the input and every element exit up to turn t), recorded inside the reference's run.
  `N/line_scale.jl` on the CPU arm, both precisions, 1 to 3 turns, envX taken as 1 (a strict floor): case L at 8 and
  16 cells with nst 1 / order 2, nst 1 / order 4 and nst 8 / order 4, the six lattice cells, the lens rows; the
  16-cell sliced line the reviewer flagged (x 594 ulps) reads 69 at worst; the largest k needed with P in element specs
  6.0 (Float64) and 8.7 (Float32), so k = 16 leaves 2.7 and 1.8; P stays in specs (counting kicks spreads the need no
  less: 0.7 to 5.8 against 0.8 to 8.7). k = 16 is the value the data so far supports; it lands only after the census
  (U0) re-reads it on a grid (orders 2 and 4, nst 1 to 8, 8 to 32 cells, 1 to 20 turns), since order 4 is measured
  only to 16 cells and 3 turns and longer runs only at order 2 in a turn-end scale.
- R-5, fixed (section 10 rewritten with the compile cost, sections 1 and 2): a new `arms` field on instance rows; case
  L is `:cpu` (X on the CPU arm only, the CUDA script skips it; its CUDA compile 50 to 374 s per precision). The added
  rows about 60 per precision under the row rule, their compile estimated 2 to 3 min per precision from M5's averages
  (not measured). The rounding measurement splits into two suite files, one per precision: Float64 worker 13 to 18
  min, Float32 13 to 15 (one worker would be 22 to 28); `tracking_backend_consistency.jl` about 15 to 17 min against its
  1800 s guard; the gate's wall about 27 to 29 min against 31.9 today. All estimates; U1 reads the real minutes.

**Minors and Infos.**

- R-6, fixed (sections 9, 4.3): new rows `elements_tracking.jl:2047`, :4357-4362, :6482, :7277, :10082-10139;
  `tracking_backend_consistency.jl` :282, :304, :323, :377, :501; `lattice_cells.jl:259`; `cuda.jl:1656`, :1670 with
  `Track.jl:1023-1031`; the docs row cites the theory note at :1044, :1049, :1596 and `gpu_line_segments.md:425`; the
  removal tripwire names the old metric keys and `_cross_backend_measured_particles`; the two `get(..., default)`
  readers index the new keys (a missed rename throws); the split class gets its own point check (`n ==
  _CUDA_SPLIT_PARTICLES`, 10000).
- R-7, fixed (section 3): 230 routed today, 259 with M's strong-beam and draw seams, 266 with M3's prototypes;
  verified: the 26 strong beams, the 4 runtime rf rows, the 2 radiation rows; unverified (they fail the leaf check):
  `rf modulated`, `crab modulated`, `linear6d particle tunes`, the composed line; U2's red-first tests add the leaf
  check on `crab modulated` and the composed line; "all 266 routed and verified" claimed only after the widening
  through T.
- R-8, fixed (section 11): UF, then U0, then U2 with U6 beside it, then U1 integrated on U2's tree, and U3, then U5;
  `_lattice_survives` and C_A(P) move into U1; U4 removed; three sessions.
- R-9, fixed (section 6.3): the survival threshold becomes U0's measurement on FX1's grids, both directions, the
  `:exact` twin as control; 0.4 the starting point.
- R-10, fixed (section 1 item 4, a `coordinates` field): declarations replace G and X only on the coordinates they
  bound; the untouched check runs on a declared instance's other coordinates.
- R-11, fixed with a correction (section 7): U6 adds a ring of combined-function bends (the ESR translation's arcs);
  G1's must-not-warn set holds 30 negative-k1 magnets beside the 35 dipoles (`N/warn_candidates.out`), not only k1 = 0.
- R-12, fixed: the CUDA arm 170 to 823 in section 4.1; section 4.2 separates the device arm (6.84 to 9.44) from the
  host-run Weideman form.
- R-13, fixed: the status block's quotation split into the policy's two places.
- R-14, fixed (section 3's floors): a Float32 arm rounds `SQRT2` and `SQRTPI` to T (`strong_beam.jl:2115`, :2118)
  while the reference widens the Float64 literals: up to about half an ulp of the kick, a code constant the widening
  through T does not reach.
- R-15, fixed with a correction (section 6.1): the 35 B's stand under the rule as written (per coordinate, each beyond
  64 x max(envX, 1) of its own coordinate, those envX 0.002 to 0.016); the four values the lead names (65.9 to 70.9)
  fall within the bound only with the largest envX over all six coordinates (1.42 to 1.43), which is not the rule.
- R-16, fixed (section 2's row rule, section 6.1): rows also stay for parameter ranges within a factor 2 of their
  bound; an edge keeps its inside row too when its outside row reads within a factor 2; G misses parameter-range B's
  (R2-14, FX-KR at `../history/gpu_segments_2026_12_08.md` lines 137-139, the near-round beam), so the instance set is
  the whole of X's reach.
- R-17, fixed (Q4): the 1.4 min is the one-run column with no envX; with the strong beams declared the lazy runs 2.1
  min; CI's runner slower (`mpi.jl` 61.3 min in run 524 against 27.0 locally); the shard's minutes read from the first
  CI run.

## Questions changed or added

Q12 changed (the element-boundary scale; C_A(P) = max(64, 16 sqrt(P)) x max(envX, 1), P in element specs; k = 16,
the lines measured needing at most 8.7, re-read by the census; the policy's item 7 closes; default yes). Q13 changed
(the Float64 near-round B from the switch's edge to about eta 0.1, guard 0.2; the Faddeeva difference's cancellation on
both arms, G holding; rows across eta; the cure must reach eta 0.1; default yes, declared). Q15 new (G NOT JUDGED and
named on a line holding a member whose declaration bounds CPU against CUDA, suite and contract alike; until U3 any
user's Float64 line holding an elliptic strong beam; default yes). Q4 changed (the numbers and the CI caveat; default
yes). Q8 changed (the device's algorithm class declared at every eta until U3; Float32's margin 1.1 at eta 0.05). Q14
changed (the untouched check also on a declared instance's unbounded coordinates). Q1, Q2, Q10 wording only.
Engineering defaults added: the two suite files by precision; the `arms` field; the element-boundary scale recorded
inside the reference's run; the stale-declaration tripwire; the row rule by parameter range; one declaration per op,
the larger bounds and both rows where two causes overlap.

## The near-round row (title and cause for the ledger)

Title: "The strong beam's Faddeeva difference loses digits in Float64 near round (eta below about 0.1)". Cause:
`_elliptic_gaussian_kick_principal` forms the kick as `A * (faddeeva_w(z1) - B * faddeeva_w(z2))`
(`src/elements/strong_beam.jl:2119`); near round the two terms approach each other and their difference cancels. In
Float64 each arm (host `erfcx` or device Weideman alike) is beyond C_A max(envX, 1) of the 256-bit result from the
near-round switch's outer edge, eta 4.4e-4 (`strong_beam.jl:1864-1867`), to eta 0.05 (the host arm 9.05 times the
bound at 5e-4, 2.26 at 0.005, 1.45 at 0.02, 1.08 at 0.05), at the bound near 0.07 to 0.1 (0.92, 0.997), 0.52 at 0.2.
Below the edge the near-round series and its blend carry the round-at-IP beams (up to 11.7 times). G holds (CPU against
CUDA at most 9.0 times envT). Float32 within the bound everywhere measured (the device arm 0.905 at eta 0.05). Not the
switch's balance (which acts only below 4.4e-4); no Faddeeva algorithm removes it. The class edge
`_ROUNDING_EDGE_NEAR_ROUND_ETA = 0.01` (`strong_beam.jl:727`) is not the kernel's edge; no regime row between eta 0.01
and 0.98 today. The cure: a formulation without the cancellation reaching eta about 0.1 (a near-round expansion carried
that far, or the difference formed from small quantities); no candidate measured. Until then a Float64 `DeclaredClass`
guarded at eta 0.2 with an exact bound on both arms, rows at eta 0.005, 0.02, 0.05, 0.1 and 0.2. Evidence:
`M/m1_table.md`, `R/r_strong_unchosen.out`, `R/r_strong_eta_scan.out`.

## Not verified

The element-boundary scale on the CUDA arm, with envX (taken as 1), beyond 16 cells or 3 turns at order 4, or on any
line but case L, the six cells and the lens rows; its recording hook has no `src/` form or prototype. Estimates only:
the added rows' compile, both rounding workers' minutes, the backend script's minutes, the gate's wall. The untouched
check not prototyped. The new metric's effect on single elements beyond the reviewer's re-read of the declared B's.
The draw seam's ScopedValue under worker tasks (unit M used a global `Ref`). The turn-table digest over Float64 values
and the widening through T in `src/` form. R2-14's mechanism; the Float32 off-h dipole on the device. No near-round cure
tried. R-11's correction read from the author's earlier output, not re-run.

# The last fix pass, on the review's second pass (as returned to the coordinator)

The note: 892 lines (848 before), no new probes. R2P-1 (Major) fixed in sections 4.1, 6.1, 2, U5 and Q9: the R2-14 row
reads B in today's metric and A in the new one on the six re-read instances (0.07 to 0.81 of the bound,
`R/r2_singles_steady.out`), not declared unless the census finds a B; section 4.1's closing paragraph lists every B
that stays B in the new metric (the Float32 drift-kick dipole off h among them, 1.7 to 4.8 times); section 6.1 retitled
"likely a metric artifact, pending the census", stating for the owner that the Major taken in with answer 3 is likely
an artifact of today's per-turn scale and that its row closes on U0's numbers if all 35 pass; section 2's row-rule
examples FX-KR and the near-round strong beam; U5's R2-14 work and red-first test only if U0 finds a B. R2P-2 fixed
(section 1 item 5, Q15, U3's done-when, the readers table): until U3, G NOT JUDGED in Float64 on the backend script's
composed line (it holds the 110 x 12 um elliptic beam, `Contracts.jl:2556ff`), the two `cuda.jl` lines and any user line
with an elliptic strong beam; any line holding a quarter- or half-turn bend NOT JUDGED in the precisions its
declaration bounds; a Float64 twin of the composed line without the strong beam runs beside it until U3. R2P-3 fixed
(section 10, the readers table): the quick mode runs only its `QUICK_SET` (`rounding_triage.jl:463`), no `:cpu` row;
the full mode runs case L on both arms; no gate reader compares CPU against CUDA on case L, as today (the split class's
run of case L in `cuda.jl` is CUDA against CUDA). R2P-4 fixed (sections 4.1, 10): the stale-declaration tripwire uses
X's test, the declaration's witness (one inside instance per declaration and precision) still beyond C_A(P) x
max(envX, 1), each witness running its own envX (about ten declarations, seconds each, 18 to 42 s for a strong-beam
witness). R2P-5 fixed (section 5, Q12): the largest need 6.0 (Float64) and 9.85 (Float32; case L at 32 cells 8.85 and
9.49), the Float32 margin 1.6, rising with turns; the census's 10- and 20-turn points decide k. R2P-6 fixed (section
4.3): the removal tripwire names the prefix `:rounding_class_` (all eight keys). R2P-7 fixed (section 9): the PSD row
cites `R/r_cholesky_psd.out`. R2P-8 fixed (section 1): the hook in the CPU route's elementwise plan
(`phase6d_track.jl:277-297`; a spec is one runtime op, `R/r2_ops_of_specs.out`), the reader asserting the recorded plan
(`:cpu_tracking_plan`, strategy `:elementwise`; the scalar plan `_HostLineMap` has no element exit), the per-op
reduction a concurrency surface (U1's: the `Core.Box` tripwire and thread-count invariance at four threads). R2P-9: the
reviewer's self-corrections, nothing to change. Changed questions: Q9, Q12, Q15. Not verified: which precisions the
quarter- and half-turn declarations bound CPU against CUDA in (the census's); the composed-line twin (a proposal, not
built); R2-14's other 29 readings in the new metric.
