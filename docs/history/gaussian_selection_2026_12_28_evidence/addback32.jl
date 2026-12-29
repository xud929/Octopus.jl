# Re-evaluate both uncoupled analytic impulses at the same inputs, before
# the Float32 momentum store. No production methods change on disk.
using Octopus
const O=Octopus
include_string(Main,first(split(read(joinpath(@__DIR__,"float32-check.jl"),String),"function main()")))
let src=read("src/tasks/strongstrong/gaussian_pic.jl",String)
    a=first(findfirst("function _gpic_apply_kick_range!",src))
    b=last(findnext("\nend",src,a))
    marker="            dpy_a = kick_scale * Ky_a"
    @assert count(marker,src[a:b])==1
    injection="""
            if evaluator === Val(:quadrature) && !pic.longitudinal_kick
                lx,ly=gaussian_beambeam_kick(bndL.sigx,bndL.sigy,x-bndL.mux,y-bndL.muy)
                rx,ry=gaussian_beambeam_kick(bndR.sigx,bndR.sigy,x-bndR.mux,y-bndR.muy)
                for (p,d,alt,std) in ((field.px[i],Kx_d,dpx_a,kick_scale*(half_ns*(zL*lx+zR*rx))),
                                      (field.py[i],Ky_d,dpy_a,kick_scale*(half_ns*(zL*ly+zR*ry))))
                    @assert typeof(alt)===typeof(std)===typeof(p)===Float32
                    Threads.atomic_add!(calls32[1],1)
                    Threads.atomic_add!(calls32[2],Int(alt != std))
                    Threads.atomic_add!(calls32[3],Int(p+(kick_scale*d+alt) != p+(kick_scale*d+std)))
                end
            end
    """
    @eval O const calls32=[Threads.Atomic{Int}(0) for i in 1:3]
    Base.include_string(O,replace(src[a:b],marker=>marker*"\n"*injection))
end
for strength in (1.e-12,1.e-10)
    foreach(x -> (x[]=0),O.calls32)
    a,b = map((:standard,:quadrature)) do method
        sample(GaussianPICPoissonSolver,CPUThreadsExecutionPolicy(),(;),method,false,strength)
    end
    counts=map(x->x[],O.calls32)
    println((;strength,counts,standard=a.hash,selected=b.hash))
    @assert counts[2]>0
    @assert (a.hash!=b.hash)==(counts[3]>0)
end
