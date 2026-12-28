# Opt-in probe, run from the Octopus root. No source files are changed.
# julia --project=. -t4 consumers.jl cpu path/to/candidate.jl [64 7 4096]
# julia --project=. -t4 consumers.jl cuda path/to/candidate.jl [64 7 4096]
# The variant module specializes the Float64 principal response. The provided
# candidate selects the method with an explicit radius and anisotropy guard.
# Diagnostic windows write luminosity and coordinates into memory. Timing
# windows use identical tasks and particles with diagnostics off and fresh
# solver caches, and include execute! setup through final synchronization.
# Report each case separately. Flag slowdown when all paired ratios
# exceed one over ≥7 pairs. This screen imposes no owner slowdown budget.
using SHA, Statistics, LinearAlgebra
2<=length(ARGS)<=5 && ARGS[1] in ("cpu","cuda") || error("cpu|cuda candidate.jl [turns repeats n]")
const cfg=(;cuda=ARGS[1]=="cuda",candidate=abspath(ARGS[2]),turns=length(ARGS)>=3 ? parse(Int,ARGS[3]) : 64,
           repeats=length(ARGS)>=4 ? parse(Int,ARGS[4]) : 7,n=length(ARGS)>=5 ? parse(Int,ARGS[5]) : 4096,
           nslices=3,grid=32,limits=(;tune=1e-8,emit=1e-7,lum=1e-7,coord=1e-6))
cfg.n>=128 && cfg.turns>=2 && cfg.repeats>0 || error("n≥128, turns≥2 and repeats≥1 required")
println("U3 ",cfg," candidate sha256 ",bytes2hex(sha256(read(cfg.candidate))),
        " julia ",VERSION," threads ",Threads.nthreads()," BLAS ",BLAS.get_num_threads()," CPU ",Sys.CPU_NAME)
flush(stdout)
module Standard
    include(joinpath(pwd(),"src/Octopus.jl"))
    include("probe_context.jl")
    include("addback_path.jl")
    include("task_timing.jl")
end
module Variant
    include(joinpath(pwd(),"src/Octopus.jl"))
    Base.include(Octopus,Main.cfg.candidate)
    Base.include(Octopus,joinpath(@__DIR__,"response_variant.jl"))
    include("probe_context.jl")
    include("addback_path.jl")
    include("task_timing.jl")
end
const arms=(;Standard,Variant)
if cfg.cuda
    Standard.C.functional() || error("CUDA requested but unavailable")
    println("GPU ",Standard.C.name(Standard.C.device()))
end
include("addback.jl")
verify_addback(arms)
flush(stdout)

state_digest(states) = bytes2hex(sha256(reduce(vcat,[reinterpret(UInt8,v) for b in states for v in b])))
function emittances(coords)
    ntuple(3) do j
        q=coords[2j-1].-mean(coords[2j-1])
        p=coords[2j].-mean(coords[2j])
        sqrt(dot(q,q)*dot(p,p)-dot(q,p)^2)/length(q)
    end
end
# Normalized phasor for the matched uncoupled alpha=0 map, plus perturbations.
# Principal angle increments are unambiguous if each step lies inside ±π.
function tunes(initial,series)
    ntuple(2) do j
        q=hcat(initial[2j-1][1:16],series[2j-1])
        p=hcat(initial[2j][1:16],series[2j])
        z=q .- (im*Standard.beta[j]).*p
        @assert minimum(abs,z)>0
        steps=angle.(conj.(z[:,1:end-1]).*z[:,2:end])./(2pi)
        @assert maximum(abs,steps)<0.45
        vec(mean(steps;dims=2))
    end
end
function differences(data,a,b)
    lum=maximum(abs.((b.lum.-a.lum)./a.lum))
    beams=ntuple(2) do i
        x,y=a.states[i],b.states[i]
        losses=map((x,y)) do s
            count(j->!all(v->isfinite(v[j]),s),eachindex(s[1]))
        end
        @assert losses==(0,0)
        scale=map(q->sqrt(mean(abs2,q)),data[i])
        coord=ntuple(j->maximum(abs,x[j].-y[j])/scale[j],6)
        ex,ey=emittances(x),emittances(y)
        emit=abs.((ey.-ex)./ex)
        qx,qy=tunes(data[i],a.series[i]),tunes(data[i],b.series[i])
        tune=ntuple(j->maximum(abs,qx[j].-qy[j]),2)
        (;coord,emit,tune,losses)
    end
    accepted=lum<=cfg.limits.lum && all(beams) do m
        maximum(m.coord)<=cfg.limits.coord && maximum(m.emit)<=cfg.limits.emit && maximum(m.tune)<=cfg.limits.tune
    end
    (;lum,beams,accepted)
end
function run_case(kind,regime,data)
    label=(;kind,regime)
    println("initial ",label," ",state_digest(data)," rms=",map(b->map(v->sqrt(mean(abs2,v)),b),data))
    flush(stdout)
    diagnostic(M)=M.inspect_run(M.setup(kind,data,true),cfg.turns)
    a=diagnostic(Standard)
    b=diagnostic(Variant)
    aa=diagnostic(Standard)
    control=differences(data,a,aa)
    result=differences(data,a,b)
    println("control ",label," ",control)
    println("candidate ",label," ",result)
    for (arm,window) in zip((:standard,:candidate), (a,b))
        for i in 1:2
            q=tunes(data[i],window.series[i])
            println("physics ",label," ",(;arm,i,qmean=mean.(q),qrange=extrema.(q),emit=emittances(window.states[i]),
                lum_mean=mean(window.lum),lum_range=extrema(window.lum),digest=state_digest(window.states)))
        end
    end
    flush(stdout)
    for turns in (1,cfg.turns)
        samples=Dict(id=>NamedTuple[] for id in keys(arms))
        once(M)=M.timed_window(M.setup(kind,data,false),turns)
        for (id,M) in pairs(arms)
            warm=once(M)
            println("warmup ",label," ",(;id,turns,wall=warm.wall,compile=warm.compile))
            once(M)
        end
        for r in 1:cfg.repeats
            for id in (isodd(r) ? keys(arms) : reverse(keys(arms)))
                m=once(arms[id])
                reference=id===:Standard ? a : b
                tracking_check=if turns==cfg.turns
                    maximum(maximum(abs,m.states[i][j].-reference.states[i][j])/sqrt(mean(abs2,data[i][j])) for i in 1:2,j in 1:6)
                else
                    nothing
                end
                sample=(;id,turns,r,wall=m.wall,stream=m.stream,bytes=m.bytes,gctime=m.gctime,compile=m.compile,tracking_check,
                        digest=state_digest(m.states))
                push!(samples[id],sample)
                println("sample ",label," ",sample)
                @assert isnothing(tracking_check) || tracking_check <= cfg.limits.coord
            end
        end
        for clock in (cfg.cuda ? (:wall,:stream) : (:wall,))
            t=[getproperty.(samples[id],clock) for id in keys(arms)]
            ratios=t[2]./t[1]
            min_slow=cfg.repeats>=7 && minimum(ratios)>1
            max_fast=cfg.repeats>=7 && maximum(ratios)<1
            println("timing ",label," ",(;turns,clock,sec_per_turn=median.(t)./turns,
                range_sec=extrema.(t),ratio=median(ratios),spread=extrema(ratios),min_slow,max_fast))
        end
        flush(stdout)
    end
    control.accepted && result.accepted
end
function main()
    passes=Bool[]
    for regime in (:near,:flat)
        data=Standard.initial(regime)
        for kind in (:gaussian,:hybrid)
            push!(passes,run_case(kind,regime,data))
        end
    end
    println("U3 physics screen ",passes)
    all(passes) || error("Failed a case. Inspect standard repeats and candidate separately.")
end
main()
