# U1 · Static named strengths

04564aba0db144649f6d03d8de096be1

Unix start 1798781546, end 1798781648. Clean detached `442414bce41ba36edb250eaa6cc06a4ff4754375` before and after. Read `src/knowledge/Knowledge.jl:1–445` and `src/elements/lattice_magnets.jl:3620–3810` in full. Executed Julia 1.12.4 with `--startup-file=no --project=. --threads=1`, CPU only.

### LEAD U1-1 [Moderate, confidence high] src/knowledge/Knowledge.jl:422

Claim: `set_param!` accepts all 22 named strengths from the five assigned thick magnet kinds while leaving every static compiled magnet unchanged.

Mechanism: Property assignment calls `_reject_folded_override` at line 363. The setter stores the key at line 434 and increments the epoch at 436. The constructor folds into positional slot `order + 1` and removes the alias at `src/elements/lattice_magnets.jl:3739–3759`. The setter skips that fold.

Repro: Run the following with `julia --startup-file=no --project=. --threads=1` on the base. Every alias passed these assertions. A quadrupole compiled with empty `kn` and `ks` after either named write. Its corresponding positional tuple was `(0.0, 0.25)` under the working controls.

```julia
using Octopus
for (k,C) in ((:quadrupole,QuadrupoleSpec),(:sextupole,SextupoleSpec),
              (:octupole,OctupoleSpec),(:multipole,MultipoleSpec),(:sbend,SBendSpec))
    for (a,b,n) in Octopus._FOLDED_NAMED_STRENGTHS[k], (key,slot) in ((a,:kn),(b,:ks))
        q = C(L=1.0)
        before = compile_runtime(q)
        msg = try
            setproperty!(q,key,0.25)
            nothing
        catch e
            sprint(showerror,e)
        end
        @assert !isnothing(msg) && occursin(String(key),msg) && !hasparam(q,key)
        epoch = Octopus._spec_epoch()
        @assert set_param!(q,key,0.25) == 0.25
        @assert Octopus._spec_epoch() == epoch+1 && getproperty(q,key) == 0.25
        @assert compile_runtime(q) === before
        direct = C(;L=1.0,key=>0.25)
        v = ntuple(i->i==n+1 ? 0.25 : 0.0,n+1)
        @assert !hasparam(direct,key) && getproperty(direct,slot) == v
        ref = C(L=1.0)
        set_param!(ref,slot,v)
        @assert compile_runtime(ref) === compile_runtime(direct)
        @assert before !== compile_runtime(ref)
    end
end
```

## Controls and limits

All 22 property refusals named their key. All 22 positional writes changed the runtime and matched the constructor exactly. On a fresh 1 m quadrupole `set_param!(q,:survey_note,"west")` returned and stored `"west"` with unchanged compiled output. The registry also listed solenoid and four thin kinds, outside the assigned fold sites. No live, tracking, GPU or suite checks in this unit.
