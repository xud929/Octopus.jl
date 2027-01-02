using Octopus, ForwardDiff
const D = ForwardDiff
function need(ok, what)
    ok || (println("NOT VERIFIED: ", what); exit(1))
    println("ok  ", what)
end
const Q = (.003, .002, -.0001, -.0003, .035, .002)
const H = 2.0^-18
refused(f) = try f(); nothing catch e; e end
