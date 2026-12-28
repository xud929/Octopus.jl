# Optional CPU-only postscript. Invoke after timing in the same Julia process.
# julia --project=. -t4 -e 'include("consumers.jl"); include("consumer_cpu_branches.jl")' cpu /path/to/candidate.jl
# Record the actual GL24 and fallback calls, with no counters in timed code.
cfg.cuda && error("The call counter is a host-only diagnostic.")
@eval Variant.O begin
    const u3_inside=Threads.Atomic{Int}(0)
    const u3_outside=Threads.Atomic{Int}(0)
    @inline function campaign_inside(v::Float64,eta::Float64,x::Float64,y::Float64)
        active=invoke(campaign_inside,Tuple{Any,Any,Any,Any},v,eta,x,y)
        Threads.atomic_add!(active ? u3_inside : u3_outside,1)
        return active
    end
end
function count_calls()
    M=Variant
    for regime in (:near,:flat)
        data=Standard.initial(regime)
        for kind in (:gaussian,:hybrid)
            (;task,pair)=M.setup(kind,data,false)
            M.O.u3_inside[]=0
            M.O.u3_outside[]=0
            M.O.execute!(task,pair...;turns=cfg.turns)
            selected=M.O.u3_inside[]
            fallback=M.O.u3_outside[]
            expected=(kind===:gaussian ? 2 : 4)*cfg.n*cfg.nslices*cfg.turns
            @assert selected+fallback==expected
            @assert regime===:near ? 0<selected<expected : selected==0
            println("CPU field calls ",(;kind,regime,selected,fallback,expected,digest=state_digest(map(M.snap,pair))))
            flush(stdout)
        end
    end
end
count_calls()
