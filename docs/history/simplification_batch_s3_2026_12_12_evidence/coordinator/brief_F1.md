# Unit F1 brief: the rounding reader's verification, scale and suppressing branches (2026-12-12)

You are unit **F1** (effort xhigh). Read `briefs/common.md` beside this file first; your wrapper is `.../bin/jl-F1`; CPU
on NUMA node 0 (`numactl --cpunodebind=0 --membind=0`); the GPU is shared (your CUDA runs are correctness runs).

Your input is the batch's first review pass: `docs/history/simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md`
(read RV-2, RV-5, RV-7, RV-9, RV-11, RV-12, RV-17 whole, with their probes under `RV/probes/` and outputs under `RV/out/`)
and the `docs/todo.md` rows "The 256-bit reference's verification cannot see a data path narrowed in code" and "The
simplification batch's first review pass: its Minor and Note leads". The note's section 1 (items 1-5, "The metric") is
the specification; the reader is `src/contracts/rounding_reader.jl` (`_rounding_read`). Your verification rule decides
whether every 256-bit reference counts, so it is the session's most load-bearing change: measure before you choose.

## The work, in this order (commit each item separately)

1. **RV-2 (Major): the verification sees a narrowed data path.** `_verify_exact_reference` tests
   `moved < 2^-100` over every coordinate and particle together, so a term narrowed to Float64 inside the BigFloat path
   (its response to a 2^-180 nudge is 0, hidden under the identity part's) verifies, and X then passes a 53,600-ulp
   defect as 6.78 ulps (RV's witness: the elliptic strong beam with the reference's `faddeeva_w(::Complex{BigFloat})`
   routed through the arm's Float64 function). Make the nudge a test of the response's scaling: one input coordinate at
   a time at two step sizes (RV tried 2^-180 and 2^-40 on 16 particles: every output's response against the other's
   times 2^140; on five genuine references in both precisions |log2(ratio) - 140| <= 2.4e-10 over 432 pairs; narrowed:
   13.1 and 10.6), or a Jacobian check against the arm's finite difference; choose the sizes, the particle count and the
   threshold from measurements on EVERY instance of the set in both precisions (274 rows each; `_rounding_instances(T)`):
   report the distribution of the statistic on the genuine references and on at least three narrowed ones (the
   elliptic and the near-round strong beam with w(z) narrowed, and one kind you narrow yourself, e.g. a magnet whose
   BigFloat kick takes a Float64 `sin`), and the margin between them. A failed verification stays red by name ("a
   narrowed data path"), never a skip. Print the nudge's and the 512-bit gap's numbers in the reader's output (U1c
   removed the triage's printing of them) so that a log shows them. Measure the cost (per instance and on the rounding
   files' minutes) and keep it modest: if the full test costs more than about 2 minutes per file, find a cheaper form
   (fewer particles, coordinates batched by a random direction per coordinate pair, ...) that keeps the separation, and
   say what it gives up.
2. **RV-5 (Minor): the element-boundary scale over the survivors.** `_record_element_boundary!`
   (`src/track/phase6d_track.jl`) takes the largest |c| over the particles finite at each exit, so a particle lost
   downstream enlarges its survivors' scale (RV's witness: a thin quadrupole k1l 99, a 1 m drift, a 1 mm aperture; a
   300-ulp CUDA defect read as 37.5 ulps). Take the scale over the particles alive at the judged turn (a per-particle
   maximum folded after the turn), with the cost measured; this hook is a concurrency surface (the `Core.Box` tripwire;
   the scale bitwise the same at 1 and 4 workers, as U1a's testset checks).
3. **RV-17 (Note): one implementation of G.** The reader's G and `_rounding_g` (the contract's, called from
   `src/contracts/Contracts.jl`) implement the same rule twice; make the reader call `_rounding_g` at each judged turn
   with its scale passed in (the contract keeps calling it with its own scale). Every NOT JUDGED reason and the member
   rule then live once. Re-run the contract's G tests (`grep -rn '_rounding_g\|rounding_judged' test/suite`).
4. **RV-9 (Note) and RV-12 (Note): nothing passes unjudged and unnamed.** Exempt only losses attributed to an aperture
   (the task's loss records; `_rounding_series` runs with `loss_report = false` today), require at least one survivor at
   some judged turn (a beam killed whole is red or named, never green with nothing judged), keep the comparison "loses or
   keeps particles the 256-bit reference does not" outside X's branch (a line with a declared member still compares
   losses); name every unjudged turn (a task-managed instance judged at its last turn only names the others) and a
   `:cpu` row's G NOT RUN in the instance's own named list.
5. **RV-7 (Minor): a witness per suppressing branch.** In the reader's red-witness testset (`rounding_float64.jl`), one
   red-or-named witness per branch that suppresses a judgement: a line with a declared member (each precision), a
   declared instance read at `turns + 1`, a map with envX above 1024 (category C; RV did not reach it with a sextupole:
   build a map for it), a declared no-route reason on a test kind, a beam an aperture kills whole; each asserting the
   NAMED sentence and that nothing else is suppressed.
6. **RV-11, third part: one rule for the suite and the triage.** The triage (`validation/rounding_triage.jl`, near its
   rule) exempts an instance with a declared no-route reason from "the reference did not verify", the suite
   (`test/suite/common.jl`, `@test r.verified`) does not; the note's section 1 item 5 says named. Put the rule in ONE
   function of the reader that both call, with the declared no-route case named (item 5's witness covers it).

## Checks

Red first for each item (the new test against `df4f7f0`'s `src/`). `only=rounding_float64` and `only=rounding_float32`
WHOLE on your final tree (read the accounting), `only=core`, `only=cuda` (the contract's G), `only=elements_tracking` if
anything it reads moved (`grep` first), `validation/rounding_triage.jl` in its quick mode, the thread-count invariance of
the scale. Lessons (`docs/experiences.md`): "A verification that nudges every input at once cannot see a narrowed term",
"A file that stops at its first failing unit hides every unit after it", "Threaded BigFloat code can deadlock in MPFR's
constant cache" (every 256-bit run goes through `_with_exact_reference`).

Evidence dir: `docs/history/simplification_batch_s3_2026_12_12_evidence/F1/`. Commit subjects e.g.
`fix(contracts): the exact reference's verification tests each input's response, so a narrowed data path is red`.
