# U7 probe (2026-12-11): on every order-2 instance the implementation warns on (grids.jl's impl column, warns = 1),
# how far off the axis the `:exact` twin carries the probe while "keeping" it (R1's rule keeps a particle up to 1 m):
# the twin's maximum |x| and |y| over the passes it keeps the probe (100), and its one-pass horizontal and vertical
# cos mu on the axis. A twin that keeps the probe only on an orbit tens of centimetres off the axis keeps it outside
# every vacuum chamber: the warning's claim ("the :exact model keeps it") then holds under R1's rule only.
# run (sharded): SHARD=i NSHARDS=n jl-U7 --project=. twinamp.jl <bulk>/grids/grids_*.tsv > <bulk>/twinamp/twinamp_i.tsv
include(joinpath(@__DIR__, "lib.jl"))
const SHARD = parse(Int, get(ENV, "SHARD", "0"))
const NSHARDS = parse(Int, get(ENV, "NSHARDS", "1"))
include(joinpath(@__DIR__, "grid_instances.jl"))
warned = Set{Tuple{String,String}}()
for path in ARGS, line in eachline(path)
    startswith(line, "grid\t") && continue
    f = split(line, '\t')
    length(f) >= 11 || continue
    split(f[11], ',')[2] == "1" && push!(warned, (String(f[1]), String(f[3])))
end
SHARD == 0 && println(stderr, "warned instances ", length(warned))
function cosmu(op)
    d = 1.0e-7
    J = zeros(4, 4)
    for j in 1:4
        vp = zeros(6); vm = zeros(6); vp[j] = d; vm[j] = -d
        a = pass(op, Tuple(vp)); b = pass(op, Tuple(vm))
        for i in 1:4
            J[i, j] = (a[i] - b[i]) / (2d)
        end
    end
    return (J[1, 1] + J[2, 2]) / 2, (J[3, 3] + J[4, 4]) / 2
end
function twinmax(op, n)
    v = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
    mx = 0.0; my = 0.0
    for k in 1:n
        v = pass(op, v)
        (all(isfinite, v) && abs(v[1]) <= 1 && abs(v[3]) <= 1) || return (k, mx, my)
        mx = max(mx, abs(v[1])); my = max(my, abs(v[3]))
    end
    return (0, mx, my)
end
println("grid\tlabel\ttwin_lost\ttwin_max_x\ttwin_max_y\ttwin_cosmu_x\ttwin_cosmu_y\tdk_cosmu_x\tdk_cosmu_y")
i = 0
for (g, order, label, spec, twin) in instances
    (g, label) in warned || continue
    global i += 1
    (i - 1) % NSHARDS == SHARD || continue
    op = bare(build(spec)); tw = bare(build(twin))
    k, mx, my = twinmax(tw, 100)
    ct = cosmu(tw); cd = cosmu(op)
    @printf("%s\t%s\t%d\t%.4g\t%.4g\t%.6f\t%.6f\t%.6f\t%.6f\n", g, label, k, mx, my, ct..., cd...)
    flush(stdout)
end
