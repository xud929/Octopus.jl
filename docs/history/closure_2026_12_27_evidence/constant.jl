# Diagnostic for the 6D spectral field and overlap. One stream owns both
# limbs. The scale and number of atomics are independent of slice length.
const FRACTION = 62
const UNIT = UInt64(1) << FRACTION
const HALF_BITS = FRACTION ÷ 2
const MASK = (UInt64(1) << HALF_BITS) - 1
struct Bins
    hi::CUDA.CuMatrix{UInt64}
    lo::CUDA.CuMatrix{UInt64}
    loss::CUDA.CuVector{Float64}
end
Bins(n,nx,ny) = Bins(CUDA.zeros(UInt64,nx,ny), CUDA.zeros(UInt64,nx,ny),
                      CUDA.zeros(Float64,cld(n,NT)*(NT÷32)))
@inline quantize(x) = unsafe_trunc(UInt64,round(x * Float64(UNIT)))

# Reflect the fractions into the nearest quadrant. Quantize the small
# marginals and their intersection. Derive the other three integers by
# subtraction so neither the marginals nor total acquire a rounding residue.
@inline function stencil(u,v)
    x,y = Float64(u),Float64(v)
    a,b = min(x,1-x),min(y,1-y)
    qx,qy,qxy = quantize(a),quantize(b),quantize(a*b)
    w,z = qx-qxy,qy-qxy
    t = UNIT-qx-z
    l,r = ifelse(x>0.5,(w,t),(t,w))
    p,q = ifelse(x>0.5,(qxy,z),(z,qxy))
    ifelse(y>0.5,(p,q,l,r),(l,r,p,q))
end
@inline function add_bin!(hi,lo,i,j,v)
    CUDA.@atomic hi[i,j] += v >> HALF_BITS
    CUDA.@atomic lo[i,j] += v & MASK
    nothing
end

function scatter!(hi,lo,loss,x,px,y,py,idx,d,lx,ly,hx,hy,nx,ny,n)
    t = tid()
    lost = 0.0
    @inbounds if t <= n
        p = index_of(idx,t)
        X = (x[p]+px[p]*d+lx)/hx
        Y = (y[p]+py[p]*d+ly)/hy
        i,j = O._grid_floor(X),O._grid_floor(Y)
        if 0 <= i <= nx && 0 <= j <= ny
            u,v = X-i,Y-j
            q = stencil(u,v)
            a,b,c,e = (1-u)*(1-v),u*(1-v),(1-u)*v,u*v
            written = zero(a)
            if i>0 && j>0;    add_bin!(hi,lo,i,j,q[1]);     written+=a; end
            if i<nx && j>0;   add_bin!(hi,lo,i+1,j,q[2]);   written+=b; end
            if i>0 && j<ny;   add_bin!(hi,lo,i,j+1,q[3]);   written+=c; end
            if i<nx && j<ny;  add_bin!(hi,lo,i+1,j+1,q[4]); written+=e; end
            clip = O._cuda_spectral_clipped(a,b,c,e,written,i,j,u,v)
            lost = clip>0 ? Float64(clip) : 0.0
        else
            lost = 1.0
        end
    end
    lost = warp_sum(lost)
    @inbounds (t-1)%32==0 && (loss[1+(t-1)÷32]=lost)
    nothing
end

function unpack!(rho,dropped,hi,lo,loss,np)
    t = tid()
    @inbounds if t<=32
        v = 0.0
        for j in t:32:np
            v += loss[j]
        end
        v = warp_sum(v)
        t==1 && (dropped[1]+=v)
    end
    # Combine in Float64 before converting to the field type.
    @inbounds if t<=length(hi)
        rho[t] = eltype(rho)(Float64(hi[t])*0x1p-31 + Float64(lo[t])*0x1p-62)
    end
    nothing
end

function fixed!(rho,dropped,b::Bins,x,px,y,py,idx,geo)
    n = length(isnothing(idx) ? x : idx)
    @assert eltype(x)==eltype(rho) && size(b.hi)==size(rho)==geo[6:7]
    @assert n<=typemax(Int32) && NT%32==0
    if n==0
        fill!(rho,0)
        return nothing
    end
    blocks = cld(n,NT)
    np = blocks*(NT÷32)
    @assert np<=length(b.loss)
    fill!(b.hi,0)
    fill!(b.lo,0)
    CUDA.@cuda threads=NT blocks=blocks scatter!(
        b.hi,b.lo,b.loss,x,px,y,py,idx,geo...,n)
    CUDA.@cuda threads=NT blocks=cld(length(rho),NT) unpack!(
        rho,dropped,b.hi,b.lo,b.loss,np)
    nothing
end

function step!(s,b::Bins,::Val{whole}) where whole
    (;w,a,geo,d,lx,ly,fields) = s
    whole && O._spectral_cuda_setbox!(w,Float64(2lx),Float64(2ly))
    fixed!(w.rho,w.dropped,b,a[1],a[2],a[3],a[4],length(a)==5 ? last(a) : nothing,geo)
    whole && O._cuda_spectral_solve_from_rho!(w,fields...,2lx,2ly,length(last(a)))
    nothing
end
