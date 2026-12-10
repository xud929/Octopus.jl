# DK: PTCConsistencyContract on the tree of the active project: pass, and every sbend/drift-kick case's deviation.
using Octopus
r = validate(PTCConsistencyContract())
println("passed=", r.passed, " ", r.message)
for k in sort!(collect(keys(r.metrics)); by=string)
    startswith(string(k), "dev_") && println(rpad(string(k), 40), r.metrics[k])
end
