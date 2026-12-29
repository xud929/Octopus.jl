# Julia -t4 --project=. half.jl cpu|cuda 16384|131072 9 3 64 src/elements/gaussian_quadrature.jl
# Match the single-slice shape controls and seven-slice studies.
let src=read(joinpath(@__DIR__,"probe.jl"),String)
    include_string(Main,first(split(src,"function instrument!")))
end
function compile_case(T,ring,flat,cross)
    input,spec=fixture(T,ring,flat,cross)
    base=todev(input)
    a=prepare(spec,base,true,false)
    ks=GPU ? kernel_set(a) : nothing
    f=if GPU
        () -> device_time(ks,1)
    else
        () -> @elapsed O._with_execution_policy(a.policy) do
            for i=1:1
                pass!(a,TrackingContext())
            end
        end
    end
    f()
    sync()
    restore!(a.rep,base)
    f()
    sync()
    sig=digest(host(a.rep))
    (;T,ring,flat,cross,a,base,f,sig)
end
function trial(entry)
    restore!(entry.a.rep,entry.base)
    t=entry.f()
    sync()
    @assert digest(host(entry.a.rep))==entry.sig
    t*1e9/N
end
function measure()
    src=read(ARGS[6],String)
    i=first(findfirst("@inline function _gaussian_half",src))
    j=first(findfirst("@inline function _gaussian_integral",src))
    normal=src[i:j-1]
    altered=replace(normal,"@inline function _gaussian_half"=>"@noinline function _gaussian_half")
    for T in TYPES
        inputs=[(T,ring,flat,cross) for ring in (true,false) for flat in (true,false) for cross in (true,false) if !ring || cross]
        control=map(x->Base.invokelatest(compile_case,x...),inputs)
        if GPU
            Base.include_string(O,altered)
            second=map(x->Base.invokelatest(compile_case,x...),inputs)
            for i in eachindex(inputs)
                a,b=control[i],second[i]
                @assert a.sig==b.sig
                u,v=Float64[],Float64[]
                for j in 1:REPS
                    for k in (isodd(j) ? (1,2) : (2,1))
                        push!(k==1 ? u : v,Base.invokelatest(trial,k==1 ? a : b))
                    end
                end
                println((;case=inputs[i],sig=a.sig,before=median(u),after=median(v),ratio=median(v./u),u,v))
                flush(stdout)
            end
            Base.include_string(O,normal)
        else
            # Keep world ages separate for the otherwise identical CPU closures.
            u=Base.invokelatest(sample,control)
            Base.include_string(O,altered)
            second=map(x->Base.invokelatest(compile_case,x...),inputs)
            v=Base.invokelatest(sample,second)
            Base.include_string(O,normal)
            last=map(x->Base.invokelatest(compile_case,x...),inputs)
            w=Base.invokelatest(sample,last)
            for i in eachindex(inputs)
                a,b,c=control[i],second[i],last[i]
                @assert a.sig==b.sig==c.sig
                println((;case=inputs[i],sig=a.sig,before=median(u[i]),after=median(v[i]),restored=median(w[i]),u=u[i],v=v[i],w=w[i]))
            end
        end
    end
end
function sample(arms)
    v=[Float64[] for _ in arms]
    for r in 0:REPS, i in circshift(collect(eachindex(v)),r)
        t=trial(arms[i])
        r>0 && push!(v[i],t)
    end
    v
end
measure()
