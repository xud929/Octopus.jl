# s_solenoid_split.jl (unit S, 2026-12-13; the third review pass's lead RV3-17): a defect planted in the plain straight
# solenoid's kernel (an @eval in this process only: px and py of `_solenoid_map` scaled by 1 + 1000 eps(T), about 1000
# ulps of their |value| per pass) read by the rounding reader (CPU arm, 3 turns, 400 particles) on a long solenoid inside
# the pi band (L 2 at 3.14 rad per step, |ks| 3.14) and on the band's short witness (L 0.1 at pi, |ks| 62.8): the
# declaration each reaches, its exact bound in T, green or RED. One bound of 16384 for the band lets the long magnet's
# defect pass; the split on |ks| bounds it by 2048. Usage: julia --project=. s_solenoid_split.jl
using Octopus, Logging
const O = Octopus
@eval O function track_particle(::Symplectic6DMap, elem::Solenoid{M,T,0,false}, x, px, y, py, z, pz) where {M,T}
    xn, pxn, yn, pyn, zn, pzn = _solenoid_map(elem.ks, elem.L, x, px, y, py, z, pz)
    f = 1 + 1000 * eps(typeof(pxn))
    return xn, pxn * f, yn, pyn * f, zn, pzn
end
rows = (("long: L 2, 3.14 rad per step (|ks| 3.14)", SolenoidSpec(L=2.0, ks=3.14)),
        ("short: L 0.1 at pi per step (|ks| 62.8)", SolenoidSpec(L=0.1, ks=2 * 3.1416 / 0.1)))
for T in (Float64, Float32), (label, spec) in rows
    el = O._cross_backend_in_precision(spec, T)
    r = with_logger(NullLogger()) do
        Base.invokelatest(O._rounding_read, label, el, T; turns=3, arms=:cpu, n=400)
    end
    d = r.declared
    k = T === Float64 ? 1 : 2
    println(rpad(string(T), 8), rpad(label, 46), isempty(r.violations) ? "green" : "RED ($(length(r.violations)))",
            "; declared: ", d === nothing ? "none" : "bound $(d.exact_bound[k]): $(d.regime)",
            isempty(r.violations) ? "" : "; first: " * first(first(r.violations), 200))
end
