# beyond_witness.jl (unit W, 2026-12-13): the documented limit's witness (`_rounding_declaration_beyond_rows`, the wide strong beam) read as the
# declarations testset reads it (the suite's N, both arms when CUDA is active), each coordinate's worst d / (C_A max(envX, 1)).
using Octopus, Logging, Printf
const O = Octopus
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
for T in (Float64, Float32), b in O._rounding_declaration_beyond_rows(T)
    occursin("wide strong beam", b.label) || continue
    rb = with_logger(NullLogger()) do
        O._rounding_read(b.label, b.element, T; turns=b.turns, arms=b.arms, cuda=cuda)
    end
    @printf("%s %s: turns %d arms %s verified %s, %d violations\n", T, b.label, b.turns, b.arms, rb.verified, length(rb.violations))
    foreach(v -> println("   ", first(v, 400)), rb.violations)
    for c in O._COORDINATE_NAMES
        w = maximum((max(isnan(r.d_cpu) ? 0.0 : r.d_cpu, isnan(r.d_cuda) ? 0.0 : r.d_cuda) / (r.C_A * max(isnan(r.envX) ? 1.0 : r.envX, 1.0)) for r in rb.rows if r.c == c); init=0.0)
        @printf("   %s ratio %.3f\n", c, w)
    end
end
