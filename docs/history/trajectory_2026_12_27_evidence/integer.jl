# Probe-only fixed-point CIC. Loaded after the frozen probe's helpers.
# One stream, one scratch owner, equal field and coordinate precision.
# Choose the largest binary scale safe for n coincident unit weights in
# a UInt64, capped at 2^61. Each particle visits a given node at most once.
scale_bits(n) = leading_zeros(UInt64(max(4,n)))
struct Bins
    q::CUDA.CuMatrix{UInt64}
    loss::CUDA.CuVector{Float64}
end
Bins(n,nx,ny) = Bins(CUDA.zeros(UInt64,nx,ny),CUDA.zeros(Float64,cld(n,NT)*(NT÷32)))

@inline function add_weight!(q,i,j,w,scale)
    # Each retained weight lies in [0,1]. Round before converting to integer.
    v = unsafe_trunc(UInt64,round(w*scale))
    CUDA.@atomic q[i,j] += v
    w
end

function scatter!(q,loss,x,px,y,py,idx,d,lx,ly,hx,hy,nx,ny,n,scale)
    t = tid()
    lost = 0.0
    @inbounds if t <= n
        p = index_of(idx,t)
        X = (x[p]+px[p]*d+lx)/hx
        Y = (y[p]+py[p]*d+ly)/hy
        i,j = O._grid_floor(X), O._grid_floor(Y)
        u,v = X-i,Y-j
        a,b,c,e = (1-u)*(1-v),u*(1-v),(1-u)*v,u*v
        written = zero(a)
        if 1<=i<=nx && 1<=j<=ny; written += add_weight!(q,i,j,a,scale); end
        if 1<=i+1<=nx && 1<=j<=ny; written += add_weight!(q,i+1,j,b,scale); end
        if 1<=i<=nx && 1<=j+1<=ny; written += add_weight!(q,i,j+1,c,scale); end
        if 1<=i+1<=nx && 1<=j+1<=ny; written += add_weight!(q,i+1,j+1,e,scale); end
        clip = O._cuda_spectral_clipped(a,b,c,e,written,i,j,u,v)
        lost = clip>0 ? Float64(clip) : 0.0
    end
    # All lanes participate, including the last partial warp. Do not
    # quantize the clipping diagnostic or discard prior planes.
    lost = warp_sum(lost)
    @inbounds (t-1)%32==0 && (loss[1+(t-1)÷32]=lost)
    nothing
end

function unpack!(rho,dropped,q,loss,np,invscale)
    t = tid()
    @inbounds if t<=32
        v = 0.0
        for j in t:32:np
            v += loss[j]
        end
        v = warp_sum(v)
        t==1 && (dropped[1]+=v)
    end
    @inbounds t<=length(q) && (rho[t]=eltype(rho)(q[t])*invscale)
    nothing
end

function fixed!(rho,dropped,b::Bins,x,px,y,py,idx,geo)
    n = length(isnothing(idx) ? x : idx)
    T = eltype(rho)
    @assert eltype(x)==T && size(b.q)==size(rho)==geo[6:7]
    @assert n<=typemax(Int32) && NT%32==0
    if n==0
        fill!(rho,0)
        return nothing
    end
    scale = ldexp(one(T),scale_bits(n))
    blocks = cld(n,NT)
    np = blocks*(NT÷32)
    @assert np<=length(b.loss)
    fill!(b.q,0)
    CUDA.@cuda threads=NT blocks=blocks scatter!(
        b.q,b.loss,x,px,y,py,idx,geo...,n,scale)
    CUDA.@cuda threads=NT blocks=cld(length(rho),NT) unpack!(
        rho,dropped,b.q,b.loss,np,inv(scale))
    nothing
end

function step!(s,b::Bins,::Val{whole}) where whole
    (;w,a,geo,d,lx,ly,fields) = s
    whole && O._spectral_cuda_setbox!(w,Float64(2lx),Float64(2ly))
    fixed!(w.rho,w.dropped,b,a[1],a[2],a[3],a[4],length(a)==5 ? last(a) : nothing,geo)
    whole && O._cuda_spectral_solve_from_rho!(w,fields...,2lx,2ly,length(last(a)))
    nothing
end
