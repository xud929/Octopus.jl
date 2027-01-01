# U5 · Emittance from a stored size

66ceb069fb0f45518d357dc2f4bba05a

Start 1798833203
End 1798833279

Read `src/elements/radiation.jl:93–140` in full at `d6967b4391b387207be7d8f594f1a058fa4ea75a`. `git rev-parse HEAD` and `git status --porcelain` confirmed the same clean revision before and after. Julia 1.12.4 reported one Julia thread, one OpenBLAS thread and an empty CUDA device list. Used a private first depot.

### LEAD U5-1 [Moderate, confidence high] src/elements/radiation.jl:138

Claim: Nine of 15 printed emittances differed from the widened reference, including two of the three ledger values.

Mechanism: The Float64 square overflows or underflows before division. For equal positive sizes and betas, the exact quotient is the original size. The message printed `(Inf, 0.0, 3.0)` for `(1e160, 1e-200, 3.0)`. Changing every beta by one Float64 step in either direction retained both failures.

Repro: Run the following probe. The five mismatch counts were `2, 2, 2, 0, 3` with exact comparisons after rounding the 256-bit reference to Float64.

```sh
julia --startup-file=no --project=. - <<'JL'
using Octopus
println((VERSION, Threads.nthreads(), ENV["OPENBLAS_NUM_THREADS"], ENV["CUDA_VISIBLE_DEVICES"]))
function msg(s,b)
    try
        ElementSpec{:lumped_radiation}(; sigma=s,beta=b,is_excitation=true)
    catch e
        @assert e isa ArgumentError
        return sprint(showerror,e)
    end
    error("sigma accepted")
end
a=(1e160,1e-200,3.0)
println(msg(a,a))
println(msg((-1,-1,-1),a))
for (s,b) in [(a,a),(a,prevfloat.(a)),(a,nextfloat.(a)),((0.5,0.25,0.0),(2.,4.,1.)),((floatmax(),nextfloat(0.),floatmin()),(floatmax(),nextfloat(0.),floatmin()))]
    m=match(r"emit = \(([^)]*)\)",msg(s,b))
    got=Tuple(parse.(Float64,split(m[1],",")))
    ref=setprecision(256) do
        Float64.(BigFloat.(s).^2 ./ BigFloat.(b))
    end
    println((got,ref,count(got .!= ref)))
end
JL
```

## Controls and limits

The ordinary tuple gave `(0.125, 0.015625, 0.0)` exactly. The all-negative sentinel recommended dropping both `sigma` and `is_excitation = true`. Every call raised `ArgumentError`. The endpoint case printed `(Inf, 0.0, 0.0)` against `(1.7976931348623157e308, 5.0e-324, 2.2250738585072014e-308)`. No patched code, suite, GPU, excitation calculation or tracking ran in this read-only unit.
