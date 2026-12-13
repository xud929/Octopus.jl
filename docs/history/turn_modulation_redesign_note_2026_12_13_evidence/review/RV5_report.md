## Review of the turn-value design note draft

Probe: `/tmp/claude-octopus-tv/RV/probe_rv5.jl`, run with the jl-CO wrapper on `0c76ccd6`, one thread.

1. **RV5-1, Critical, D13 and the section 0 example (the ramp spelling).** The note says "The executing beam's reference already accepts a knob energy". The constructor accepts the spelling, but it resolves the knob immediately and stores only a number: `_numeric_reference` → `_resolve_knob_param` → `knob_value` (`src/beam/Beam.jl:2146-2153`, docstring 1252-1254). The probe confirms it: `beam.reference isa ReferenceParticle{Float64}` is true. Under the note's own rule in 4.1 (`knob_value` of a program knob refuses), `Beam(...; reference=ReferenceParticle(; E0=@knob_expr(hsr.E0)))` would throw. Even if it did not, the task could not find the program on the beam afterwards, and `_transition_reference!` refuses a knob-given reference (`Beam.jl:955-962`). Today the ramp's knob reference is the cavities' design reference, and the beam stays numeric (`ReferenceRamp.jl:22-27, 81-84`). 7a has the same problem: the strong beam's factors come from the beam (`_strong_beam_factors`, `Tasks.jl:1767`). **Fix:** say where the program lives. Options: the cavities'/machine design reference plus a task-level declaration naming the reference knob, or `Beam` keeps a knob-given reference (this reverses API migration stage 4's numeric record). Make it an owner question in place of Q6. Q6's "keep `ReferenceRamp`" alternative contradicts decision 8 and the standing rule anyway.

2. **RV5-2, Major, sections 0, 4.1 and 6 (arithmetic on sources).** `0.0 + WhiteNoise(...)` and `Sx * (1 + d)` written in a script hit the deliberate refusal of eager arithmetic on knob expressions (`Knobs.jl:1118-1141`; `knob_control.md:240-241` "Compose syntactically"; pinned in `test/suite/lattice_machine.jl:6697-6708`, audit U14-7). `_knob_arith` is an internal fold used at constructor fold sites, not an operator overload. **Fix:** decide it, as an owner question: either operators that build trees when a source is involved (this reverses U14-7; the test and the effectiveness contract's expression arm must be re-pinned), or `@knob_expr` accepting source calls and interpolation. Then rewrite the spellings.

3. **RV5-3, Major, D7 (i) and section 6 ("the first three rows reproduce today's arithmetic").** This is false for the RF voltage route. Today the strength is `base.strength * (one(T) + dstrength)`, where `base.strength` is the compiled `charge*voltage/(beta0*e0)` (`rf_cavity.jl:226, 1324-1331`). The proposed `voltage = V*(1+r)` compiles to `q*(V(1+d))/(b e)` instead. Probe: **26,712 of 100,000 turns differ**. The same holds on the prepared route, which today computes `T(rf_strength(E0(n)))*(1+d)`. The crab cavity is fine: probe 0 of 10,000 turns differ in Float64. The named baselines use RF phase noise only, but the suite has RF strength-noise pins. **Fix:** state the exception. Either re-record those pins with the measured ulp distance, or name `strength = S*(1+r)` on the strength route as the only bitwise spelling.

4. **RV5-4, Major, 4.3 step 2 against D13 (where the boundary map runs).** Today the ramp is the plan's last segment and rescales at the end of turn n, before the luminosity rows and the task observers (`Tasks.jl:2706-2737`). The note moves the map to the start of turn n+1, after the task actions. That changes the coordinates at the end of a window: the ramp preservation instrument "records every continued window's coordinates" (`api_migration_ramp_preservation.jl:6-9`), and its changing-program arms step on every turn. It also changes what the observers record on step turns. And it contradicts D13's "moves the beam's current reference at each window's end as today". **Fix:** apply the map after turn n's last segment, from row n+1. The buffer then needs one row past the window, or that row evaluated separately; D8's "never past the window's last turn" must say so.

5. **RV5-5, Major, D4/D5 and 4.2 step 4 (7a by wrapping the strong beam).**
   - (a) With an artifact, the default `luminosity_tracking = :isolated` refuses a strong beam hidden behind a wrapper, `TurnModulated` included (`Tasks.jl:2456-2468`; default at `:357`). Every weak-strong ramp run with an artifact would be refused at stage 1.
   - (b) `TurnModulated(base, base, ...)` combined with an in-place `_realise!` mutates `base`. The contextless `track!` (T9), `_declared_class(w.base)` and the scale receipts would then read the last turn's `kbb`.
   - (c) `LuminousFusedSegment` (the "exact while no strong beam is turn-modulated" quote) belongs to `TrackingTask` (`Tasks.jl:4236-4251`). It is a stage-1 matter, not D14's strong-strong one.
   - (d) `_derived_strong_beam_scales` throws, warns and reads a ScopedValue. The per-turn arithmetic is `_strong_beam_kick_scale`.
   - (e) `_scale_factor_key` excludes `E0_current` (`Tasks.jl:1777-1779`). The static case (no program, `beam.reference` different from the construction reference) is not addressed, although 7a is "follows the beam's live energy".

   **Fix:** no wrapper for the mutable strong beams. The plan holds a direct handle and writes `thin.kbb` and `klum` in place, keeping a separate nominal copy. Re-key the compile on the live energy.

6. **RV5-6, Major, D4 and T1 (the realiser ignores the task's post-compile binds).** `_survey_rebind` sets a harmon cavity's `k = 2*pi*h*beta0/C` and `ds_turn` (`Tasks.jl:3562-3603`). `_aperture_rebind` and `_chain_rebind` also rebuild the wrapper from the bound `base`. Before binding the cavity has `k = NaN` and `ds_turn = NaN` (`rf_cavity.jl:1352-1357`). Under a ramp `k` follows `beta0(n)`; `_prepare_nominal` handles that through `harmon` and `circumference`. A realiser built only from compile-time inputs would produce unbound cavities. **Fix:** realiser inputs bound after the survey (circumference, `ds_turn`), the rebind walks rebuild the inputs, and T1 compares against compile plus binds, not `compile_runtime` alone.

7. **RV5-7, Major, D3 ("the per-turn staleness test ... goes with the recompile route").** The prepared route also checks foreign knob moves every turn. A suite testset pins it: "a knob moved by a user hook is seen on the prepared route ... recompiling within the window" (`test/suite/reference_preparation.jl:1055`, lead R6-1). Dropping this is an unlisted change in behaviour. **Fix:** keep the one-`Ref` epoch check per turn for the static parts, or list the removal as an owner question and warn when the epoch moves mid-window.

8. **RV5-8, Major, D7 (the 256-bit reference and the draw preflight are left out).** The 256-bit reference widens rules to BigFloat: `_widen_through` for `WhiteNoise`, `PinkNoise` and `TurnTable` (`turn_modulated.jl:2204-2217`), with `_DRAW_SHADOW`. The rounding reader has "rf modulated" and "crab modulated" rows (`rounding_reader.jl:1468-1472`), and `TurnTable{BigFloat}` exists for the reference. A Float64-only tape makes the reference's parameter a rounded value widened afterwards, so the reader goes blind to its rounding. `_counter_draw_type(::TurnModulated)` (the draw preflight, owner answer 4 of 2026-12-09) also changes meaning. **Fix:** make the tape generic over its register type, or declare the change and measure it. Add the reader rows and the preflight to the blast radius.

9. **RV5-9, Major, D7 (iii) (derivatives).** `KnobConst` holds only Float64, and `_knob_node` refuses duals (`Knobs.jl:139-157`). A dual static knob inside a dynamic expression (`Sx_knob*(1+d)`) is therefore either refused at the fold with an unrelated message, or loses its partials in a Float64 tape, silently. The claim "derivatives pass" holds only for non-dynamic parameters. **Fix:** refuse that case by name, or use a generic tape; add a test.

10. **RV5-10, Major, D6 and T10 (no allocation on long lines).** Lines longer than 128 entries are held as `Ref{Any}` (`Tasks.jl:2904-2912`) and tracked through a `Vector{Any}` host map. Any rebuilt tuple stored back is boxed. Probe: a 130-entry line of plain drifts with **no wrapper** allocates **65,792 B per `update_line`**. So defect 8(a) affects every long line, not only wrapped ones. A chunked unroll alone cannot reach 0 B. **Fix:** specify the representation (for example the realised elements kept in typed cells that the long-line map reads), measure it before claiming T10 at 130 and 300 entries, and restate defect 8(a).

11. **RV5-11, Major, D9 against decision 8 ("what the tracking used").** The `parameters` dataset records spec-level values (`voltage`, `e0`). The kick uses the compiled `strength`, `k` and `beta0`, and a strong beam's `kbb` is not a parameter at all. **Fix:** owner question: spec-level values (reconstructable through the compile arithmetic) or the realiser's runtime fields. Cite the AGENTS spec/runtime separation either way.

12. **RV5-12, Major (loud beats silent), D8 deduplication against the D10 sharing check.** Sources are isbits, so two equal constructions are `===` to one shared source. The intended sharing (section 0; migration row 2's "the same `r_i` in both planes") cannot be told apart from an accidental duplicate, which today warns. As written, either the migration spelling warns, or deduplication silences the accident. **Fix:** intended sharing only through a named knob; coinciding inline sources warn; run the check before deduplicating. Also include the spectral tables' documented cross-class cells (radiation, BPM: `turn_modulated.jl:144-153`).

13. **RV5-13, Major, section 9 stage 1 ("the PTC cavity if the survey finds it reachable") and section 5.** It is reachable: a ramp on a PTC cavity works today on the recompile route (todo row "The prepared ramp route for the PTC finite-length cavities", 117 against 76 ms/turn). Under Q5's recommendation it would be refused, a regression. That row is missing from the section 5 table. **Fix:** declare the PTC realisers in stage 1, or name them in Q5; add the row.

14. **RV5-14, Minor, D8 against D12.** D8 says the plan is "cached with the compiled line and keyed as the line is". D12 says a static-knob recompile keeps the spectral table. Both cannot hold; a separate table cache keyed by source is needed. When the global seed is read (plan build or each `execute!`) also needs stating, since it decides what the seed-drift warning means.

15. **RV5-15, Minor, the migration table is incomplete.** Missing:
    - exported `realize` (`turn_modulated.jl:1`), and a refusal for `update_line`;
    - `spectral_turn_table(...; slot)` → `lane`, and `slot=` inside the canonical spectral name;
    - `SpectralNoise(rng_id=0)`, which takes a counter id today (`turn_modulated.jl:897-907`);
    - `TurnTable` stored as Float64: the digest of a Float32 table changes, and BigFloat tables;
    - the `:reference_ramp_recompiles` receipt;
    - `ReferenceRamp` in TOML snapshots (`toml_hooks.jl`) and `read_machine` of old snapshots;
    - `action_option_schema(ReferenceRamp)`;
    - every reader of knob values that a program knob reaches (`KnobNamespace` property reads, `knob_report`, `write_machine`).

16. **RV5-16, Minor, owner items decided without being asked.**
    - Decisions taken in the note and never put as questions: item (a), whose row says "renaming is the owner's call"; (d) (1) to (3), the explicit "confirm or reverse" defaults; (e), the pink layout.
    - Owner decisions it supersedes without saying so: `turn_modulation.md` D7 (the owner's 2026-10-12 table semantics: offsets, the rule owning `phi + d` and `S(1+d)`) and D2 ("never a knob expression of the turn").
    - Q4 says `:auto` was "decided as the default"; decision 8 lists `:auto` without making it the default.
    - Q1 should say that "a pure function of the turn" is narrowed to whitelist expressions of `TURN`.

17. **RV5-17, Minor, T3 and the new options.** "K bitwise for every value" also passes with an inert buffer. Add a check at the consumer: fills equal `ceil(turns/K)`, and the buffer's row count. `lane` (its valid range below the particle-tune band, inactive on tables) and `hold` (only `:ends`) lack metadata, invalid/inactive behaviour and effectiveness tests. `turn_value(...; seed)` has no rng method argument.

18. **RV5-18, Minor, section 9 process.**
    - Stage 0's "fast lane" gate breaks the verification matrix: a validation harness puts the batch in the "validation" class, so the full gate applies.
    - Neighbour audits only at stages 3 and 7, but the Definition of Done ends every campaign with one.
    - Stage 1's "ramp preservation bitwise on prepared-route cases" includes the `weak_derived` arm, which 7a changes by design (the instrument's header, lines 7-9). Exempt it and measure it under T4.

19. **RV5-19, Minor, anchors and details.**
    - F-66 was closed by fix batch 3 (the owner-items row); drop it from sections 1 and 5.
    - Section 2 cites "(D4)" for in-place strong beams, but `turn_modulation.md` D3 rejects mutable elements for fused segments.
    - D1 (c): 306 ns is for a five-node expression, not per node.
    - The strong beam's "0.0 ns" is likely the loop-invariant call hoisted out of the timing loop, not the timer's resolution.
    - The pink source must state today's order, `sigma*acc/sqrt(K)` with `acc` summed k = 0..K-1.
    - Section 7's "five orders" is about 4.5 (3.4 ms against 100 ns).
    - "slot" means three things: the RNG slot, the wrapper's column block and the artifact's execution slot.
    - With a Float32-given voltage, D3's base no longer follows the given-precision derivation (`_stored_reference_input`).
    - A `TurnTable` used as an absolute value has nominal 0, so the contextless base element is meaningless.

20. **RV5-20, Note.**
    - D14's solver scales as "reference-reading inputs": solvers are not line elements, so the wrapper and plan do not reach them; name the mechanism.
    - Adding `inputs` grows the host tuple, and the CPU per-worker allocation grows with it (todo row U1-4: +960 B per worker per turn); fold that row in.

**Checked and found correct:**
- The RNG layout: base 1024, pink stride `64(k+1)`, crab slot `i` and `N+i`, RF slots 1 and 2, the spectral slot in the turn field and the bin in the particle field.
- `_realize_draws` and `_turn_offset` arithmetic as quoted, and the crab Float64 bitwise equivalence (probe).
- `_prepare_nominal`'s compile-arithmetic rule.
- The wrapper's fields, the adapt drop to `inner`, the typed `Ref` segments.
- The mutable strong beams and the identity-keyed `WeakKeyDict` workspace.
- 7a's construction-energy read, `knob_value`'s lock and `Any[]`.
- The MPI line-action refusal and the strong-strong refusal message.
- The recorder's layout and option.
- The fast loop calling `update_line` (defect 8(b) is real); the 128-entry fallback.
- The probe's numbers match its output file.
- The commits `92d10a8`, `62c5aa2` and `0cc2c44` exist.
- Decisions 9a, 12, 18 and 20 are all placed with stages.
