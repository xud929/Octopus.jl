<!-- Reviewer RV2's final report, saved by the coordinator from its final message (2026-12-12). The leads in full: RV2_leads.md beside this file. Evidence commits fast-forwarded onto main, the last 6d266916. -->

## RV2 final report: the simplification batch's second review pass (2026-12-12, read-only, 11:01 to 16:06)

I changed no file outside the evidence directory, fixed nothing and pushed nothing. The leads file, probes and outputs are on my branch `worktree-agent-ab8e4655f3ca958b9`, 27 evidence commits on top of `main` `e50a223a`, the last one `6d266916`. The deliverable is `/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ab8e4655f3ca958b9/docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md` (77.6 kB), with `probes/` and `out/` beside it. No gate ran. CPU work ran on NUMA node 1. The GPU was used for correctness runs only, and each output's header names the other processes on it.

### Summary table

| id | severity | one line | unit |
|---|---|---|---|
| RV2-1 | **Major** | The "Float64-accurate" w(z) reads up to 23.5 eps (30.6 at a random point) in Johnson's continued fraction for 20 <= \|z\| < 160 with y above about 20. No U3 grid and no set instance reaches this zone, but the near-round Float64 switch evaluates there. With one more term (the zone then reads 1.48 eps), the validation's Float64 conditioning factor falls from 40.53 to 3.84 and the script's floor turns red. So the factor 64 is calibrating the fraction's truncation, not the conditioning. | U3 (pre-existing) |
| RV2-2 | Minor | The ForwardDiff rule `dw = -2 z w + 2i/sqrt(pi)` cancels as \|z\| grows: 155 to 605 eps at eta >= 0.2, up to 2.1e5 at eta 0.001. The kick's Jacobian reads 8.3e4 eps at eta 0.001. | U3 (rule predates it) |
| RV2-3 | Note | The theory note still quotes the old near-round factors (61.937 / 4.948); measured now 40.5 / 2.945. | U3 |
| RV2-4 | Note | The Forest-Ruth source tripwire only sees one spelling. | U5 |
| RV2-5 | Note | The near-round declaration's B is w's own 2 to 4 eps, amplified by the difference, so its bound moves whenever w changes. | U3 / F2 |
| RV2-6 | Note | The verification sample could miss a branch-only narrowing. F1's spread sample catches the witnesses I tried; on F1's tip the band witness is still refused. | U1a / F1 |
| RV2-7 | Note | Under F5's 0.1 m loss rule, the warning's remedy for rectangular order-2 drift-kick bends grows to nst 62. On L 3 m bends of 1.3 to 1.7 rad it says "no nst up to 64": loud, but no nst helps. | F5 |
| RV2-8 | Minor, **RESOLVED** | The F1/F2 integration hazard (the per-coordinate bound not reaching G). On `main` the walk, X and G are all per coordinate (`rounding_reader.jl:121, :650, :842`). | F1 / F2 |
| RV2-9 | **Major** | Five guards narrowed by F2 leave a B undeclared just outside their new edges. Four are on magnets F2's scans did not use; the many-steps one is on F2's own magnet. | F2 |
| RV2-10 | Minor | Pre-existing: every lattice-magnet declaration is gated on survival at 3 turns, while a row is read at the turns it survives. An `:exact` sbend at nst 48 that survives 2 turns reads x 79.6 against 64 at its 2 turns, undeclared and red. Bypassing the gate alone makes it declared and green. No set row is red today. | U0 / F4 |
| RV2-11 | Note | One row off its pinned turns makes `_rounding_instances` throw, so every testset in that rounding file errors and no row is judged. With F4's own synthetic defect: 6 of 6 Float32 blocks errored. | F4 |
| RV2-12 | Minor | G's envT moves inputs by one ulp. Where a coordinate is quantized by a large intermediate (a pitched sextupole's px at ulp(0.01), 512 ulps of its scale), envT reads 0 or a whole quantum by chance. Float64 at N 400 reads envT 0 and G is red (757 / 1254 ulps against 32); N 2000 and Float32 read green. This is F2's finding (3), explained. | F1 / F2 |
| RV2-13 | Note | F6, small edges off the kick's path: `(Inf, Inf)` gives 0 in Float32 and NaN in Float64; the reflection below the real axis has 2 device double multiplies (device sin/cos); the host-IR test only sees helpers while they inline. | F6 |

**Counts:** 0 Critical, 2 Major, 4 Minor, 7 Note.

### Major leads in full

**RV2-1 (Major): Johnson's fraction with his fitted term count is not Float64-accurate at 20 <= |z| < 160, where the near-round switch evaluates**
- **Note / brief:**
  - The owner's answer 8: "one w(z) accurate to Float64 on both backends".
  - U3's docstring claims: at most 4.1 eps on the 2508-point grid, 6.8 on [0, 60] x [0, 20], 2.3 on a ring of |z| from 40 to 1e300.
  - The suite's testset "The Faddeeva function both backends evaluate: one algorithm, Float64-accurate" (`test/suite/elements_tracking.jl:4493`): 24 points, bound 8 eps.
  - `docs/todo.md`, "Small observations of the simplification batch's second session", item (10).
- **Code:** `src/math/SpecialMath.jl:386-422`, `_faddeeva_w_cf_reim` with `nu = floor(3.9 + 11.398 / (0.08254 x + 0.1421 y + 0.2023))`. This is Johnson's fit, sized for about 1e-13 relative. It is reached from `faddeeva_w_upper_reim` where y > 7, or x > 6 with y > 1, and so on.
- **Claim, measured on |z| in [5, 3e4) x 91 angles (`out/rv2_w_cf_region.out`):**

  | \|z\| range | worst | points above 4.1 eps |
  |---|---|---|
  | below 20 | 2.8 eps | — |
  | [20, 40) | 10.1 eps | 114 of 1183 |
  | [40, 80) | 23.5 eps (at (46.3, 44.7), nu = 4) | 209 of 1092 |
  | [80, 160) | 4.7 eps | — |
  | 160 and up | within 2.8 eps | — |

  - A random point reads 30.6 eps at (31.2, 53.6).
  - U3's grids miss the zone.
  - It is not a regression: the base's `erfcx(-im z)` reads the same 23.47 eps.
  - One more term (nu + 1) brings the zone to 1.48 eps, at 14 to 25 ns per call there.
- **What reaches it:**
  - In units of sigma, |z| is about r / (2 sqrt(eta)), so the zone is a near-round beam's tails.
  - The instance set's beam stays within about 1 sigma, so its largest |z| is 28.5. All 15 Float64 strong-beam rows read the same to the digit with nu + 1.
  - The same beams made narrow (reaching about 6 sigma), worst over 3 turns: eta 0.001 goes from 23.52 to 8.41 ulps with nu + 1.
  - The kick on a grid to 12 sigma, tree against w correctly rounded, in eps of each component's largest |K|: eta 0.001 x 260 / y 292 against 63 / 61; eta 0.05 23 / 62 against 4.7 / 8.6.
  - Every reading stays inside X's bound.
- **Where it matters, the near-round switch:**
  - In Float64 the elliptic side of the blend runs at eta 2.2e-4 to 4.4e-4, where |z| is 24 to 34 per sigma: inside the zone.
  - `validation/near_round_gaussian_transition.jl` with nu + 1, Float64:
    - outer exact response error 2.04e-11 -> 1.93e-12;
    - observed outer conditioning factor 40.53 -> 3.84;
    - the script then exits 1 ("Float64 observed 3.838... against nominal 64.0").
  - So the factor 64 calibrates Johnson's truncation, not the conditioning the derivation balances.
- **Reproduction:**
  - probes: `rv2_w_cf_region.jl`, `rv2_w_cf_terms.jl`, `rv2_w_accuracy.jl`, `rv2_w_instance_reach.jl` with `rv2_cf_plus1.jl`, `rv2_w_nearround_rows.jl`, `rv2_w_reach_rows.jl`, `rv2_near_round_cf_plus1.jl`;
  - outputs of the same names in `out/`.
- **Direction:**
  - Size the fraction's term count for Float64 (nu + 1 measured here, or refit Johnson's constants), measure it at every angle for 20 <= |z| < 160, and add a point such as (46.3, 44.7) to the suite.
  - In the same change, re-calibrate the Float64 near-round factor on the fixed w and re-read RV2-5 and RV2-3.
  - Give the set one near-round row whose beam reaches the tails.
  - F6's landed Float32 function does not use the fraction (asymptotic series above |z| = 6): the lead is Float64's alone and is unchanged on `main` `e50a223a`.

**RV2-9 (Major, F2, `1782a0b`): five narrowed guards leave a B undeclared just outside their new edges, four on magnets F2's scans did not use, the many-steps one on F2's own magnet**
- **Note / brief:**
  - Section 4.1: the guard reads the kernel's own quantity.
  - F2's brief item 2: move the edge to the B's onset; if the onset can't be separated from A, keep the edge and state the factor.
  - `docs/experiences.md`, "A B lives in a parameter range, not in a branch".
- **Code (F2's guards):**
  - pitched frame: pitch sine above 1e-4 (`src/elements/misalignment.jl`);
  - translation: above 0.5 mm;
  - near round: eta below 0.08 (`src/elements/strong_beam.jl`);
  - skew content: above 0.03 at order 4;
  - many steps: from 64 in Float64 (`src/elements/lattice_magnets.jl`).
- **Claim (CPU arm, 3 turns), N = 2000 on F2's tree against the base:**

  | instance just outside F2's edge | base: declared, reading | F2: verdict |
  |---|---|---|
  | quadrupole L 3 k1 0.5, x and y pitch 0.7e-4 (sine 0.99e-4), Float64 | yes, z 551 ulps, within 8192 | RED: z 186 / 368 / 551 at t1 / t2 / t3 against 64 / 64 / 66.3 |
  | sextupole L 2 k2 6, x_pitch 5e-5, Float64 | yes, z 173 | RED: 173 against 64 |
  | near round, eta 0.085, Float64 | yes, py 90.5 | RED: 90.5 against 80.2 |
  | octupole L 0.5 k3 300, offset 0.45 mm in x and y, Float32 | yes, y 77.6 | RED: 77.6 against 76.0 |
  | drift-kick body L 1, 0.3 rad, k1s 0.025, nst 3, order 4, Float64 / Float32 | yes, py 79.1 / 86.1 | RED: against 67.6 |

  - **At the suite's N = 400 on `main` (F2 integrated):** quadrupole 8.33 of its bound, sextupole 2.69, eta 0.085 1.04, skew body 1.24 / 1.14, all red. Only the Float32 octupole is green at this N (0.78).
- **Many steps, F2's own magnet** ("dk body h 0.1 K0 h": 1 m, 0.1 rad, drift-kick, order 4, Float64):
  - F2 scanned nst 8 to 48 and 64, and put the edge at its first B, 64.
  - Between its last two scan points the magnet reads, as a fraction of its bound:

    | nst | 48 | 50 | 52 | 54 | 56 | 58 | 60 | 62 |
    |---|---|---|---|---|---|---|---|---|
    | N 2000 | 0.95 | 1.20 | 1.41 | 0.93 | 1.80 | 1.39 | 1.19 | 0.89 |
    | N 400 on `main` | — | 1.15 | 1.34 | 0.88 | 1.60 | 1.20 | 1.42 | 1.06 |

    That is 5 of 7 red at N 2000 and 6 of 7 at N 400.
  - Stronger or longer bodies read B from nst 48, one from 40. The 3 m, 0.3 rad, k1 0.2 body reads 1.05 / 1.52 at nst 40 / 48.
  - Every one of these is declared from nst 32 and green on the base.
- **Other observations:**
  - The B is not monotonic in pitch or step count. The 2 m sextupole reads B at a pitch of 5e-5 but A at 9.9e-5.
  - The solenoid's band and the patch's 1 mm edge read green on the instances I tried; the Float32 many-steps edge (24) holds.
  - No set row is red: these instances are outside the set.
- **Reproduction:**
  - probes: `rv2_guard_edges.jl`, `rv2_guard_edges2.jl`, `rv2_guard_edges_n.jl`, `rv2_many_steps.jl`, `rv2_many_steps_fine.jl`;
  - outputs in `out/` under the same names (`_f2`, `_base`, `_main_n400`).
- **Direction:**
  - Pitched frame, translation, skew content: keep the base's edges and state the factor, or find a guard quantity that scales with length and strength.
  - Near round: move the edge to where the ratio clearly falls below 1 (0.1 read 0.78) and re-read 0.085 to 0.1 on both arms at N = 2000.
  - Many steps in Float64: go back to the base's 32, and read a long body at nst 32 too.
  - Add a row just outside each kept edge on a long magnet.

### Fix units: what I checked
- **F1:**
  - RV2-8 resolved on `main`.
  - The central-difference nudge still refuses the branch-narrowed band witness.
  - Its tests are not vacuous. Two narrow spots: a source tripwire that checks the old copies' spellings, and a routes loop that iterates no method today.
- **F2:**
  - Its findings (1) to (3), checked independently:
    - (1) Confirmed, and it is a band about ±1.2e-3 rad around pi/2 per body step, not a pole: 1.4 to 2.6 times 65536 from 1.5704 to 1.572, the plain bend in the same band 2.8e3 to 4.8e3. A finite bound (about 2^21) or a refused band would work. I'd call it Minor, since it needs a total bend angle of about pi.
    - (2) Confirmed: px 1228 / 1426 against 1024 at N = 2000.
    - (3) Explained: it is RV2-12.
  - The declared-bounds tripwire reaches all ten causes.
- **F3:** The widening is re-verified, and the landed patches equal the tip I read (`git range-diff`).
- **F4:** The pins and stream ids are sound; F2's 284-row set holds every pin.
- **F5:** Its neighbour audit, as above (RV2-7).
- **F6:**
  - At most 0.488 eps on my grids, including the |z| = 6 circle, negative x and the far field.
  - No Float64 operation in the Float32 kick's device IR.
  - The near-round validation's output is unchanged to the last digit.
  - The 30 Float32 strong-beam rows read identically to the Float64 evaluation (largest X ratio 0.240).

### Item 5: the rounding files on the integrated tree
I ran them on the merge of F1's `c403476` and F3's `04d766f` (tree `17e596e`, exported). Its code equals `main` `e50a223a` except for one comment in `rounding_float64.jl`. CUDA was active, NUMA node 1, 4 threads.

| file | verdict | units | passed | failed / errored / broken | judge | units expected / exactly-once violations |
|---|---|---|---|---|---|---|
| rounding_float64.jl | ok | 10 | 3384 | 0 / 0 / 0 | 15.5 min, 284 instances | 36 / 0 |
| rounding_float32.jl | ok | 6 | 3269 | 0 / 0 / 0 | 16.2 min, 284 instances | 32 / 0 |
| core.jl (beside each) | ok | 26 | 406 | 0 / 0 / 0 | — | — |

No instance was red or threw. The only named sentences are the phase-space reset's two and the two case-L rings' "CPU against CUDA NOT RUN". The excerpts are `out/suite_rounding_float{64,32}_17e596e_excerpt.out`. The full logs are in `result/simplification_batch_s3_2026_12_12/RV2/`, which is git-ignored.

### Not covered
- **Not run on the integrated tree:** `elements_tracking.jl`, the backend-consistency script, every other suite file, the gate (you said you will run those).
- **CUDA arm:** my guard and many-steps probes and RV2-10 read the CPU arm only.
- **Not re-measured:** F1's finding 3 (the round beam's q <= 2 series truncated at 25 terms in BigFloat).
- **No one-thread runs.**
- **F6 preview:** most F6 readings were taken on a snapshot of its working tree. Its `SpecialMath.jl` is byte-identical to the commit, and I re-read the device IR on `main`.
