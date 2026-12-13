# a prelude for test/run_extracted_testsets.jl: elements_tracking.jl's file-level `let` block defining the near-round
# testset's quadrature (its `global const`s, which the runner's resolution does not pick up)
using LinearAlgebra
let n = 96
    beta = [k / sqrt(4k^2 - 1) for k in 1:(n - 1)]
    quadrature = eigen(SymTridiagonal(zeros(n), beta))
    global const TRANSITION_NODES = (quadrature.values .+ 1) ./ 2
    global const TRANSITION_WEIGHTS = quadrature.vectors[1, :] .^ 2
end
