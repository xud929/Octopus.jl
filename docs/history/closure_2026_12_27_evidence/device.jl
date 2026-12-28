# Same order-four map for both arms, one whole eight-cell tour per thread.
# Usage and fixed inputs in README.md. Times exclude transfers and compilation.
using CUDA
include("sector.jl")
const POP = 32768
const THREADS = 128
# Force specialization of the shared callback on both GPU paths.
@inline drift(::Union{typeof(SC.production),typeof(compensated)},e,v) =
    O.track_particle(Symplectic6DMap(),e,v...)
function ring_kernel!(out,x,r,k,::Val{trial}) where trial
    i = (CUDA.blockIdx().x-1)*CUDA.blockDim().x+CUDA.threadIdx().x
    @inbounds if i<=size(x,1)
        p = ntuple(j->x[i,j],6)
        y = tour(trial ? compensated : SC.production,r,k,p)
        for j in 1:6
            out[i,j] = y[j]
        end
    end
    nothing
end
function snapshot(T)
    # First two particles are the derivative points. The rest span a
    # small neighbourhood of the displaced point, in the stored precision.
    x = zeros(T,POP,6)
    for i in 2:POP
        x[i,:] .= T.(SC.OFFSET)
        i>2 && (x[i,1]+=T(i-2)*T(2.0^-29))
    end
    x
end
fingerprint(x) = bytes2hex(sha256(reinterpret(UInt8,vec(x))))
function launch!(out,x,r,k,v)
    CUDA.@cuda threads=THREADS blocks=cld(POP,THREADS) ring_kernel!(out,x,r,k,v)
end
function measure_device(io,checks,T,n)
    _,r = lattice(T,n)
    @assert isbitstype(typeof(r))
    host = snapshot(T)
    x = CuArray(host)
    y = similar(x)
    k = T(K)
    tags = (Val(false),Val(true))
    digests = String[]
    regs = Int[]
    # Repeated copies do not contribute to the clock.
    for (i,tag) in enumerate(tags)
        kernel = launch!(y,x,r,k,tag)
        CUDA.synchronize()
        push!(regs,CUDA.registers(kernel))
        @assert CUDA.maxthreads(kernel)>=THREADS
        out = Array(y)
        @assert all(isfinite,out)
        push!(digests,fingerprint(out))
        for j in 1:2
            p = Tuple(host[j,:])
            answer = tour(SC.cartesian,r,BigFloat(k),BigFloat.(p))
            cpu = tour(last(arms[i]),r,k,p)
            emit(checks,T,n,i,j,Float64(maximum(abs,out[j,:].-answer)),
                 Float64(maximum(abs,cpu.-answer)),maximum(abs,out[j,:].-cpu),out[j,:]...)
        end
        launch!(y,x,r,k,tag)
        CUDA.synchronize()
        @assert fingerprint(Array(y))==last(digests)
    end
    beg,fin = CUDA.CuEvent(),CUDA.CuEvent()
    function window(tag)
        CUDA.record(beg)
        launch!(y,x,r,k,tag)
        CUDA.record(fin)
        CUDA.synchronize(fin)
        CUDA.elapsed(beg,fin)
    end
    for tag in tags
        window(tag)
        CUDA.@allocated launch!(y,x,r,k,tag)
        CUDA.synchronize()
    end
    bytes = map(tag->(CUDA.@allocated launch!(y,x,r,k,tag)),tags)
    CUDA.synchronize()
    for j in 1:16, i in (isodd(j) ? (1,2) : (2,1))
        t = @timed window(tags[i])
        @assert isfinite(t.value) && t.value>0
        @assert fingerprint(Array(y))==digests[i]
        emit(io,T,n,i,j,POP,THREADS,regs[i],t.value,t.bytes,bytes[i],t.compile_time,digests[i])
    end
    @assert Array(x)==host
    println(T," ",n," registers ",regs," input ",fingerprint(host))
    flush(io)
    flush(checks)
end
@assert CUDA.functional() && Threads.nthreads()==4
println(VERSION," ",Threads.nthreads()," ",CUDA.name(CUDA.device())," ",Base.pkgversion(CUDA))
open(joinpath(stage,"device.tsv"),"w") do io
    open(joinpath(stage,"points.tsv"),"w") do checks
        emit(io,"T","nst","arm","repeat","particles","threads","registers","seconds","host_bytes","device_bytes","compilation","sha256")
        emit(checks,"T","nst","arm","point","gpu_error","cpu_error","gap","x","px","y","py","z","pz")
        for T in (Float64,Float32), n in SC.GRID
            measure_device(io,checks,T,n)
        end
    end
end
println("complete")
