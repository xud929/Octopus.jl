# rv3_row_coords.jl (reviewer RV3, 2026-12-13): the rows of the instance set whose labels match a regex, read by the
# rounding reader with witness=true (envX on every coordinate) at the row's turns, the suite's 400 particles unless N is
# given, CUDA as the host has it (the row's arms): per row and coordinate the worst distance from the 256-bit result over
# the arms and turns (ulps of the coordinate's scale), the bound X would apply undeclared (C_A(P) max(envX, 1), at the
# same turn) and the bound the row's declaration applies instead (or "-"). How much room a declaration's coordinate
# list gives the rows it covers. Usage: julia --project=<tree> --threads=4 rv3_row_coords.jl <Float64|Float32> <N> <regex>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
rx = Regex(ARGS[3])
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
all_labels = [r.label for r in with_logger(() -> O._rounding_instances(T), NullLogger())]
labels = filter(l -> occursin(rx, l), all_labels)
rows = with_logger(() -> O._rounding_instances(T; labels=labels), NullLogger())
println("# pkgdir ", pkgdir(Octopus), "; ", T, " N ", N, ", CUDA ", cuda === nothing ? "inactive" : "active", ": ", length(rows),
        " of ", length(all_labels), " rows match ", repr(ARGS[3]))
println("# per coordinate: d = worst distance from exact over arms and turns (ulps of its scale) / X's undeclared bound ",
        "C_A(P) max(envX, 1) at that turn / the declared bound (- none)")
for r in rows
    rd = with_logger(NullLogger()) do
        O._rounding_read(r.label, r.element, T; turns=max(r.turns, 1), arms=r.arms, cuda=cuda, n=N,
                         runtime_label=r.runtime_label, witness=true)
    end
    dec = rd.declared
    cells = String[]
    for c in O._COORDINATE_NAMES
        wd = 0.0; wb = NaN
        for row in rd.rows
            row.c == c || continue
            v = max(isnan(row.d_cpu) ? 0.0 : row.d_cpu, isnan(row.d_cuda) ? 0.0 : row.d_cuda)
            if v >= wd
                wd = v; wb = row.C_A * max(isnan(row.envX) ? 1.0 : row.envX, 1.0)
            end
        end
        db = dec !== nothing && c in dec.coordinates ? O._declared_exact(dec, T, c) : nothing
        push!(cells, @sprintf("%s %.3g/%.3g/%s", c, wd, wb, db === nothing ? "-" : string(db)))
    end
    @printf("%-95s %d turns %s: %s\n", first(r.label, 95), r.turns, dec === nothing ? "undeclared" : "declared",
            join(cells, "  "))
    flush(stdout)
end
