# the survival check's function, read from u0_survival.jl (tree 65d772b)
const PROBES = ((0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (1.0e-4, 0.0, 0.0, 0.0, 0.0, 0.0), (-1.0e-4, 0.0, 0.0, 0.0, 0.0, 0.0),
                (0.0, 0.0, 8.0e-5, 0.0, 0.0, 0.0), (0.0, 0.0, -8.0e-5, 0.0, 0.0, 0.0))
"""The note's `_lattice_survives(op, turns)` (section 6.3), per pass count 1..turns: the running largest |px|, |py|,
|h x|, |h y| over the five probes and the passes, Inf from the pass where one is lost."""
function lattice_survives_series(op, turns)
    T = typeof(real(op.L))
    h = Float64(real(op.h))
    out = zeros(turns)
    for v0 in PROBES
        v = T.(v0)
        worst = 0.0
        for t in 1:turns
            v = O.track_particle(op.method, op, v...)
            if any(x -> !isfinite(x), v)
                for u in t:turns
                    out[u] = Inf
                end
                break
            end
            worst = max(worst, abs(Float64(v[2])), abs(Float64(v[4])), abs(h * Float64(v[1])), abs(h * Float64(v[3])))
            out[t] = max(out[t], worst)
        end
    end
    # the running maximum over probes is per pass count; make it monotone in the pass count
    for t in 2:turns
        out[t] = max(out[t], out[t - 1])
    end
    return out
end
