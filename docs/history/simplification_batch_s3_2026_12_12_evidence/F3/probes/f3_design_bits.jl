# Unit F3 (2026-12-12), lead RV-10: MPFR's constant caches after `using Octopus` (cold on the base, warmed by
# `__init__` with the fix), and every design the compile forms in 256 bits, bitwise the same either way. In a fresh
# process: the four caches' precisions read right after the load (MPFR's `__gmpfr_cache_const_*` objects, the first
# field of each `mpfr_t`, 0 while empty), then 96 magnets compiled on one task and the same 96 compiled again by eight
# tasks after the memos are emptied (the designs formed concurrently, as U6's eight-task test forms them), each
# design memo's entries listed by key and hashed over their bits (`reinterpret` of every number). The serial and the
# eight-task digests are equal, and equal across trees. Run from the repository root of each tree:
#   numactl --cpunodebind=1 --membind=1 jl-F3 --project=<tree> --threads=8 f3_design_bits.jl
using Octopus, SHA
const O = Octopus
const H = Libc.Libdl.dlopen(Base.MPFR.libmpfr)
cacheprec(n) = unsafe_load(Ptr{Clong}(Libc.Libdl.dlsym(H, Symbol("__gmpfr_cache_const_", n))))
caches() = join(("$(n)=$(cacheprec(n))" for n in ("pi", "log2", "euler", "catalan")), " ")
println("# tree $(pkgdir(Octopus)), threads $(Threads.nthreads()); MPFR caches after the load: ", caches())

magnets = Any[]
for a in (0.05, 0.1234, 0.4, 0.8, 1.2, 1.5), order in (2, 4), T in (Float64, Float32)
    push!(magnets, O._cross_backend_in_precision(SBendSpec(L=1.0, angle=a, k1=0.3, nst=3, integrator_order=order), T))
    push!(magnets, O._cross_backend_in_precision(SBendSpec(L=1.0, angle=a, nst=2, integrator_order=order, bend_model=:drift_kick), T))
    push!(magnets, O._cross_backend_in_precision(SBendSpec(L=0.7, angle=a, k1=-0.2, nst=4, integrator_order=order, bend_model=:drift_kick), T))
    push!(magnets, O._cross_backend_in_precision(SBendSpec(L=1.3, angle=a, k1=0.1, nst=1, integrator_order=order), T))
end
bits(x::Number) = x isa Complex ? (bits(real(x)), bits(imag(x))) : reinterpret(Unsigned, x)
bits(x::Union{Tuple,NamedTuple}) = map(bits, Tuple(x))
bits(::Nothing) = nothing
function digest(memo)
    entries = lock(memo.lock) do
        sort!([(repr(k), repr(bits(v))) for (k, v) in memo.table]; by=first)
    end
    return length(entries), bytes2hex(sha256(join((k * "=>" * v for (k, v) in entries), "\n")))[1:16]
end
reset!() = foreach(O._design_memo_reset!, (O._DESIGN_MEMO, O._DK_SURVIVAL_DESIGNS, O._DK_SURVIVAL_MEMO))
reset!()
t1 = @elapsed foreach(m -> compile_runtime(m), magnets)
serial = (digest(O._DESIGN_MEMO), digest(O._DK_SURVIVAL_DESIGNS))
println("serial, one task ($(round(t1; digits=2)) s): design memo $(serial[1]), survival designs $(serial[2]); caches ", caches())
reset!()
t8 = @elapsed fetch.([Threads.@spawn foreach(m -> compile_runtime(m), magnets[i:8:end]) for i in 1:8])
eight = (digest(O._DESIGN_MEMO), digest(O._DK_SURVIVAL_DESIGNS))
println("eight tasks ($(round(t8; digits=2)) s): design memo $(eight[1]), survival designs $(eight[2]); caches ", caches())
println(serial == eight ? "the eight-task designs are the serial ones, bitwise" : "THE EIGHT-TASK DESIGNS DIFFER FROM THE SERIAL ONES")
