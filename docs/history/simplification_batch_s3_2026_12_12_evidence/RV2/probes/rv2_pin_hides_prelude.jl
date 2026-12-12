# rv2_pin_hides_prelude.jl (reviewer RV2, 2026-12-12): an OCTOPUS_EXTRACT_PRELUDE for test/run_extracted_testsets.jl
# running every column-0 testset of test/suite/rounding_float32.jl. It plants unit F4's own synthetic defect
# (`F4/probes/f4_shorten.jl`): the long straight quadrupole's Float32 compiled type survives one pass, so its row
# ("added: strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8", pinned at 2) derives 1. The question (the brief's
# item 5, "any testset that a red earlier unit would hide"): with one row off its pin, which of the file's testsets
# still judge the other rows. Usage:
#   OCTOPUS_EXTRACT_PRELUDE=<this file> julia --project=. --threads=4 test/run_extracted_testsets.jl <the six titles>
using Octopus
let O = Octopus, T = Float32
    q = compile_runtime(O._cross_backend_in_precision(QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4), T))
    S = typeof(q)
    @eval O _lattice_survives(op::$S, t::Integer) = t >= 2 ? Inf : invoke(_lattice_survives, Tuple{LatticeMagnet,Integer}, op, t)
end
println("# RV2 prelude: the long straight quadrupole's Float32 survival shortened to one pass (F4's synthetic defect)")
