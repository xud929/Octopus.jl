# U4 · Lumped radiation size sentinel

4c7cbd04536b40af9745781c82ea8846

Unix start 1798818581, end 1798819120

**Scope and provenance.** I read `src/elements/radiation.jl:265–684` line by line at `0006bb706e02de0d6200929845b9d810fbcfcc32` under the audit and correctness review route. I executed isolated validation, coefficient generation, public compilation and deterministic particle probes on Julia 1.12.4, `sapphirerapids`, one Julia thread, one OpenBLAS thread and CUDA hidden. The clone remained clean.

**Sentinel hypothesis.** I could not reproduce a Float16 rejection on this revision. `_lumped_rad_coefficients` constructs the negative sentinel at line 381 and validates it before using an emittance. `_validate_lumped_rad_parameters` returned `false` for `(-1,-1,-1)` both in isolation and through the compiled coefficient path. The public runtime with omitted emittance had `is_excitation=false`, nine zero coefficients, and the expected damping-only behavior.

### LEAD U4-1 [Minor, confidence high] src/elements/radiation.jl:392

Claim: Outside the sentinel hypothesis, two finite positive inputs can silently yield zero excitation in one plane despite a representable momentum coefficient of approximately 0.93.

Mechanism: `sqrt(beta_t[i] * emit_t[i])` takes the square root after the product has underflowed to zero. For equal positive inputs `b`, the mathematical size is `b` and dividing by beta at line 675 should cancel that factor. With unit damping turns, the momentum coefficient is therefore `sqrt(-expm1(-2)) = 0.9298734950321937`.

Repro: `julia --project=. --startup-file=no --threads=1 -e 'using Octopus; for (T,n) in ((Float16,-13),(Float32,-76),(Float64,-540)); b=T(2.0^n); m=compile_runtime(LumpedRadSpec{T}(;damping_turns=(1,1,1),rng_id=7,beta=(b,1,1),emit=(b,1,1))); @show T b*b m.is_excitation m.excitation[2] m.excitation[5]; end'` gives product `0`, flag `true` and first-plane momentum coefficient `0` in all three types. The second-plane control gives `0.9297`, `0.9298735` and `0.9298734950321937`, respectively. The Float32 and Float64 examples use extreme inputs. I checked the coefficients and a deterministic unit-noise call, without asserting support for Float16 stochastic tracking.

## Clean checks and reproduction

Under native `-O2`, each type gave 8 disabled, 64 enabled and 657 rejected triples, with **zero discrepancies in 729 cases** against the independent widened scalar classification below. Mixed signs and nonfinite entries produced `ArgumentError`. Omitted, zero and unit emittances gave availability and runtime excitation flags `false`, `true`, `true` respectively. The first two cases had all-zero excitation coefficients. Damping a six-component unit tuple with no emittance exactly repeated each stored damping factor twice. Equality here checks the routing and stored values with no numerical tolerance.

```bash
JULIA_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 CUDA_VISIBLE_DEVICES='' \
julia --project=. --startup-file=no --threads=1 - <<'JL'
using Octopus
function check(T)
    a,b,c,z=T.((1,2,3)),T.((1,1,1)),T.((0,0,0)),T.((0,0,0,0))
    v(s)=Octopus._validate_lumped_rad_parameters(a,b,c,s,z,z,z)
    m(;kw...)=compile_runtime(LumpedRadSpec{T}(;damping_turns=a,rng_id=7,kw...))
    vals=T.((-Inf,-2,-1,-0.0,0.0,1,2,Inf,NaN))
    counts=zeros(Int,3)
    wrong=0
    for s in Iterators.product(vals,vals,vals)
        q=try
            v(s) ? 2 : 1
        catch e
            e isa ArgumentError || rethrow()
            3
        end
        counts[q]+=1
        u=Float64.(s)
        expect=any(!isfinite,u) ? 3 : maximum(u)<0 ? 1 : minimum(u)>=0 ? 2 : 3
        wrong+=(q!=expect)
    end
    @show T counts wrong
    for e in (nothing,c,b)
        k=Octopus._lumped_rad_coefficients(T,
            (turns=a,beta=b,alpha=c,zeta=z,eta=z,R=z,emit=e))
        r=e===nothing ? m() : m(emit=e)
        @assert r.is_excitation==k.excitation_available==(e!==nothing)
        @assert r.excitation==k.excitation && all(iszero,r.excitation)==(e!=b)
        @assert r.damping==k.damping
        if e===nothing
            @assert r(T.((1,1,1,1,1,1))...) == ntuple(i->r.damping[cld(i,2)],6)
        end
    end
    for kw in ((beta=(1,0,1),),(alpha=(0,Inf,1),),(R=(0,0,0,NaN),),(emit=(-1,1,1),))
        ok=try
            m(;kw...)
            false
        catch err
            err isa ArgumentError
        end
        @assert ok
    end
end
foreach(check,(Float16,Float32,Float64))
JL
```

I additionally ran a **subset** with `-O0 --compiled-modules=existing`, `-Cgeneric --compiled-modules=existing`, `--check-bounds=yes --compiled-modules=existing` and `-O3`. Float16 and Float32 both retained the off sentinel, the three coefficient availability decisions, and the damping-only unit-tuple result. Direct `(0,-1,-1)` and `(-1,-1,Inf)` controls threw in each configuration. The generic CPU target warned that Random123 lacked AES acceleration. No stochastic draws were required.

**Unchecked.** No historical revisions, package suite, GPU, turn-program realization, stochastic RNG sequences, or independent derivation of the full coupling and dispersion transforms. The assignment covered the current revision's host sentinel path. No repository edits or gate claims.
