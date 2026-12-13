# rv3_pitch_exact.jl (reviewer RV3, 2026-12-13): unit D's widened pitched-frame exact bound (8192 -> 32768, constant in
# the pitch, while its CPU-against-CUDA bound scales with the quantum ulp(sin pitch)) read against what pitched magnets
# read across the pitch: a 0.4 m quadrupole, a 0.25 m sextupole and a 1 m sector bend of 0.1 rad, pitched 1e-6 to just
# under 10 mrad, and (D's finding "in Float32 the pitched frame is declared on offset-only curved frames because of a
# spurious pitch sine") offset-only magnets, straight and curved. The rounding reader (`_rounding_read`, witness=true,
# CPU arm, every turn up to the survival turns, N particles): per instance the frame's pitch sine, the declaration's
# causes, and per coordinate the worst distance from exact (ulps of its scale) against the bound the reader applies (the
# declared exact bound, or "X" for C_A max(envX, 1)).
# Usage: julia --project=<tree> --threads=4 rv3_pitch_exact.jl <Float64|Float32> <N> [dense <pitch> ...]
# With `dense`, the given pitches on a wider set of magnets (quadrupoles 0.4 m k1 0.8 and 2 m k1 2.5, sextupoles 0.25 m
# k2 6 and 1 m k2 20, an octupole 0.3 m k3 300, the 1 m sector bend), in x and in y, and no offset-only rows.
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
println("# pkgdir ", pkgdir(Octopus), "; ", T, " N ", N, ", CPU arm, threads ", Threads.nthreads())
edge = 1.0e-2 * (1 - 1.0e-4)
cases = Tuple{String,Any}[]
dense = length(ARGS) >= 3 && ARGS[3] == "dense"
if dense
    for p in parse.(Float64, ARGS[4:end]), (ax, kw) in (("x", :x_pitch), ("y", :y_pitch))
        push!(cases, ("quadrupole 0.4 m $(ax)_pitch $(p)", QuadrupoleSpec(; L=0.4, k1=0.8, nst=2, kw => p)))
        push!(cases, ("quadrupole 2 m k1 2.5 $(ax)_pitch $(p)", QuadrupoleSpec(; L=2.0, k1=2.5, nst=8, kw => p)))
        push!(cases, ("sextupole 0.25 m $(ax)_pitch $(p)", SextupoleSpec(; L=0.25, k2=6.0, nst=2, kw => p)))
        push!(cases, ("sextupole 1 m k2 20 $(ax)_pitch $(p)", SextupoleSpec(; L=1.0, k2=20.0, nst=4, kw => p)))
        push!(cases, ("octupole 0.3 m k3 300 $(ax)_pitch $(p)", OctupoleSpec(; L=0.3, k3=300.0, nst=2, kw => p)))
        push!(cases, ("sbend 1 m 0.1 rad $(ax)_pitch $(p)", SBendSpec(; L=1.0, angle=0.1, nst=4, kw => p)))
    end
end
for p in (dense ? () : (1.0e-6, 1.0e-5, 1.0e-4, 1.0e-3, edge))
    push!(cases, ("quadrupole 0.4 m x_pitch $(p)", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, x_pitch=p)))
    push!(cases, ("sextupole 0.25 m y_pitch $(p)", SextupoleSpec(L=0.25, k2=6.0, nst=2, y_pitch=p)))
    push!(cases, ("sbend 1 m 0.1 rad x_pitch $(p)", SBendSpec(L=1.0, angle=0.1, nst=4, x_pitch=p)))
end
for o in (dense ? () : (1.0e-5, 1.0e-4))
    push!(cases, ("quadrupole 0.4 m x_offset $(o)", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, x_offset=o)))
    push!(cases, ("sbend 1 m 0.1 rad x_offset $(o)", SBendSpec(L=1.0, angle=0.1, nst=4, x_offset=o)))
    push!(cases, ("sbend 3 m 0.3 rad x_offset $(o)", SBendSpec(L=3.0, angle=0.3, nst=8, x_offset=o)))
end
for (label, spec) in cases
    el = O._cross_backend_in_precision(spec, T)
    op = only(O._rounding_compiled_ops(el))
    ps = try
        Float64(O._frame_pitch_sine(op))
    catch
        NaN
    end
    turns = O._rounding_survival_turns(el)
    turns < 1 && (println(label, ": survives no pass"); continue)
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, T; turns=turns, arms=:cpu, n=N, witness=true)
    end
    dec = r.declared
    cells = String[]
    for c in O._COORDINATE_NAMES
        wd = 0.0; wb = NaN
        for row in r.rows
            row.c == c || continue
            v = isnan(row.d_cpu) ? 0.0 : row.d_cpu
            v >= wd && (wd = v; wb = row.C_A * max(isnan(row.envX) ? 1.0 : row.envX, 1.0))
        end
        db = dec !== nothing && c in dec.coordinates ? O._declared_exact(dec, T, c) : nothing
        push!(cells, @sprintf("%s %.3g/%s", c, wd, db === nothing ? @sprintf("X %.3g", wb) : string(db)))
    end
    @printf("%-36s pitch sine %-9.3g %d turns; %s\n    %s; %d violations\n", label, ps, turns,
            dec === nothing ? "undeclared" : "declared: " * join((k.regime for k in O._declared_causes(dec)), " || "),
            join(cells, "  "), length(r.violations))
    flush(stdout)
end
