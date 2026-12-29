# Reuse the ring fixtures and launch wrappers from prepare.py. Only alter
# inlining in fresh probe methods. Capture compiled kernels before timing
# so the arm order can be rotated without recompilation.
# julia --project=. -t4 spills.jl cuda 131072 9 3 32 src/elements/gaussian_quadrature.jl
let src = read(joinpath(@__DIR__,"probe.jl"),String)
    include_string(Main,first(split(src,"function instrument!")))
end
@assert GPU
function make_cases()
    records=[]
    for T in TYPES, flat in (true,false)
        input,spec=fixture(T,true,flat,true)
        base=todev(input)
        for fused in (false,true)
            a=prepare(spec,base,true,fused)
            ks=kernel_set(a)
            k=ks[fused ? 1 : 2][1]
            launchall!(ks)
            sync()
            expected=digest(host(a.rep))
            push!(records,(;T,flat,fused,a,base,ks,reg=CU.registers(k),localbytes=CU.memory(k).local,expected))
        end
    end
    records
end
function trial(r)
    restore!(r.a.rep,r.base)
    t=device_time(r.ks,1)
    sync()
    @assert digest(host(r.a.rep))==r.expected
    t*1e9/N
end
function study()
    src=read(ARGS[6],String)
    firstline=first(findfirst("@inline function _gaussian_panel",src))
    lastline=first(findfirst("@inline function _quadrature_axes",src))
    src=src[firstline:lastline-1]
    ids=("baseline","half","integral","response","panel")
    arms=Any[]
    for variant in ids
        if variant!="baseline"
            target=variant=="response" ? "_quadrature_response" : "_gaussian_"*variant
            @assert count("@inline function "*target,src)==1
            Base.include_string(O,replace(src,"@inline function "*target=>"@noinline function "*target))
        end
        records=Base.invokelatest(make_cases)
        push!(arms,records)
        for r in records
            println("kernel ",(variant,r.T,r.flat,r.fused,r.reg,r.localbytes,r.expected))
            Base.invokelatest(trial,r)
        end
        flush(stdout)
    end
    samples=Dict((i,j)=>Float64[] for i in eachindex(ids) for j in eachindex(arms[i]))
    for rep in 1:REPS, i in circshift(collect(eachindex(ids)),rep), j in eachindex(arms[i])
        push!(samples[i,j],Base.invokelatest(trial,arms[i][j]))
    end
    for i in eachindex(ids), j in eachindex(arms[i])
        r=arms[i][j]
        v=samples[i,j]
        println(join((ids[i],r.T,r.flat,r.fused,r.reg,r.localbytes,median(v),join(v,","),r.expected),'\t'))
    end
end
study()
