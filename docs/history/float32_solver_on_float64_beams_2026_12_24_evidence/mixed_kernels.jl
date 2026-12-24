# The real per-particle PIC kernels, timed in three forms: all Float64, all Float32, and mixed (Float64 coordinates, Float32
# mesh and kick arithmetic). The mixed form redefines three small helpers in this process only. 128 x 128 mesh, 15 slices.
using Octopus, Statistics, Printf, Random
import CUDA
const O = Octopus
@eval O begin
    @inline function _cuda_pic_deposit_point!(charge::CUDA.CuDeviceArray{S}, plane::Int32, xd::C, yd::C, x0, y0, hxi, hyi,
                                              nx::Int32, ny::Int32, method_code::Int32) where {S,C}
        ux, uy = S(xd - x0)*S(hxi), S(yd - y0)*S(hyi)
        ix, wx1, wx2 = _cuda_pic_cic_weights(ux, nx)
        iy, wy1, wy2 = _cuda_pic_cic_weights(uy, ny)
        @inbounds begin
            CUDA.@atomic charge[ix, iy, plane] += wx1 * wy1
            CUDA.@atomic charge[ix + 1, iy, plane] += wx2 * wy1
            CUDA.@atomic charge[ix, iy + 1, plane] += wx1 * wy2
            CUDA.@atomic charge[ix + 1, iy + 1, plane] += wx2 * wy2
        end
        return nothing
    end
    @inline function _cuda_pic_apply_indexed_longitudinal_kick!(xarr::CUDA.CuDeviceVector{C}, pxarr, yarr, pyarr, pzarr, zarr,
            particle, phiL::CUDA.CuDeviceArray{S}, ExL, EyL, phiR, ExR, EyR, x0, y0, hx, hy, nx::Int32, ny::Int32,
            method_code::Int32, source_center, field_hzi, field_zbias, kbb) where {C,S}
        oldx, oldpx, oldy, oldpy = xarr[particle], pxarr[particle], yarr[particle], pyarr[particle]
        oldz, oldpz = zarr[particle], pzarr[particle]
        s1 = C(0.5) * (oldz - source_center)
        x, y = oldx + oldpx * s1, oldy + oldpy * s1
        pz = oldpz - C(0.25) * (oldpx * oldpx + oldpy * oldpy)
        zL = S(-oldz * field_hzi + field_zbias)
        zL = min(max(zL, zero(zL)), one(zL))
        Kx, Ky, Kz = _cuda_pic_interpolate_kick(method_code, S(x - x0), S(y - y0), zero(S), zero(S), inv(S(hx)), inv(S(hy)),
                                                nx, ny, phiL, ExL, EyL, phiR, ExR, EyR, zL, one(zL) - zL)
        scale = S(2 * kbb)
        newpx, newpy = oldpx + C(scale * Kx), oldpy + C(scale * Ky)
        pz += C(scale * Kz * S(field_hzi))
        xarr[particle] = x - s1 * newpx
        yarr[particle] = y - s1 * newpy
        pxarr[particle], pyarr[particle] = newpx, newpy
        pzarr[particle] = pz + C(0.25) * (newpx * newpx + newpy * newpy)
        return nothing
    end
end
const NS = 15
function case(N, C, S, order)
    rng = Xoshiro(1); sg = (1e-4,1e-4,1e-5,1e-4,1e-2,5e-4)
    c = [CUDA.CuArray(C.(s .* clamp.(randn(rng,Float32,N),-4f0,4f0))) for s in sg]
    d = [copy(a) for a in c]
    slice = rand(rng, Int8(1):Int8(NS), N)
    order === :sorted && sort!(slice)   # each slice contiguous in memory
    idx = [CUDA.CuArray(Int.(findall(==(k), slice))) for k in 1:NS]
    g = 128
    charge = CUDA.zeros(S, 2g, 2g, 4)
    f = [view(CUDA.CuArray(S.(randn(rng,Float32,g,g,6))),:,:,k) for k in 1:6]
    x0, y0, hx, hy = C(-5e-4), C(-5e-5), C(1e-3/(g-1)), C(1e-4/(g-1))
    n32 = Int32(g); mc = O._PIC_DEPOSIT_CODE_CIC
    pt = Dict(k => O._cuda_pic_threads(k) for k in (:deposition,:kick))
    dep() = for i in idx
        CUDA.@cuda threads=pt[:deposition] blocks=cld(length(i),pt[:deposition]) O._cuda_pic_deposit_drifted_indexed_plane_pair_kernel!(
            charge, Int32(1), Int32(2), c[1],c[2],c[3],c[4], i, C(1e-3), C(-1e-3), x0,y0,hx,hy,n32,n32,mc)
    end
    kick() = for i in idx
        CUDA.@cuda threads=pt[:kick]÷2 blocks=cld(length(i),pt[:kick]÷2) O._cuda_pic_kick_pair_indexed_longitudinal_kernel!(
            c[1],c[2],c[3],c[4],c[6],c[5],i, d[1],d[2],d[3],d[4],d[6],d[5],i, f..., f...,
            x0,y0,hx,hy,x0,y0,hx,hy,n32,n32,mc, C(0),C(10),C(0.5),C(1e-20), C(0),C(10),C(0.5),C(1e-20))
    end
    best(f) = (f(); minimum(1e3*CUDA.@elapsed(CUDA.@sync f()) for _ in 1:8))
    t = (best(dep), best(kick))
    foreach(CUDA.unsafe_free!, c); foreach(CUDA.unsafe_free!, d); GC.gc(); CUDA.reclaim()
    return t
end
println("time of all 15 slices through one kernel [ms]")
for N in (1_000_000, 10_000_000, 40_000_000), order in (:scattered, :sorted)
    r = Dict(k => case(N,k...,order) for k in ((Float64,Float64),(Float32,Float32),(Float64,Float32)))
    a, b, m = r[(Float64,Float64)], r[(Float32,Float32)], r[(Float64,Float32)]
    for (j,name) in ((1,"deposit, two planes"),(2,"kick, both beams"))
        @printf("N=%9d %-9s %-20s F64 %8.2f  F32 %8.2f  mixed %8.2f\n", N, order, name, a[j], b[j], m[j])
    end
    flush(stdout)
end
# The price of the reordering: six coordinates of one beam gathered through a permutation, once.
for N in (1_000_000, 10_000_000, 40_000_000), C in (Float64,Float32)
    rng = Xoshiro(2); src = CUDA.rand(C,N); dst = similar(src); perm = CUDA.CuArray(sortperm(rand(rng,Int8(1):Int8(NS),N)))
    f() = for _ in 1:6; dst .= view(src,perm); end
    f(); t = minimum(1e3*CUDA.@elapsed(CUDA.@sync f()) for _ in 1:8)
    @printf("N=%9d reorder one beam %s %8.2f ms\n", N, C, t)
    CUDA.unsafe_free!(src); CUDA.unsafe_free!(dst); CUDA.unsafe_free!(perm); GC.gc(); CUDA.reclaim()
end
