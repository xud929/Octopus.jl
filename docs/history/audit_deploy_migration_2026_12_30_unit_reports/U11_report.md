## U11 — Weak-strong artifact identities

f3178b154da14c6cae6c3e88985061b5

Clean base `b60760fad2f6f4373a3e41b056d4ac87683e9aad`. Unix start 1798680502, end 1798680602.

**Scope.** Read `validation/api_migration_preservation.jl` lines 214–336 and 484–547 line by line. Checked `docs/public_api.md` lines 632–674, 708–732 and 835–847, `validation/README.md` lines 430–477 and `157e1383:docs/todo.md` line 68.

**Clean evidence.** Python 3.13.14 `-B` with `tarfile` and `tomllib` inspected every `_artifact_rank0.toml` in the stage-0 corrections archive `green_runs_records.tar.gz`. All seven weak-strong records have exactly one `strong_beam_1` luminosity channel and matching `tracking_output.channels`. All 17 strong-strong records already use `ip`. All 41 probes have `s=0.125`, empty `attrs`, no `path`, and the 27 six-coordinate monomials of total degree one or two. Every luminosity and moment series has three finite values on turns 0, 1, 2. Both weak-strong cases have identical luminosity and moment data across `all_t1` and `all_t4`.

Lines 266–289 imply fresh weak-strong `ip`, scalar luminosity `s=0.125` and `beam1.path="ring1/beam1"`. The probe’s existing `s` must survive. All nine archived weak-strong controls lack `outputs`. Current controls read outputs at line 522. With `append=false`, odd split repeats retain turns 1 through `turns-1`, whole repeats start at 0.

### LEAD U11-1 [Minor, confidence high] validation/api_migration_preservation.jl:319
Claim: Outside the hypothesis, the attached identity assertion can accept an incomplete returned tuple.
Mechanism: `zip(tracked,beams)` ends at the shorter input. Line 314 checks lattice count, leaving returned count unchecked.
Repro: `python3 -B -c 'b=(object(),object()); print([len(t) for t in ((),b[:1],b,b+(object(),)) if all(x is y for x,y in zip(t,b))])'` models the predicate and returns `[0, 1, 2, 3]` for two expected beams.

**Unchecked.** The assignment excluded comparator review, Julia and GPU execution. Fresh output expectations are source-derived. No actual return-arity failure was observed.
