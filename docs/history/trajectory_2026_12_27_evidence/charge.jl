# Run from Octopus root: julia --startup-file=no --threads=4 charge.jl
# CPU simulation of the isolated integer deposit on manufactured inputs.
# Never imports CUDA. A serial + handles each atomic, and lane 1 runs last.
# Inputs are dyadic where exact equality is asserted. No GPU codegen claim.
using Random
module CUDA
const CuMatrix = Matrix
const CuVector = Vector
macro atomic(ex)
    esc(ex)
end
macro cuda(threads,blocks,ex)
    @assert threads.args[1] == :threads && blocks.args[1] == :blocks
    esc(quote
        for k in ($(threads.args[2]) * $(blocks.args[2])):-1:1
            TID[] = k
            $ex
        end
    end)
end
end
const TID = Ref(0)
const lanes = zeros(32)
tid() = TID[]
function warp_sum(x)
    lane = mod1(tid(),32)
    lanes[lane] = x
    lane == 1 || return 0.0
    for stride in (16,8,4,2,1), j in 1:stride
        lanes[j] += lanes[j+stride]
    end
    lanes[1]
end
function takeexpr(path, anchor)
    text = read(path, String)
    loc = only(findall(anchor, text))
    ex, _ = Meta.parse(text, first(loc))
    Core.eval(Main, ex)
end
const O = Main
for anchor in ("const _GRID_REJECT =", "@inline _grid_floor(X) =")
    takeexpr("src/tasks/strongstrong/spectral.jl", anchor)
end
takeexpr("src/tasks/strongstrong/spectral_cuda.jl", "@inline function _cuda_spectral_clipped(")
for anchor in ("const NT =", "@inline index_of(idx,t) =", "@inline index_of(::Nothing,t) =")
    takeexpr("docs/history/diagnostics_2026_12_27_evidence/probe.jl", anchor)
end
include(abspath("docs/history/trajectory_2026_12_27_evidence/integer.jl"))
const large = cld(2_560_000, 15)
const pop = (large,1025,384,333,257,256,255,33,32,31,8,7,4,3,1,0)

function run!(bins, a, idx=nothing)
    T = eltype(first(a))
    rho = fill(T(NaN), size(bins.q))
    loss = [2.0]
    geo = (T(.25),one(T),one(T),T(.25),T(.25),7,7)
    fixed!(rho,loss,bins,a...,idx,geo)
    return rho, only(loss)
end
function geometry(T)
    rng = Xoshiro(123456789)
    bins = Bins(large,7,7)
    for n in pop
        z = ntuple(_ -> rand(rng,-96:96,n),4)
        a = map(v -> T.(v) ./ 64, z)
        # Integer hat functions at each interior node, in 1/64 mesh units.
        units = zeros(Int64,7,7)
        for t in 1:n
            x = 256 + 4z[1][t] + z[2][t]
            y = 256 + 4z[3][t] + z[4][t]
            for j in 1:7, i in 1:7
                units[i,j] += max(64-abs(x-64i),0) * max(64-abs(y-64j),0)
            end
        end
        ids = randperm(rng,2n+1)[1:n]
        full = map(a) do v
            p = fill(T(NaN),2n+1)
            p[ids] .= v
            p
        end
        for (values,idx) in ((a,nothing),(full,ids),(full,reverse(ids)))
            rho,loss = run!(bins,values,idx)
            n>0 && @assert bins.q == UInt64.(units) .<< (scale_bits(n)-12)
            @assert rho == T.(units ./ 4096)
            @assert loss == 2.0+n-sum(units)/4096
        end
    end
    # Use the independent analytic charge totals of the historical probe.
    x = T[-.875,.875,2,NaN,Inf,1e20,.125,-.25]
    y = T[0,.875,0,0,0,0,-.125,.25]
    px = zeros(T,8)
    px[8] = 1
    for idx in (nothing,collect(8:-1:1))
        rho,loss = run!(bins,(x,px,y,-px),idx)
        @assert sum(rho)==2.75 && loss==7.25
    end
    println(T, " exact geometry ", 3length(pop), " reject ", 2)
end
function limits(T)
    counts = unique(n for i in 0:31 for n in ((1<<i)-1,1<<i,(1<<i)+1) if 1<=n<=typemax(Int32))
    for n in counts
        b = scale_bits(n)
        peak = UInt128(n)<<b
        @assert peak <= typemax(UInt64)
        if n>=4
            @assert 2peak > typemax(UInt64)
            @assert reinterpret(Int64, UInt64(peak)) < 0
        end
        @assert T(UInt64(peak))*ldexp(one(T),-b) == T(n)
    end
    bins = Bins(large,7,7)
    for n in pop[1:end-1]
        z = zeros(T,n)
        rho,loss = run!(bins,(z,z,z,z))
        @assert loss==2 && rho[4,4]==sum(rho)==n
        @assert bins.q[4,4]==UInt64(n)<<scale_bits(n)
    end
    println(T, " limits ", length(counts), " coincident ", length(pop)-1)
end
function bias()
    n = large
    S = 1<<scale_bits(n)
    @assert S==1<<46
    bins = Bins(n,7,7)
    x = fill(-.75+2.0^-49,n)
    z = zeros(n)
    for y0 in (0.0,-.5+.5/257)
        rho,loss = run!(bins,(x,z,fill(y0,n),z))
        @assert loss==2
        raw = sum(Int128,bins.q)-Int128(n)*S
        @assert raw == (y0==0 ? 0 : -n)
        # Compare exact normalized hats with the integer and decoded bins.
        X,Y = 4(BigFloat(x[1])+1),4(BigFloat(y0)+1)
        hats = [n*max(0,1-abs(X-i))*max(0,1-abs(Y-j)) for i in 1:7,j in 1:7]
        fixed = BigFloat.(bins.q)./S
        @assert all(abs.(fixed .- hats) .<= n/(2S))
        @assert all(abs.(BigFloat.(rho) .- fixed) .<= 2.0^-53 .* fixed)
        println("Y ",Float64(Y)," units ",raw," mass error ",Float64(sum(BigFloat,rho)-n),
                " peak error ",Float64(maximum(abs.(fixed .- hats))))
    end
end
@assert Threads.nthreads()==4 && NT==256
for T in (Float32,Float64)
    geometry(T)
    limits(T)
end
bias()

# Adding a particle far from one node can change that node's resolution.
function jump()
    bins = Bins(512,7,7)
    x = fill(-.75+2.0^-29,511)
    y = fill(-.75+2.0^-30,511)
    z = zeros(511)
    a,d1 = run!(bins,(x,z,y,z))
    b,d2 = run!(bins,(vcat(x,0.),vcat(z,0.),vcat(y,0.),vcat(z,0.)))
    @assert scale_bits(511)==55 && scale_bits(512)==54
    @assert d1==d2==2 && b[4,4]==1 && a[4,4]==0
    @assert a[2,2]==511*2.0^-55 && b[2,2]==0
    println("n 511 and 512, same sources at (2,2) ",a[2,2]," ",b[2,2])
end
jump()
