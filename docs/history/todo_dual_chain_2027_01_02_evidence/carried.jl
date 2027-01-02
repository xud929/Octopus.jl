# A seed upstream with a large cancelled partial, then a station with a small real one (lead U2-R1).
using Octopus, ForwardDiff
const FD, F = ForwardDiff, 394e6
const U = (0.003, 0.002, -0.0001, -0.0003, 0.0, 0.002)
acc(a, phi; g=3.0) = ThinAcceleratingCavitySpec(F; strength=a, gamma0=g, phase=phi)
ring(g, T) = ThinRFCavitySpec(F; strength=0.02, gamma0=g, phase=0.2, numeric_type=T)
gamma1(spec) = compile_runtime(spec).gamma1
function pz(line)
    r = Phase6DRep(map(v -> [promote_type(map(numeric_type, line)...)(v)], U)...)
    execute!(TrackingTask(line), r)
    return only(r.pz)
end
function line(t, r, follow)
    T = typeof(t)
    a = acc(0.01, 2pi*F*t)
    b = acc(0.01*(1 + r*t), 0.0; g=gamma1(a))
    g = gamma1(b)
    return (a, b, ring(follow ? g : ForwardDiff.value(g), T))
end
for r in (0.1, 0.2, 0.3, 10.0)
    t = FD.Dual(0.0, 1.0)
    exact = FD.partials(pz(line(t, r, true)))[1]
    plain = try string(FD.partials(pz(line(t, r, false)))[1]) catch e; occursin("derivatives differ", sprint(showerror, e)) ? "refused" : rethrow() end
    # The derivative in the phase of the first station is zero at z = 0 and zero length, so it can stay fixed here.
    second(x) = acc(0.01*(1 + r*x), 0.0; g=gamma1(acc(0.01, 0.0)))
    numeric(x) = pz((acc(0.01, 0.0), second(x), ring(gamma1(second(x)), Float64)))
    h = 2.0^-10
    println("r = $r  follows the exit $exact  difference quotient $((numeric(h) - numeric(-h))/2h)  plain next energy $plain")
end
