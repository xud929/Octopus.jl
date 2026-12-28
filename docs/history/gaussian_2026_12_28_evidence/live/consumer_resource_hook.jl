# Include in an Octopus module only after timing. Instrument the actual capped
# launch, then invoke the unmodified generic launcher. Replay on the host
# counts candidate-mixed warps as a proxy. These are not GPU branch counters.
const u3_launch_records=NamedTuple[]
const u3_resource_cache=Dict{Any,NamedTuple}()
function u3_kick_info(kernel,threads)
    get!(u3_resource_cache,(typeof(kernel),threads)) do
        tt=typeof(kernel).parameters[2]
        asm=only(m for m in Base.loaded_modules_array() if nameof(m)===:CUDA_Compiler_jll)
        ptxas=Base.invokelatest(asm.get_ptxas_path)
        target=CUDA.capability(CUDA.device())
        arch=string("sm_",target.major,target.minor)
        log=mktempdir() do dir
            file=joinpath(dir,"kick.ptx")
            out=joinpath(dir,"kick.cubin")
            open(file,"w") do io
                CUDA.code_ptx(io,kernel.f,tt;kernel=true,dump_module=true)
            end
            buf=IOBuffer()
            run(pipeline(`$ptxas -v -O3 --gpu-name $arch $file -o $out`; stdout=buf,stderr=buf))
            String(take!(buf))
        end
        total(pattern)=sum(parse(Int,m.captures[1]) for m in eachmatch(pattern,log);init=0)
        @assert occursin("spill stores",log) && occursin("spill loads",log)
        (;kernel=nameof(kernel.f),regs=CUDA.registers(kernel),memory=CUDA.memory(kernel),
          occupancy=CUDA.occupancy(kernel.fun,threads),maxthreads=CUDA.maxthreads(kernel),
          spill_stores=total(r"(\d+) bytes spill stores"),spill_loads=total(r"(\d+) bytes spill loads"))
    end
end
function u3_add_mask!(masks,sx,sy,x,y)
    v=(sx*sx+sy*sy)/2
    eta=abs((sx*sx-sy*sy)/(2v))
    push!(masks,Main.Variant.O.campaign_inside(v,eta,x,y))
end
function u3_masks(::typeof(_cuda_gaussian_fused_kick_kernel!),args)
    @assert length(args)==19
    rep1,rep2,perm1,perm2,beam,off,len,mcol,center,_,_,_,_,kmoments,means,_,drift,nsegments = args[1:18]
    maps=map(Array,(perm1,perm2))
    coords=map(rep->map(Array,(rep.x,rep.px,rep.y,rep.py,rep.z,rep.pz)),(rep1,rep2))
    cols,origin=Array(kmoments),Array(means)
    side,offset,n,idx,c=map(Array,(beam,off,len,mcol,center))
    masks=Vector{Bool}[]
    for i in 1:nsegments
        v=Bool[]
        for j in 1:n[i]
            p=maps[side[i]][offset[i]+j]
            x,_,y,_,_,_,S=_forward_virtual_drift(drift,map(a->a[p],coords[side[i]])...,c[i],Float64)
            k=idx[i]
            a,_,d,_,_,_=_transport_transverse_moments(cols[k],S)
            u3_add_mask!(v,sqrt(a),sqrt(d),x-origin[1,k]+origin[2,k]*S,y-origin[3,k]+origin[4,k]*S)
        end
        push!(masks,v)
    end
    return masks
end
function u3_masks(::typeof(_cuda_gpic_kick_pair_indexed_longitudinal_kernel!),args)
    @assert length(args)==47
    masks=Vector{Bool}[]
    for side in 0:1
        x,px,y,py,_,z,idx=map(Array,args[1+7side:7+7side])
        sc=args[38+5side]; g=args[42+5side]
        @assert !g.coupled && g.ns>0
        for (sx,sy,mx,my) in ((g.sigxL,g.sigyL,g.muxL,g.muyL),(g.sigxR,g.sigyR,g.muxR,g.muyR))
            v=Bool[]
            for p in idx
                d=0.5*(z[p]-sc)
                u3_add_mask!(v,sx,sy,x[p]+px[p]*d-mx,y[p]+py[p]*d-my)
            end
            push!(masks,v)
        end
    end
    return masks
end
const U3Kicks=Union{typeof(_cuda_gaussian_fused_kick_kernel!),typeof(_cuda_gpic_kick_pair_indexed_longitudinal_kernel!)}
function _cuda_launch_capped!(f::U3Kicks,launch,stream,args...)
    kernel=CUDA.@cuda launch=false f(args...)
    threads=min(launch.threads,CUDA.maxthreads(kernel))
    @assert launch.threads==threads
    resource=u3_kick_info(kernel,threads)
    masks=u3_masks(f,args)
    warps=mixed=0
    for mask in masks, group in Iterators.partition(mask,32)
        warps+=1
        mixed+=any(group) && !all(group)
    end
    push!(u3_launch_records,(;threads,blocks=launch.blocks,resource,lanes=sum(length,masks),
        selected=sum(count,masks),warps,mixed))
    return invoke(_cuda_launch_capped!,Tuple{Any,Any,Any,Vararg{Any}},f,launch,stream,args...)
end
