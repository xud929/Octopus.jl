# Inventory the load-time RNG check independently from the shard-header check.
include(joinpath(pwd(), "test", "suite_structure.jl"))
include(joinpath(pwd(), "test", "parallel_driver.jl"))
for s in ("x = rand()", "x::Float64 = rand()", "const x::Float64 = rand()", "f()::Float64 = rand()")
    println(s, " escapes=", length(pw_rng_escapes(Dict("e.jl" => suite_units(s; filename="e.jl")))))
end
println("Unique process facts: ", allunique(first, pw_process_facts()))
