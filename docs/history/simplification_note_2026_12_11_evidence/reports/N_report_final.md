# Author N's final report (the simplification note, 2026-12-11), as returned to the coordinator

Saved by the coordinator from the author's final message (the author's interim report, after the draft, is summarized
in the session record). Path: `docs/design/rounding_simplification.md`, 703 lines, no placeholders.

## Changes since the draft

- Evidence paragraph: citations `N/<file>` = `../history/simplification_note_2026_12_11_evidence/probes/N/<file>`,
  `M/<file>` = `.../probes/M/<file>` (M's outputs cited flat in `probes/M/`).
- New probes (`probes/N/`): `caseL_causal_scale.jl` / `.out` (M's case-L data re-read in a causal scale, turns up to
  t only); `m5_declared_cost.py` / `.out` (M's costs re-priced with declared instances skipping their envelopes;
  reproduces M's lazy totals); `warn_cost_pinned.jl` / `.out` (the warning criterion timed, pinned 40-47).
- Section 1: X's bound C_A(P) = max(64, 16 sqrt(P)) x max(envX, 1); X's reference built from the parameters rounded
  through T, then widened; new item 4, the untouched-coordinate check; the metric paragraph rewritten around the
  causal steady scale (the 1-turn result read from the same run's snapshot); the suite at N = 400; message forms for
  an untouched failure and a declared class.
- Section 2: the instance set gains the registry examples of the 15 frozen-point kinds, the triage's 22 backlog rows,
  case L at 8 and 32 cells, `sbend_misaligned`.
- Section 3: the routes table filled from M1 to M3 with each family's seam and measured distance; the strong beam
  reference's floors; the widening through T; the strict leaf check; the turn-table advice defect; the 256-bit w(z)
  cost.
- Section 4: `KnownCancellation` renamed `DeclaredClass` (`_known_cancellation` -> `_declared_class`), since it also
  carries the algorithm class; a per-precision `nothing` means the generic rule judges that precision. The table gains
  the near-round Float64 B, the elliptic Float64 algorithm class, the x_offset row and `sbend_misaligned`. A declared
  instance runs no envelope. 4.2 holds M1's per-family results and the proposal. 4.3's class histogram replaced by a
  pointer to the census output.
- Section 5: M4's case-L results, the per-pass rule and how k was chosen, `whole_line`.
- Section 7: the pinned cost: the criterion 0.7 to 70 us per magnet, the twin's fresh compile 65 to 144 us.
- Section 9: seven new rows (the widening, the PSD check and its probing tests, the near-round factor's test,
  `faddeeva_w`, the draw refusals with `beam_core.jl:45-296`, the turn-table digest and its advice, `ParticleLinear6D`).
- Sections 10 and 11: M5's costs with a gate estimate; a new unit U3 (the device algorithm); the estimate three
  sessions.
- Section 12: not measured (N's and M's), 14 questions.

## Decisions on the coordinator's points (a) to (h)

- (a) Answer (8): one w(z) accurate to Float64 on both backends, a single generic function; unit U3 chooses it against
  the 256-bit w (target within the host's 63 eps) and measures its device cost. The elliptic family's Float64 class
  stays declared until it lands (host erfcx 0.06 to 0.41 C_A from exact; device Weideman 2.5 to 17.2 C_A). The Float32
  strong-beam classes go (every algorithm fits). BBSCL's tabulated form not adopted (1e7 to 1e8 eps in Float64); its
  todo row closes with M's numbers. One function rather than two is a preference: two accurate algorithms would likely
  pass G as well (an inference).
- (b) The near-round Float64 beams (11 instances): a new B, 134 to 1030 ulps from exact with either algorithm, the
  near-round switch's balanced error; declared with an exact bound only, since G holds (CPU-CUDA 246 to 1000 against
  envT 169 to 1216); their own todo row for the switch (question 13).
- (c) The Float32 reference: every parameter (rule parameters, sources, table entries included) rounded through T and
  then widened, in `_cross_backend_in_precision` itself, so the Float32 256-bit pins at `elements_tracking.jl:6331`,
  :6519 and :7425 follow; the triage reports the parameter rounding as a column, judged by no reader (question 11).
- (d) Case L: the causal steady scale (the largest |c| of the reference over the input and every turn up to t); C_A(P)
  = max(64, 16 sqrt(P)) x max(envX, 1), P = element specs x turns; re-read causally case L needs k 5.5 to 6.9, so
  k = 16 leaves 2.3 to 2.9 (k = 8 only 1.2 to 1.5); `whole_line` 70.0 / 59.6 (Float64 CPU / CUDA), 134 / 138 (Float32),
  inside 234, its cause unbisected; case L at 32 cells, 3 turns is the witness red under a flat 64 (question 12).
- (e) The seams in section 3, U2 and the blast radius: three strong-beam seams (the PSD check by a Cholesky after the
  tests probing it are found, the F-121 ForwardDiff test included); the draw shadow-type seam (both refusals outside
  its scope stand); the turn-table digest over the entries' Float64 values; the runtime-row builder in BigFloat;
  `ParticleLinear6D` accepting BigFloat; the leaf check kept strict, the widening converting the rule parameters it
  rejects today.
- (f) N = 400; the new worker about 15 min with the strong beams declared, 19 min if not, against the other workers'
  27 min (23 to 42 min at N = 2000); declared instances skipping their envelopes cut the lazy cost to 2.1 min at
  N = 400; a faster 256-bit w(z) part of U2.
- (g) The elliptic beam at x_offset 1 cm in the translations row (policy item 5): 175 / 173 ulps, either algorithm,
  both precisions.
- (h) The impossible turn-table advice named in section 3, U2's red-first test (`M/repro_turntable_bigfloat.jl`), at
  `rf_cavity.jl:1422` and `crab_cavity.jl:715`.
- Untouched coordinates: kept as section 1's item 4: a coordinate the 256-bit run returns bitwise equal to its widened
  input is untouched, and each arm must return it bitwise unchanged; no per-kind table; runs wherever X runs; not in
  the contract; declared classes replace it on their instances (question 14).

## Questions for the owner (default in brackets)

1. A declared class keeps an exact bound beside its CPU-CUDA bound [yes].
2. The CUDA split class untouched [keep; open a later row].
3. The contract judges G only [yes].
4. The rounding file's CPU half on CI (about 1.4 min of 256-bit runs, 3.5 min of their compile, up to 3.3 min of CPU
   compile) [yes; changed from no].
5. The warning at order 4 only [yes; U6 measures order 2].
6. The fingerprint's CUDA arrays judged by G per tree [yes].
7. Bitwise CPU-CUDA pins kept only for designed spellings and RNG identities [as stated].
8. The strong beam's algorithm as in (a) [as stated].
9. The Float32 drift-kick dipole off h and R2-14: rewrite where the cause is the design, else declare [as stated].
10. The contract's metrics renamed, no alias [yes].
11. The Float32 reference through T [yes].
12. The causal steady scale with C_A(P), k = 16 [yes; the census re-reads k].
13. The near-round Float64 beams a declared B [yes].
14. The untouched check in the suite's reader only [yes].

## Not verified

Nothing on the GPU; the untouched check not prototyped (how many instances it fails today unknown); the steady
scale's effect on single elements' verdicts not measured; k from case L alone (one ring, the snapshots of 1, 3, 10, 20
turns); whether the generic Cholesky accepts ForwardDiff duals (the F-121 test) not checked; whether Octopus's CPU
worker tasks inherit a ScopedValue not checked (the draw seam's first test); the turn-table digest over Float64 values
not prototyped (M used the inner constructor and skipped the re-digest); the worker's minutes an estimate from M's
pinned runs and compile times, not a gate run; the declared-class saving a re-reading of M's timings; the warning's
pinned cost on 3 magnets only; "two accurate algorithms would pass G" an inference; no candidate for the near-round
switch measured.

Todo rows the note implies: the near-round Float64 switch (Q13), the elliptic device algorithm (U3) if none exists,
the BBSCL tabulated-Faddeeva row closed, the split class's later row (Q2).
