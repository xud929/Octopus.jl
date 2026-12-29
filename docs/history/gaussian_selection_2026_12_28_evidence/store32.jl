# Record actual CPU store pairs in deterministic traversal order at one
# logical worker. Compare the same sites against the uninstrumented digests.
using Octopus
const O = Octopus
include_string(Main,first(split(read(joinpath(@__DIR__,"float32-check.jl"),String),"function main()")))
let src=read("src/tasks/strongstrong/gaussian_pic.jl",String)
    a=first(findfirst("function _gpic_apply_kick_range!",src))
    b=last(findnext("\nend",src,a))
    marker="            field.py[i] += kick_scale * Ky_d + dpy_a"
    @assert count(marker,src[a:b])==2
    @eval O const trace32=NTuple{5,Float32}[]
    injection="""
            @assert typeof(dpx_a)===typeof(dpy_a)===typeof(field.px[i])===Float32
            push!(trace32,(field.z[i],dpx_a,dpy_a,field.px[i],field.py[i]))
    """
    Base.include_string(O,replace(src[a:b],marker=>marker*"\n"*injection))
end
for strength in (1.e-12,1.e-10)
    a,b = map((:standard,:quadrature)) do method
        empty!(O.trace32)
        run=sample(GaussianPICPoissonSolver,CPUThreadsExecutionPolicy(threads=1),(;),method,false,strength)
        (run.hash,copy(O.trace32))
    end
    @assert first.(a[2])==first.(b[2])
    rows=length(a[2])
    @assert rows==4096
    counts=map(1:2) do t
        range=1+(t-1)*2048:t*2048
        impulse=sum(a[2][i][j]!=b[2][i][j] for i in range for j in 2:3)
        store=sum(a[2][i][j]!=b[2][i][j] for i in range for j in 4:5)
        (;t,impulse,store)
    end
    println((;strength,counts,standard=a[1],selected=b[1]))
    flush(stdout)
    @assert all(c->c.impulse>0,counts)
    @assert (a[1]!=b[1])==(strength==1.e-10)
end
