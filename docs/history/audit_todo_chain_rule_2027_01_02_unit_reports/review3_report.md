# Review of the strict rule (`out/rule_strict.patch`, sha256 a9f70e9c...)

**Verdict: ship.** I found no materially wrong derivative that passes. Every wrong
line of my two earlier reviews is refused. One printed remedy needs a few more
words (S1). It costs a reader a second try and never gives a wrong number, so it
can go in with the integration.

CPU, four threads, patch applied to `9787056a`. Scripts and outputs are in
`out/review_rule3/`.

## Findings

### S1. The remedy after a ring cavity by voltage fails to the letter. Confirmed, minor.

Source: `src/tasks/Tasks.jl`, `_chain_derivative_message`; `docs/public_api.md`,
"After a ring cavity repeat its own `gamma0`". Script `r1_remedy.jl`.

The message says "After a ring cavity that is the same gamma0". A ring cavity by
voltage declares `e0` and `mc2` and no `gamma0`. With `e0 = 293.1*mc2`, a seeded
`mc2` and a next cavity by strength, the reader writes `gamma0 = 293.1`. That is the
line that was just refused. It happens for 280 of 2981 round values.

| What the reader may try next | Thin ring | Live phase | Offset | PTC ring |
|---|---|---|---|---|
| `compile_runtime(ring).gamma0` | passes | no such field | no such field | no such field |
| `compile_runtime(ring).base.gamma0` | no such field | passes | no such field | no such field |
| `gamma0 = e0/mc2` of that ring | passes | passes | passes | passes |
| the same `e0` and `mc2` beside a voltage | passes | passes | passes | passes |

Suggested text, in both places: "After a ring cavity repeat what it declares, its
`gamma0`, or its `e0` and `mc2`. Beside a strength that is `gamma0 = e0/mc2`."

### S2. The stated limit of the eV comparison is too small. Confirmed, nit.

Source: `ext/OctopusForwardDiffRules.jl`, `_fd_energies_agree`; `rule_strict.md`,
"The largest derivative this can hide". Script `p1_mix.jl`.

The report gives 8.8 `eps*gamma*|mc2'|/mc2` and says a seed in seconds cannot
inflate it. Both hold when the energies agree to the bit and for first derivatives.

- **Energies that differ within the tolerance of the values.** If `e0` is off by
  1e-10 and repeats `exit*mc2'`, a derivative of 1e-10 of the mass term passes,
  3.0e-10 at gamma 3. The value itself is off by as much.
- **Mixed second derivatives in time and mass.** The limit is then 8 eps of
  `|dgamma/dt| |dmc2|/mc2`. With a slope of 7e7 /s a wrong mixed partial of 1e-7
  passes beside a voltage and is refused beside a strength. If the first
  derivative is itself off by the allowed 1e-10, the limit is 1e-10 of that product.

I see no user harm. The large slope is in the same line, so the error stays at
1e-10 or less of the terms that the next map multiplies.

### S3. One loosened rule would survive the tests. Confirmed, nit.

Six of my seven mutants fail a testset. The one that takes `4max(a, b)` for the eV
comparison in place of `4a` passes all 957 assertions. One more line closes it:
behind `ring(2.5f0)` the cavity that is wrong by 10 eps of Float64 must be refused.

### S4. Two refusals in Float32 print another last digit. Confirmed, nit.

For a dual line in Float32 the value refusal prints the exit as compiled,
3.0269360542, and the numeric line prints 3.0269360605. The verdict was the same.

## Your questions

**1. False acceptance.** All of R1, N1 and N2 are refused, static and live. In my
own seeds of the search 17,721 plain energies stood behind a real derivative. Seven
passed, all with a compiled exit of exactly zero, where the remedy gives the same
number. Of 46,443 wrong partials none was accepted outside the tolerance of the
compiled exit. The author's remaining case is right: two stations at 0.35 rad lose a
drift below 5.5e-7 /s (825 /s in Float32) in the compile itself.

**2. The mixture.** It does not accept a wrong derivative. The two comparisons
differ by `(difference of the energies) * mc2'`, and at second order also by
products of first differences that have already passed. So one comparison can only
excuse what the other already allowed, times the mass term. 240,000 random duals at
orders 1 to 3, with slopes up to 1e9, gave at most 4.4 eps of the terms of `e0/mc2`
at first order. At higher orders it was 1e-10 of them, which is the second case
of S2.

- Where `mc2` has no seed, the eV comparison is the stricter one.
- A seeded charge, a Float32 mass or literal, and nested duals behave.
- A live `e0` turns the eV comparison off. Its derivative cannot cancel, and the
  lines I tried give the same verdict as static ones.
- On a real referenced `Beam` a dual strength tracks. A seed of 1 eV or 1e-25 eV
  in `e0`, a dual `gamma0` and a dual station are refused. A station whose
  derivative appears only on the live turn is refused as well.

**3. Remedies.** 19,300 random lines follow the remedy and none is refused, of
which 9,874 are refused as first written. By hand I followed each message behind
seven kinds of station, for thin, PTC and voltage cavities, static and live. All
pass except S1. The entry-link, species and station messages also work.

**4. Ordinary numbers (`ab.sh`).** I built `9787056a` and the patch in one checkout.
`numeric.jl` (110 lines) and `numeric_ring.jl` (14) print identical text. The live
check allocates the same bytes in all nine rows, and so does `execute!`: the 192
extra bytes do not appear in my build. One unused constant added to the patched
tree moves `execute!` by exactly +192 B in all nine rows, and the same constant on
the base moves nothing. The author's claim is right. In one image, opening six of
the package's scoped values costs 1632 to 1920 B depending on which six
(`hamt.jl`), so the hash tree explains it.

**5. Dead code and tests.** All ten removed helpers are gone from `src`, `ext`,
`test` and the living documents, and each remaining one has a caller. The mutants
that fail are: partials at 1e-9, an absolute floor, eV at the tolerance of the
values, one agreeing partial enough, roundoff of a seed in seconds, and the beam
link not compared.

## Not checked

CUDA, MPI, `Pkg.test`, strong-strong tasks and the head beyond `9787056a`.
