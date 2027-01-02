# U4 second pass: candidate2.patch

6c51ca9a5e9f4842b1761078dcaea201

Start 1798871224, end 1798872029. Patch sha256 ffe026cc, tree `c3/u4/after2`, base d8c79fe5. CPU, four threads.
Probes `s/q1.jl`, `s/q2.jl`, `s/q3.jl`, outputs in `o/`. Every remedy was compared with central differences of
the numeric line on a referenced Beam.

## Verdict
U4-1, U4-2 and U4-4 are repaired for the cases they named. I found no changed admission or refusal. Followed
word for word, the message can still end in a wrong result without a warning: S1, S2, S4 and one case of S3. All
findings are texts. No code defect was found.

## Findings
**S1. "e0 = gamma0*mc2 beside a voltage" drops the charge. Minor to moderate, high confidence.**
`src/tasks/Tasks.jl`, `_DUAL_EXIT_REFERENCE`, also the older paragraph of `public_api.md`. The voltage route
takes charge 1 when none is given. For an electron beam the natural line is a voltage alone, which takes the
beam's sign. Followed word for word, the ring cavity behind the station kicks with the wrong sign. No beam
reference is left to check it. Values differ by 8.7e-3, the derivative by 3.4e-5 of 6.3e-5. With `charge=-1`
both are exact. Proposed clause: "with the beam's mc2 and charge".

**S2. "behind it" misses the energy seed. Minor to moderate, high confidence.** The message lists the entrance
reference among the seeds. With `gamma0` seeded, a strong beam *before* the station also scales as 1/gamma0. The
text asks for a following scale only behind. A plain `kbb` before it gives exact values and loses the whole
slope: error 0.011 of 0.011. `kbb` formed with the dual `gamma0` is right to 2.6e-14. The same happens with a
ring cavity's seeded `gamma0` and a strong beam, where `_chain_derivative_message` says nothing of the kick. For
a strength, voltage or phase seed a plain scale before the station is right (8.9e-15). Also unsaid: any
physics-form strong beam in the line, before or behind, needs the explicit form on these carriers. That one is
refused loudly.

**S3. `gamma1` with a turn value or an offset. Minor, high confidence.** Word for word,
`compile_runtime(spec).gamma1` is a `FieldError` for both (`TurnModulated`, `MisalignedElement`).
`public_api.md` has the recipe and the message does not point to it. One case is silent. With `.base.gamma1` and
a nominal unlike the turn's value, a ring cavity behind is caught by the chain, but a strong beam's `kbb` is
not. Nominal phase 1.2, turn 0.3: values off by 6.3e-5, derivative by 6.2e-5 of 1.4e-4.

**S4. "kbb1, kbb2 and luminosity_scale ... formed with that gamma1" says too much. Minor.** Only the scale of
the beam that passed the station follows its `gamma1`: `kbb1` for beam 1, `kbb2` for beam 2. `klum` and
`luminosity_scale` contain no energy. Using beam 1's `gamma1` in both scales is accepted. With my two beams
(gamma 3 and 4) values are off by 5.4e-3.

**S5. Strong-strong routes that still fail, all loud. Minor, on the base already.**
- "track the Phase6DRep alone": `execute!(task, rep1, rep2)` has no method. Only the second alternative exists
  for this task.
- A typed solver with default slicing stops in `Float64(::Dual)` at `slicing.jl:270`.
- A typed PIC solver stops in `plan_fft!` at `interface.jl:1402`.
- The last two stop after the station has moved the particles. So the remedy needs the Gaussian solver and
  another slicing, such as `:equal_count`. No text says so.

**S6. The last sentence of the paragraph is false as written. Minor, high confidence.** "So is one that the
coordinates already carry" is true only of the exit energy. I tracked a rep through a ring cavity with seeded
strength, built a new Beam with a plain reference, and tracked a strong beam and a ring. The derivative is kept,
error 1.6e-14 of 3.5e-3. Behind a seeded station the error is 1.0e-4 of 1.6e-4. Proposed: "So is the derivative
of the exit energy when ... is built around coordinates that passed such a cavity."

## Question 1: followed word for word, values and derivative right
Errors are below 4e-14 weak-strong and 6e-13 strong-strong.

- One station: strength, phase, gamma0, and voltage alone, with `reference`, with `e0` and `mc2`.
- Two strength stations. Three voltage stations and a ring. A ring before the station. A finite cavity behind
  it. A live phase with its own nominal and `.base.gamma1`.
- Strong beam behind one station, and one behind each of two stations.
- Strong-strong, Gaussian, `:equal_count`: station on beam 1, on beam 2, beam 2 keeping its reference, a
  collision before the station, and two stations with two collisions when each solver has its own `gamma1`. One
  solver for both is off by 5.4e-5, accepted.

## Question 2: sentences checked
True: a beam with the three flat keywords refuses like `reference`, and one with `npart` alone tracks. Declared
energy or particle: 12 seeds on thin, finite, crab and accelerating cavities are refused on referenced, flat and
strong-strong beams before any motion, and admitted on the rep. `reference =` beside a voltage and `gamma0`
beside a strength work. "A solver typed like the line" is needed: the untyped one is a `MethodError` when built.
Not true as written: S4 and S6. Incomplete: S1, S2, S3, S5.

## Question 3: differences from candidate1
None found. The five chain testsets, four routes each, 307 runs, give the same table of statuses and equalities.
The printed results of `p4.jl`, `p6b.jl` and `p9.jl` are equal except for the new text. The two changed testsets
pass here, 45 and 27.

Not checked: CUDA, MPI, the chain agreement rule, the full suite.

## Third look, candidate3
Start 1798872244, end 1798872614. Patch sha256 c431abd2, tree `c3/u4/after3`. Probes `s/r1.jl`, `r2.jl`, `r3.jl`.
Lines were written from the section and compared with the numeric referenced run. S1, S2, S4, S5 and S6 are
repaired, and S3 is when the linked text is followed. Worst derivative error 5e-14 weak-strong, 4e-13 strong-strong.

**S7. A seeded particle still gives a silent wrong derivative. Minor to moderate, high confidence.** The
section covers "the declared energy or particle of any cavity", but says only that `gamma` must follow.
`charge_weak`, `r0_weak`, `charge1` and `r01` carry a particle seed too. `ReferenceParticle.r0` is plain.
- `mc2` seeded at fixed `e0`, `gamma = e0/mc2`, `r0` from the reference: the true kick does not depend on `mc2`.
  The d(px) is wrong by 1.1e-2 where the numeric one is 1.9e-9. Strong-strong: 1.6e-2 of 1.5e-3.
- `charge` seeded, `charge_weak` plain: the whole kick slope is lost, 1.1e-2 of 1.1e-2.
- With `r0_weak = RE*ME0/mc2` and `charge_weak` built from the seeds all are exact (4e-13).
- Proposed: "With a seeded `mc2` or `charge`, form `r0 = RE*ME0/mc2` and the charge from the seed as well."

**S8. `npart` is needed for the luminosity. Minor, on the base already.** Beams with `npart` alone give the
referenced pair's luminosity to the last bit (4.66e31), also when one beam keeps its reference. Its dual slope
agrees to 4e-8 relative. Beams with no keyword give 3.58e10, macroparticles, without a warning. The kicks are
right. The section permits `npart` and does not say that it sets the luminosity.

**S9. Sibling messages do not point to the section. Minor.** A ring cavity's seeded `gamma0`, `mc2` or `charge`
prints `_chain_derivative_message` or `_CAVITY_PARTICLE`. Neither names the kick scale or the section, so a reader
of that message alone still ends at a plain `kbb`.

**Formulas.** `kbb` and `klum` equal the referenced receipt bit for bit. `kbb1` and `kbb2` are right for two beams
with different gamma, mc2, charge and npart, both stations seeded, with each of the four other slicings.
**Turn value.** With a nominal unlike the turn's (1.2 and 0.3) `kbb` is still silently off by 6.3e-5. The linked
text says to choose a nominal with the same exit, and that gives the right result.
**Sentences.** None is false. "A plain one ... loses the derivative" is moot before the cavity for a strength seed.
