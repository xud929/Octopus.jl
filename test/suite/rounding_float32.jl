# The rounding reader in Float32 (docs/design/rounding_simplification.md, sections 1, 2, 4.1, 5 and 10): every Float32
# instance of `_rounding_instances` judged by `_rounding_read` (determinism, G, X with C_A(P) against the reference
# whose parameters are rounded through Float32, the untouched check, the declared classes) and the declarations'
# tripwires in Float32. A worker of its own beside rounding_float64.jl, which holds the reader's own red witnesses.
# CUDA active: the CUDA arm runs on every row but the `:cpu` ones; on a host with no GPU (CI) the CPU halves run and the
# CUDA halves skip loudly. Built by the batch's unit U1a.

@testset "The rounding reader judges every Float32 instance of the set: G, X with C_A(P), the untouched check and the declared classes (the rounding simplification batch, unit U1a)" begin
    rounding_suite_judge(Float32)
end

@testset "The declared classes in Float32: each reached inside and outside its guard, its rows open, its witness beyond C_A(P) max(envX, 1) (the rounding simplification batch, unit U1a)" begin
    rounding_suite_declarations(Float32)
end
