# h_explore.jl (unit H, 2026-12-13; lead RV3-18): the device code of each variant of h_variants.jl, read before any
# timing. For each variant, installed over the running Octopus (one process, each install a newer world):
#   (1) host: bitwise against the tree's evaluation (the base's source, kept as a copy below before any install) on
#       2e5 random points of |z| < 1.6 (both sides of |z| = 1) and 2e5 of [0, 8] x [0, 8];
#   (2) the strong beam's real CUDA kernel (F6's elliptic 110 x 12 um beam, 1 slice, 1e4 particles: the kernel
#       `cuda_track_gaussian_strong_beam_kernel!` the cost probe times), compiled in the newest world: its registers and
#       its PTX and SASS instruction counts (the physics is inlined into this kernel: its PTX holds every fma.rn.f64);
#       the full PTX and SASS saved under the result directory named by ARGS[1];
#   (3) the elliptic kick's px after 10 turns hashed (as W's probe), to show which evaluation ran.
# Usage: run_logged.sh <log> --threads=4 h_explore.jl <bulk output dir> [variant names; default all]
using Octopus, Printf, Random
const O = Octopus
const CU = O.CUDA
include(joinpath(@__DIR__, "h_variants.jl"))
const BULK = ARGS[1]
mkpath(BULK)
# the tree's function, as a separate copy for the host comparison
@inline function tree_w(zr::Float64, zi::Float64)
    x = abs(zr); y = zi
    if y > 7 || (x > 6 && (y > 1 || (x > 8 && y > 1e-10) || x > 28))
        return O._faddeeva_w_cf_reim(zr, y)
    end
    fma(x, x, y * y) < O.FADDEEVA_W64_SERIES_R2 && return O._faddeeva_w_series_reim(zr, zi)
    L = O.FADDEEVA_WEIDEMAN_L
    denr = L + zi; deni = -zr
    zrZ, ziZ = O._cdiv_reim(L - zi, zr, denr, deni)
    pr = 0.0; pim = 0.0
    for c in O.FADDEEVA_WEIDEMAN_COEFFS
        pr, pim = fma(pr, zrZ, fma(-pim, ziZ, c)), fma(pr, ziZ, pim * zrZ)
    end
    den2r, den2i = O._cmul_reim(denr, deni, denr, deni)
    tr, ti = O._cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = O._cdiv_reim(O.FADDEEVA_WEIDEMAN_INVSQRTPI, 0.0, denr, deni)
    return tr + ir, ti + ii
end
rng = Random.Xoshiro(20261213)
const PTS = vcat([(r * cos(t), r * sin(t)) for (r, t) in ((1.6 * sqrt(rand(rng)), pi * rand(rng)) for _ in 1:200_000)],
                 [(8 * rand(rng), 8 * rand(rng)) for _ in 1:200_000],
                 [(0.0, 0.0), (-0.0, 0.0), (0.0, 0.49), (-0.0, 0.49), (0.5, 0.0), (-0.5, 0.0), (0.0, 0.999999), (1.0, 0.0)])
elliptic() = GaussianStrongBeamSpec(; ns=1, sigz=0.01, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
    beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))
function beam(N, sx, sy)
    r = Random.Xoshiro(20261213)
    Phase6DRep(sx .* randn(r, N), 1.0e-5 .* randn(r, N), sy .* randn(r, N), 1.0e-5 .* randn(r, N),
               0.01 .* randn(r, N), 1.0e-4 .* randn(r, N))
end
counts(s, pats) = join((@sprintf("%s %d", p, count(p, s)) for p in pats), ", ")
function explore(name)
    same = count(p -> O.faddeeva_w_upper_reim(p...) === tree_w(p...), PTS)
    @printf("[%s] (1) host against the tree: bitwise at %d of %d points\n", name, same, length(PTS))
    op = compile_runtime(elliptic())
    base = beam(10_000, 110.0e-6, 12.0e-6)
    rep = Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...)
    kernel, args, _ = O._cuda_strong_beam_kernel(rep, op, 10)
    tt = Tuple{map(a -> Core.Typeof(CU.cudaconvert(a)), args)...}
    ptx = sprint(io -> CU.code_ptx(io, O.cuda_track_gaussian_strong_beam_kernel!, tt; kernel=true))
    sass = sprint(io -> CU.code_sass(io, O.cuda_track_gaussian_strong_beam_kernel!, tt; kernel=true))
    write(joinpath(BULK, "explore_$(name).ptx"), ptx)
    write(joinpath(BULK, "explore_$(name).sass"), sass)
    @printf("[%s] (2) the strong beam's kernel: %d registers; PTX %d lines: %s\n", name, CU.registers(kernel),
            count(==('\n'), ptx), counts(ptx, ("fma.rn.f64", "mul.rn.f64", "mul.f64", "selp.f64", "selp.b64", "selp.b32",
                                               "ld.global", "ld.const", "ld.local", "bra.uni", "@%p", ".func", "call")))
    @printf("[%s]     SASS %d lines: %s\n", name, count(==('\n'), sass),
            counts(sass, ("DFMA", "DMUL", "DADD", "SEL ", "FSEL", "BSSY", "BSYNC", "BRA", "LDG", "LDC", "LDL", "STL", "WARPSYNC")))
    rep2 = Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...)
    track!(rep2, (op,), 10; policy=CUDAExecutionPolicy())
    @printf("[%s] (3) px hash after 10 turns: %016x\n", name,
            foldl((h, v) -> hash(reinterpret(UInt64, v), h), Array(rep2.px); init=UInt64(0)))
    flush(stdout)
end
for name in (isempty(ARGS[2:end]) ? ("tree", "weid", "a", "a_lead", "b", "c", "p", "pc") : ARGS[2:end])
    install_variant(name)
    Base.invokelatest(explore, name)
end
