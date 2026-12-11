# U0, C4: the survival check of the note's section 6.3 measured on FX1's grids (tree 65d772b; CPU only; no timing claim).
# `lattice_survives(op, turns)` as the note defines it: five probe particles (on axis; x = +-1e-4; y = +-8e-5, the point
# beam's amplitudes, `_contract_default_initial_rep`) through the element's own `track_particle` for `turns` passes; the
# largest |px|, |py|, |h x|, |h y| over the passes, Inf when one is lost (non-finite). Read per grid instance at 1, 2 and
# 3 passes beside the ground truth: the point's first 2000 particles in Float64 and Float32 alive after each of 3 turns
# (the drift-kick body), and the `:exact` twin's (the same magnet, its kick's dipole moved into the exact map, b0 = K0,
# FX1's `exactspec`) beam and probe quantity, the control.
# Grids: FX1's two per order (`survgrid.jl`/lib.jl: L 1, angle 0.01..1.4 per pass, nst 1..8, k1 -3..3, K0 = kfac h with
# kfac 0.5..1.5 and 0.95..1.05: 11 x 6 x 9 x 13 = 7722 per order). Output TSV: U0_OUT (bulk, result/).
# Then the same quantities on every single lattice-magnet instance of the census list (U0_PART=instances).
using Octopus, Printf, Logging
const O = Octopus
quiet(f) = with_logger(f, NullLogger())
const PART = get(ENV, "U0_PART", "grids")
const NP = 2000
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
alive_count(rep, n) = (a = coordinate_arrays(rep); count(i -> all(k -> isfinite(a[k][i]), 1:6), 1:n))
function survival(op, n, T, turns)
    rep = O._contract_default_initial_rep(n, T)
    out = Int[]
    for t in 1:turns
        track!(rep, (op,), 1; policy=CPUThreadsExecutionPolicy())
        push!(out, alive_count(rep, n))
    end
    return out
end
compile(spec, T) = quiet(() -> compile_runtime(O._cross_backend_in_precision(spec, T)))
dkspec(; angle, nst, k1=0.0, kfac=1.0, order=2, L=1.0) = begin
    h = angle / L
    MultipoleSpec(L=L, h=h, kn=(k1 == 0 ? (kfac * h,) : (kfac * h, k1)), nst=nst, integrator_order=order)
end
exactspec(; angle, nst, k1=0.0, kfac=1.0, order=2, L=1.0) = begin
    h = angle / L
    MultipoleSpec(L=L, h=h, b0=kfac * h, kn=(k1 == 0 ? () : (0.0, k1)), nst=nst, integrator_order=order)
end
fmtv(v) = join((isinf(x) ? "inf" : @sprintf("%.4g", x) for x in v), ",")

function run_grids()
    out = get(ENV, "U0_OUT", "/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U0/c4_grids.tsv")
    io = open(out, "w")
    println(io, "# U0_PART=grids jl-U0 u0_survival.jl (tree 65d772b), CPU, $(NP) particles, threads $(Threads.nthreads())")
    println(io, join(["order", "angle", "nst", "k1", "kfac", "route", "alive64", "alive32", "exact_alive64", "q", "q32", "q_exact", "dep3"], '\t'))
    t0 = time(); n = 0
    for order in (2, 4), angle in (0.01, 0.03, 0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2, 1.4), nst in (1, 2, 3, 4, 6, 8),
        k1 in (-3.0, -2.0, -1.0, -0.3, 0.0, 0.3, 1.0, 2.0, 3.0), kfac in (0.5, 0.6, 0.8, 0.95, 0.99, 0.999, 1.0, 1.001, 1.01, 1.05, 1.2, 1.4, 1.5)
        spec = dkspec(angle=angle, nst=nst, k1=k1, kfac=kfac, order=order)
        op = try compile(spec, Float64) catch e; println(io, join(Any[order, angle, nst, k1, kfac, "COMPILE FAILED: " * first(sprint(showerror, e), 100)], '\t')); continue end
        op32 = try compile(spec, Float32) catch; nothing end
        ex = try compile(exactspec(angle=angle, nst=nst, k1=k1, kfac=kfac, order=order), Float64) catch; nothing end
        a64 = survival(op, NP, Float64, 3)
        a32 = op32 === nothing ? [-1, -1, -1] : survival(op32, NP, Float32, 3)
        e64 = ex === nothing ? [-1, -1, -1] : survival(ex, NP, Float64, 3)
        q = lattice_survives_series(op, 3)
        q32 = op32 === nothing ? [NaN, NaN, NaN] : lattice_survives_series(op32, 3)
        qe = ex === nothing ? [NaN, NaN, NaN] : lattice_survives_series(ex, 3)
        dep = try O._dk_design_departure(op, 3) catch; NaN end
        println(io, join(Any[order, angle, nst, k1, kfac, typeof(op).parameters[9], join(a64, ","), join(a32, ","), join(e64, ","),
                             fmtv(q), fmtv(q32), fmtv(qe), dep], '\t'))
        n += 1
        n % 500 == 0 && (flush(io); println(@sprintf("%d grid instances, %.0f s", n, time() - t0)); flush(stdout))
    end
    close(io)
    println(@sprintf("C4 grids DONE: %d instances in %.0f s", n, time() - t0))
end
PART == "grids" && run_grids()
