# rv3_pitch_ratio.jl (reviewer RV3, 2026-12-13): below the pitched frame's CPU-against-CUDA threshold (a pitch sine of
# 2^-14 = 6.1e-5), would X alone hold the pitched magnets? Per instance the largest ratio d / (C_A(P) max(envX, 1)) on
# the pitched cause's coordinates (x, px, py, z) and on the rest, the rounding reader at witness=true (envX on every
# declared coordinate), CPU arm, N particles, every turn up to the survival turns, and each coordinate's own worst
# ratio; pitch 0 (the magnet unpitched, offset
# 1e-12 so that it is a misaligned element too) beside the pitched ones. Magnets: quadrupoles 0.4 m k1 0.8 and 2 m k1
# 2.5, sextupoles 0.25 m k2 6 and 1 m k2 20, an octupole 0.3 m k3 300; pitched in x and in y.
# Usage: julia --project=<tree> --threads=4 rv3_pitch_ratio.jl <Float64|Float32> <N> <pitch> [<pitch> ...]
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
pitches = parse.(Float64, ARGS[3:end])
println("# pkgdir ", pkgdir(Octopus), "; ", T, " N ", N, ", CPU arm, threads ", Threads.nthreads())
mags = (("quadrupole 0.4 m k1 0.8", kw -> QuadrupoleSpec(; L=0.4, k1=0.8, nst=2, kw...)),
        ("quadrupole 2 m k1 2.5", kw -> QuadrupoleSpec(; L=2.0, k1=2.5, nst=8, kw...)),
        ("sextupole 0.25 m k2 6", kw -> SextupoleSpec(; L=0.25, k2=6.0, nst=2, kw...)),
        ("sextupole 1 m k2 20", kw -> SextupoleSpec(; L=1.0, k2=20.0, nst=4, kw...)),
        ("octupole 0.3 m k3 300", kw -> OctupoleSpec(; L=0.3, k3=300.0, nst=2, kw...)))
for (name, mk) in mags, p in pitches, ax in (:x_pitch, :y_pitch)
    p == 0 && ax === :y_pitch && continue
    spec = p == 0 ? mk((; x_offset=1.0e-12)) : mk(NamedTuple{(ax,)}((p,)))
    el = O._cross_backend_in_precision(spec, T)
    turns = O._rounding_survival_turns(el)
    turns < 1 && (println(name, " ", ax, " ", p, ": survives no pass"); continue)
    r = with_logger(NullLogger()) do
        O._rounding_read("$(name) $(ax) $(p)", el, T; turns=turns, arms=:cpu, n=N, witness=true)
    end
    wp = 0.0; wpc = :none; wo = 0.0; woc = :none
    per = Dict{Symbol,Float64}()
    for row in r.rows
        isnan(row.d_cpu) && continue
        per[row.c] = max(get(per, row.c, 0.0), row.d_cpu / (row.C_A * max(isnan(row.envX) ? 1.0 : row.envX, 1.0)))
    end
    for row in r.rows
        isnan(row.d_cpu) && continue
        ratio = row.d_cpu / (row.C_A * max(isnan(row.envX) ? 1.0 : row.envX, 1.0))
        if row.c in (:x, :px, :py, :z)
            ratio > wp && (wp = ratio; wpc = row.c)
        else
            ratio > wo && (wo = ratio; woc = row.c)
        end
    end
    @printf("%-24s %-8s %-8g declared %-40s x/px/py/z worst ratio %6.3f (%s); y/pz %6.3f (%s)\n", name, ax, p,
            r.declared === nothing ? "none" : first(join((k.regime for k in O._declared_causes(r.declared)), " || "), 40),
            wp, wpc, wo, woc)
    println("    per coordinate: ", join((@sprintf("%s %.3f", c, get(per, c, 0.0)) for c in O._COORDINATE_NAMES), ", "))
    flush(stdout)
end
