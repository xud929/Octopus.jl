# U2 — Local collision energies, solver dispatch and serial retunes

## Scope and provenance

Reading unit U2 reviewed the frozen stage 7 diff over `d591557` under “Audit, correctness review, or post-campaign neighbour audit”. I read every changed line and enclosing function in `src/tasks/strongstrong/slicing.jl` and `gaussian_pic.jl`, plus `interface.jl` lines 4832–5249, 5329–5358 and 5643–5774. Other reads were targeted. The predictions below await coordinator reproduction.

### LEAD U2-1 [Major, confidence high] src/tasks/strongstrong/interface.jl:5034
Claim: A serial action that requests a configuration report after changing the program can leave the beam committed to a different energy from the one used for tracking.
Mechanism: `configuration_report` at 3631–3641 calls the cache writer at 5659–5678. The loop checks the epochs of whatever is now cached, so a fresh report can bypass the program identity check at 5104 and the rebind at 5165. Even on the final turn, the boundary at 5233 uses the original plan while `_strong_strong_exit_reference` at 4030–4034 consults the replacement plan.
Repro: Run the following in the fixture context of `test/suite/reference_preparation.jl:43,2158` after defining `_RecompileNoise`, whose callback fires at turn 1. Expect the turn receipt to end at 2.7e9 and the beam at 3.7e9. A refusal or equal endpoints would disprove the prediction.

```julia
let
    p = @knob u2probe.p = TurnProgram([2.5e9,2.6e9,2.7e9])
    r = ReferenceParticle(:proton; E0=p)
    a,b = _rp_beam(Float64,r), _rp_beam(Float64,r;rng_id=61002)
    hook = _RecompileNoise(() -> begin
        @knob u2probe.p = TurnProgram([2.5e9,2.6e9,3.7e9])
        configuration_report(t,a,b)
    end)
    t = StrongStrongTask((hook,), (DriftSpec(L=1.),);
                         policy=_RP_CPU, reference_programs=(r,nothing))
    audit = with_execution_audit(() -> execute!(t,a,b;turns=2))
    rec = only(x.values for x in execution_receipts(audit)
               if x.consumer === :turn_values && x.values.beam == 1)
    @show rec.reference_program.E0_last a.reference.E0
end
```

### LEAD U2-2 [Moderate, confidence high] src/tasks/strongstrong/interface.jl:5157
Claim: A static retune reaches an unprogrammed companion within a mixed window, contradicting D3.
Mechanism: The presence of either program enables retuning. The loop at 5101 rebuilds both lines, including any fixed companion with a stale knob epoch. `docs/design/turn_values.md:422–423` says “a line without one sees such a move at the next `execute!`.”
Repro: Use the same fixture with `s = @knob u2probe.s = 1e-4`, `hook = _RecompileNoise(() -> set_knob!("u2probe.s",2e-4))`, `(CorrectorSpec(hkick=s),)` as the second line and three turns. Predict beam 2 gains 0.0004 in each px against D3's 0.0003, allowing 1e-12 absolute rounding error.

### LEAD U2-3 [Major, confidence med] src/tasks/strongstrong/interface.jl:5233
Claim: An external reference step on CUDA may race the next turn’s first line kernel when timing is disabled.
Mechanism: `src/tasks/reference_program.jl:116–123` queues three broadcasts on the current stream. The next line launches on a separate stream (`interface.jl:5563–5583`, `src/tasks/turn_segments.jl:106–114`, `src/track/phase6d_track.jl:876`). The line streams synchronize after launch. Only `record_turn_times` explicitly synchronizes the boundary at 5237–5238.
Repro: `sed -n '/steps\[1\].*_ramp_rescale!/,/push!(task.turn_times/p' src/tasks/strongstrong/interface.jl | grep -c CUDA.wait` gives 0. Check device ordering with a late action queuing a delay on the current stream, zero initial px and a 0.001 corrector starting each turn. At successive momentum ratios 0.5 and 1 the ordered result is 0.0015, versus 0.001 if both kicks precede the first rescale. Implicit dependency handling remains unverified.

## Clean checks and limits

D7 and D16 agree with the occurrence count at `interface.jl:5755–5773` and the one-based entrance and successive exits in `src/tasks/reference_program.jl:384–402`. The single-pass branch at 5054–5057 reads the live gain following refresh, consistent with `src/tasks/turn_plan.jl:487–499`. The physical scale uses the kicked particle's inverse gamma and the opposing population. Explicit values win in `slicing.jl:128–144`. The active solver reaches backend dispatch at 5353–5355. Gaussian-PIC preserves its nested PIC solver at `gaussian_pic.jl:292–294`, including division by the opposing global slot count in `pic_cpu.jl:1043–1048`. I inspected Gaussian, spectral and PIC dispatch and schedule memoization selectively. No Julia tests, device execution, MPI runs, contract validation, performance measurements or repository edits were assigned to this unit.
