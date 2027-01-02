# U2 review of dual_chain.patch: derivative mathematics and admission rule

3a33ac5be8164ca3a44063de220f8434

Start 1798860288, end about 1798862060 (`date +%s`). Base 95722560. CPU only, four threads, Julia 1.12.4, ForwardDiff 1.5.1.

## Verdict

- **No finite silently lost partial found.** I seeded every cavity field I could think of. Every accepted line agreed with an independent reference. The one accepted mismatch is an infinite partial (U2-6).
- **Refusing a plain next `gamma0` behind a seeded station is right.** An absolute-energy tracker confirms it.
- **The rule is wrong in the other direction.** It refuses correct lines for roundoff, including lines built by its own printed remedy (U2-1, U2-2).
- **Several printed remedies fail when followed literally** (U2-3, U2-4, U2-5).
- None of this is a regression: on the base, two cavities with dual fields already died in a `MethodError`.

Line numbers below are on the patched tree.

## Findings

**Reproduction.** Scripts are in `c2/u2/probes/` and share `lib.jl`. Run one with:

```bash
cd c2/u2 && source env.sh && run patched $U2/probes/<name>.jl     # or: run base ...
```

Notation: `F=394e6`, `D(x,d)=ForwardDiff.Dual(x,d)`, `T=typeof(D(1.0))`.
- `ring(a,g)` is `ThinRFCavitySpec(F; strength=a, gamma0=g, phase=0.2)`.
- `acc(a,phi)` is `ThinAcceleratingCavitySpec(F; strength=a, gamma0=3.0, phase=phi, L=0.25)`.

### U2-1. The printed remedy `e0 = gamma0*mc2` is refused for roundoff when mc2 is seeded
Severity: minor to moderate. Confidence: high. `ext/OctopusForwardDiffRules.jl:165-170`; remedy text at `src/tasks/Tasks.jl:3690-3698`.

```julia
m = D(938.27208816e6, 1.0)
line = (ring(0.01, 293.1; numeric_type=T),
        ThinRFCavitySpec(F; voltage=1e7, e0=293.1*m, mc2=m, phase=0.2))
```

Output (`b1.jl`, `p13.jl`):

```
REFUSED: cavity reference chain broken at the ring cavity at s = 0.0 (cavity 2 of 2): its gamma0 = 293.09999999999997 agrees with the chain's local reference, but their derivatives differ.
dual gamma0 of the pair: Dual{Nothing}(293.09999999999997,6.058308626901701e-23)
numeric admitted for mc2 offsets [(1.0, 1), (1.0e6, 1), (1.0e9, 1), (-5.0e8, 1)]
```

- **Cause.** The true partial of `e0/mc2` is zero; the quotient rule leaves 6e-23. With `bound === nothing`, the size is that 6e-23 itself, so the relative test can never pass.
- **Independent reference.** The numeric line is admitted at every step along the seed, even at mc2 + 1e9 eV. By the patch's own criterion ("one step along the seed breaks the agreement") the line must be accepted.
- **Rate.** 35 of 400 random `gamma0` in [2,300], and 37 of 400 rounded to 0.1, are refused for protons (`p8.jl`). With the seed `D(m,m)` instead of `D(m,1.0)` the 293.1 pair passes. This is a rounding lottery.
- **Missing scale.** It is available from the inputs: `|e0'|/mc2 + e0*|mc2'|/mc2^2`.

### U2-2. The zero-crossing allowance lasts one link only
Severity: minor. Confidence: high. Same lines, plus `bound = nothing` after a ring cavity in `_validate_reference_chain`.

With `z = acc(D(0.01), pi/2)` and `g = compile_runtime(z).gamma1 = Dual(3.0, 1.73e-16)` (`p3.jl`, `p13.jl`):

| Line | Result |
|---|---|
| `z, ring(3.0), ring(3.0)` | accepted, agrees with central differences to 2.1e-14 |
| `z, ring(g), ring(g)` | accepted, agrees to 2.1e-14 |
| `z, ring(g), ring(3.0)` | refused, "derivatives differ" |
| `z, ring(3.0), ring(g)` | refused |
| `z`, unseeded station with gamma0 = g, ring with its plain exit | refused |

The numeric line of the third row is admitted at steps h = 0.1 and 0.5 (exit minus 3 is exactly 0.0). The bound belongs to the last station alone. One link later, the roundoff partial is its own scale.

### U2-3. `compile_runtime(spec).gamma1` does not exist for a misaligned or rolled station
Severity: minor. Confidence: high. `Tasks.jl:3693-3698`. Output of `p4.jl`:

```
x_offset   ERROR FieldError: type MisalignedElement has no field `gamma1`, available fields: `inner`, ...
ref_tilt   ERROR FieldError: type RefTilted has no field `gamma1`, available fields: `inner`, ...
live x_offset           .base.gamma1 ERROR FieldError: type RefTilted has no field `gamma1`
live phase + x_offset   .base.gamma1 ERROR FieldError: type MisalignedElement has no field `base`
```

`tilt` and `x_pitch` fail the same way. Using the `gamma1` of the same station without placement is accepted and agrees with central differences to 7.1e-14, so only the instruction is wrong.

### U2-4. A live station whose nominal exit differs from its turn exit has no dual spelling on bare coordinates
Severity: minor. Confidence: high. `turn_plan.jl:638-646` and the same message. `p7.jl`: station phase `TurnValue([0.31]; nominal=0.19)`, next `gamma0` a `TurnValue` holding the matching exits.

- **Numeric:** admitted. Rebuilding both tables gives a good central difference (pz slope -0.14527).
- **Dual, same spelling:** refused at compile, "derivatives differ".
- **Dual, printed remedy `.base.gamma1`:** refused on turn 0, `gamma0 = 3.027775274152213 follows 3.0269360610087115`.
- A turn table or expression refuses dual numbers, so the "local reference with its derivative" cannot be written.
- The workaround is to give the station a nominal with the same exit. The message does not say so.

### U2-5. Two "track the beam's coordinates" remedies can lead nowhere
Severity: minor. Confidence: high.

- **`_CAVITY_PARTICLE` (`Tasks.jl:3756`) under a `reference_program`.** A bare `Phase6DRep` with an active `mc2` or `charge` is told to call `execute!(task, beam.rep)`. That is the call being made; the program itself puts the reference in scope (`Tasks.jl:2748-2756`). Seen for thin ring, accelerating and PTC cavities, with and without a station (`p5.jl`, `p9.jl`).
- **The `from_beam` message (`Tasks.jl:3691-3693`) when the line also holds a physical-input cavity.** On bare coordinates that cavity is refused for having no reference (`p12.jl`). The first remedy, a fixed `gamma0`, still works.

### U2-6. An infinite partial passes the comparison
Severity: nit. Confidence: high. `ext:168`. The test becomes `Inf <= rtol*Inf`.

`(ring(0.01, D(3.0,Inf)), ring(0.01, 3.0))` is accepted and returns NaN partials in z and pz. `Inf` against `2.0`, and `Inf` against `-Inf`, also agree. NaN is refused. The NaN output keeps this visible.

### U2-7. Neighbour: the live species check misreads a dual Float32 mc2
Severity: minor. Confidence: high. `src/elements/rf_cavity.jl:1308` still has `mc2 isa AbstractFloat ? eps(typeof(mc2)) : eps(Float64)`. The patch replaced the identical expression in `_cavity_declared_species` but not here.

One ring cavity, a reference in scope, live `gamma0`, `mc2 = Dual{Float32}(938.27208816f6, 0)` (`p7.jl`, `b1.jl`):

```
REFUSED ... refused turn 0: ThinRFCavitySpec: charge = 1, mc2 = Dual{Nothing}(9.3827206e8,0.0) disagree with the tracking reference (charge = 1.0, mc2 = 9.3827208816e8)
```

The same line is accepted with a plain Float32 mc2, with a static `gamma0`, or on bare coordinates.

### U2-8. Neighbours that still give a bare `MethodError: no method matching Float64(::Dual)`
Severity: minor. Confidence: high. Same on base and patched unless noted.

- **`rf_cavity.jl:561`.** The removed `beta0` spelling with a dual `beta0`, thin and PTC. A plain `beta0` gets the named refusal.
- **`src/beam/reference.jl:137-139`.** `ReferenceParticle(E0=Dual)` and `(gamma0=Dual)`. A next cavity written with `reference=` therefore cannot follow the remedy, and the message does not say so.
- **PTC `gamma0 = Dual(3,1)` (integer dual), patched tree.** It fails in the constructor, while the thin cavity accepts it. `_stored_reference_input` tests `_primal(x) isa AbstractFloat`.
- **`ThinRFCavitySpec{Float64}` and `RFCavitySpec{Float64}` with a dual `gamma0`, patched tree.**
- **A station of dual type with a reference in scope, even with zero partials, patched tree.** `_station_exit_reference`, `Tasks.jl:3326`. The author assigns this to the other patch. This patch alone does not cover it.

### U2-9. A programmed station refuses a phase derivative that moves no energy
Severity: observation. Confidence: high. `reference_program.jl:465` tests `amplitude` and `phase` separately, not the gain.

At `phase = 0` the gain's phase derivative is exactly zero, and numeric steps of 1e-4 and 1e-5 rad are admitted. The dual is refused with no remedy. On a single pass the same seed with a plain next `gamma0` is accepted and agrees to 4.1e-13. The refusal is loud, so this is a limitation only.

### U2-10. On the strength route the remedy holds the normalised strength fixed, not the voltage
Severity: documentation. Confidence: high. Behind a station seeded per relative voltage (`p3.jl`), against the fixed-voltage derivative:

| Next cavity | Deviation from the absolute tracker |
|---|---|
| `voltage, e0 = gamma1*mc2, mc2` | 6.2e-14 |
| `gamma0 = gamma1`, strength a plain number | 3.8e-5 of 1.56e-3 (2.4 %) |
| `gamma0 = gamma1`, strength recomputed with its derivative | 6.2e-14 |

Each is right for what it holds fixed, and numeric lines behave alike. A user who thinks in volts should be told.

### U2-11. `_chain_plain` refuses a wide dual with zero partials
Severity: nit. Confidence: high at unit level; no user route tried. `_chain_plain(Dual(big"0.1", big"0"), msg)` throws, because the value difference from Float64 rounding meets `rtol = 0`.

## Answers to the questions

**1. Which derivative.** The second map reads its own gamma0 and beta0, so the three choices are:

- **Follow the exit.** This matches an absolute-energy and arrival-time tracker that uses no reference in the second kick, to 6.2e-14. It also matches central differences of admitted numeric tasks to 7.1e-14.
- **Plain next gamma0.** Composed by hand, this misses the tracker by 4.4e-5 of 1.56e-3 (2.8 %).
- Numeric tasks admit the fixed declaration only for strength steps up to 1e-10. At 1e-9 they refuse. So no usable family of numeric lines has that derivative.

**2. Scale of a partial.**

- **The bound holds.** Sizes obey the triangle and product rules. Every derivative of cos is at most one in size. Every derivative of exp at zero is one, and the chain-rule coefficients are non-negative. So exp of a zero-valued size bounds cos at every order and for every combination of seeds. Over 2e5 random triply nested cases with two seeds per level, the largest ratio of component to bound was 1.0.
- **It is not too loose.** If B is the bound of a partial, any numeric step h with B*h at or below the exit energy stays within tolerance. So for such steps it accepts no more than the numeric check.
- **What can pass.** A relative mismatch of 1.9e-10 passed and moved the result by 3.3e-13 of 0.145. 2.2e-10 was refused.
- **Units.** A relative test per component is the right choice for seeds with units. `Dual(3e9,1e9)` against `Dual(3e9,1.0)` is refused. What it lacks is a floor when a partial is itself the residue of a cancellation (U2-1, U2-2).
- **Roundoff in long lines.** Seven random linacs each in Float64 and Float32, with 3 to 24 stations, some with phases up to 1000 rad, gave no refusal.

**3. Recursion.** Correct for outer zero with inner active, mixed-only partials, one side nested deeper, and two tags in either order. A two-tag station line matched first differences to 6.9e-14 and the mixed second derivative to 1.6e-8 of 0.079. Tags without an order raise ForwardDiff's own error.

**4. Remedies.**

- **They work and agree to 7e-14 or better for:** PTC and crab cavities by strength and by voltage, thin voltage, accelerating by strength and by voltage, harmonic, typed dual, live strength, live phase, live frequency, and misaligned or rolled next cavities.
- **Nested dual:** second derivative to 6e-13.
- **Failures:** U2-1, U2-3, U2-4, U2-5, and `reference=` in U2-8.

**5. Programmed rings.** No route reached `_ring_operand`, `_program_signature` or `ring.gamma` with an active partial. I tried:

- a live voltage times a dual literal or a dual knob
- a static dual knob, including a partial switched from 0 to 1 between windows and by a hook mid-run
- active `charge` and `mc2` in station, ring and PTC cavities

**6. Neighbours.** U2-7 and U2-8.

## Suspicions tested and found false

- A partial lost through voltage, e0, mc2, charge, frequency, phase or gamma0 of the first station (at most 1.8e-13 off), or through a station strength of value zero (1.9e-11 off).
- A Hessian in phase at the crest slipping past a plain next energy: refused, correctly.
- Chunked partials: three seeds agree to 1.5e-13, and one component off by 1e-8 is refused.
- Closed bumps of two and three stations ending on a plain energy: accepted, at most 1.6e-14 off.
- A frequency seed in a programmed station, and dual ring, PTC and harmonic cavities in programmed rings: agree to 2.1e-14 or better.
- `set_knob!` between windows, assignment of a dual `gamma0`, and a nested line holding the same spec twice: all meet the check.
- A knob changed by a hook mid-window in a chain without a program is not read. The numeric line behaves the same, so this is existing behaviour.
- In-memory run artifacts, recorded turn values and an aperture between dual cavities raised no conversion error.

## What I read

- The whole patch and the author's report. Added and removed lines of `dual_beam.patch` (first 260) and all of `dual_beam_after_chain.patch`.
- `AGENTS.md`, `docs/history/audit_todo_dual_cavities_2027_01_01.md`. Of `docs/experiences/magnets.md`, only the lines matching dual or cavity.
- `src/elements/rf_cavity.jl` 100-800, 1155-1480, 1525-1900. The 460-690 part was truncated in my view.
- `src/elements/ptc_finite_length.jl` 437-545, the rest by search.
- `src/tasks/Tasks.jl` 1330-1380, 2748-2762, 2990-3080, 3170-3830.
- `src/tasks/turn_plan.jl` 1-760. `src/tasks/reference_program.jl` 60-560. `src/tasks/strongstrong/interface.jl` 5255-5310.
- `ext/OctopusForwardDiffRules.jl` 135-215. `src/knobs/Knobs.jl` 130-200. `src/knobs/turn_values.jl` 140-180 and 395-480.

## What I ran

- One clone and one `git apply` in my scratch directory.
- `load.jl` on both trees; `p1` to `p13` on the patched tree.
- `b1`, `p11` and `p12` on both trees. On the base, `p11` and `p12` stop at their first two-cavity dual line, with the original `MethodError`.
- I stopped my first run of `p6` because it compiled too slowly, and reran it with fewer linac sizes.
- The assigned clone is unchanged.

## Not checked

- CUDA, MPI, the test suite, timing and allocations.
- A real referenced `Beam`. I put a reference in scope directly, because the base fails earlier in `_strong_beam_factors`. The combined tree with the other patch was not built.
- Dual strong-strong tasks. The refusal at `strongstrong/interface.jl:5299` was read, not reached. It names no remedy.
- Script mode without the package extension, and complex-step inputs.
- The author's own scripts and mutants were not rerun. Ordinary numeric lines belong to U1.

# Second pass: the coordinator's repair of these findings

The coordinator repaired U2-1 to U2-8 and U2-11 where they apply and asked for
the repair to be attacked. What follows is the reviewer's second report on
that first repair (`repair1.patch`), not on the committed rule.

U2 report on repair1.patch: your eight items are fixed, but the carried size now accepts a derivative that is wrong by 17 % (U2-R1), and two kinds of correct line are still refused (U2-R2, U2-R3).

Start 1798863089, end about 1798864060. Tree: `c2/u2/patched2` = 95722560 + `repair1.patch` (sha256 starts `6600227840613d49`). CPU, four threads. I deleted my old `patched`. I wrote nothing in the assigned clone.

Run any probe with:

```bash
cd c2/u2 && source env.sh && run patched $U2/probes/<name>.jl
```

## Verdict of the second pass

- **Your eight items are fixed**, along with the message repairs of U2-5.
- **U2-R1 is new and matters most.** A plain next energy passes where the derivative is wrong by 17 %. By my restatement of its bound, the first patch refused that line.
- **U2-R2 and U2-R3 are correct lines still refused**, because two kinds of cancellation are not in the carried size.
- R1 comes from using 1e-10 on the carried size. Correct links needed far less (see R1).

## Findings of the second pass

### U2-R1. A wrong derivative is accepted because an upstream size is carried
Severity: moderate. Confidence: high. `_fd_energies_agree` in `ext/OctopusForwardDiffRules.jl`, `_chain_advance` and `_chain_larger` in `rf_cavity.jl`. Probe `q1.jl`, case A1; control in `q4.jl`.

- The seed is time in seconds.
- Station 1 is on crest with phase `2*pi*F*t`, so its exit partial is exactly zero and its size is 7e7.
- Station 2 has strength `0.01*(1 + r*t)`.
- The next ring has a plain `gamma0`. The particle has z = 0.

```
r=0.1  d(gamma exit)/dt=0.002858409632555273  plain next: ACCEPTED, pz' = -2.2632204096692966e-6 against -2.7307040238175467e-6 following the exit   without the phase seed: refused
r=0.2  d(gamma exit)/dt=0.005716819265110546  plain next: ACCEPTED, pz' = -4.526440819338593e-6 against -5.4614080476350934e-6 following the exit   without the phase seed: refused
r=0.3  ... plain next: refused
central difference of numeric tasks, r=0.2 (phase of station 1 held): pz' = -5.46140804769113e-6
size in the first patch 0.005716819265110546, carried now 7.001983511109267e7
```

- **Reference.** The central difference matches the follow-the-exit derivative, not the accepted one. I held station 1's phase there, because its own derivative at z1 = 0 is zero.
- **First patch.** I restated its bound in `q4.jl` rather than rerunning that tree. It is 0.0057 for this link, so a plain energy fails it.

Two weaker cases of the same effect (`q1.jl`):

- **Up to gamma 2e4 and back to 10 (A2).** A station of strength slope 1e-7 at the dump has exit partial 9.9e-7. A plain next energy is accepted. Alone, the same station is refused. Numeric steps of 1e-2 and 0.5 are refused.
- **24 alternating seeded stations (A5).** A next partial wrong by 1e-9 of one station's term is accepted; 1e-8 is refused.

**A possible direction.** Over 60 random correct lines, the largest mismatch among accepted links was 0.42 eps times the size. The tolerance is 450360 eps times the size. Keeping 1e-10 on the partials themselves, and a small multiple of eps on the carried size, would separate the two. By arithmetic, 1000 eps gives 1.6e-5 for A1, which refuses r = 0.1 and 0.2. I did not implement or test that.

### U2-R2. Cancellation inside the strength is not carried
Severity: minor. Confidence: high. `_chain_gain` takes the size of the compiled strength, which may itself be a residue. Probe `q4.jl`.

**Hessian in (mc2, a).** Station: `voltage = a*mc2*g0`, `e0 = g0*mc2`. Next: `gamma0 = g0*(1 + a*cos(0.31))`. 9 of 40 random `g0` are refused (`q2.jl`, R4). At `g0 = 134.6`:

```
REFUSED ... its gamma0 = 138.4455229551985 agrees with the chain's local reference, but ...
exit - declared  Dual(Dual(0.0,0.0),Dual(0.0,1.548746599562675e-14))
sizes: declared by e0/mc2 Dual(Dual(134.6,0.0),Dual(269.2,0.0))  gain Dual(Dual(4.04,134.6),Dual(0.0,1.626264838851092e-14))
```

The numeric line is admitted at all six tested pairs of steps (a + 0, 0.01, 0.1; mc2 times 0.5, 1.3). The mixed partial is pure roundoff and so is its size.

**First order.** `charge = x`, `voltage = 3e8/x`, `e0` and `mc2` plain, next energy plain. 49 of 400 are refused at the comparison level. The task refuses too, at `x = 1.246542766434613`, where the exit partial is -3.0e-17.

The missing sizes are those of `q`, `V`, `beta0` and `e0` in `q*V/(beta0*e0)`.

### U2-R3. `gamma0 = e0/mc2` written by hand on the strength route is still refused
Severity: minor. Confidence: high. Probe `q2.jl`, R2.

`ring(0.01, 293.1) | ring(0.01, 293.1*m/m)` with `m = Dual(938.27208816e6, 1.0)`:

```
REFUSED ... its gamma0 = 293.09999999999997 agrees with the chain's local reference, but their derivatives differ.
refusal rate 35 of 400
```

The spec stores only the quotient, so its inputs cannot give a scale. The printed advice ("the same gamma0") does work here. This may be a limitation to document.

### U2-R4. The programmed-station refusal still names no remedy
Severity: nit. Confidence: high. `_PROGRAM_GAIN` states the rule only (`q3.jl`, S4).

## What held in the second pass

**1. Accepting too much**

- A strong seed in one component does not loosen another: a 1e-9 partial dropped beside a 1e9 one is refused.
- Hessian with phase seeds from 1 to 1e6 at a zero crossing: my truncated second partial was refused. That test removed a large part, so it is not a tight one.
- Live strength 1e4 times below its nominal: nominal exit, turn exit and plain energy were all refused.
- Infinite and NaN partials are refused.

**2. Refusing correct lines**

- U2-1 in both orders and through a PTC cavity, and all three U2-2 lines, are accepted.
- mc2 grid: 0 of 3000 refused at first order, nested, and nested with curvature.
- Random mixed lines of thin, PTC, strength and voltage links, plain and dual: 0 of 60 at first order, 0 of 40 nested. Seeds that my generator could not build are skipped but still counted in those totals.
- A further 60 lines gave one refusal, seed 17. Its strength-route rings are written `g*mc/mc`, the form of U2-R3, and I read the refusal as that case without isolating it.
- Random linacs: 0 of 7 refused in Float64, 0 of 7 in Float32.
- Closed bumps, three chunked seeds and every field seed of my first round agree as before.
- Gain fixed while the phase is seeded (`voltage = G/cos(phi)`): accepted.
- Not rerun: the two-tag line at task level. I checked two tags only in the size function.

**3. The size of e0/mc2**

- The derivation is right. With d the nilpotent part of m, `1/m` is the sum of `(-d)^k/m0^(k+1)`, and `1/(2*m0 - |m|)` is the same sum with positive signs.
- Random duals gave a largest component-to-size ratio of 1.0 at order 3 (1e5 cases) and order 4 (2e4 cases). A negative dm reaches equality.
- Plain `e0`, integer `e0` and two tags all work.
- Live and static agree on 30 of 30 random lines, with the same derivatives. The live lines had a live frequency at its nominal, so this does not test a turn value far from nominal.

**4. Messages followed literally**

- These work and agree with central differences to 7.1e-14: a station with offset and roll, one with a live offset only, a live phase with its own nominal, a live phase with the opposite nominal, and a live phase with an offset.
- `e0 = gamma1*mc2` with mc2 seeded agrees to 1.4e-14.
- "without a reference_program" works: the line with `e0` from the program knob and seeded mc2 agrees to 6.9e-14.
- The beam message works when all cavities declare a reference.

**5. Other repaired leads**

- Live `gamma0` beside `Dual{Float32}` mc2, the integer dual on a PTC cavity, and the wide dual in `_chain_plain` all work.

## Not checked in the second pass

CUDA, MPI, the suite, a real referenced `Beam`, strong-strong tasks, and the tree combined with the dual-beam patch. I read only the source part of the patch, not its tests.
