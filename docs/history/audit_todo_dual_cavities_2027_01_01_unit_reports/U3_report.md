# U3 · Thin cavity constructor storage

5b78f7137c384cd985eb742e7550f82d

Unix start 1798784007, end 1798784385. Clean `27c0d20356d9682e59feadc662cc32604487770b` before and after. Read `src/elements/rf_cavity.jl` lines 387–433, 620–650, 1031–1082, 1161–1189, 1488–1556 and 1665–1709 in full. Measured on Julia 1.12.4, one CPU thread, ForwardDiff 1.5.1 from an offline scratch environment, `OctopusForwardDiffExt` loaded. CUDA hidden. Package loading warned about CUDA runtime 13.3 versus compiler 13.0.

### LEAD U3-1 [Minor, confidence high] src/elements/rf_cavity.jl:1057
Claim: Both thin constructors give a fixed length zero derivatives but a dual type, causing every tested line length query to fail.
Mechanism: `_cavity_eltype` at 413–417 promotes the fields together. Lines 1057, 1078, 1523 and 1552 convert `L` alongside phase for both reference forms. The typed route also retains this dual. The measured failure is `Float64(::ForwardDiff.Dual)` in `_placement_length_value` at `src/elements/beam_line.jl:951`.
Repro: Run `julia --startup-file=no --project=. --threads=1 probe.jl` with ForwardDiff on the load path. The following reduced probe gives 48 conversion failures on the base.

```julia
using Octopus, ForwardDiff
d = ForwardDiff.Dual{Nothing}(0.01, 1.0)
ref = ReferenceParticle(charge=1, mc2=1e9, E0=3e9)
for C in (ThinRFCavitySpec, ThinAcceleratingCavitySpec),
    F in (C, C{typeof(d)}),
    kw in ((;strength=d, gamma0=3.), (;voltage=d*1e9), (;voltage=d*1e9, reference=ref)),
    phase in (0.2, TurnValue([0.2]; nominal=0.1, name="phase")),
    len in ((;), (;L=0.25))
    s = F(4e8; kw..., phase, len...)
    @show Octopus.getparam(s, :L, nothing)
    try
        @show Octopus.total_length(BeamLine("probe", s))
    catch err
        @show typeof(err)
    end
end
```

## Controls and limits

The 48 stored lengths split evenly between `Dual(0,0)` and `Dual(0.25,0)`. All 24 static bare compiles retained these lengths and gave strength `(value, derivative)` of `(0.01,1.0)` or `(0.0035355339059327372,0.35355339059327373)` on either voltage route. Supply `reference=ref` to `compile_runtime` for voltage alone.

Replacing `d` by `0.01` on the untyped routes gave 24 correct numeric lengths. Raw `ElementSpec{K}(;frequency=4e8,strength=d,gamma0=3.,phase,len...)` for both kinds gave eight correct lengths. Explicitly seeding `L` with derivative 1 and keeping the amplitude numeric gave 24 conversion failures too. These lengths carry genuine derivative information and need separate handling. Initial probes used an unnamed table and invalid line constructors. The counts above use the corrected inputs shown. Task execution, other walkers, suites and GPU checks were outside this unit.
