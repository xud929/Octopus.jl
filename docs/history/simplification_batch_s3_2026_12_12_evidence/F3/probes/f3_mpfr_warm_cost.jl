# Unit F3 (2026-12-12), lead RV-10: the cost of warming MPFR's constant caches in a fresh process, the body of
# `Octopus._warm_mpfr_constant_caches(bits)` (src/contracts/Contracts.jl) copied here so that no Octopus load precedes
# it (the caches start cold: MPFR's cached precision of each constant read from its `__gmpfr_cache_const_*` object, the
# first field of its `mpfr_t`, 0 while empty). Each configuration in a fresh process:
#   jl-F3 --startup-file=no f3_mpfr_warm_cost.jl <bits>
# prints the four caches' precisions before and after, the warm call's time (first call: compilation included, then
# the caches freed with mpfr_free_cache and warmed again: the cost alone), and the time of a second warm call (caches
# already that wide).
const LIB = Base.MPFR.libmpfr
const HANDLE = Libc.Libdl.dlopen(LIB)
cacheprec(name) = unsafe_load(Ptr{Clong}(Libc.Libdl.dlsym(HANDLE, name)))
caches() = join(("$(n)=$(cacheprec(Symbol("__gmpfr_cache_const_", n)))" for n in ("pi", "log2", "euler", "catalan")), " ")
function warm(bits)
    setprecision(BigFloat, bits) do
        BigFloat(pi); BigFloat(MathConstants.eulergamma); BigFloat(MathConstants.catalan)
        exp(BigFloat(1)); log(BigFloat(3)); expm1(BigFloat(1) / 3)
    end
    return nothing
end
bits = parse(Int, ARGS[1])
println("# julia $(VERSION), MPFR $(Base.MPFR.version()), bits $(bits)")
println("before: ", caches())
t1 = @elapsed warm(bits)
println("after the first call (compilation included): ", caches(), "; ", round(1e3 * t1; digits=2), " ms")
ccall((:mpfr_free_cache, LIB), Cvoid, ())
println("after mpfr_free_cache: ", caches())
t2 = @elapsed warm(bits)
println("after a warm from cold (compiled): ", caches(), "; ", round(1e3 * t2; digits=2), " ms")
t3 = @elapsed warm(bits)
println("a second call (caches already that wide): ", round(1e3 * t3; digits=3), " ms")
