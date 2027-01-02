# A new rule for the partials of a cavity reference chain

Patch `out/rule.patch` against `d8c79fe5`. Scripts, mutants and records are in
`out/rule/`. CPU only, Julia 1.12.4, four threads, ForwardDiff 1.5.

**Result.** All lines of R1 (a1, a2, a3, a4, a5) are refused. R2, R3, R4, R5
and the 22 round `gamma0` of U2-1 pass. R6 is fixed. Ordinary numbers give the
same bits, messages and allocations. A zone stays in which a wrong derivative is
accepted. It is set by roundoff and is measured below.

To run a script again, name a checkout that holds the patch and a Manifest.toml:
`export TREE=<checkout>; source env.sh; run $PWD/<name>.jl`. My clone, its
worktrees and its depot are deleted.

## The rule

The estimate `S` is gone. Each energy of a dual line is formed a second time
with a small number type that holds a value and a bound on its rounding error
(`_Rounded` in `ext/OctopusForwardDiffRules.jl`). ForwardDiff nests over it, so
every partial of every order has its own bound.

Two partials `a` and `b` agree when

`|a - b| <= (1e-10 + 4 eps)(|a| + |b|) + bound(a) + bound(b)`.

There is no safety factor. The bounds come from three sources.

- An operation adds `eps/2` of its result and passes the operands' bounds on at
  the actual numbers. Zero times anything adds nothing.
- A number in a spec is good to one rounding, in the precision it was given in
  or in the type of the cavity if that is coarser.
- A number the compile formed also gets its difference from the same formula
  evaluated here. This carries the error of `beta0` at high energy (R4).

**The next energy may agree with either of two exits.**

1. The exit of the last station as compiled. This is what the printed remedy
   gives.
2. The energy followed from the first cavity, with each phase where it was meant
   to be. A phase within four roundings of a multiple of a quarter period is
   taken to be that multiple, so its sine or cosine is exactly zero.

The gain is written without `beta0`: `q V cos(phase)/mc2` beside a voltage and
`strength*sqrt((g-1)(g+1))*cos(phase)` beside a strength. Old errors pass through
a station with the true slope. That slope is one beside a voltage.

## Where I left your direction, and why

You proposed that `2 pi n` contributes `eps*|phase|` to the bound. I tried it
first. It accepts R2, and it also accepts a wrong line. Take the linac of R1 with
whole periods in its phases. The rounding of the phase times `2 pi f` is then
larger than a real drift of the voltage, and a plain energy passes. The mutant
`phase_as_bound` shows this: 16 assertions fail, all of them wrong lines that
pass. With the second exit the drift stands alone against exact zeros, so the
line is refused for 0, 1, 100 and 1e5 periods and for drifts from 1e-8 to
1e-2 /s. The last lines of a3 also need this.

## Why it is sound

- Each bound follows the usual running error analysis of the formula that is
  evaluated. Nothing is estimated from sizes.
- If the next energy repeats the compiled exit, the difference is zero. The
  printed remedy therefore passes, except when a partial overflows.
- A plain energy passes only if one of the two exits has a partial that is zero
  within its own rounding error.

## What is not proved

- **A zone of roundoff.** A derivative is hidden when it is smaller than the
  rounding of the terms that cancelled in front of it. In first-order Float64 the
  largest error hidden was 27 eps of those terms for a first `gamma0` of 2 or
  more, and 1050 eps (2e-13 of the terms) for `gamma0` from 1.001. The relative
  error is then up to 100 %, also where a followed line would be right to a few
  per cent. No rule that passes U2-1 can avoid this.
- **Second and third order.** A seed in seconds makes the compile itself lose
  digits. An error up to that loss is accepted.
- **Meant phases.** A phase nearer than `2 eps*|phase|` to a quarter period is
  read as that quarter period. A plain energy then passes, although the line with
  the phase as stored has a tiny derivative. This is R2. Phases uncertain by more
  than 0.01 rad are never moved.
- **One rounding per input** is an assumption about how users write numbers. The
  search supports it and does not prove it.

## Evidence

**Replay of the review** (`replay/`, every script exits 0).

| Lead | Before | Now |
|---|---|---|
| R1: a1, a2, a3, a4 with a plain energy | 17 to 99.9 % wrong, accepted | all refused, followed lines accepted |
| R2: three whole-period lines, n = 0 to 400 | 369 to 372 of 401 refused | 0 refused |
| R3: growth, 12 and 20 stations | refused | accepted |
| R4: exact second and third derivatives | refused from gamma 1000 | accepted up to 1e5 |
| R5: Float32 residue, 2981 values | 291 refused | 0 |
| Observation: nominal size of a live link | up to 50 of 401 refused | 0, the turn's inputs are read |
| U2-1: 299 round `gamma0` | 0 (22 in the candidate) | 0 |

`lib.jl` and `c1_live.jl` were adapted to the new helpers. `f_variant.jl` and
`stress.jl` test helpers that no longer exist and were not run.

**Random search** (`fuzz.jl`, `fuzzall.sh`, `records/search.txt`). One plan is
evaluated in 320-bit arithmetic for the truth and in the working precision for
the numbers a user writes. Two complete runs with different seeds gave the same
picture. The second:

| Type, order | Correct lines | Refused | Closest to the limit | Wrong partials tried |
|---|---|---|---|---|
| Float64, 1 | 102,442 | 17 | 0.38 | 280,158 |
| Float64, 2 and 3 | 127,810 | 830 | 1.0 | 411,765 |
| Float32, 1 | 90,827 | 238 | 0.99 | 210,288 |
| Float32, 2 and 3 | 113,639 | 3568 | 1.0 | 296,304 |
| mixed, 1 | 94,625 | 306 | 1.0 | 204,162 |
| mixed, 2 and 3 | 117,012 | 2123 | 1.0 | 295,056 |

A ratio of 1.0 appears where the difference from the compile is itself part of
the bound. Third-order Float32 refusals include partials that overflow.
Lines with a large phase off a quarter period, or whose spelling changes midway,
are counted apart and described below.

**Real tasks** (`tasks.jl`, `records/tasks.txt`). About 1400 tasks, static and
live, gave the same verdict as the search. The live check was tested on its own,
with the compile check switched off.

**Remedy** (`remedy.jl`, `remedy_e1.jl`). 7406 random correct lines that were
refused as written, and 209 lines of `e1_fuzz.jl`, all pass with the printed
remedy. So do 123,182 drawn lines in total. Only 563 third-order Float32 lines
fail, where a partial overflows.

**Mutants** (`mutants/`, `mutants.sh`). Seventeen mutants each fail at least one
testset: exact inputs, exact operations, phase as given, phase as bound, phase
moved without a limit, formula alone, slope one, slope from sizes, no followed
exit, no compiled exit, no carried error, Float64 for every input, no rounding
error, loose, values only, live station and live PTC link.

**Ordinary numbers.** `numeric.jl` and `numeric_ring.jl` print identical text on
both trees. `live_cost.jl` gives the same bytes in all nine rows, per check and
per `execute!`.

**Tests.** The new testset "A plain energy is refused behind any real derivative
and accepted behind roundoff" has 170 assertions. On `d8c79fe5` 63 of them fail,
and all pass now. In "A cancelled derivative is judged by the terms..." I removed
the block that tested the old size helpers. That is its only change, so it is
green on both trees. The other testsets with duals are unchanged and pass.
`verify/chain.sh` ends with CHAIN VERIFIED.

`Pkg.test` with `only=` ran `turn_modulation`, `reference_preparation`,
`ptc_elements`, `beam_reference` and `core` on exactly this patch. All 212
testset units ran once and passed. The testsets that need CUDA were skipped
(`records/suites.txt`).

`validation/tracking_backend_consistency.jl` passed its CPU legs. Element
metadata, element help, the registry snapshot and the symplecticity contract
pass.

## Correct lines that are still refused

The printed remedy works for each.

1. **Phases off a quarter period that cancel each other.** `V cos(0.3)` and later
   `V cos(0.3 + pi + 2 pi n)` with a plain energy behind (`records/erl.txt`).
   Refusal starts at 5 to 10 periods. With a seed in seconds and a phase of
   0.05 rad it starts at none. An energy-recovery line off crest is of this kind.
   About 4 % of such random Float64 lines and 22 % of the Float32 ones are
   refused. Giving the rounding of these phases to the bound would accept them
   and hide a slow drift behind them, so I kept the strict side.
2. **`gamma0 = e0/mc2` by hand on the strength route with a seeded `mc2`.** This
   is the known row OCT-CHAIN-RESIDUE. The old size hid many of them. In
   `e1_fuzz.jl` refusals rise from 3 to 12 of 3000 first-order lines to 39 to 57.
3. **Two spellings in one line.** Some stations copy the compiled exit and later
   ones use the user's own formula, behind phases with many periods. These are
   the Float64 refusals in the table. Of 36,132 Float64 lines written in one way
   throughout, none was refused (`records/search_one_way.txt`).
4. **Float32 energies inside a Float64 line, or a Float32 phase or strength
   stored in Float64.** The stored number keeps no record of its rounding. This
   is most of the mixed refusals.

## R6

The refusal of a programmed gain now adds: "Such a line runs for one turn, so
write several turns as one line, each pass of a cavity with its own reference".
The testset follows it for one and two turns and compares with differences.

## Size of the change

Source and extension: 168 lines added, 93 removed in six files with the
documentation. The extension grows by 60 lines. The size helpers
(`_chain_size`, `_chain_gain`, `_chain_larger`, `_chain_advance`,
`_chain_declared_size`, `_CHAIN_ROUNDOFF`, `_fd_size`, `_fd_larger`) are gone.
The tests gain 150 lines and lose 10.

The patch also applies to `9787056a`, the later head of the other session, and
all fourteen testsets with duals of `beam_reference` and `turn_modulation` pass
there (`records/on_later_head.txt`).

## Not checked

CUDA, MPI, the full gate and the other suite files. The refusal of a seeded
`mc2` beside a `reference_program` has the same gap as R6 on a line that
accelerates. Its remedy then meets the single-pass refusal (read, not run), which names the way
out, so I left its text.
No ledger, handoff, index or history file was touched.

One process of an earlier `tasks.jl` batch stopped in Julia's start-up, with no
CPU time used and no output, and was ended by hand. The counts above come from a
later batch in which all twelve processes finished.
