# Unit F6 (2026-12-12), PROBE ONLY: the prelude of the red run against the Float32-in-Float32 alternative
# (OCTOPUS_EXTRACT_PRELUDE for test/run_extracted_testsets.jl): Octopus's Float32 method replaced by src/'s N = 40
# generic body evaluated in Float32 (unit U3's "native" variant, f6_variants.jl's `f6_native`).
include(joinpath(@__DIR__, "f6_variants.jl"))
f6_install_w!(:(Main.f6_native))
println("prelude: faddeeva_w_upper_reim(::Float32, ::Float32) is the N = 40 body evaluated in Float32")
