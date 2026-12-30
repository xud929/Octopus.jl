# Run under --project=. with path to the prepared after/probe.jl as first argument.
# Only in-process call-site annotations change, never the tracking equations.
file=popfirst!(ARGS)
include_string(Main,first(split(read(file,String),"println(\"# Julia ")),file)
@assert GPU && N==131072 && TURNS==3 && REPS==9
function call_trial(label)
    data=Any[]
    for flat in (true,false), order in (false,true)
        input,specs=fixture(Float64,true,flat,true)
        cfg=ordering(input,map(compile_runtime,specs),true,order)
        base=todev(cfg.initial)
        a=prepare(specs,base,false,false)
        out=zeros(Float64,TURNS)
        ks=kernel_set(a)
        @assert audit_pass!(a,base)==length(ks)==3
        q=sample!(a,base,ks,out)
        sample!(a,base,ks,out)
        k=ks[2][1]
        res=(CU.registers(k),CU.occupancy(k.fun,THREADS),CU.memory(k).local)
        println("fixture ",label," ",flat," ",order," ",digest(cfg.initial)," ",res)
        push!(data,(;flat,order,a,base,ks,out,lum=q.lum,coords=digest(q.result),
                    walls=Float64[],bytes=Int[],times=Float64[]))
    end
    for j in 1:REPS, c in circshift(data,j)
        q=sample!(c.a,c.base,c.ks,c.out)
        @assert c.coords==digest(q.result) && c.lum==q.lum
        push!(c.times,1e9*q.device_s/(N*TURNS))
        push!(c.walls,1e9*q.wall_s/(N*TURNS))
        push!(c.bytes,q.bytes)
    end
    for c in data
        println(join((label,c.flat,c.order,c.coords,join(c.lum,','),median(c.times),median(c.walls),
                      median(c.bytes),join(c.times,','),join(c.walls,',')),'\t'))
    end
    flush(stdout)
end
function install(label)
    src=read(joinpath(pkgdir(O),"src/elements/gaussian_quadrature.jl"),String)
    ix=first(findfirst("@inline function _standard_core(",src))
    s=src[ix:end]
    calls=("_standard_tail(kbb, s1, s2, x, y, eta)",
           "_standard_panel(rule, q, d, eta, overlap)",
           "_standard_panel(_GAUSSIAN_GL, q, d, eta, true)")
    for i in label
        old=calls[i]
        @assert count(old,s)==1
        s=replace(s,old=>"(@noinline "*old*")")
    end
    Core.eval(O,Meta.parse(s))
    println("installed ",label," ",Base.tls_world_age()," ",Base.get_world_counter())
end
println(pathof(O)," Julia ",VERSION," ",CU.name(CU.device()))
call_trial("start")
for idx in ((1,),(3,),(1,3),(2,),(1,2,3),())
    install(idx)
    Base.invokelatest(call_trial,isempty(idx) ? "restored" : join(idx))
end
