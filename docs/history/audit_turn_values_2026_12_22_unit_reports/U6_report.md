# U6 report: programmed ring, reference programs, cavities under a program

Independent audit of turn values, unit U6, 2026-12-22. Frozen tree: commit 57fedefe. The `docs/history` records of
the implementation were opened only after the leads below existed; none of the leads is recorded there or in `docs/todo.md`.

## Region and provenance

READ in full: `src/tasks/reference_program.jl`, `src/tasks/turn_segments.jl`, `src/beam/reference.jl`,
`src/elements/rf_cavity.jl`, `src/elements/ptc_finite_length.jl`, `src/elements/crab_cavity.jl`,
`docs/theory/programmed_ring.md`, `docs/theory/reference_ramp.md`, `docs/theory/arc_survey_and_velocity_slip.md`,
`validation/generate_programmed_ring.py`, `validation/reference_ramp.jl`. READ in part, as callers: the plan refresh and
binding in `src/tasks/turn_plan.jl` (60-600), the general loop, the compile, the survey bind and the chain validator in
`src/tasks/Tasks.jl`, `rf_cavity_and_reference_energy.md` sections 3 to 7, `turn_values.md` sections 0 to 3 (D1 to D10),
8, 9 and 11, and the turn-value section of `docs/public_api.md`.
EXECUTED (probes and outputs in `result/tva/probes/U6/`): `ref.py`, `gen_cases.py`, `run_cases.jl`, `compare.py` (the
independent reference); `xs.py` (the Xsuite table recomputed); `p2.jl` to `p10.jl`. `ref.py` was written and agreed with
Octopus before `generate_programmed_ring.py` was opened.

## Derivation, term by term, and where the code holds it

Physical state (x, P_x, y, P_y, tau = -c dt, E); design clock d/(c beta_i) per segment; P = sqrt(E^2 - m^2), beta = P/E.

1. Path length l over design length d: tau gains d/beta_i - l/beta. With z the path deficit and u = tau, z = beta u after a
   thin centre, then z -> z + (d - l), so u at the next centre is [z + d (beta/beta_i - 1)]/beta. Slip and its sign as in
   `_acc_kick` (1681-1684) and `_rf_kick` (163-166); division by beta in `convert_longitudinal`. The factored form equals
   beta/beta_i - 1 through (1+delta)^2 - (1 + beta_i p_t)^2 = p_t (2/beta_i + p_t)/gamma_i^2.
2. Station: E' = E + qV cos(k u + phi), design gain qV cos(phi), P_x and P_y unchanged. Dividing by P_{i+1}:
   p_t' = (P_i/P_{i+1}) [p_t + S cos(k u + phi) - S cos(phi)], S = qV/P_i, p_x' = (P_i/P_{i+1}) p_x. `_acc_kick` 1689-1695;
   the ratio and the exit pair come from the host references (`_station_map`), the gain from `_station_exit`.
3. Entrance of the first turn: with tail = C - s_N, the wrap convention means u_0 = [z_0 + tail (beta/beta_1 - 1)]/beta.
   `_bind_survey` 3120-3124.
4. cT = sum (s_{j+1} - s_j)/beta_{j+1} over accelerating centres only, k = 2 pi h/(cT): `_flight_length`, `_harmonic_k`.
5. Next entrance: refs[1] is reset to the program each turn; the ratios telescope to P_1(n)/P_{N+1}(n), so the
   particles' momentum scale follows the program to the per-turn closure residual, which is NOT carried forward (lead U6-4).
6. Boundary model: 1 + delta' = rho (1 + delta), p_x' = rho p_x, z' = z. z is a path deficit with no reference in it, so
   it is unchanged; the tail slip taken at beta_0(n+1) is the exact one for a particle that already gained the step.
7. Phase from the energy step: sin(phi_s) = [E(n+1) - E(n)]/(qV); one-turn map with slope S k cos(phi_s) and
   dz = -eta C delta, stable iff S cos(phi_s) eta > 0 (leads U6-1, U6-2).

## Leads

### LEAD U6-1 [Major, confidence high] docs/public_api.md:"For an accelerating cavity subtract those phases from pi/2" (Turn values and reference programs)
Claim: the public recipe for reusing `synchronous_phase_program` on a `ThinAcceleratingCavitySpec`, `phase = pi/2 - phi_s`, gives the right design gain and the WRONG focusing sign: above transition the ring that is stable with the ring RF at `phi_s` is unstable with the documented accelerating phase.
Mechanism: ring RF body `sin(k u + phi_s)`; accelerating body `cos(k u + phi)`. With `phi = pi/2 - phi_s` the kick is `sin(phi_s - k u)`, the mirrored slope; the matching phase is `phi = phi_s - pi/2`, `cos(k u + phi_s - pi/2) = sin(k u + phi_s)`. (`pi/2 - phi` is the conversion to Xtrack, whose argument carries `-k u`; it was carried over to Octopus's own cavity.)
Repro: `OCTO_UNIT=U6 /dev/shm/octo-tva/jl --project=. result/tva/probes/U6/p2.jl`, block A (proton 2.5 GeV, C = 100 m, alpha_c = 0.2, V = 200 kV, dE = 100 keV/turn, 3000 turns, launched at z = 5 cm): documented phase max|z| = 799.9 m; `phi_s - pi/2` max|z| = 0.0536 m; ring RF at `phi_s`, boundary model, 0.0533 m. The design particle stays at 0 (to 2e-12 m) in all, so a design-particle check cannot see it.

### LEAD U6-2 [Moderate, confidence high] src/tasks/reference_program.jl:41-59
Claim: `synchronous_phase_program` always returns the `asin` branch, which is the unstable fixed point below transition and, with `charge = -1` and a positive voltage, above transition; neither its docstring nor `docs/public_api.md` says so.
Mechanism: the linearised kick slope is `S k cos(phi)`, `S = qV/P`; stability needs `S cos(phi) eta > 0`. `asin` gives `cos(phi) > 0` always, so `qV < 0` above transition or `qV > 0` below it needs `pi - asin(...)`. The signed `charge` the docstring advertises invites exactly the first case.
Repro: p2.jl blocks B and C, 3000 turns from z = 5 cm. Proton below transition (alpha_c = 0.05): helper 51.9 m, `pi - helper` 0.0499 m. Electron above transition, V = +200 kV, charge = -1: 2075 m; V = -200 kV: 0.0498 m. The design particle itself leaves the origin (0.032 m in 3000 turns, from rounding).

### LEAD U6-3 [Moderate, confidence high] src/tasks/reference_program.jl:29,49-58
Claim: with an energy program that starts late (`TurnProgram(energies; start_turn=n0)`), the helper's phase program with the same `start_turn` accelerates the particles on every turn before `n0`, while the reference stays flat.
Mechanism: a program holds its FIRST value before `start_turn`. For the energy that is flat; for the phase it is `asin(dE_1/qV) != 0`. The docstring handles only the other end ("every turn but the last, whose phase is 0 ... the flat top"). No check compares the RF gain with the step in the boundary model, so nothing warns.
Repro: p2.jl block D (start_turn = 500, dE = 100 keV, V = 200 kV): the design particle, launched at 0, reaches |z| = 16.35 m and delta = 2.2e-3 within the 490 flat turns; correct 0. Prepending one repeated first energy (phase 0) avoids it.

### LEAD U6-4 [Moderate, confidence high] src/tasks/reference_program.jl:386-402 (tolerance src/elements/rf_cavity.jl:1254)
Claim: on a Float32 line the closure check accepts a mismatch of up to 4.8e-7 of the reference per turn, larger than a real per-turn ramp step, so a ring whose accelerating cavities give NO energy passes a ramping program, silently and without damping.
Mechanism: `_prepare_ring!` compares two Float64 numbers derived in Float64 on the host, with `1e-10 + 4 eps(Float32) = 4.77e-7` because an accelerating map tracks in Float32. The only Float32 input of that comparison is the stored phase, whose effect is of order `eps32 * qV/E`, far below 1e-10 for a ring. The entrance is reset to the program each turn, so the accepted residual accumulates linearly in the particles' momentum scale: the claim "the momentum ratios already telescope to the programmed ratio" (programmed_ring.md, closure) fails by up to 4.8e-7 per turn.
Repro: probes/U6/p3.jl block B: E = 1 TeV + 470 keV/turn, 20000 turns, one `ThinAcceleratingCavitySpec{Float32}` with voltage 0: ACCEPTED, px/px0 = 1.0000; correct (and with V = 470 kV) 0.99069. The Float64 line refuses turn 0. In Float64 the same accumulation is bounded by 1e-10 per turn (block E: 0.9e-10 short per turn, 10000 turns, px off by 9.1e-7 relative).

### LEAD U6-5 [Moderate, confidence high] src/tasks/reference_program.jl:116-124 and 235-244 (`_ramp_rescale!`, `_boundary_ratio`), src/elements/rf_cavity.jl:1604-1610 (`_station_map`)
Claim: in Float32 the adiabatic damping of a slow ramp is silently wrong: zero below a relative step of 3.0e-8 per turn, and wrong by factors up to about 4 between 3e-8 and 1e-7.
Mechanism: the ratio `rho` is rounded to Float32 once per turn (`Float32(1 - 2.9e-8) == 1`), and `px * rho` rounds to a whole ulp each turn; neither rounding averages out when the step is of the order of eps(Float32). `_boundary_ratio` checks that the converted ratio is finite and positive, not that it differs from one; no warning.
Repro: p3.jl block C, boundary model, 10000 turns, (1 - px/px0) measured over theory for px0 = 1.0, 1.3, 1.9 mrad: step 2.9e-8 gives 0, 0, 0; 3.1e-8 gives 3.76, 2.89, 1.98; 7e-8 (LHC-like, 485 keV per turn at 7 TeV) gives 1.66, 1.28, 0.88; 1e-6 gives 1.06, 0.99, 1.00; Float64 gives 1.00000 everywhere.

### LEAD U6-6 [Moderate, confidence high on the number, med on intent; out of hypothesis, static model] src/elements/ptc_finite_length.jl:462,539-545,691-693; docs/theory/ptc_finite_length_elements.md section 3
Claim: a physical `voltage` on `RFCavitySpec` (PTC) changes a particle's energy by `beta0 q V`, not `q V`: the same voltage on `ThinRFCavitySpec` gives `q V`. The difference is stated nowhere as a factor.
Mechanism: the voltage route derives `a = qV/(beta0 E0) = qV/(P0 c)`, which is the kick in `p_t = dE/(P0 c)`, and then adds it to `delta = dP/P0`. For the reference particle `d(delta) = dE/(beta0 P0 c)`, so the energy gain is short by `beta0`. The note says the model "does not claim to be the exact energy-to-momentum conversion", but calls `V` a peak voltage and the parameter help says "peak integrated voltage in volts", and `programmed_ring.md`/D7 treat it as a physical input beside the thin cavities.
Repro: probes/U6/p5.jl last block, V = 100 kV on crest, zero length: 2.5 GeV proton gains 100000 eV (thin) and 92690 eV (PTC); a 50 MeV (kinetic) proton 100000 and 31409 eV. Consequence for a ramp: a ring accelerated by an `RFCavitySpec` at `synchronous_phase_program(E, V)` misses the program's energy step by 1 - beta0.

### LEAD U6-7 [Moderate, confidence high; outside my region and hypotheses, a seam] src/tasks/Tasks.jl:2353-2360
Claim: after one aperture loss, a weak-strong run's artifact silently stops receiving luminosity rows for every later turn.
Mechanism: without `allow_lost_particles` the luminosity sum includes the NaN particle, and `lum > 0.0 && push_luminosity!` drops the NaN row. `docs/public_api.md` ("Particle Loss") says a non-finite coordinate fails fast by default; here nothing throws and nothing warns.
Repro: probes/U6/p10.jl: 50 protons, one outside a rectangular aperture, 4 turns, all warnings visible: luminosity turns = [0]; under `allow_lost_particles` = [0, 1, 2, 3], which is the correct set.

## Clean list, with the evidence

- **The programmed ring map (hypotheses 1 and 2).** `ref.py` tracks in physical variables with 40 digits; no package formula. Six
  rings, 12 particles (including the design particle and pure z and pure delta), 6 turns: proton 2.5 GeV with finite-length
  stations, changing voltages and phases, a harmonic and a fixed-frequency ring RF between stations, correctors, quadrupoles;
  electron 5 MeV with negative and positive voltages; gold (q = 79); a decelerated 120 MeV proton; a 2 MeV proton
  (beta 0.065 upward); a ring with its station at the very end. Largest absolute deviation over all rings and turns:
  Float64 x 2.5e-16 m, px 4.2e-17, z 4.6e-15 m, delta 8.6e-16; Float32 x 1.1e-7 m, px 4.7e-10 (py 4.3e-9), z 1.0e-6 m, delta 9.4e-8.
  CUDA: Float64 z 4.6e-15, delta 8.5e-16; Float32 z 6.2e-7, delta 7.5e-8.
  Negative controls of the same comparison: tail not wrapped 1.8e-3 m in z; cT at the entrance speed 6.9e-6 m; k u sign
  flipped 5.2e-2 m; corrector in entrance units 2.6e-6 in px; |q| for q 6.6e-3 m (electron).
- **Windows.** For all six rings, both precisions and both backends: 6 windows of 1, 1 of 6, 2 + 4, and a new task with
  `start_turn = 2` are bitwise equal.
- **What an element between stations sees.** p4.jl A: corrector, physics-form Gaussian (kbb), PTC RF and PTC crab at physical
  voltage, thin crab, quadrupole, aperture, on both sides of a station, against static one-turn tasks on a beam at each local
  energy plus my own station map: proton, electron, gold, 3 turns, CPU and CUDA: Float64 at most 3.7e-15 m (z), 1.5e-15 (delta),
  2.6e-17 (px, py); Float32 at most 6.0e-8 m, 1.4e-8, 1.1e-9.
- **Boundary model.** p4.jl B: per-turn static tasks at E(n) plus my rescale, with physical harmonic and fixed-frequency RF, a
  flat step and a deceleration: Float64 3.7e-16 m, Float32 3.0e-8 m. p3.jl D: 1000 steps, px, py, 1+pz against P ratios within
  5.6e-15 relative for the four energy keys; x, y, z bitwise unchanged. p9.jl: 1000-turn ramp (8.5% damping), 500 particles:
  eps P0 constant to 8.5e-14 (Float64) and 3.3e-5 (Float32), boundary and station profiles, four energy keys.
- **7a static.** p4.jl C: one task used before and after another task moved the reference: the second window is bitwise a
  fresh task at the new energy (both precisions); the old energy would differ by 0.073.
- **Order at the boundary.** p8.jl: an in-line observer reads P(n) units (boundary) or the last station's exit units; a task
  observer reads P(n+1) units in both, to 1e-18.
- **Closure (hypothesis 3).** The check uses E and P as documented: a 5e-11 step in E passes at 2.5 GeV and is refused 2 MeV
  above rest; 2e-10 is refused in Float64. Its Float32 size is lead U6-4.
- **Refusals (hypothesis 7).** 27 cases in p5.jl, 24 refused and 3 rightly accepted (a matching `start_turn = 1`, zero turns, a plain Linear6D line). Numeric, static, noise, function, generator, table and composite programs;
  an entry below rest; another species or energy; a wrong first turn; e0, strength or gamma0 off the program knob, in
  fixed or other-knob form; a doubled energy; a station of another species; open closures; a raw compiled station: each
  refused with a message naming the cause, with coordinates, reference and cursor unchanged. A closure failing at a
  later turn leaves the completed turns' coordinates moved and the reference and cursor at the entrance, as documented.
  Zero turns changes nothing. The strength route on the program knob equals the voltage route to 8.7e-18; a declared
  local energy equals the physical form bitwise.
- **Holds.** A station program ending in 0 closes on the held flat top; 6 turns = 3 + 3 bitwise.
- **`turn_segments.jl`.** p6.jl, p6b.jl: rings padded with 140 markers past the 128-entry limit, with moving girders, moving
  strong beams, apertures with losses, stations or the boundary model, CPU and CUDA, both precisions, split or single
  window: bitwise the unpadded ring, including losses; luminosity rows equal (fused on CPU, isolated on CUDA).
- **External table (hypothesis 8).** My formulas reproduce `programmed_ring.tsv` to 7.1e-16 (z), 4.9e-16 (delta), 4.8e-7 eV; with the
  slip omitted the distance is 5.5e-3 m, with the wrong k u sign 1.2e-2 in delta. The table is consistent with an independent
  computation of the physics; that Xtrack produced it was read from the script, not re-run. The suite compares all six
  coordinates at both stations at 32 eps (Float64), both charge signs: a wrong sign would be seen. Not in the table, and
  covered only by self-replay in the suite: the wrapped tail, the harmonic wave number, finite length, a ring RF
  between stations, |q| > 1. `cases.json` with `ref.py` covers those and could be committed as a second control.

## Unchecked, with the reason

- Two or more MPI ranks, and `StrongStrongTask` with programs: other units' regions.
- Xtrack itself was not run (the package was not installed for this audit).
- T4's `weak_derived` contract arm was not re-run; T4's content was tested by p4.jl instead.
- `PhaseSpaceReset` and particle tunes beside a program: the refusals were read (reference_program.jl:248-249), not executed.
- `turn_values.md` sections 4 to 6 were searched, not read line by line.
- Dual or complex element types under a program: not probed.
- A static knob moved by a user hook inside a programmed window: read, not executed (other units).
- Longitudinal emittance and synchrotron tune along a long station ramp: only the stability runs of p2.jl (3000 turns).
- Observation: the `ThinRFCavitySpec` docstring has a broken sentence at rf_cavity.jl:274-276 ("survives refresh. harmon
  cavity's `k`) is carried into every realised cavity").
