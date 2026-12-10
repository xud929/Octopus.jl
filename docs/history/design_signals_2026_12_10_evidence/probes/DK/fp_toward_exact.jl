# DK: every fingerprint array that moved, base (fp_base) and new (fp_new), against the 256-bit evaluation of the same
# case on the fingerprint's own beam and turns (the map is the same in exact arithmetic: dk_same_map.jl), in ulps of
# each coordinate's scale. Usage: julia --project=. fp_toward_exact.jl <fp_base> <fp_new>
const BASEDIR, NEWDIR = "/tmp/claude-octopus-s9b/DK/fp_base", "/tmp/claude-octopus-s9b/DK/fp_new"
let src = read(joinpath(pwd(), "validation", "lattice_magnet_fingerprint.jl"), String)   # cases, initial, LINE, NP, TURNS
    include_string(Main, src[1:first(findfirst("mode = isempty(ARGS)", src)) - 1])
end
setprecision(BigFloat, 256)
function loadbin(dir, backend, T, name)
    raw = reinterpret(T, read(joinpath(dir, "$(backend)_$(T)", name * ".bin")))
    [raw[(k - 1) * NP + 1:k * NP] for k in 1:6]
end
function bigref(T, names, turns)
    cT = Dict(cases(T));
    ops = Tuple(compile_runtime(O._cross_backend_in_precision(cT[n](), BigFloat)) for n in names)
    init = initial(T)
    out = [Vector{BigFloat}(undef, NP) for _ in 1:6]
    for i in 1:NP
        v = Tuple(BigFloat(init[k][i]) for k in 1:6)
        for _ in 1:turns, op in ops
            v = op(v...)
        end
        for k in 1:6; out[k][i] = v[k]; end
    end
    out
end
function far(arr, ref, T)
    s = String[]
    for (k, nm) in enumerate(NAMES)
        fin = [i for i in 1:NP if isfinite(arr[k][i]) && isfinite(ref[k][i])]
        sc = maximum(i -> abs(Float64(ref[k][i])), fin)
        d = maximum(i -> abs(BigFloat(arr[k][i]) - ref[k][i]), fin)
        push!(s, "$(nm) $(round(Float64(d / BigFloat(eps(T(sc)))); sigdigits=3))")
    end
    join(s, " ")
end
for T in (Float64, Float32)
    for (name, names, turns) in (("sbend_dk_nst4_o2", ("sbend_dk_nst4_o2",), TURNS), ("sbend_dk_nst1_o4", ("sbend_dk_nst1_o4",), TURNS),
                                 ("sbend_dk_fringe_faces", ("sbend_dk_fringe_faces",), TURNS), ("whole_line", LINE, 1))
        ref = bigref(T, names, turns)
        for backend in ("CPUThreadsBackend", "CUDABackend")
            println(rpad(name, 24), rpad(string(T), 8), rpad(backend, 18), "base: ", far(loadbin(BASEDIR, backend, T, name), ref, T))
            println(rpad("", 50), "new:  ", far(loadbin(NEWDIR, backend, T, name), ref, T)); flush(stdout)
        end
    end
end
