# julia -t4 --project=. fields.jl. Each hardware evaluator uses the same
# T input. Widen rounded coordinates before the independent log integral.
using Octopus, Statistics, SHA
const O=Octopus
const CU=O.CUDA
include("candidate.jl")
include("U1/gaussian_ref.jl")
let src=read(joinpath(@__DIR__,"U1","gaussian_accuracy.jl"),String)
    include_string(Main,src[first(findfirst("function beams(",src)):first(findfirst("function trial(",src))-1])
end
const GL16=campaign_gl(16)
@inline function field(p,::Val{N},std) where N
    s,t,x,y=p
    v=(s*s+t*t)/2
    e=(s*s-t*t)/(2v)
    N==0 && return std(one(x),s,t,x,y)
    N==24 && return campaign_response(one(x),s,t,x,y,std)
    campaign_inside(v,e,x,y) || return std(one(x),s,t,x,y)
    campaign_direct(one(x),v,e,x,y,GL16)
end
device(p,n)=field(p,n,O._cuda_gaussian_beambeam_kick_response_principal)
cpu(p,n)=field(p,n,O._gaussian_beambeam_kick_response_principal)
function study(T)
    inputs=NTuple{4,T}[]
    tags=String[]
    refs=NTuple{5,BigFloat}[]
    for (name,s,t) in beams(T)
        g=loggrid(s,t)
        for (x,y) in points(s,t)
            v=(s*s+t*t)/2
            e=(s*s-t*t)/(2v)
            push!(inputs,(s,t,x,y))
            push!(tags,name*"/"*(campaign_inside(v,e,x,y) ? "inside" : "outside"))
            fine,coarse=logfield(g,x,y)
            @assert maximum(abs.((fine.-coarse).*(sqrt(v),sqrt(v),v,v,v))) < 1e-21
            push!(refs,fine)
        end
    end
    d=CU.CuArray(inputs)
    println("# ",T," input ",length(inputs)," sha256 ",bytes2hex(sha256(reinterpret(UInt8,inputs))))
    for n in (0,16,24)
        for (arm,f) in (("cpu",cpu.(inputs,Ref(Val(n)))),("cuda",Array(device.(d,Ref(Val(n))))))
            for tag in sort(unique(tags))
                selected=findall(==(tag),tags)
                errors=map(selected) do i
                    s,t,_,_=inputs[i]
                    v=(BigFloat(s)^2+BigFloat(t)^2)/2
                    r=refs[i]
                    diff=BigFloat.(f[i]).-r
                    k=hypot(diff[1],diff[2])
                    norm=hypot(r[1],r[2])
                    @assert !iszero(norm) || iszero(k)
                    Float64.((iszero(norm) ? k : k/norm,sqrt(v)*k,
                              v*max(abs(diff[3]),abs(diff[4])),v*abs(diff[5]),
                              v*abs(6diff[3]-4diff[4]-6diff[5])/400))
                end
                err=reduce((a,b)->max.(a,b),errors)
                @assert all(isfinite,err)
                println(join((T,arm,n,tag,length(errors),err...),","))
            end
        end
        flush(stdout)
    end
end
println("type,arm,n,regime,count,Krel,Kabs_scaled,Pabs_scaled,Labs_scaled,chain")
for T in (Float64,Float32)
    study(T)
end
