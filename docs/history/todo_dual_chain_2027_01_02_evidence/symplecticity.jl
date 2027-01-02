using Octopus
report = validate(SymplecticityContract())
println("symplecticity passed: ", report.passed)
for (k, v) in pairs(report.metrics)
    occursin(r"cavity|max"i, string(k)) && println(k, " = ", v)
end
