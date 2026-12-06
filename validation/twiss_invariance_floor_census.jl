#=
The (I1) invariance-floor census: every formed dispersion-route graph the tree's Twiss fixtures produce, with
the floor `c_inv eps kappa_route` its acceptance was judged by, so the owner's decision 14 of 2026-12-05
(`_INVARIANCE_RESIDUAL_CAP` from 3 to 1, docs/history/owner_decisions_2026_12_05.md) is taken with the cases it
moves named.

What it measures
----------------
`_route_from_graph` (src/analysis/dispersion_routes.jl) accepts a converged graph `D` when its normalized (I1)
residual is at or below `inv_floor = _ROUTE_INVARIANCE_MULTIPLIER * eps * _kappa_route(M, D, gamma)` and refuses
the graph as `:singular_coefficient` when `inv_floor` reaches `_INVARIANCE_RESIDUAL_CAP` (under the cap 3 such a
floor could not fail; under the cap 1 it admits the zero graph). The normalized residual of the zero graph is `||M_rl||_F / max(1, ||M_rl||_F)`, exactly 1 whenever
`||M_rl||_F >= 1`, so a floor in [1, 3) admitted the zero graph under the cap 3. This driver records, for every
call of `_route_from_graph` the fixtures make, the floor the source computes (recomputed here by the source's own
`_kappa_route` and constants on the same arguments, and checked against the kernel's verdict: a converged row at
or above the running cap must come back `:singular_coefficient` with the cap's detail, every other row must not),
the returned status, the normalized residual and whether the floor admits it. A row is VALID when it is converged
and `normalized <= floor` with no other refusal (status `:none` on a tree whose cap lies above its floor, status
`:singular_coefficient` from the cap otherwise: the column `admits` carries the floor test alone, so the census
reads the same on both trees). The band [1, 3) is the decision's: its valid rows are certified under the cap 3 and
refused by name under the cap 1.

How it records
--------------
A method of `Octopus._route_from_graph` more specific than the source's (float matrices and a float trace) records
and then `invoke`s the source method, and one of `Octopus._analyze_matrix` counts the `analyze` calls, so a
row is labelled by the case that produced it and by its analyze call; a kernel call made outside `analyze` (the
suite's kernel tests drive the routes with synthetic amplifications) has call 0 and is counted apart. The method
is added only in the processes this driver starts; nothing in src/ changes. Case names come from the code that
built the case (fixture names, table ids, testset titles, the script's path and its analyze-call index); none is
typed here.

Families (each case's name carried with its floor):
  identity   the identity contract's fixtures at the route dump's size (200 dense 6x6 maps, 20 dense 4x4 maps, the
             DBA tuple and BeamLine, the detuned FODO, DBA + RF, DBA + RF + crab, the coasting map), its D12 weak
             cavity (the route dump's added fixture) and its 17 silent-diagnostic rows, each through its own analysis
  maps       every row of validation/reference/twiss_benchmark_maps.tsv (the stage 8 benchmark fixtures S0 .. B5,
             bare and task compile, the dense D6/D8 and the coasting F8), `TwissDispersionAnalysis(strict=false)`
             (all five routes); the D8 4x4 maps through their 4x4 block
  contracts  validate(TwissDispersionIdentityContract()) and validate(TwissExternalReferenceContract()), labelled
             by the contract and its analyze-call index (the contracts' own analysis objects)
  scripts    examples/twiss_dispersion_dba_ring.jl, validation/twiss_madx_benchmark.jl, twiss_ptc_benchmark.jl,
             twiss_xsuite_benchmark.jl, madx_translation_ptc.jl (portable, esr, hsr), large_lattice_public_api.jl,
             twiss_dispersion_acceptance_windows.jl (the stage 4a window driver: route kernels on the suite's own
             fixture builders and the false and zero guard graphs),
             bbscl_comparison/octopus_lattice_bbscl.jl (OCT_MODE=optics, CPU), each in its own process with this
             file loaded first (`julia -L`); the translation comparator and the large-lattice run read the ESR and
             HSR sources at the paths the reference TOML records (outside the tree): a script that cannot run is
             reported by name with its exit status, never skipped silently
  suite      every testset of the suite files that reaches a route (`analyze(`, `_dispersion_routes(` or a route
             kernel in its text, found through test/suite_structure.jl's parser), run by
             test/run_extracted_testsets.jl with this file loaded first; the suite's own verdicts are not this
             driver's (the recorder allocates, so an allocation pin may read differently, and its extra method of
             `_analyze_matrix` is what `first(methods(...)).file` finds in one testset; the extracted runner has no
             ForwardDiff or Symbolics and no earlier testset's state): its exit status is printed
The route dump (validation/twiss_dispersion_route_dump.jl) is the identity family's subset with its kappa columns.

How to run (from the repository root; CPU only; the suite family takes the longest)
-----------------------------------------------------------------------------------
    CUDA_VISIBLE_DEVICES= julia --project=. --threads=4 validation/twiss_invariance_floor_census.jl \
        [out=result/twiss_invariance_floor_census] [families=identity,maps,contracts,scripts,suite]
    julia --project=. validation/twiss_invariance_floor_census.jl aggregate=<dir>[,<dir>...]   # re-print a summary
Writes <out>/<family>.tsv and <out>/census.tsv (columns below) and prints, per family, the rows by floor band and
status, every row of the band [1, 3) by name with its floor, and the largest floor below 1 with its name (the
margin of the nearest valid case to the cap 1). Exit status 1 when a recorded floor disagrees with the kernel's
verdict, a script exits non-zero or a family writes no table; 0 otherwise (the suite runner's own failing blocks
are printed, not counted: see the suite family above).
Columns: family, case, call (analyze-call index under the case, 0 = a kernel call outside analyze), input (the
tunes of the analyzed map, or of the kernel's matrix, and the two innermost call sites outside src/), route,
converged, status, floor, normalized, admits (normalized <= floor), kappa_route, gamma, cap (the running
`_INVARIANCE_RESIDUAL_CAP`), band (`below_1`, `band_1_3`, `at_or_above_3`, `nonfinite_graph`).

What it found (2026-12-06, native arm sapphirerapids, the tree before the move, c3b1034, cap 3)
-------------------------------------------------------------------------------------------
12691 route rows, 0 floor/verdict mismatches:
  family                          rows  kernel  below_1  [1, 3)  >= 3  non-finite graph
  identity                        1046       0     1045       0     1  (the D12 weak cavity's projector, floor 78)
  maps                              40       0       40       0     0
  contracts                        535       0      533       0     2
  scripts                         2219    1764     2219       0     0  (DBA example 10, PTC 20, Xsuite 35, MAD-X
                                                                         translation 380, BBSCL 10, acceptance
                                                                         windows 1764; MAD-X benchmark and
                                                                         large lattice 0: coasting maps only)
  suite (43 blocks)               8851    1423     8816       2    32  1
The band [1, 3) holds two rows, both valid (converged, admitted by their floor, certified `:none` under the cap 3):
  projector, floor 1.0630, normalized 9.43e-11: testset "Stage 6: the identity contract passes on the tree with
    pinned metrics, and every negative is red", analyze call 1404, its n5b probe: the F8 coasting map (D7's input)
    perturbed by exp(1e-8 S H) on its `scaling = :none` run, tunes 7.551597e-6, 1.415716e-4, 0.04611945 (the
    perturbation splits the coasting Jordan pair into an elliptic pair beside the 1.42e-4 one); its four other
    routes `:none` with floors at most 1.8e-6; refused by the cap 1 by name (the analysis's verdict, `:failed`
    on this perturbed map, and its primary route, eigenplane, are the same on both trees)
  projector, floor 2.9700: the kernel fixture of the testset "a vacuous (I1) floor is a refusal ..." at 0.99 of the
    cap, which follows the constant (floor 0.99 under the cap 1)
Largest floor below 1: 5.3e-4 inside `analyze` (the polynomial route of a declaring kind's metadata example in the
identity contract's kind sweep, its `closed_orbit = :warn` run, tunes 0 and 3.6e-4: the contract's analyze call 166,
the suite's "Stage 5: every kind that declares the analysis ..." call 33), 1.8e-2 among the window driver's kernel rows, below 1e-8 on every benchmark map and
1.7e-5 on the D12 weak cavity's polynomial route.
On the tree with the cap 1 (same day, same arm) the same families record the same floors with 0 mismatches: the n5b
projector row (floor 1.063) is `:singular_coefficient` with the cap's detail, every row below 1 keeps its status, and
the suite's 8875 rows add the new zero-graph testset's kernel calls (floors 2.0 and 1.01, refused; 0.99, judged). The
suite family's extracted run fails two blocks under the recorder, both outside the census's question: "Analysis
object: constructor rules ..." reads the file of `first(methods(_analyze_matrix))`, which is this driver's method,
and "Particle tunes: ..." needs a helper an earlier block of its file defines.
=#
using Octopus, LinearAlgebra, Printf, Random, Test
const _CENSUS_O = Octopus

# ---------------------------------------------------------------------------------------------------------------
# The recorder (installed in every process that loads this file)

const _CENSUS_ROOT = normpath(joinpath(@__DIR__, ".."))
const _CENSUS_ROWS = NamedTuple[]
const _CENSUS_LABEL = Ref("")        # set by the families this driver iterates; "" = the testset or the family name
const _CENSUS_CALLS = Dict{String,Int}()   # analyze calls per label
const _CENSUS_DEPTH = Ref(0)         # > 0 inside an analyze call
const _CENSUS_CALL = Ref(0)          # the current analyze call's index under its label
const _CENSUS_MISMATCH = Ref(0)      # recomputed floor against the kernel's verdict
const _CENSUS_INPUT = Ref("")        # the current analyze input: its tunes and the call site outside src/
const _CENSUS_FAMILY = Ref(get(ENV, "OCTOPUS_CENSUS_FAMILY", "driver"))

function _census_label()
    isempty(_CENSUS_LABEL[]) || return _CENSUS_LABEL[]
    Test.get_testset_depth() > 0 && return "testset: " * _census_description(Test.get_testset())
    return _CENSUS_FAMILY[]
end
# a `@testset let` is a ContextTestSet, whose title is its parent's
_census_description(ts) = hasproperty(ts, :description) ? string(ts.description) :
                          hasproperty(ts, :parent_ts) ? _census_description(ts.parent_ts) : string(typeof(ts))

function _census_band(floor::Float64, finite_graph::Bool)
    finite_graph || return "nonfinite_graph"
    !isfinite(floor) && return "at_or_above_3"
    floor < 1 && return "below_1"
    floor < 3 && return "band_1_3"
    return "at_or_above_3"
end

function _census_record(route::Symbol, M, D, r, kw)
    Df = Matrix{Float64}(D)
    finite_graph = all(isfinite, Df)
    cc = get(kw, :coefficient_condition, nothing)
    gamma = cc === nothing ? 1.0 : (_CENSUS_O.is_determined(cc) ? _CENSUS_O.determined_value(cc) : 1.0)
    converged = get(kw, :converged, true)
    floor = NaN; kappa = NaN; normalized = NaN
    if finite_graph
        kappa = _CENSUS_O._kappa_route(M, Df, gamma)
        floor = _CENSUS_O._ROUTE_INVARIANCE_MULTIPLIER * eps(Float64) * kappa
        normalized = _CENSUS_O._graph_invariance_residual(M, Df).normalized
        # the kernel's verdict and the recomputed floor must agree: a converged row at or above the running cap is the
        # cap's refusal, no other row is
        capped = converged && (!isfinite(floor) || floor >= _CENSUS_O._INVARIANCE_RESIDUAL_CAP)
        by_cap = r.status === :singular_coefficient &&     # the cap's detail: under the cap 3, then under the cap 1
                 (occursin("the acceptance cannot fail", r.detail) || occursin("admits the zero graph", r.detail))
        capped == by_cap || (_CENSUS_MISMATCH[] += 1)
    end
    label = _census_label()
    push!(_CENSUS_ROWS, (family=_CENSUS_FAMILY[], case=label, call=_CENSUS_DEPTH[] > 0 ? _CENSUS_CALL[] : 0,
                         input=_CENSUS_DEPTH[] > 0 ? _CENSUS_INPUT[] : _census_input(M),
                         route=route, converged=converged, status=r.status, floor=floor, normalized=normalized,
                         admits=finite_graph && normalized <= floor, kappa_route=kappa, gamma=gamma,
                         cap=_CENSUS_O._INVARIANCE_RESIDUAL_CAP, band=_census_band(floor, finite_graph)))
    return nothing
end

# More specific than the source's (Symbol, AbstractMatrix{<:Real}, AbstractMatrix{<:Real}, Real): every route
# hands the kernel Float64 matrices and a Float64 trace; `invoke` runs the source method itself.
@eval _CENSUS_O function _route_from_graph(route::Symbol, M::AbstractMatrix{<:AbstractFloat}, D::AbstractMatrix{<:AbstractFloat},
                                           tau_s::AbstractFloat; kw...)
    r = invoke(_route_from_graph, Tuple{Symbol, AbstractMatrix{<:Real}, AbstractMatrix{<:Real}, Real}, route, M, D, tau_s; kw...)
    Main._census_record(route, M, D, r, kw)
    return r
end
for T in (AbstractFloat, Integer)
    @eval _CENSUS_O function _analyze_matrix(analysis::TwissDispersionAnalysis, M::AbstractMatrix{<:$T}, input::_ANALYSIS_INPUT_T)
        Main._census_enter(M)
        try
            return invoke(_analyze_matrix, Tuple{TwissDispersionAnalysis, AbstractMatrix{<:Real}, _ANALYSIS_INPUT_T}, analysis, M, input)
        finally
            Main._CENSUS_DEPTH[] -= 1
        end
    end
end
# the input's fingerprint: the tunes of its eigenvalues (one per conjugate pair, |angle| / 2 pi, 7 digits) and the
# first stack frame outside the package's src/ (the test line, script line or contract probe that called analyze)
function _census_input(M)
    tunes = try
        t = sort(unique(round.(abs.(angle.(eigvals(Matrix{Float64}(M)))) ./ (2pi); sigdigits=7)))
        join(string.(t), ",")
    catch
        "?"
    end
    src = joinpath(_CENSUS_ROOT, "src")
    sites = String[]
    for fr in stacktrace()
        f = string(fr.file)
        # the repository's own frames outside src/ (a test block the extracted runner names "<file>.jl[<title>]", a
        # script, a contract probe's caller); Base, the stdlibs and this file are skipped; the two innermost are kept
        startswith(f, src) && continue
        occursin("twiss_invariance_floor_census", f) && continue
        (startswith(f, _CENSUS_ROOT) || (occursin(".jl[", f) && !startswith(f, "/"))) || continue
        push!(sites, (occursin(".jl[", f) ? first(split(f, '[')) : replace(f, _CENSUS_ROOT => "")) * ":" * string(fr.line))
        length(sites) == 2 && break
    end
    return "tunes " * tunes * (isempty(sites) ? "" : " at " * join(sites, " < "))
end
function _census_enter(M)
    _CENSUS_INPUT[] = _census_input(M)
    label = _census_label()
    _CENSUS_CALLS[label] = get(_CENSUS_CALLS, label, 0) + 1
    _CENSUS_DEPTH[] += 1
    _CENSUS_CALL[] = _CENSUS_CALLS[label]
    return nothing
end

const _CENSUS_COLUMNS = (:family, :case, :call, :input, :route, :converged, :status, :floor, :normalized, :admits, :kappa_route,
                         :gamma, :cap, :band)
_census_cell(x::Float64) = @sprintf("%.6e", x)
_census_cell(x::Bool) = x ? "1" : "0"
_census_cell(x) = replace(string(x), '\t' => ' ', '\n' => ' ')
function _census_write(path::AbstractString, rows)
    mkpath(dirname(path))
    open(path, "w") do io
        println(io, join(string.(_CENSUS_COLUMNS), '\t'))
        for row in rows
            println(io, join((_census_cell(getfield(row, c)) for c in _CENSUS_COLUMNS), '\t'))
        end
    end
end
function _census_read(path::AbstractString)
    rows = NamedTuple[]
    isfile(path) || return rows
    lines = readlines(path)
    for line in lines[2:end]
        f = split(line, '\t'; keepempty=true)
        length(f) == length(_CENSUS_COLUMNS) - 1 && insert!(f, 4, "")     # a table written before the input column
        length(f) == length(_CENSUS_COLUMNS) || continue
        push!(rows, (family=String(f[1]), case=String(f[2]), call=parse(Int, f[3]), input=String(f[4]), route=Symbol(f[5]),
                     converged=f[6] == "1", status=Symbol(f[7]), floor=parse(Float64, f[8]), normalized=parse(Float64, f[9]),
                     admits=f[10] == "1", kappa_route=parse(Float64, f[11]), gamma=parse(Float64, f[12]), cap=parse(Float64, f[13]),
                     band=String(f[14])))
    end
    return rows
end

# a process that loads this file as a prelude (`julia -L`) writes its rows at exit
if abspath(PROGRAM_FILE) != abspath(@__FILE__) && haskey(ENV, "OCTOPUS_CENSUS_OUT")
    atexit() do
        _census_write(ENV["OCTOPUS_CENSUS_OUT"], _CENSUS_ROWS)
        println(stderr, "census: ", length(_CENSUS_ROWS), " route rows, ", _CENSUS_MISMATCH[], " floor/verdict mismatches -> ",
                ENV["OCTOPUS_CENSUS_OUT"])
        _CENSUS_MISMATCH[] == 0 || println(stderr, "census: MISMATCH between the recomputed floor and the kernel's verdict")
    end
end

# ---------------------------------------------------------------------------------------------------------------
# The families this driver iterates in its own process

function _census_run_case(label, analysis, input)
    _CENSUS_LABEL[] = label
    try
        analyze(analysis, input)
    catch err
        # a diagnostic row may throw by design (D11's closed orbit); its rows up to the throw are kept
        println("  (", label, ": ", typeof(err), ")")
    finally
        _CENSUS_LABEL[] = ""
    end
end

function _census_family_identity()
    c = TwissDispersionIdentityContract(dense_maps=200, dense_maps_4d=20)
    for f in _CENSUS_O._identity_contract_fixtures(c)
        _census_run_case(f.name, f.analysis, f.input)
    end
    # the route dump's added fixture, built as validation/twiss_dispersion_route_dump.jl builds it
    co = _CENSUS_O._identity_contract_coasting(c.seed)
    Mc = _CENSUS_O._identity_contract_mcal(zeros(4), co.eta)
    weak = Mc * _CENSUS_O._identity_contract_blockdiag(co.A4, [1.0 0.7; -1e-6 1 - 0.7e-6]) * _CENSUS_O._symplectic_inverse(Mc)
    _census_run_case("D12 weak cavity (M[6,5] = -1e-6 folded, shear 0.7)",
                     TwissDispersionAnalysis(strict=false, emittances=c.emittances, dispersion_routes=_CENSUS_O.DISPERSION_ROUTES), weak)
    for d in _CENSUS_O._identity_contract_diagnostics(c)
        _census_run_case(d.name, d.analysis, d.input)
    end
end

function _census_family_maps()
    path = joinpath(@__DIR__, "reference", "twiss_benchmark_maps.tsv")
    tab = _CENSUS_O._extref_read_wide(path)
    a = TwissDispersionAnalysis(strict=false)
    for row in tab.rows
        M = _CENSUS_O._extref_matrix(row, "m")
        startswith(row["id"], "D8") && (M = M[1:4, 1:4])
        _census_run_case("maps $(row["id"]) $(row["compile"])", a, M)
    end
end

function _census_family_contracts()
    for c in (TwissDispersionIdentityContract(), TwissExternalReferenceContract())
        _CENSUS_LABEL[] = string(nameof(typeof(c)))
        try
            res = validate(c)
            println("  ", nameof(typeof(c)), ": passed = ", res.passed)
        finally
            _CENSUS_LABEL[] = ""
        end
    end
end

# ---------------------------------------------------------------------------------------------------------------
# The families run in their own processes, this file loaded first

function _census_subprocess(family, out, args::Vector{String}; env=Dict{String,String}())
    tsv = joinpath(out, family * ".tsv")
    log = joinpath(out, family * ".log")
    rm(tsv; force=true)
    cmd = `$(Base.julia_cmd()) --project=$(_CENSUS_ROOT) --threads=4 -L $(abspath(@__FILE__)) $args`
    e = merge(Dict(k => v for (k, v) in ENV), env, Dict("OCTOPUS_CENSUS_OUT" => tsv, "OCTOPUS_CENSUS_FAMILY" => family))
    # one handle for both streams: a file name given twice is opened twice and the two writers clobber each other
    t = @elapsed ok = open(io -> success(pipeline(setenv(Cmd(cmd; dir=_CENSUS_ROOT), e); stdout=io, stderr=io)), log, "w")
    # the subprocess's own floor/verdict check, printed by its atexit hook
    m = match(r"census: \d+ route rows, (\d+) floor/verdict mismatches", read(log, String))
    m === nothing || (_CENSUS_MISMATCH[] += parse(Int, m.captures[1]))
    println("  ", family, ": exit ", ok ? 0 : 1, " in ", round(t; sigdigits=4), " s, ", m === nothing ? "NO census line" :
            m.match, ", log ", log)
    return (rows=_census_read(tsv), ok=ok && m !== nothing, ran=isfile(tsv))
end

function _census_family_scripts(out)
    rows = NamedTuple[]; failed = String[]
    scratch = joinpath(out, "scripts_scratch"); mkpath(scratch)
    esr = "/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"   # the reference TOML's recorded source paths
    runs = Any[("example DBA ring", ["examples/twiss_dispersion_dba_ring.jl"], Dict{String,String}()),
               ("MAD-X benchmark", ["validation/twiss_madx_benchmark.jl"], Dict{String,String}()),
               ("PTC benchmark", ["validation/twiss_ptc_benchmark.jl"], Dict{String,String}()),
               ("Xsuite benchmark", ["validation/twiss_xsuite_benchmark.jl"], Dict{String,String}()),
               ("MAD-X translation PTC", ["validation/madx_translation_ptc.jl", "kinds=portable,esr,hsr", "output=" * joinpath(scratch, "madx_translation_ptc.toml")], Dict{String,String}()),
               ("large lattice public API", ["validation/large_lattice_public_api.jl", "output=" * joinpath(scratch, "large_lattice_public_api")], Dict{String,String}()),
               ("acceptance windows", ["validation/twiss_dispersion_acceptance_windows.jl",
                                        joinpath("validation", "reference", "twiss_oracle_maps.tsv"),
                                        joinpath("validation", "reference", "twiss_oracle_reference.tsv"),
                                        joinpath(scratch, "twiss_dispersion_acceptance_windows.md")], Dict{String,String}()),
               ("BBSCL lattice optics", ["validation/bbscl_comparison/octopus_lattice_bbscl.jl"],
                Dict("OCT_MODE" => "optics", "OCT_GPU" => "0", "OCT_OPTICS" => joinpath(scratch, "bbscl_lattice_optics.txt")))]
    for (name, args, env) in runs
        r = _census_subprocess("scripts: " * name, out, args; env=env)
        append!(rows, r.rows)
        r.ok || push!(failed, name)
    end
    isfile(esr) || println("  note: the ESR/HSR inputs of the large-lattice runs are outside the tree (", esr, ")")
    return rows, failed
end

const _CENSUS_SUITE_NEEDLES = ("analyze(", "_dispersion_routes(", "_route_from_graph(", "_eigenplane_route(", "_polynomial_route(",
                               "_projector_route(", "_newton_route(", "_fixed_point_route(")

function _census_family_suite(out)
    files = filter(f -> endswith(f, ".jl"), readdir(joinpath(_CENSUS_ROOT, "test", "suite")))
    titles = String[]
    for f in sort(files)
        text = read(joinpath(_CENSUS_ROOT, "test", "suite", f), String)
        lines = split(text, '\n'; keepempty=true)
        for u in suite_units(text; filename=f)
            u.kind in (:testset, :gated) || continue
            body = join(lines[u.first:u.last], '\n')
            any(n -> occursin(n, body), _CENSUS_SUITE_NEEDLES) && push!(titles, u.name)
        end
    end
    println("  suite: ", length(titles), " blocks reach a route")
    r = _census_subprocess("suite", out, vcat(["test/run_extracted_testsets.jl"], titles))
    # the runner's failing blocks are reported, not counted against the census: under the recorder two blocks fail for
    # reasons outside its question (see the header); a suite run that wrote no table or no census line is a failure
    r.ok || println("  suite: the extracted runner exited non-zero; its log names the failing blocks (see the header)")
    return r.rows, (r.ran && !isempty(r.rows)) ? String[] : ["suite (no census table written)"]
end

# ---------------------------------------------------------------------------------------------------------------
# The summary

function _census_summary(rows)
    println("\n=== census: ", length(rows), " route rows; the cap the rows were recorded under: ",
            join(string.(sort(unique(r.cap for r in rows))), ", "), " (this process: ", _CENSUS_O._INVARIANCE_RESIDUAL_CAP,
            "), c_inv = ", _CENSUS_O._ROUTE_INVARIANCE_MULTIPLIER, " ===")
    @printf("%-34s %7s %7s %9s %9s %9s %9s\n", "family", "rows", "kernel", "below_1", "band_1_3", ">=3", "nonfin")
    for fam in unique(r.family for r in rows)
        fr = [r for r in rows if r.family == fam]
        @printf("%-34s %7d %7d %9d %9d %9d %9d\n", fam, length(fr), count(r -> r.call == 0, fr),
                count(r -> r.band == "below_1", fr), count(r -> r.band == "band_1_3", fr),
                count(r -> r.band == "at_or_above_3", fr), count(r -> r.band == "nonfinite_graph", fr))
    end
    band = [r for r in rows if r.band == "band_1_3"]
    valid(r) = r.converged && r.admits && r.status in (:none, :singular_coefficient)
    println("\nrows with a floor in [1, 3): ", length(band), " (", count(r -> r.call > 0, band), " inside analyze, ",
            count(r -> r.call == 0, band), " kernel calls); valid (converged, admitted by the floor, no other refusal): ",
            count(valid, band), " (", count(r -> valid(r) && r.call > 0, band), " inside analyze)")
    for r in sort(band; by=r -> (r.family, r.case, r.call, string(r.route)))
        @printf("  %-9s %-11s floor %.4f  normalized %.3e  status %-20s %s | %s | analyze call %d | %s\n",
                valid(r) ? "VALID" : "not-valid", r.route, r.floor, r.normalized, r.status, r.family, r.case, r.call, r.input)
    end
    println("\nlargest floor below 1 per family (the margin of the nearest case to the cap 1; inside analyze, else kernel calls):")
    for fam in unique(r.family for r in rows)
        fr = [r for r in rows if r.family == fam && r.band == "below_1" && r.call > 0]
        isempty(fr) && (fr = [r for r in rows if r.family == fam && r.band == "below_1"])
        isempty(fr) && continue
        m = argmax(r -> r.floor, fr)
        @printf("  %-34s %.3e (%s, %s, analyze call %d, %s, status %s; valid rows below 1: %d)\n", fam, m.floor, m.case, m.route,
                m.call, m.input, m.status, count(valid, fr))
    end
    return (band=band, valid=filter(valid, band))
end

function _census_main(args)
    opts = Dict(String(split(a, '='; limit=2)[1]) => String(split(a, '='; limit=2)[2]) for a in args)
    out = abspath(get(opts, "out", joinpath(_CENSUS_ROOT, "result", "twiss_invariance_floor_census")))
    fams = split(get(opts, "families", "identity,maps,contracts,scripts,suite"), ',')
    if haskey(opts, "aggregate")
        # the summary of tables an earlier run wrote (one directory or several, comma separated): every <family>.tsv
        rows = NamedTuple[]
        for dir in split(opts["aggregate"], ','), f in sort(readdir(dir; join=true))
            (endswith(f, ".tsv") && basename(f) != "census.tsv") || continue
            r = _census_read(f)
            isempty(r) && println("  ", basename(f), ": no route row (every analyzed map coasting, or no 6x6 map)")
            append!(rows, r)
        end
        _census_summary(rows)
        return 0
    end
    mkpath(out)
    println("census: out ", out, ", families ", join(fams, ","), ", cap ", _CENSUS_O._INVARIANCE_RESIDUAL_CAP, ", host ", Sys.CPU_NAME,
            ", arm ", get(ENV, "OPENBLAS_CORETYPE", "native"))
    rows = NamedTuple[]; failed = String[]
    for (fam, f) in (("identity", _census_family_identity), ("maps", _census_family_maps), ("contracts", _census_family_contracts))
        fam in fams || continue
        _CENSUS_FAMILY[] = fam
        n0 = length(_CENSUS_ROWS)
        t = @elapsed try
            f()
        catch err
            push!(failed, fam); println("  ", fam, " FAILED: ", sprint(showerror, err))
        end
        println("  ", fam, ": ", length(_CENSUS_ROWS) - n0, " route rows in ", round(t; digits=1), " s")
        _census_write(joinpath(out, fam * ".tsv"), _CENSUS_ROWS[n0+1:end])
    end
    append!(rows, _CENSUS_ROWS)
    if "scripts" in fams
        r, f = _census_family_scripts(out); append!(rows, r); append!(failed, f)
    end
    if "suite" in fams
        r, f = _census_family_suite(out); append!(rows, r); append!(failed, f)
    end
    _census_write(joinpath(out, "census.tsv"), rows)
    s = _census_summary(rows)
    println("\nfloor/verdict mismatches (this process and the subprocesses' census lines): ", _CENSUS_MISMATCH[])
    isempty(failed) || println("families or scripts that did not run green: ", join(failed, "; "))
    return _CENSUS_MISMATCH[] == 0 && isempty(failed) ? 0 : 1
end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    include(joinpath(_CENSUS_ROOT, "test", "suite_structure.jl"))   # the suite family's parser (test/suite_structure.jl)
    exit(_census_main(ARGS))
end
