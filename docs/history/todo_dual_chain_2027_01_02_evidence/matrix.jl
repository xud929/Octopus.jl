# Checks the matrix names for this change class, on the CPU.
using Octopus
v = validate_element_metadata()
@assert v.passed
println("element metadata passed, errors ", length(v.errors))
for s in (:thin_rf_cavity, :thin_accelerating_cavity, :rf_cavity, :crab_cavity)
    for query in (s, element_meta(s).friendly_constructor)
        help = sprint(io -> element_help(io, query))
        @assert occursin("Element kind: :$s", help) && occursin("Construction:", help)
    end
    println("element_help ", s, " by kind and constructor")
end
path = tempname()
write_registry_snapshot(path)
println("registry snapshot unchanged: ", read(path, String) == read(joinpath(pkgdir(Octopus), "docs", "registry_snapshot.md"), String))
