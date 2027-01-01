# U6 · Stored radiation sizes through constructors and overrides

5b86129b080f4b0092e06d8e655684c8

Start 1798833226
End 1798833327

Read `src/knowledge/Knowledge.jl:2606–2683` and `test/suite/emittance_interface.jl:582–705` in full. `git rev-parse HEAD` returned `d6967b4391b387207be7d8f594f1a058fa4ea75a` and `git status --porcelain` was empty before and after. Both CPU probes recorded Julia 1.12.4, one Julia thread, one OpenBLAS thread and CUDA hidden. Each used the same private first depot.

### LEAD U6-1 [Moderate, confidence high] src/knowledge/Knowledge.jl:2634

Claim: All four public paths printed `emit = (Inf, 0.0, 3.0)` for a representable replacement of `(1.0e160, 1.0e-200, 3.0)`.

Mechanism: The raw guard passes the parameter dictionary at line 2663 and the assignment guard passes the spec’s parameters at line 2681. Both dispatch to the same value-specific formatter at line 2634. The discrepancy matches squaring in Float64 before division. The formatter itself lies outside this unit.

Repro: The first probe below printed the same wrong tuple four times. All 16 calls raised the named `ArgumentError` and left `sigma` absent. The ordinary inputs matched the widened result `(4.0e-6, 2.0e-6, 3.0e-6)` on all four paths. All eight negative cases advised dropping `sigma` for damping only. Exactly the four true-flag cases also advised dropping `is_excitation = true`.

### LEAD U6-2 [Moderate, confidence high] src/knowledge/Knowledge.jl:2681

Claim: An entry with an existing beta override printed the replacement for the original spec’s beta.

Mechanism: The assignment guard passes `getfield(spec, :params)` as siblings. This omits the placement’s already stored beta. The original ordinary case had no placement override.

Repro: The second probe below showed `:beta => (1.0, 4.0, 9.0)` before and after refusal. The widened replacement at that placement was `(1.0e-6, 1.0e-6, 1.0e-6)` and the printed tuple was `(4.0e-6, 2.0e-6, 3.0e-6)`. This separate placement issue needs a cross-file review.

## Commands

Ran `julia --startup-file=no --project=. -` twice, with this common input followed by the respective block.

```julia
using Octopus
@show VERSION Threads.nthreads() ENV["OPENBLAS_NUM_THREADS"] ENV["CUDA_VISIBLE_DEVICES"]
function hint(f)
    try f() catch e
        m = sprint(showerror,e)
        @assert e isa ArgumentError && occursin("`sigma`",m) && occursin("removed in the API cleanup",m)
        return get(split(m,"; here: "),2,"none")
    end
    error("accepted")
end
t=(10.,20.,30.)
a=(1e160,1e-200,3.)
b=(0.25,2.,3.)
s=(1e-3,2e-3,3e-3)
```

First probe

```julia
for (sigma,beta,on) in ((s,b,false),(a,a,false),((-1.,-2.,-3.),b,true),((-1.,-2.,-3.),b,false))
    fields=(; damping_turns=t,beta,is_excitation=on)
    spec=ElementSpec{:lumped_radiation}(; fields...,name="R")
    line=BeamLine("L",spec)
    entry=first(line_entries(line))
    if all(>=(0),sigma)
        println(Float64.(BigFloat.(sigma).^2 ./ BigFloat.(beta)))
    end
    for f in (() -> ElementSpec{:lumped_radiation}(; fields..., sigma),
              () -> (spec.sigma=sigma),
              () -> (entry.sigma=sigma),
              () -> with_overrides(Lattice(line),"L/R" => (; sigma)))
        println(hint(f))
    end
    @assert !haskey(Octopus.params(spec),:sigma) && !haskey(entry.overrides,:sigma)
end
```

Second probe

```julia
spec=LumpedRadSpec(; damping_turns=t,beta=b,name="R")
line=BeamLine("L",spec)
entry=first(line_entries(line))
entry.beta=(1.,4.,9.)
@show entry.overrides
println(Float64.(BigFloat.(s).^2 ./ BigFloat.(entry.overrides[:beta])))
println(hint(() -> (entry.sigma=s)))
@show entry.overrides
```

No suite, GPU, compilation of the remedy, machine-file replay or modified source was exercised in this read-only review.
