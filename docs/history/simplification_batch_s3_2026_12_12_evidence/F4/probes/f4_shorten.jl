# numactl --cpunodebind=1 --membind=1 jl-F4 --project=<tree> --threads=4 f4_shorten.jl (unit F4, 2026-12-12; lead
# RV-14): a synthetic defect that shortens one magnet's survival by one pass, the same on every tree: a method of
# `_lattice_survives` added for the long straight quadrupole's compiled type alone (Inf from pass 2 on, the general
# method below), then that row built alone through `labels=`, both precisions. The base derives turns 1 for the row
# pinned nowhere and builds green; a tree that pins the row's turns refuses the build by name.
using Octopus, Logging
const O = Octopus
println("# tree $(pkgdir(Octopus)), threads $(Threads.nthreads())")
label = "added: strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8"
for T in (Float64, Float32)
    q = compile_runtime(O._cross_backend_in_precision(QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4), T))
    before = only(with_logger(() -> O._rounding_instances(T; labels=[label]), NullLogger())).turns
    S = typeof(q)
    @eval O _lattice_survives(op::$S, t::Integer) = t >= 2 ? Inf : invoke(_lattice_survives, Tuple{LatticeMagnet,Integer}, op, t)
    println("$(T): the row's turns before the defect $(before); the defect: ", Base.invokelatest(O._lattice_survives, q, 2), " at pass 2, ",
            Base.invokelatest(O._lattice_survives, q, 1), " at pass 1 (a top-level loop runs in the world it started in: every call after the method through invokelatest)")
    try
        r = only(with_logger(() -> Base.invokelatest(O._rounding_instances, T; labels=[label]), NullLogger()))
        println("$(T): BUILT GREEN with the defect, the row's turns $(r.turns) (moved silently from $(before))")
    catch err
        println("$(T): REFUSED by name: ", first(sprint(showerror, err), 600))
    end
    Base.delete_method(which(O._lattice_survives, (S, Int)))
end
