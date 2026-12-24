# Prototype: a Float64 beam collided through a Float32 (or Float64) work copy ordered by slice. The present collide! runs on
# the copy unchanged, and the beam receives the copy's change. Time per collision and error of the kick, whole collision.
using Octopus, Statistics, Printf
import CUDA
const O = Octopus
include_string(Main, first(split(read(joinpath(@__DIR__,"probe.jl"),String),"println(\"== time per turn")))
rms(x) = sqrt(mean(abs2,x))
arrs(b) = coordinate_arrays(b.rep)
CuInt32(i) = CUDA.CuArray{Int32}(i)
struct Work{B,A}; beam::B; start::A; perm::CUDA.CuVector{Int32}; end
Work(p,N,T,id) = (b = beam(p,N,T,id); Work(b, map(similar,arrs(b)), CUDA.CuVector{Int32}(undef,N)))
function load!(w, b, ordered)
    if ordered
        at = 1    # the slicer's own index lists, one after the other
        for i in O._cuda_longitudinal_slices(b.rep, slicing(15)).indices; copyto!(w.perm, at, CuInt32(i), 1, length(i)); at += length(i); end
        at == length(w.perm)+1 || error("a particle is in no slice")
    end
    for (d,s0,s) in zip(arrs(w.beam),w.start,arrs(b))
        ordered ? (d .= view(s,w.perm)) : (d .= s)
        s === arrs(b)[6] && fill!(d,0)    # :hirata reads no pz, so the copy holds its change alone
        copyto!(s0,d)
    end
end
function store!(b, w, ordered)
    for (d,s0,s) in zip(arrs(w.beam),w.start,arrs(b))
        ordered ? (v = view(s,w.perm); v .+= d .- s0) : (s .+= d .- s0)
    end
end
const BK = O.CUDABackend
direct!(sol,a,b) = collide!(sol,a,b,BK)
through!(sol,a,b,wa,wb,ord) = (load!(wa,a,ord); load!(wb,b,ord); l = collide!(sol,wa.beam,wb.beam,BK); store!(a,wa,ord); store!(b,wb,ord); l)
timed(f) = (f(); f(); median(1e3*CUDA.@elapsed(CUDA.@sync f()) for _ in 1:7))
solver(name) = name == "gauss" ? gau() : pic(parse(Int,name[4:end]))
for N in (1_000_000, 10_000_000), name in (N > 2_000_000 ? ("pic128","gauss") : ("pic128","pic256","gauss"))
    a, b = beam(ele,N,Float64,1), beam(pro,N,Float64,2)
    s0 = (map(copy,arrs(a)),map(copy,arrs(b)))
    reset!() = (foreach(copyto!,arrs(a),s0[1]); foreach(copyto!,arrs(b),s0[2]))
    after() = map(x -> map(Array,arrs(x)),(a,b))
    ms = Float64[]; res = Any[]; lum = Any[]
    push!(ms, timed(() -> direct!(solver(name),a,b))); reset!(); push!(lum,direct!(solver(name),a,b)); push!(res,after())
    f32 = (beam(ele,N,Float32,1),beam(pro,N,Float32,2)); push!(ms, timed(() -> direct!(solver(name),f32...))); f32 = nothing; free!(nothing)
    for (T,ord) in ((Float32,false),(Float64,true),(Float32,true))
        wa, wb = Work(ele,N,T,1), Work(pro,N,T,2)
        push!(ms, timed(() -> through!(solver(name),a,b,wa,wb,ord)))
        if T === Float32 && ord
            push!(ms, timed(() -> (load!(wa,a,ord); load!(wb,b,ord); store!(a,wa,ord); store!(b,wb,ord))))
            reset!(); push!(lum,through!(solver(name),a,b,wa,wb,ord)); push!(res,after())
        end
        wa = wb = nothing; free!(nothing)
    end
    @printf("%-7s N=%9d each | F64 now %7.1f | all-F32 now %7.1f | F32 copy %7.1f | F64 copy, ordered %7.1f | F32 copy, ordered %7.1f (of which copying %5.1f) ms\n",
            name, N, ms[1], ms[2], ms[3], ms[4], ms[5], ms[6])
    h0 = map(s -> map(Array,s), s0)
    @printf("        rms difference / rms kick  px,py,pz:")
    for w in 1:2, k in (2,4,6); @printf(" %.1e", rms(res[2][w][k].-res[1][w][k])/rms(res[1][w][k].-h0[w][k])); end
    @printf("   x,y / rms size: %.1e %.1e   luminosity %.1e\n", maximum(rms(res[2][w][1].-res[1][w][1])/rms(h0[w][1]) for w in 1:2),
            maximum(rms(res[2][w][3].-res[1][w][3])/rms(h0[w][3]) for w in 1:2), Float64(lum[2])/Float64(lum[1])-1)
    flush(stdout); a = b = s0 = nothing; free!(nothing)
end

println("== where the 10M PIC collision spends its time")
for (T,ord) in ((Float64,false),(Float32,true))
    N = 10_000_000
    a, b, wa, wb = beam(ele,N,Float64,1), beam(pro,N,Float64,2), Work(ele,N,T,1), Work(pro,N,T,2)
    go() = ord ? through!(solver("pic128"),a,b,wa,wb,ord) : direct!(solver("pic128"),a,b)
    go(); go()
    d = (CUDA.@profile go()).device
    tot = Dict{String,Tuple{Float64,Int}}()
    for (n,s,e) in zip(d.name,d.start,d.stop); k = n === missing ? "?" : first(replace(String(n), r"^julia_" => ""),60); v = get(tot,k,(0.0,0)); tot[k] = (v[1]+(e-s), v[2]+1); end
    println(ord ? "F32 copy, ordered" : "F64 now", ": GPU busy ", round(1e3*sum(first,values(tot));digits=1), " ms")
    for (n,(s,c)) in first(sort(collect(tot);by=x->-x[2][1]),7); @printf("   %7.1f ms %5d  %s\n", 1e3s, c, n); end
    flush(stdout); a = b = wa = wb = nothing; free!(nothing)
end
