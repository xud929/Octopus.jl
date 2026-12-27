# Run the archived U7 lattice grids A, A' and B before changing the study.
p = joinpath(pwd(),"docs/history/simplification_batch_s2_2026_12_11_evidence/U7/probes/lattices2.jl")
include_string(Main, first(split(read(p,String), "println(\"== C.")),p)
