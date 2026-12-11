# U6 probe: the DBA ring at 1.2 rad per bend, its bends drift-kick at the nst the warning names (3) and at 4, against
# `:exact`, 1000 turns, the class point's 400 particles (lattices.jl's helpers); the tree with the change.
include(joinpath(@__DIR__, "lattices_lib.jl"))
println("== DBA h = 1.2 at the named remedy")
report("DBA h = 1.2 (angle 1.2 per bend)", (m, nst) -> dba(1.2, m, nst), (3, 4))
