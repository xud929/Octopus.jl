# s_fmt.jl (unit S, 2026-12-13; the third session's small observation (7)): the rounding reader's number printing
# (`_rounding_fmt`) on the values its testset reads, and the CHECK sentence of one verified reference (where F1's
# 1.2999999999999999e-73 was printed: the 512-bit gap). Usage: julia --project=. s_fmt.jl
using Octopus, Logging
const O = Octopus
for v in (1.3e-73, 1.2999999999999999e-73, 1.1e-73, 1024.0, 68.8123, 0.00456, 1.07f0, 2.5e7, 64, NaN, -Inf, 0.0, -0.0123)
    println(rpad(repr(v), 26), " => ", O._rounding_fmt(v))
end
r = with_logger(NullLogger()) do
    O._rounding_read("class point: drift", O._cross_backend_in_precision(O._example_measurement_point(:drift), Float64), Float64; turns=1)
end
println("CHECK ", r.reference_check)
