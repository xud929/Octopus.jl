# U6: track every case of cases.jl through TrackingTask, turn by turn and in windows, on each precision and
# backend, and write the coordinates for compare.py.
using Octopus, DelimitedFiles
const P = @__DIR__
include(joinpath(P,"cases.jl"))
const CUDA_ON = "cuda" in ARGS
const N = Ref(0)
tv(x::Vector,T) = (N[]+=1; TurnValue(Float64.(x); name="u6v$(N[])", nominal=x[1]))
tv(x,T) = x
function element(e,T)
    e.t === :drift && return DriftSpec{T}(L=e.L)
    e.t === :corr && return CorrectorSpec{T}(hkick=e.h,vkick=e.v)
    e.t === :quad && return ThinMultipoleSpec{T}(k1l=e.k1l)
    if e.t === :rf
        haskey(e,:h) && return ThinRFCavitySpec{T}(;harmon=Int(e.h),voltage=tv(e.V,T),phase=tv(e.phi,T),L=e.L)
        return ThinRFCavitySpec{T}(;frequency=e.f,voltage=tv(e.V,T),phase=tv(e.phi,T),L=e.L)
    end
    return ThinAcceleratingCavitySpec{T}(e.f;voltage=tv(e.V,T),phase=tv(e.phi,T),L=e.L)
end
rep(c,T,device) = begin
    cols = [T[p[i] for p in c.parts] for i in 1:6]
    device ? Phase6DRep(Octopus.CUDA.CuArray.(cols)...) : Phase6DRep(cols...)
end
arr(r) = reduce(hcat, [Array(a) for a in Octopus.coordinate_arrays(r)])
for c in CASES, T in (Float64,Float32), device in (CUDA_ON ? (true,) : (false,))
    tag = "$(c.name).$(T).$(device ? "cuda" : "cpu")"
    N[] += 1
    key = "u6ring$(N[]).E"
    k = Octopus.KnobRef  # touch
    set = @eval @knob $(Symbol("u6ring$(N[])")).E = TurnProgram($(c.E))
    ref = ReferenceParticle(;charge=c.q,mc2=c.m,E0=set)
    line = Tuple(element(e,T) for e in c.ring)
    policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    mk() = TrackingTask(line;reference_program=ref,policy,loss_report=false)
    r = rep(c,T,device); t = mk()
    out = Matrix{Any}(undef,0,7)
    for n in 1:c.turns
        execute!(t,r;turns=1)
        a = arr(r); out = vcat(out, hcat(fill(n-1,size(a,1)), Float64.(a)))
    end
    writedlm(joinpath(P,tag*".tsv"),out)
    r6 = rep(c,T,device); execute!(mk(),r6;turns=c.turns)
    r3 = rep(c,T,device); t3 = mk(); execute!(t3,r3;turns=2); execute!(t3,r3;turns=c.turns-2)
    # start_turn on a NEW task from the 2-turn state
    r2 = rep(c,T,device); execute!(mk(),r2;turns=2); execute!(mk(),r2;turns=c.turns-2,start_turn=2)
    println(tag," windows bitwise: 6x1==1x6 ",isequal(arr(r),arr(r6)),"  2+4 ",isequal(arr(r3),arr(r6)),"  start_turn=2 ",isequal(arr(r2),arr(r6)))
end
