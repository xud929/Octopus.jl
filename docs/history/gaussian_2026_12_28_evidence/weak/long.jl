# From the project root. Use the same arguments as probe.jl with 4096
# particles, 7 repetitions and 128 turns, Float64. The first 16 particles
# yield tune from increments of normalized betatron phase. Time separate
# passes without diagnostics. All coordinate and luminosity samples are
# taken from the same generated initial arrays in each scenario.
using LinearAlgebra
let source = read(joinpath(@__DIR__,"probe.jl"),String)
    include_string(Main,first(split(source,"println(\"# Julia ")))
end
const BETA=(0.8,0.072)
function observe(a,base,turns)
    restore!(a.rep,base)
    state=map(v->Array(v[1:16]),coordinate_arrays(a.rep))
    phasors(s)=ntuple(i -> s[2i-1] .- im*BETA[i].*s[2i],2)
    z=phasors(state)
    q=ntuple(_->zeros(16),2)
    lum=zeros(turns)
    O._with_execution_policy(a.policy) do
        ctx=TrackingContext()
        for t=1:turns
            pass!(a,O.with_turn(ctx,Int64(t-1)))
            lum[t]=a.g.last_luminosity
            u=phasors(map(v->Array(v[1:16]),coordinate_arrays(a.rep)))
            for i in 1:2
                step=angle.(u[i].*conj.(z[i]))./(2pi)
                @assert maximum(abs,step)<0.5
                q[i] .+= step./turns
                z[i] .= u[i]
            end
        end
    end
    r=host(a.rep)
    s=coordinate_arrays(r)
    emit=ntuple(3) do i
        x=s[2i-1].-mean(s[2i-1])
        p=s[2i].-mean(s[2i])
        sqrt(dot(x,x)*dot(p,p)-dot(x,p)^2)/length(x)
    end
    @assert count_dead(r)==0 && all(>(0),lum)
    (;q,emit,lum,s,digest=digest(r))
end
function long_case(flat)
    input,spec=fixture(Float64,true,flat,true)
    scale=map(a -> sqrt(mean(abs2,a)),coordinate_arrays(input))
    base=todev(input)
    keys=[(c,f) for c in (false,true) for f in (false,true)]
    arms=[prepare(spec,base,k...) for k in keys]
    println("case flat=",flat," initial=",digest(input)," n=",N," turns=",TURNS," reps=",REPS)
    observations=[observe(a,base,TURNS) for a in arms]
    ref=first(observations)
    for (k,o) in zip(keys,observations)
        coord=ntuple(i -> maximum(abs,o.s[i].-ref.s[i])/scale[i],6)
        emit=abs.((o.emit.-ref.emit)./ref.emit)
        lum=maximum(abs,o.lum./ref.lum.-1)
        tune=ntuple(i->maximum(abs,o.q[i].-ref.q[i]),2)
        screen=maximum(coord)<=1e-6 && maximum(emit)<=1e-7 && lum<=1e-7 && maximum(tune)<=1e-8
        println("result ",k," ",(;coord,emit,lum,tune,losses=0,screen),
          " mean_q=",mean.(o.q)," emit=",o.emit," mean_lum=",mean(o.lum)," digest=",o.digest)
    end
    flush(stdout)
    samples=[Float64[] for _ in keys]
    out=zeros(TURNS)
    for rep in 0:REPS, i in circshift(collect(eachindex(arms)),rep)
        a=arms[i]
        restore!(a.rep,base)
        stats=@timed run!(a,out)
        @assert digest(host(a.rep))==observations[i].digest && out==observations[i].lum
        rep>0 && push!(samples[i],stats.time/TURNS)
        println("sample ",(rep,keys[i],stats.time/TURNS,stats.bytes,stats.compile_time))
    end
    for (k,s) in zip(keys,samples)
        println("summary flat=",flat," arm=",k," sec_per_turn=",median(s)," range=",extrema(s))
    end
    flush(stdout)
end
for flat in (false,true)
    long_case(flat)
end
