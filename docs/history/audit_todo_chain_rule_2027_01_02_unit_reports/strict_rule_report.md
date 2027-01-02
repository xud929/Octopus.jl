# The strict rule for the partials of a cavity reference chain

Patch `out/rule_strict.patch` against `9787056a`. Scripts, mutants and records are
in `out/rule_strict/`. CPU only, Julia 1.12.4, four threads, ForwardDiff 1.5.

**Result.** Every wrong line of both reviews is refused (R1, N1, N2). Every
correct line that is refused passes with the printed remedy, in Float64 and
Float32. Ordinary numbers keep their bits, messages and allocation per turn. One
false acceptance is left, where the compile itself has lost the derivative.

To run a script again, name a checkout that holds the patch and a Manifest.toml:
`export TREE=<checkout>; source env.sh; run $PWD/<name>.jl`. My clone, its
worktree and its depot are deleted, so `env.sh` needs a depot of your own.

## The rule

1. Two partials agree when `|a - b| <= (1e-10 + 4 eps)(|a| + |b|)`, at every
   level. A partial or difference that is not finite never agrees. Nothing is
   carried along the line.
2. The chain compares with the exit as compiled, `op.gamma1`.
3. A cavity that declares `e0` and `mc2` may instead agree in eV. Its `e0` is
   compared with `exit*mc2` to `4 eps (|a| + |b|)`. This is decided for each
   partial. No phase and no upstream term enters. `eps` is that of this cavity,
   the coarser of the given and the compiled type, as for the values.

The code is `_fd_all`, `_fd_near` and `_fd_energies_agree` in
`ext/OctopusForwardDiffRules.jl`. All size and gain helpers of `d8c79fe5` are
gone, in the extension, `rf_cavity.jl`, `Tasks.jl` and `turn_plan.jl`.

**Difference from the sketch `mutant_local.jl`.** You asked for four roundings of
the two terms of `e0/mc2`. To first order, comparing in eV is the same condition
multiplied by `mc2`. It needs no sizes and no number type.

## Why four roundings

With a seeded `mc2`, a derivative can cancel in `e0/mc2` or in `e0`, never in both.
Where it cancels it is roundoff, so clause 1 alone refuses `e0 = gamma0*mc2` behind
a plain `gamma0` (280 of 2981 round values, the U2-1 case).

- The printed remedy `e0 = gamma0*mc2` needs none. It repeats the same product.
- I tried seven spellings of that product on 20000 energies each (`ev.jl`). The
  worst needed 2.7 roundings. Four is the next step up, and it is the number the
  tolerance of the values already uses.
- One spelling, `sqrt(p^2 + mc2^2)`, loses digits in its own second derivative.
  It is refused there.

**The largest derivative this can hide** is 8.8 `eps*gamma*|mc2'|/mc2` in one
partial. That is 2e-15 of the mass term in Float64 and 1e-6 in Float32. A partial
in which `mc2` has no seed gains nothing, so a seed in seconds cannot inflate it.

## False acceptance that is left

- **The compile lost the derivative.** Its exit has a partial of exactly zero,
  though the true one is not zero. A plain energy then passes. Following the exit
  gives the same numbers, so no check of the exit can see it. The random search
  found 12 such lines in 35567, all Float32. By hand I also have one in Float64,
  two 500 MV stations at 0.35 rad with a drift below 5.5e-7 /s. In Float32 that line
  hides a drift up to 825 /s.
- **The tolerance of the values.** A wrong part below 2e-10 of the partial (1e-6
  in Float32) passes. You set this. It matters when the exit has a large slope of
  its own, for example `2 pi f` in a time derivative.

## Correct spellings that are refused

The remedy is always the same. Give each cavity the exit of the one before it:
`gamma0 = compile_runtime(spec).gamma1`, or `.base.gamma1` with a turn value, or
`.gamma0` after a ring. Beside a voltage give `e0 = gamma0*mc2` with the charge.

| Spelling | Refused |
|---|---|
| plain energy behind a zero crossing | always |
| plain energy behind a closed bump | when roundoff is left |
| plain energy behind whole periods, such as phase `200 pi` with a seed | always, except phase exactly 0 |
| plain energy behind an energy-recovery pair or two opposite bunchers | when roundoff is left |
| own sum `e0 + V*cos(phase)` behind such a pair | when its terms cancel |
| own sum `e0 + V*cos(phase)`, second derivative in a voltage | from the second station on, also where nothing was given back |
| own sum with energies and voltages proportional to a seeded `mc2` | second derivatives |
| own formula `g*(1 + a*beta*cos(phase))` | second derivatives at high energy (R4) |
| plain `gamma0` behind a ring with `e0 = gamma0*mc2` and a seeded `mc2` | 280 of 2981 values. The other order passes |
| `gamma0 = e0/mc2` by hand | when its terms cancel (row OCT-CHAIN-RESIDUE) |
| `gamma0 = 3.3f0`, then `e0 = 3.3*mc2` with a seeded `mc2` | when the value is not exact in Float32 |

First derivatives of a line in which nothing cancels are not affected. Of 4000
random Float64 lines with the user's own sums none was refused, and 5 of 4000 in
Float32 (`easy.jl`). In second derivatives by voltage 11 % were refused in Float64.
`spellings.jl` runs each row of the table with its remedy as a real task.

## Evidence

| Check | Result |
|---|---|
| all scripts of both reviews | R1, N1 and N2 plain lines refused, static and live. Remedies pass |
| random search, orders 1 to 3, Float64, Float32 and mixed | 35567 plain energies behind a real derivative, 12 accepted, all with an exit of exactly zero. 94251 wrong partials, none accepted outside the tolerance |
| printed remedy | 123175 random lines, 64900 of them refused as written. None refused with the remedy, except 562 in Float32 third order whose partial overflows |
| the same on the generator of the first review | 21500 lines, 3269 refused as written, none with the remedy |
| real tasks, static and live | 1369 verdicts, all equal to the search |
| mutants | 16 of 17 fail a testset |
| tracking_backend_consistency.jl | passes, 622 instances bitwise on CPU/CPU, CUDA legs skipped |
| numeric.jl, numeric_ring.jl, symplecticity.jl | identical on both trees |
| live_cost.jl | same bytes per check |
| verify/chain.sh, verify/beam.sh | pass |
| the three changed testsets on `9787056a` | red, 1, 13 and 36 failures or errors |
| the same on the patch | green, 147, 216 and 307 |
| only= on the four files and core | green. 218 testset units, 13777 assertions, 43 marked broken because they need CUDA |

In `m6_erl.txt` the column "followed" is the user's own sum, which is now refused.
The remedy on that line is in `m5_local_tasks.txt`. It gives -5.25e-5 against
-5.64e-5 from central differences.

**The mutant that survives** forms `exit*mc2` in Float64. The four roundings cover
the difference, so it is equivalent.

**`execute!` allocates 192 B more in `live_cost.jl`,** once per call and for every
line length. It comes from the hash tree of Base's scoped values, which depends on
the package image. One unused constant added to `9787056a` moves the same number by
400 B. The bytes per check and turn are unchanged.

## Also in the patch

- R6. The refusal under a `reference_program` says to write several turns as one
  line. A test does it for one and two turns.
- Both refusals name the charge and the kick scale, as octopus-c3 asked.
- `docs/public_api.md` says in plain words when a cancelled derivative is refused
  and how to follow the exit.
- OCT-DUAL-EMPTY. A dual without partials is now its value, alone and nested. The
  rule gives this without extra code. It is tested on two rings, and on one ring and
  one station on a referenced beam.

## Checks not run

- No CUDA run. The changed code runs on the host, at compile and between turns.
- Not the full gate and not the fast lane. The other 25 suite files did not run.
- Nothing was run on a head later than `9787056a`. The patch applies to the working tree
  of `clone` as it stood at the end.
