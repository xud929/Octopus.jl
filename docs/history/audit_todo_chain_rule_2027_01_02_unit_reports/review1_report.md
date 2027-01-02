# Review of the final rule of OCT-DUAL-REFERENCE-CHAIN (d8c79fe5)

**Verdict: the rule can be broken from both sides.** A wrong derivative of a
plain Float64 line is accepted with an error of 99.9 % (R1). In Float32 the
17 % case of U2-R1 still passes. Four kinds of correct line are refused
(R2 to R5), and there the printed remedy works. Ordinary numbers are unchanged.

CPU only, four threads, Julia 1.12, ForwardDiff from the evidence environment.
Scripts and outputs are in `out/review_rule/`. To run one:

```bash
cd /var/tmp/octopus-claude-20270102/out/review_rule
TREE=<checkout of d8c79fe5 with a Manifest.toml>; source env.sh; run $PWD/<name>.jl
```

`S` is the carried size, `a` and `b` the two partials.

## Findings

### R1. A wrong derivative is accepted. Confirmed, moderate.

Source: `ext/OctopusForwardDiffRules.jl:166-170` (`exp` of the phase size) and
`:187-192`; `src/elements/rf_cavity.jl:1275` (`_CHAIN_ROUNDOFF`).

On crest at phase 0 the sine is exactly zero, so the phase adds no partial and
no roundoff. `S` still counts the full `|dphase|`. With a seed in seconds this
is `2 pi f`, and `16 eps S` hides a real derivative.

**Float64, an electron linac (`a4_linac.jl`).** Ten stations of 500 MV at
2.856 GHz, all on crest. Seed: time, in every phase `2 pi f t` and in every
voltage `V (1 + r t)`. A voltage cavity with a plain `e0` follows. The particle
has z = 0.

| r | dgamma/dt | 16 eps S | plain `e0` | pz' accepted | pz' by numeric lines |
|---|---|---|---|---|---|
| 1e-5 /s | 0.098 | 0.62 | accepted | -1.92e-10 | -1.911e-7 |
| 5e-5 /s | 0.489 | 0.62 | accepted | -9.61e-10 | -9.557e-7 |
| 1e-4 /s | 0.979 | 0.62 | refused | | -1.911e-6 |

Following the exit gives the numeric value to seven digits.

**Float32, the line of U2-R1 (`a1_time_seed.jl`).** The plain energy is accepted
for r = 0.1, 0.2, 10, 1000 and 4000 /s, each time 17.1 % wrong in pz'. It is
refused at 5000 /s. In Float32 the rule allows `16 eps S`. The repair that U2-R1
rejected allowed `(1e-10 + 4 eps) S`, which is four times less.

**Float64 with one Float32 literal (`a2_mixed.jl`).** If only the last ring is
given `gamma0 = Float32(...)`, its eps multiplies the whole `S`. The values
r = 0.2, 10, 1000 and 4000 /s pass again.

**Second order, Float64 (`a3_second_order.jl`).** Two bunchers at opposite zero
crossings, then a voltage with curvature `1/tau^2`. At tau = 6 ms a plain energy
is accepted with pz'' = -0.231 against -0.325 (29 %). The followed line itself
carries 1.4 % of noise there.

**Limit of the damage (`a5_particles.jl`).** Only particles on the RF phase lose
a visible part. In the linac the relative error is 9e-10 at z = 1e-9 m and less
beyond, because the phase derivative then dominates. The synchronous particle is
the one affected. Thin, PTC, crab, live and station last links all accept.

**Smallest error that can be hidden.** Relative to `|a|` it is
`(1e-10 + 4 eps)(1 + |b|/|a|) + 16 eps S/|a|`. The whole partial is lost once
`S/|a|` exceeds 2.8e14 in Float64 or 5.2e5 in Float32. For a voltage drift `r`
beside a phase `2 pi f t` this means `r < 16 eps 2 pi f`, whatever the energy or
the number of stations. At 2.856 GHz that is 6.4e-5 /s in Float64 and 3.4e4 /s
in Float32. In 35,000 random moved partials (`e1_fuzz.jl`) the largest accepted
error was 91 % (Float64) and 99.7 % (Float32). The smallest refused ones were
2.0e-10 and 4.8e-6.

### R2. A station phase with whole periods is refused. Confirmed, minor.

Source: `ext/OctopusForwardDiffRules.jl:169`. Script `b1_phase.jl`.

`2 pi n` is rounded, so the sine is about `eps |phase|` and not zero. `S` has no
factor `|phase|`. With a plain next energy:

| Line | Refused, n = 0 to 400 | First n |
|---|---|---|
| crest `2 pi n`, phase seeded | 369 of 401 | 11 |
| zero crossing `pi/2 + 2 pi n`, strength seeded | 372 of 401 | 10 |
| crest `2 pi f t0`, `t0` seeded in s, or `f` in Hz | 372 of 401 | 10 |

The n = 0 line is accepted, and the numeric lines are accepted at every step
tried. The largest residue seen was 814 eps of `S`. `stress.jl` used phases up
to 1000 rad but always followed the exit with the same bits, so it could not
see this. The printed remedy works.

### R3. A residue grows with the energy, `S` does not. Confirmed, minor.

Source: `src/elements/rf_cavity.jl:1287-1288`, `Tasks.jl:3628`, `turn_plan.jl:647`.
Script `b3_growth.jl`.

With a fixed strength, `dgamma1/dgamma0` exceeds one. A zero crossing seeded in
strength, then 12 unseeded stations built with the printed remedy, then the
plain energy: refused at 37 eps of `S` (gamma 3 to 376). At 20 stations the
ratio is 951. The true partial is zero and the numeric lines are accepted.
"Terms add, so acceleration and deceleration do not multiply" holds for the
terms and not for the residues already present. The printed remedy works.

### R4. Exact second derivatives are refused at high energy. Confirmed, minor.

Source: `src/track/longitudinal.jl:146`. Scripts `b2_curvature.jl`, `c3_nested.jl`.

Station with fixed strength, `gamma0` seeded at second order. The next `gamma0`
carries the exact derivatives from 256-bit arithmetic, or the formula
`g*(1 + a*sqrt(1 - 1/g^2)*cos(phase))`. Both are refused at gamma 2000, 5871
(3 GeV electrons) and 19570. At third order refusal starts at gamma 1000.
The second partial of `beta0` is about `gamma^-4`, formed from terms of
`gamma^-2`. The error of `gamma1` from the compile is 4e-9 at 5871 and 5e-8
at 19570. `S` takes `beta0` as one finished term, so the mismatch reaches
8e8 eps of `S` at gamma 1e5. The spelling `g + a*sqrt(g^2 - 1)*cos(phase)` and
the printed remedy pass.

### R5. A Float32 residue two links back is refused. Confirmed, minor.

Source: `ext/OctopusForwardDiffRules.jl:190`. Script `b4_precision.jl`.

`S` is multiplied by the eps of the current pair, also where the terms came from
a coarser link. `e0 = g*m, mc2 = m` in Float32, then
`gamma0 = compile_runtime(first).gamma0`, then the plain number: 291 of 2981
values of `g` are refused, for example 2.8. The static and the live check agree.
Without the middle cavity the line passes. R5 and the literal in R1 are the same
flaw in opposite directions.

### R6. The remedy of a programmed gain fails for more than one turn. Confirmed, minor.

Source: `src/tasks/reference_program.jl:462-464`. Script `c2_routes.jl`.

"Track without a reference_program and declare the reference of every cavity"
works for `turns = 1`. For `turns = 2` the same line meets the SINGLE-PASS
refusal (`Tasks.jl:1692`). The text should say one turn, or an unrolled line.

### Observations

- **Live size at the nominal.** `turn_plan.jl:606-613` keeps the declared size of
  the nominal value. At helper level, nominal 1.5 and live 300 to 357 refuses 50
  of 401 residues. I found no user route, since a turn expression refuses a dual
  (`c1_live.jl`).
- **Known row.** A station of dual type with zero partials and a reference in
  scope still ends in `Float64(::Dual)`, static or live. OCT-DUAL-BEAM has it.

## Does S bound the roundoff?

Shown: each product and sum costs a few eps of its size, and the sizes bound the
terms of `gamma0 (1 + strength beta0 cos)` at every order.
On the voltage route this is enough. In 37,500 random lines of up to eight
links, orders 1 to 3, gamma - 1 from 1e-3 up to gamma 1e5, the largest mismatch
was 2.2 eps of `S` and none was refused (`e3_fuzz_voltage.jl`).

Steps that fail:

1. the rounding of the phase itself, a factor `|phase|` (R2);
2. the passage of an old residue through a station (R3);
3. `beta0` beyond the first order (R4);
4. one eps for terms of two precisions (R5);
5. quotients formed before the chain sees them, the known OCT-CHAIN-RESIDUE. All
   the refusals of `e1_fuzz.jl` that I traced are of this kind.

`S` is also no lower than needed where the trigonometric factor is exactly
zero, which is R1.

## A direction, tried but not reviewed

`f_variant.jl` changes three things at the level of the walk. It carries
`eps*size` instead of the size. It multiplies it by the size of `dgamma1/dgamma0`
at a station. It sizes the cosine with `|cos phase| + |phase|` for even and
`|sin phase| + |phase|` for odd orders. The first-order lines of R1 that I
replayed are then refused, and all lines of R2, R3 and R5 are accepted. Random
correct voltage lines give no refusal in 15,500, with at most 1.5 of the
weighted size. R4 is not touched. Near a phase of `2 pi n` with n > 0 a real
derivative can still hide, but there the roundoff is real too.

## What held

- Seeds from 1e-320 to 1e300: following is accepted, a plain number and a 1 %
  error are refused. At second order a phase seed of 1e160 overflows and is
  refused even when followed.
- Three partials of size 1e12, 1 and 1e-12: an error of 1e-8 in any one is refused.
- PTC and crab cavities, a knob-built station, a nested line, a reference in
  scope as first link, and a static and live plain energy: as documented, with
  R1 as the only exception.
- Acceleration and deceleration near rest: 8,500 voltage lines with an entry
  gamma - 1 between 1e-3 and 1, none refused.

## Ordinary numbers

Base `d8c79fe5~1` against the commit. `numeric.jl` and `numeric_ring.jl` print
the same text, coordinates in hexadecimal included, after the checkout path is
removed. `live_cost.jl` gives the same bytes per check in all nine rows: 0 for
short lines, 4560 at 33 cavities and 40672 at 40. `execute!` allocates 192 B
less in every row.

## Not checked

The suite, CUDA, MPI, a real referenced `Beam`, strong-strong tasks and
complex numbers. Nothing in tracked files was changed.
