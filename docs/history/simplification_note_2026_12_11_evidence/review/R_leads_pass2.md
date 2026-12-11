# Reviewer R, second pass: the revised `docs/design/rounding_simplification.md` (848 lines, tree 634d7d3, read-only)

Inputs: the revised note, `N/report_fixes.md`, `N/probes/line_scale.jl` / `.out` / `line_scale_first_attempt.out`.
New probes in `/tmp/claude-octopus-sn/R/probes/` (`r2_*`), outputs in `/tmp/claude-octopus-sn/R/out/`, each output's
first line the command, pinning and tree; Julia through `bin/jl-R --project=<repo>`; CPU only this pass (no GPU run).
The element-boundary scale is sampled as the author's probe does it (each turn's 256-bit line tracked element by
element from the line-run reference's state at the turn's start), coded independently in `r2_element_scale.jl`; for a
single element it is the turn-end steady scale (`r2_singles_steady.jl`), since every spec compiles to one runtime op
(`r2_ops_of_specs.out`: a misaligned, pitched or offset element is one `MisalignedElement`, a ref-tilted bend one
`RefTilted`, a 3-slice strong beam one `GaussianStrongBeam`).

## Major

### R2P-1 (Major): R2-14's B's vanish in the note's adopted metric; the note keeps them as B

- Note: section 4.1, line about "Every row but the lens compositions stays B in the new metric" (after the table) and
  the table's R2-14 row ("66 to 8660 ... envX at most 1.58"); section 6.1 ("X names B on 35 ... the census re-reads
  them in the new metric", the mechanism lead, U5's rewrite or declaration); section 2's row rule (R2-14 cited as the
  parameter-range B that G misses); section 11, U5's done-when ("R2-14's instances pass X or read their declared
  class") and red-first test ("R2-14's worst instance under X"); question 9.
- Code: the twins as `N/preexisting.jl` builds them (`SBendSpec(L=1.0, h=a, b0=f a, k1, nst=3, integrator_order,
  bend_fringe=false)`; straight frame `h=0, b0=0.3`; `QuadrupoleSpec(L=1.0, b0=0.05, k1, nst=3)`).
- Claim: on the six R2-14 instances measured (the four weakest of the 35 and the two worst), both precisions, CPU arm,
  2000 particles, the 3-turn distance is B in today's metric and A in the steady scale (which for a single element is
  the note's element-boundary scale), every one:

  | instance | T | today: worst, ratio to 64 max(envX_c, 1) | steady scale: worst, ratio |
  |---|---|---|---|
  | `:exact` o4, angle 0.3, k1 1, f 0.95 (worst) | F64 / F32 | px 6019 (59.6) / px 8660 (85.8) | px 11.8 (0.18) / x 24.3 (0.38) |
  | `:exact` o4, angle 1.0, k1 3, f 0.5 (worst) | F64 / F32 | x 8371 (131) / x 7369 (115) | px 34.2 (0.53) / px 51.5 (0.81) |
  | `:exact` o4, angle 0.3, k1 1, f 0.5 | F64 / F32 | px 70.9 (1.11) / 81.7 (1.28) | px 17.7 (0.28) / 20.4 (0.32) |
  | `:exact` o4, angle 1.0, k1 3, f 1.5 | F32 | x 70.3 (1.10) | px 26.1 (0.41) |
  | straight frame b0 0.3, o2, k1 1 | F64 / F32 | px 65.9 (1.03) / 72.3 (1.13) | z 4.2 (0.07) / 6.1 (0.10) |
  | quadrupole b0 0.05, o4, k1 1 | F64 / F32 | px 68.2 (1.07) / 109 (1.70) | px 8.5 (0.13) / 13.6 (0.21) |

  At 1 and 2 turns every one already passes in both metrics; at 3 turns the coordinate's scale at the turn end is up
  to 512 times below its value at an earlier turn end (measured: 6019 / 11.8; the cause an inference, not measured:
  the design orbit's departure off the curvature, (h - b0) L per pass, of order 1e-2 in px, with the 3-turn snapshot
  near its return), which is the scale dip
  the note's section 1 defines away. So the R2-14 item the owner's answer 3 took in as a Major is, in the adopted
  metric, rounding at the scale the particles pass through; the envT of 4100 quoted as the "kernel amplifying its own
  rounding" is read in the same dipping scale. R2's CPU-CUDA "class violations" (6976 x and so on) were today's metric
  too; G passes them in either.
- Self-correction: my first-pass R-16 used R2-14 as its example of a parameter-range B that only X catches; in the
  adopted metric it is not a B. FX-KR (historical, fixed) and the near-round strong beam (below, still B) remain.
- Reproduction: `probes/r2_singles_steady.jl` (24 threads, cores 24-47), output `out/r2_singles_steady.out`.
- Direction: state in 4.1 and 6.1 that R2-14's 35 are B in today's metric and (on the six re-read) A in the adopted
  one; make U5's R2-14 work conditional on U0's re-read of all 35 at 1 to 3 turns (no rewrite, no declaration, no
  red-first "worst instance under X" if they pass); correct section 2's example, question 9, and tell the owner the
  answer-3 Major is likely a metric artifact (the todo row "The `:exact` curved body's class off the curvature ..."
  would then close on the census's numbers).

## Minor

### R2P-2 (Minor): G NOT JUDGED reaches further than item 5 and question 15 say: the backend script's composed line in Float64, and lines holding a quarter- or half-turn bend

- Note: section 1 item 5 and question 15 ("until unit U3 lands that is the two `cuda.jl` strong-beam lines and any
  user's Float64 line holding an elliptic strong beam"); section 1's reader table (the CUDA arm's script judges "its
  composed line"); U3's done-when names only the two `cuda.jl` lines.
- Code: `_cross_backend_composed_line` (`src/contracts/Contracts.jl:2556ff`) holds the 110 x 12 um elliptic
  `GaussianStrongBeamSpec` (eta 0.98), whose device algorithm class bounds CPU against CUDA in Float64 (G fails there
  at 36-75 x envT), so in Float64 the composed line, the CUDA arm's main CPU-against-CUDA line check
  (`validation/tracking_backend_consistency.jl`'s line arm), judges G on nothing from U1 until U3, and for good if U3
  finds no function. The quarter- and half-turn declarations must bound CPU against CUDA (1181 x envT at 1 turn,
  5225 x at 10, `N/triage_b_ratios.out`), so any line holding such a bend is NOT JUDGED in both precisions.
- Direction: list these in item 5, question 15 and U3's done-when; keep a Float64 G on the composed line until U3 (for
  example its strong beam judged on its own row and the line judged without it), so the gate's CUDA arm does not lose
  its composed-line check for the batch's duration.

### R2P-3 (Minor): what the triage's quick mode does with `arms = :cpu` rows is unstated

- Note: section 1's reader table (the triage "quick mode in the CUDA arm | the instance set"), section 2 (`arms`),
  section 10 ("The CUDA arm's script skips `:cpu` rows"; "G on case L is the triage's study").
- Claim: if the triage's quick mode runs the instance set as it stands, case L's CUDA compile (12.6 min for both
  lengths and precisions, `R/r_caseL_cuda_cost.out`) moves into `cuda_validation.jl` (the quick mode 170 s today),
  undoing section 10's saving; if it skips them, no gate reader runs CPU against CUDA on case L at all and "the
  triage's study" means the full mode only.
- Direction: say which, and price it.

### R2P-4 (Minor): the stale-declaration tripwire uses C_A(P) where X uses C_A(P) max(envX, 1)

- Note: section 4.1 ("at least one of its inside instances still beyond C_A(P) on a coordinate it bounds"; "A declared
  instance runs no envelope").
- Claim: a declaration whose inside instances read between C_A(P) and C_A(P) max(envX, 1) is kept alive although X
  would pass them without it; the declared regimes have envX above 1 (damping in maps 1.81, the quarter and half turn
  1.24 to 1.52, the near-round strong beams 1.24 to 1.37), so the gap is real, and the tripwire's direction (a
  declaration no longer needed is red) fails silently there.
- Direction: run envX on each declaration's inside witness (one instance per declaration), or state the tripwire as
  d > C_A(P) max(envX, 1) with that envelope measured.

### R2P-5 (Minor): k = 16's margin on lines the author did not run is 1.6, and the need rises with turns

- Note: section 5 ("the need on every line measured at 1 to 3 turns is at most 6.0 in Float64 and 8.7 in Float32
  ... k = 16 leaves a margin of 2.7 and 1.8"), question 12 ("the lines measured need at most 8.7").
- Claim (CPU arm, element-boundary scale, envX taken as 1 except where run): k = 16 holds on every line I added, but
  the Float32 need reaches **9.85** (the DBA+sext cell repeated 16 times, 160 specs, 3 turns) and 9.49 (case L at 32
  cells, nst 1, order 4, 3 turns), and it rises with turns (DBA+sext x 16: 5.6 / 5.3 / 9.85 at 1 / 2 / 3 turns; case L
  32 cells o4: 7.0 / 7.2 / 9.5), so the margin is 1.6 and the 10- and 20-turn points of U0's grid decide k.
  Float64: at most 5.4.
- Reproduction: `probes/r2_element_scale.jl`, outputs `out/r2_element_scale_LA.out`, `out/r2_element_scale_BC.out`.
- Direction: update the numbers; keep k's landing conditional on U0's 20-turn order-4 points, as the note already says.

### R2P-6 (Minor): the removal tripwire's key list misses three of the eight old metric keys

- Note: section 4.3 (the tripwire names `:rounding_class_judged`, `_violations`, `_note`, `_summary`, `_diagnostic`).
- Code: `:rounding_class_turns`, `:rounding_class_regime`, `:rounding_class_measured` are written at
  `src/contracts/Contracts.jl:1952-1954` (docstring :1941) and read at `test/suite/elements_tracking.jl:4810`
  (`grep -rhoE ":rounding_class_[a-z_]+" src test validation | sort | uniq -c`: 8 keys).
- Direction: name the prefix `:rounding_class_` in the tripwire rather than a list.

## Info

- **R2P-7:** section 9's PSD row still ends "whether the generic Cholesky takes them is not verified", while section
  12's engineering defaults cite the check (`R/r_cholesky_psd.out`: same verdicts, BigFloat and ForwardDiff duals
  carried).
- **R2P-8:** the element-boundary hook. A spec is one runtime op (`out/r2_ops_of_specs.out`), so "every element exit"
  per op is per spec and a single element's scale is its turn ends (the declared single-element B's keep theirs). The
  CPU route's elementwise plan (`src/track/phase6d_track.jl:277-297`, op by op over the batch) takes such a hook
  naturally; the scalar plan (`_HostLineMap`, :359-372, ops fused per particle) does not. The note does not say which
  plan the 256-bit reference takes, and the hook's per-op reduction runs on the CPU route's worker threads (the
  matrix's concurrency row).
- **R2P-9 (self-corrections, both author corrections verified):** my R-11 was partly wrong: G1's must-not-warn set
  holds 30 negative-k1 magnets beside 35 dipoles (`N/warn_candidates.out`: k1 0 35, -0.3 18, -1 9, -3 3). My R-15 used
  the largest envX over coordinates; the rule is per coordinate, and the four values' own envX are 0.0059 to 0.0163
  (`out/r2_singles_steady.out`), so they were B in today's metric as the note says (and A in the new, R2P-1).

## Sound (each with its probe)

- **R-1 resolved:** the lens rows are A in the element-boundary scale, computed independently: R1-1 3.28 / 3.33 / 3.56
  ulps at 1 / 2 / 3 turns, R1-7 0.985 / 1.47 / 1.96 (Float64; envX 0.003-0.008 where run), the same as
  `N/line_scale.out`; U1's red-first "R1-1 red in today's metric and A in the new" holds (`out/r2_element_scale_LA.out`).
- **R-4 resolved on lines the author did not run** (CPU arm): case L at 32 cells with nst 8, order 4 (need 4.5 to 5.4
  Float64, 7.85 to 8.85 Float32; envX run at 1 turn: 1.1), case L at 32 cells, nst 1, order 4 (3.7 to 4.4 / 7.0 to
  9.5), the DBA+sext cell x 16 (3.0 to 4.1 / 5.3 to 9.85): all within k = 16 (R2P-5 for the margin).
- **The declared B's stay B in the new metric** (single elements, steady scale = element-boundary scale): the 10 mrad
  pitched sextupole (11 to 23 x the bound), the pitched sextupole inside the 1e-4 offset edge (1.1 to 2.4), the
  elliptic beam at x_offset 1 cm (2.7 to 2.9), the tilted face in Float32 (1.04 to 2.07), the Float32 drift-kick dipole
  off h (1.7 to 4.8), the near-round strong beams in Float64 (eta 5e-4 7.7 to 9.1, 0.005 1.9 to 2.3, 0.02 1.25 to 1.45;
  `out/r2_nearround_steady.out`); with the first pass's quarter and half turn, markers, 1 cm sextupole and octupole,
  solenoid and damping maps. The marker at 1 cm reads exactly 64, the bound (A at the edge, as the note says). R2-14 is
  the exception (R2P-1).
- **R-2, R-3, R-5 are in the text** and their numbers match my outputs (4.2's family table: G 9.3 to 12.7 up to eta
  0.5, near round 0.92 to 9.05 host / 6.84 to 9.44 device, Float32 device 0.905 at eta 0.05; 4.1's "R's 6" and "R's
  11"; section 10's 62.6 / 49.5 / 270.4 / 373.9 s). The new rules are implementable: G NOT JUDGED per op through
  `_declared_class` (R2P-2 for its reach); `arms` a row field (R2P-3); the row rule by parameter range a census
  decision with the edge-pair clause; the split class's own point check (`n == _CUDA_SPLIT_PARTICLES`) removes the
  dependency R-6 found.
- **Minors and Infos fixed as reported** (R-6 to R-17); anchors spot-checked and resolving: `elements_tracking.jl:2047`,
  :4357-4362, :6482, :7277, :10082-10139; `tracking_backend_consistency.jl:282`, :304, :323, :377, :501;
  `lattice_cells.jl:259`; `Track.jl:1023-1031`, :1190; the theory note :1044, :1049, :1596; `gpu_line_segments.md:425`;
  `lattice_magnets.jl:2760`; `strong_beam.jl:727`. Section 3 now states 230 / 259 / 266 and which references are
  verified; the status block's quotation is split; the SQRT2 / SQRTPI floor is stated for Float32; U0 before U2 before
  U1; the survival threshold is U0's.
- **Section 12's questions are consistent with the body** except Q9 (R2P-1), Q12's 8.7 (R2P-5) and Q15's list
  (R2P-2); Q1, Q2, Q4, Q8, Q10, Q13, Q14 match their sections.

## Not verified

- Anything on the CUDA arm in the new metric (CPU only this pass); envX on the added lines beyond case L's 1-turn point
  and the lens rows (taken as 1, the author's floor).
- R2-14's other 29 B's (six re-read); FX-KR in the new metric (historical, fixed).
- The hook's `src/` form and which CPU plan the reference takes; the triage's handling of `:cpu` rows.
- k at 10 and 20 turns at order 4 (U0's).

## Summary

- **Major (1):** R2P-1, R2-14's B's are scale dips: A in the adopted metric on all six re-read.
- **Minor (5):** R2P-2 the NOT JUDGED rule's reach (the composed line, quarter-turn lines); R2P-3 the triage and
  `:cpu`; R2P-4 the stale tripwire without envX; R2P-5 k's margin 1.6 and rising with turns; R2P-6 three metric keys
  missing from the tripwire.
- **Info (3):** R2P-7, R2P-8, R2P-9.
