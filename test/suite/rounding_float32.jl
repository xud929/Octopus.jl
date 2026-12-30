# The rounding reader in Float32 (docs/design/rounding_simplification.md, sections 1, 2, 4.1, 5 and 10): every Float32
# instance of `_rounding_instances` judged by `_rounding_read` (determinism, G, X with C_A(P) against the reference
# whose parameters are rounded through Float32, the untouched check, the declared classes) and the declarations'
# tripwires in Float32. A worker of its own beside rounding_float64.jl, which holds the reader's own red witnesses.
# CUDA active: the CUDA arm runs on every row but the `:cpu` ones; on a host with no GPU (CI) the CPU halves run and the
# CUDA halves skip loudly. Built by the batch's unit U1a; unit U1b moved unit U2's no-route tripwire and widening
# testset in here (their Float32 halves; the Float64 halves are in rounding_float64.jl).

@testset "The rounding reader judges every Float32 instance of the set: G, X with C_A(P), the untouched check and the declared classes (the rounding simplification batch, unit U1a)" begin
    rounding_suite_judge(Float32)
end

@testset "The declared classes in Float32: each reached inside and outside its guard, its rows open, its witness beyond C_A(P) max(envX, 1) (the rounding simplification batch, unit U1a)" begin
    rounding_suite_declarations(Float32)
end

@testset "The pitched frame in Float32: its momenta declared from a pitch sine of 2^-15, a binade under where their B begins, z declared by none (its faces' offset formed from small quantities); below, X reads a planted defect the base's bound at any pitch let pass (review lead RV3-20; the rounding simplification batch's fourth session, unit P; the faces' offset session, unit F)" begin
    rounding_suite_pitched_frame(Float32)
end

@testset "The 256-bit reference rounds every stored parameter through T before it widens, in Float32 (the owner's question 11; the rounding simplification batch, unit U2; moved here by unit U1b)" begin
    rounding_suite_widening(Float32)
end

@testset "Every Float32 instance has a 256-bit route or declares why (_no_exact_route, both ways; the rounding simplification batch, unit U2; moved here by unit U1b)" begin
    rounding_suite_routes(Float32)
end

@testset "The Float32 instance set is one set in every build: every row alone, a few named together and a second whole build equal to it, the drawing rows' stream ids fixed, an unknown label refused by name (the rounding simplification batch, unit U1b; every row and the stream ids, unit F4 of the third session)" begin
    rounding_suite_labels(Float32)
end

@testset "The Float32 instance set's turns are pinned: each row's derived turns equal its stated ones, a magnet surviving one pass less or more red by name (the rounding simplification batch's third session, unit F4)" begin
    rounding_suite_turns(Float32)
end

@testset "Survival search, placed line and empty reference in Float32" begin
    rounding_suite_survival(Float32)
end
