# Compare production atomic 6D CUDA spectral deposits and a sorted gather on
# frozen inputs. Run at repository root, Julia 1.12.4, CUDA device required.
# julia --project=. --threads=4 --startup-file=no probe.jl backend=cuda out=<scratch>
# Reuse the historical first-solve capture and API fixture, without output files.
# Stdout is TSV. Repeated-grid checks and manufactured controls are exact.
# Relative infinity errors against dense Float64 sine sums are descriptive.
# This is a per-plane measurement. No public option or altered tolerance.
using Random
@assert length(ARGS)==2 && ARGS[1]=="backend=cuda" && startswith(ARGS[2],"out=")
const history_path = abspath("docs/history/numerical_2026_12_26_evidence/spectral.jl")
include_string(Main,first(split(read(history_path,String),"\nfunction isolate(")),history_path)
@assert GPU && Threads.nthreads()==4
const NT = 256
const TRIALS = 32
const WINDOWS = 16
const BATCH = 16
row(xs...) = (println(join(xs, '\t')); flush(stdout))
@inline index_of(idx,t) = @inbounds idx[t]
@inline index_of(::Nothing,t) = t
@inline tid() = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
@inline basecell(k) = Int(k >> 32)
@inline source(k) = Int(k & 0xffffffff)
@inline function warp_sum(v)
    for offset in (16,8,4,2,1)
        v += CUDA.shfl_down_sync(0xffffffff,v,offset)
    end
    v
end

# Each thread computes the production weights once. The low 32 bits of the
# key break ties by position in the slice, regardless of sorting stability.
# Base cells 0:Nx, 0:Ny can contribute. The extra key 0 never contributes.
function make_keys!(keys,weights,lost,x,px,y,py,idx,d,lx,ly,hx,hy,nx,ny)
    t = tid()
    t <= length(keys) || return nothing
    @inbounds begin
        p = index_of(idx,t)
        X = (x[p]+px[p]*d+lx)/hx
        Y = (y[p]+py[p]*d+ly)/hy
        i = O._grid_floor(X)
        j = O._grid_floor(Y)
        wx = X-i
        wy = Y-j
        a,b,c,f = (1-wx)*(1-wy), wx*(1-wy), (1-wx)*wy, wx*wy
        valid = 0<=i<=nx && 0<=j<=ny
        cell = valid ? 1+i+(nx+1)*j : 0
        keys[t] = (UInt64(cell)<<32) | UInt64(t)
        weights[t] = (a,b,c,f)
        written = zero(a)
        if 1<=i<=nx && 1<=j<=ny; written+=a; end
        if 1<=i+1<=nx && 1<=j<=ny; written+=b; end
        if 1<=i<=nx && 1<=j+1<=ny; written+=c; end
        if 1<=i+1<=nx && 1<=j+1<=ny; written+=f; end
        clip = O._cuda_spectral_clipped(a,b,c,f,written,i,j,wx,wy)
        lost[t] = clip>0 ? Float64(clip) : 0.0
    end
    nothing
end

# Unique start per occupied base cell. Write a dropped-charge partial per
# warp in the same launch, preserving the collision-level accumulator.
function mark!(keys,starts,lost,partials)
    t = tid()
    @inbounds begin
        if t <= length(keys)
            cell = basecell(keys[t])
            if cell>0 && (t==1 || basecell(keys[t-1])!=cell)
                starts[cell] = Int32(t)
            end
        end
        v = warp_sum(t<=length(keys) ? lost[t] : 0.0)
        (t-1)%32==0 && (partials[1+(t-1)÷32]=v)
    end
    nothing
end

# Warp 0 finishes the diagnostic. Each remaining warp owns one interior
# node. Read its four source cells in a fixed order, with fixed lane strides.
function gather!(rho,dropped,keys,starts,weights,partials,nx)
    lane = (tid()-1)%32
    node = (tid()-1)÷32
    @inbounds if node==0
        v = 0.0
        for j in lane+1:32:length(partials)
            v += partials[j]
        end
        v = warp_sum(v)
        lane==0 && (dropped[1]+=v)
    elseif node<=length(rho)
        cell = node + nx + 2 + (node-1)÷nx  # (i,j) in padded base-cell indexing
        q = zero(eltype(rho))
        for h in 1:4
            k = cell - (h-1)%2 - ((h-1)÷2)*(nx+1)
            start = Int(starts[k])
            if start>0
                s = start+lane
                while s<=length(keys)
                    key = keys[s]
                    basecell(key)==k || break
                    q += weights[source(key)][h]
                    s += 32
                end
            end
        end
        q = warp_sum(q)
        lane==0 && (rho[node]=q)
    end
    nothing
end

function scratch(T,n,nx,ny)
    @assert n<=typemax(Int32) && (nx+1)*(ny+1)<=typemax(Int32)
    (keys=CUDA.CuVector{UInt64}(undef,n),
     weights=CUDA.CuVector{NTuple{4,T}}(undef,n),
     lost=CUDA.CuVector{Float64}(undef,n),
     starts=CUDA.CuVector{Int32}(undef,(nx+1)*(ny+1)),
     partials=CUDA.CuVector{Float64}(undef,cld(n,NT)*(NT÷32)))
end

function sorted!(w,b,x,px,y,py,idx,geo)
    n = length(b.keys)
    if n==0
        fill!(w.rho,0)
        return nothing
    end
    CUDA.@cuda threads=NT blocks=cld(n,NT) make_keys!(
        b.keys,b.weights,b.lost,x,px,y,py,idx,geo...)
    sort!(b.keys)
    fill!(b.starts,0)
    CUDA.@cuda threads=NT blocks=cld(n,NT) mark!(b.keys,b.starts,b.lost,b.partials)
    CUDA.@cuda threads=NT blocks=cld(length(w.rho)+1,NT÷32) gather!(
        w.rho,w.dropped,b.keys,b.starts,b.weights,b.partials,w.Nx)
    nothing
end

# Exact production deposit calls. Include zeroing in the atomic arm.
function atomic!(w,a,geo)
    fill!(w.rho,0)
    n = length(last(a))
    n==0 && return nothing
    if length(a)==5
        CUDA.@cuda threads=NT blocks=cld(n,NT) O._cuda_spectral_deposit_idx_kernel!(
            w.rho,a...,geo...,w.dropped)
    else
        CUDA.@cuda threads=NT blocks=cld(n,NT) O._cuda_spectral_deposit_drift_kernel!(
            w.rho,a...,geo...,w.dropped)
    end
    nothing
end

# Use invoke to bypass the historical capture overload for atomic whole solves.
function plane!(w,fields,a,d,lx,ly)
    if length(a)==5
        invoke(O._cuda_spectral_potential_solve_idx!,Tuple{O._SpectralCudaWS,Vararg{Any,11}},
               w,fields...,a...,d,lx,ly)
    else
        invoke(O._cuda_spectral_potential_solve!,Tuple{O._SpectralCudaWS,Vararg{Any,10}},
               w,fields...,a...,d,lx,ly)
    end
    nothing
end

function step!(s,buf,::Val{whole}) where whole
    (;w,a,geo,d,lx,ly,fields) = s
    if buf===nothing
        whole ? plane!(w,fields,a,d,lx,ly) : atomic!(w,a,geo)
    else
        whole && O._spectral_cuda_setbox!(w,Float64(2lx),Float64(2ly))
        idx = length(a)==5 ? last(a) : nothing
        sorted!(w,buf,a[1],a[2],a[3],a[4],idx,geo)
        whole && O._cuda_spectral_solve_from_rho!(w,fields...,2lx,2ly,length(last(a)))
    end
    nothing
end

function setup(sample)
    host,d,lx,ly,T,nx,ny = sample
    n = length(last(host))
    @assert length(host) in (4,5) && all(i->eltype(host[i])==T,1:4)
    @assert all(i->length(host[i])==length(first(host)),1:4)
    if length(host)==5
        @assert allunique(last(host)) && all(k->1<=k<=length(first(host)),last(host))
    end
    a = map(CUDA.CuArray,host)
    w = O._SpectralCudaWS(T,nx,ny)
    fields = (w.PhigL,w.ExgL,w.EygL)
    geo = (T(d),T(lx),T(ly),T(2lx/(nx+1)),T(2ly/(ny+1)),nx,ny)
    (;w,a,fields,geo,d,lx,ly)
end

function boundary(T,route)
    # Half-node, corner, exterior, three rejected points, ordinary stencil,
    # exact drift to centre. Existing aggregate charge must be preserved.
    x = T[-.875,.875,2,NaN,Inf,1e20,.125,-.25]
    y = T[0,.875,0,0,0,0,-.125,.25]
    px = zeros(T,8)
    px[end]=1
    py = -px
    data = (x,px,y,py)
    a = route===:indexed ? (data...,reverse(1:8) |> collect) : data
    q = zeros(T,7,7)
    q[1,4] = T(.5)
    q[7,7] = T(.25)
    q[4:5,3:4] .+= T(.25)
    q[4,4] += 1
    for n in (8,0)
        n==0 && (a=map(empty,a); fill!(q,0))
        s = setup((a,T(.25),1.,1.,T,7,7))
        for b in (nothing,scratch(T,n,7,7))
            fill!(s.w.rho,T(NaN))
            fill!(s.w.dropped,2.0)
            foreach(g->fill!(g,T(NaN)),s.fields)
            step!(s,b,Val(true))
            @assert Array(s.w.rho)==q
            @assert only(Array(s.w.dropped))==2.0+(n==0 ? 0.0 : 5.25)
            @assert all(g->all(isfinite,Array(g)),s.fields)
            n==0 && @assert all(g->all(iszero,Array(g)),s.fields)
        end
    end
    row("controls",T,route,"wall+reject+drift",5.25,"empty",0)
end

# A synthetic flat beam, one of 15 slices at the 2,560,000-particle scale
# and the 127 by 383 mesh of strong_strong_spectral_optimization_history.
# Both routes receive the same ordered data. Empty slots in the indexed
# source are NaNs so a wrong index cannot pick up another ordinary particle.
function large_sample(T)
    rng = Xoshiro(123456789)
    m = 2_560_000
    n = cld(m,15)
    ids = randperm(rng,m)[1:n]
    compact = map(s->T.(s .* randn(rng,n)),(1e-3,2e-4,8e-5,4e-5))
    full = map(compact) do v
        a = fill(T(NaN),m)
        a[ids] = v
        a
    end
    geometry = (T(0.002),0.008,0.008,T,127,383)
    (((full...,ids),geometry...), (compact,geometry...))
end

# Independent Float64 CIC via products of linear hat functions, Kahan sum
# per node, then dense sine/cosine matrices with the grid normalization of
# docs/theory/spectral_sine_poisson_solver.md sections 9 and 18.
function reference(sample)
    a,d,lx,ly,T,nx,ny = sample
    n = length(last(a))
    q = zeros(nx,ny)
    c = zeros(nx,ny)
    for p in (length(a)==5 ? last(a) : 1:n)
        X = ((Float64(a[1][p])+Float64(a[2][p])*d)+lx)*(nx+1)/(2lx)
        Y = ((Float64(a[3][p])+Float64(a[4][p])*d)+ly)*(ny+1)/(2ly)
        0<X<nx+1 && 0<Y<ny+1 || continue
        for j in max(1,floor(Int,Y)):min(ny,ceil(Int,Y)),
            i in max(1,floor(Int,X)):min(nx,ceil(Int,X))
            b = (1-abs(X-i))*(1-abs(Y-j))-c[i,j]
            v = q[i,j]+b
            c[i,j] = (v-q[i,j])-b
            q[i,j] = v
        end
    end
    basis(k) = [i*j/(k+1) for i in 1:k, j in 1:k]
    X,Y = basis(nx),basis(ny)
    sx,sy = sinpi.(X),sinpi.(Y)
    ax,ay = collect(1:nx).*(π/(2lx)),collect(1:ny)'.*(π/(2ly))
    modes = -(sx*q*sy) ./ (lx*ly*n .* (ax.^2 .+ ay.^2))
    phi = (-4π) .* (sx*modes*sy)
    ex = (4π) .* (cospi.(X)*(ax.*modes)*sy)
    ey = (4π) .* (sx*(ay.*modes)*cospi.(Y))
    (q,phi,ex,ey)
end

function maxdiff(a,b)
    m = 0.0
    for i in eachindex(a,b)
        m = max(m,abs(Float64(a[i])-Float64(b[i])))
    end
    m
end
function repeats(s,buf,label,ref)
    rr = Set{String}()
    ff = Set{String}()
    first_values = nothing
    r0 = f0 = ""
    deviation = zeros(4)
    error = zeros(4)
    scales = map(v->maximum(abs,v),ref)
    n = length(last(s.a))
    mass = 0.0
    for i in 1:TRIALS
        fill!(s.w.dropped,0)
        step!(s,buf,Val(true))
        current = map(Array,(s.w.rho,s.fields...))
        @assert only(Array(s.w.dropped))==0
        r = digest_arrays((first(current),))
        f = digest_arrays(Base.tail(current))
        push!(rr,r)
        push!(ff,f)
        if i==1
            first_values = current
            r0,f0 = r,f
        end
        for j in 1:4
            deviation[j] = max(deviation[j],maxdiff(current[j],first_values[j]))
            error[j] = max(error[j],maxdiff(current[j],ref[j])/scales[j])
        end
        mass = max(mass,abs(sum(Float64,current[1])-n)/n)
    end
    @assert all(isfinite,error) && all(isfinite,deviation)
    if buf!==nothing
        @assert length(rr)==length(ff)==1 && all(iszero,deviation)
    end
    row("repeat",label...,buf===nothing ? "atomic" : "sorted",TRIALS,length(rr),length(ff),
        deviation...,error...,mass,r0,f0)
    # A shifted charge grid must be visible to both digest and error metrics.
    shifted = circshift(first_values[1],(1,0))
    shift_err = maxdiff(shifted,ref[1])/scales[1]
    @assert digest_arrays((shifted,))!=r0 && shift_err>maximum(error)
    row("shift",label...,buf===nothing ? "atomic" : "sorted",shift_err)
    (first_values,r0,f0)
end

function batch!(s,b,mode)
    for _ in 1:BATCH
        step!(s,b,mode)
    end
    nothing
end
function event_us(s,b,mode,beg,fin)
    CUDA.record(beg)
    batch!(s,b,mode)
    CUDA.record(fin)
    CUDA.synchronize(fin)
    1e6*Float64(CUDA.elapsed(beg,fin))/BATCH
end
function alloc(s,b,mode)
    cuda_bytes = CUDA.@allocated step!(s,b,mode)
    host_bytes = @allocated step!(s,b,mode)
    CUDA.synchronize()
    (host_bytes,cuda_bytes)
end
function compare(s,b,mode,label)
    beg,fin = CUDA.CuEvent(),CUDA.CuEvent()
    for buf in (nothing,b)
        batch!(s,buf,mode)
        alloc(s,buf,mode)
        event_us(s,buf,mode,beg,fin)
    end
    a = zeros(WINDOWS)
    d = similar(a)
    aa = alloc(s,nothing,mode)
    da = alloc(s,b,mode)
    for j in 1:WINDOWS
        if isodd(j)
            a[j] = event_us(s,nothing,mode,beg,fin)
            d[j] = event_us(s,b,mode,beg,fin)
        else
            d[j] = event_us(s,b,mode,beg,fin)
            a[j] = event_us(s,nothing,mode,beg,fin)
        end
    end
    @assert all(>(0),a) && all(>(0),d)
    scope = mode==Val(true) ? "plane" : "deposit"
    row("timing",label...,scope,WINDOWS,BATCH,median(a),median(d),median(d./a),aa...,da...)
    row("atomic_us",label...,scope,a...)
    row("sorted_us",label...,scope,d...)
end

# Measure payload separately from the live CUDA pool. The latter includes
# plan storage and any other live allocations in this process. No source
# copies, host checks, allocations of persistent scratch or plan setup are
# timed. Both arms share the same prewarmed box and cuFFT workspace.
function exercise(name,route,sample)
    host,d,lx,ly,T,nx,ny = sample
    label = (name,T,route)
    n = length(last(host))
    @assert (route===:indexed)==(length(host)==5)
    sourcehash = digest_arrays(host)
    ref = reference(sample)
    s = setup(sample)
    @assert (s.w.Nx,s.w.Ny,eltype(s.w.rho))==(nx,ny,T)
    row("input",label...,nx,ny,n,d,lx,ly,sourcehash)
    base,_,_ = repeats(s,nothing,label,ref)
    @assert s.w.a==2lx && s.w.b==2ly
    GC.gc(true)
    CUDA.synchronize()
    live_base = CUDA.used_memory()
    b = scratch(T,n,nx,ny)
    CUDA.synchronize()
    live_sorted = CUDA.used_memory()
    payload = sum(sizeof,s.a) + sum(sizeof(getfield(s.w,k)) for k in fieldnames(typeof(s.w))
        if getfield(s.w,k) isa CUDA.CuArray)
    extra = sum(sizeof,values(b))
    row("memory",label...,payload,extra,payload+extra,live_base,live_sorted)
    trial,r,f = repeats(s,b,label,ref)
    row("vs_first_atomic",label...,map(maxdiff,trial,base)...)
    compare(s,b,Val(false),label)
    compare(s,b,Val(true),label)
    @assert digest_arrays(map(Array,s.a))==sourcehash
    (r,f)
end

function study(T,samples)
    for route in (:indexed,:gathered)
        boundary(T,route)
        exercise("api",route,samples[route])
    end
    indexed,gathered = large_sample(T)
    r1 = exercise("flat",:indexed,indexed)
    r2 = exercise("flat",:gathered,gathered)
    @assert r1==r2
    row("route_identity",T,r1...)
end

function capture(T)
    empty!(solves)
    case = "SpectralPoissonSolver_explicit"
    task,beams = fixture(T,case,false,"probe")
    # Keep loss summaries visible without interleaving them with the TSV.
    receipts = redirect_stdout(stderr) do
        observed_run(task,beams;turns=1)
    end
    r = only(filter(r->r.consumer===:spectral_pair_schedule,receipts))
    @assert r.backend===CUDABackend && r.values.batch_mode===:sequential && r.values.pairs==9
    row("capture",T,case,r.backend,r.values.batch_mode,r.values.pairs,
        count(r->r.consumer===:cuda_device,receipts))
    @assert Set(keys(solves))==Set((:indexed,:gathered))
    @assert all(v->v[5]===T && v[6:7]==(31,47),values(solves))
    copy(solves)
end

function probe()
    BLAS.set_num_threads(1)
    row("environment",VERSION,Threads.nthreads(),BLAS.get_num_threads(),Base.pkgversion(CUDA),
        CUDA.driver_version(),CUDA.runtime_version(),CUDA.name(CUDA.device()),CUDA.total_memory(),
        CUDA.free_memory(),pathof(Octopus))
    file = joinpath(dirname(pathof(Octopus)),"tasks","strongstrong","spectral_cuda.jl")
    row("source",bytes2hex(sha256(read(file))),bytes2hex(sha256(read(history_path))))
    allow_lost_particles() do
        for T in (Float32,Float64)
            study(T,capture(T))
        end
    end
    row("complete","8 input pairs","4 exact controls","2 matched large slices")
end
if abspath(PROGRAM_FILE) == @__FILE__
    probe()
end
