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
floor could not fail; under the cap 1 it admits the zero graph); `_zero_graph_admitted` is the one predicate the
kernel refuses by and this driver's verdict check calls (plan step 5b measured a sub-cap rule and shipped none: the
predicate is the cap). The normalized residual of the zero graph is `||M_rl||_F / max(1, ||M_rl||_F)`, exactly 1 whenever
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
  suite      the testsets `_CENSUS_SUITE_TITLES` lists BY TITLE, each resolved through test/suite_structure.jl's
             parser to exactly one block, and checked against the parser's enumeration of the blocks that CALL
             `analyze`, `_dispersion_routes` or a route kernel (a renamed, new or removed block stops the census by
             name before anything runs; until plan step 5b the blocks were chosen by text needles), run by
             test/run_extracted_testsets.jl with this file loaded first; the suite's own verdicts are not this
             driver's (the recorder allocates, so an allocation pin may read differently, and its extra method of
             `_analyze_matrix` is what `first(methods(...)).file` finds in one testset; the extracted runner has no
             ForwardDiff and no earlier testset's state): the blocks it fails are named, those on
             `_CENSUS_SUITE_KNOWN_FAILURES` reported with their reason, any other a failure of the family
The route dump (validation/twiss_dispersion_route_dump.jl) is the identity family's subset with its kappa columns.

How to run (from the repository root; CPU only; the suite family takes the longest)
-----------------------------------------------------------------------------------
    CUDA_VISIBLE_DEVICES= julia --project=. --threads=4 validation/twiss_invariance_floor_census.jl \
        [out=result/twiss_invariance_floor_census] [families=identity,maps,contracts,scripts,suite]
    julia --project=. validation/twiss_invariance_floor_census.jl aggregate=<dir>[,<dir>...]   # re-print a summary
Writes <out>/<family>.tsv and <out>/census.tsv (columns below) and prints, per family, the rows by floor band and
status, every row of the band [1, 3) by name with its floor, and the largest floor below 1 with its name (the
margin of the nearest valid case to the cap 1). Exit status 1 when a recorded floor disagrees with the kernel's
verdict, a script exits non-zero, a family writes no table or the suite runner fails a block not on
`_CENSUS_SUITE_KNOWN_FAILURES`; 0 otherwise.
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
Plan step 6 (2026-12-07, native arm, the batch's unit QA tree over f726c0c, cap 1): with the contract-driven block "4b-B
registry, description, snapshot lines, the real validate" selected (the owner's answer 11) and the stated-error
testset of the owner's answer 1 added, 13035 route rows, 0 floor/verdict mismatches: identity 1046, maps 40, contracts
535, scripts 2219 (the same counts as above), suite 47 blocks, 9195 rows of which 1429 kernel calls (the 4b-B block 97
rows, largest floor 3.4e-7; the stated-error testset 168). Five rows in [1, 3), all refused by the cap by name: the n5b
projector (1.063) and four kernel fixtures (2.0, 1.01, 1.01 and the stated-error testset's 1.0). Largest floor below 1
inside analyze 5.3e-4 (unchanged); the same two blocks fail under the recorder, both known.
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
        # the kernel's verdict and the recomputed floor must agree: a converged row the source's own predicate refuses
        # (`_zero_graph_admitted`: the cap) is the refusal, no other row is
        capped = converged && _CENSUS_O._zero_graph_admitted(M, floor).refused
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

# The suite family's population, BY TITLE (review lead R1-9 of plan step 4, closed in plan step 5b): each title is
# resolved through test/suite_structure.jl's parser to exactly one column-0 block, as the extracted runner that runs
# them resolves it. Until plan step 5b the blocks were chosen by text needles (`analyze(` and the route kernels'
# names with a parenthesis), which a rename, a call through a binding, or a word in a string could move without a
# word said. The tripwire is the parser's own enumeration: every block whose expression CALLS a route
# (`_CENSUS_ROUTE_CALLEES`, bare, module-qualified or broadcast) must be listed, and every listed block must still
# call one, so a renamed, new, removed or duplicated block stops the census by name before anything runs (shown
# red on a synthetic renamed block, plan step 5b's record). On 93ecfd4 the list equals both the old needle selection
# and the parser's call enumeration: 44 blocks (45 since the plan step 5b review's regression block).
# A block can also reach a route only through a contract's `validate` (review lead R1-9 of plan step 4: "4b-B
# registry, description, snapshot lines, the real validate", 97 route rows, largest floor 3.4e-7), which the call
# enumeration cannot see. Plan step 6 (the owner's answer 11 of 2026-12-07) lists that block by title with its entry
# on `_CENSUS_CONTRACT_DRIVEN`, and the parser now enumerates those blocks too: a block that calls `validate` and
# constructs a ROUTE-REACHING contract, the contract types of the src/contracts files whose code names a route
# callee (`_census_route_contracts`, derived: today TwissDispersionIdentityContract, TwissExternalReferenceContract
# and AnalysisOptionEffectivenessContract, which hands `analyze` to its probe as a value; no other src/ file outside
# src/analysis calls `analyze`). Every such block has an entry, selected or not (with the reason), so a dropped
# title, a stale entry or a new contract-driven block stops the census by name, and the suite's gate testset "The
# Twiss census's suite selection names every block ..." fails where the census would.
const _CENSUS_ROUTE_CALLEES = (:analyze, :_dispersion_routes, :_route_from_graph, :_eigenplane_route, :_polynomial_route,
                               :_projector_route, :_newton_route, :_fixed_point_route)
const _CENSUS_SUITE_TITLES = (
    # analysis_twiss.jl
    "Ring integration compares matched dipoles and separates beam loss from periodic optics",
    "Ring integration refuses a changing cavity through either placement wrapper",
    "4b-B contract plumbing through an injected run: metrics count, every negative is red",
    "Stage 5: every kind that declares the analysis analyzes its own example, or refuses it for the documented reason",
    "Stage 6: the identity contract passes on the tree with pinned metrics, and every negative is red",
    "LinearOptics: the shared optics object feeds every consumer by one flattening rule",
    "Owner items 1, 4, 5 (2026-11-21, design D11-D13): form 2 through the point, the untyped LumpedRadSpec promotes, :auto is form 1",
    "Mode clusters: a capped-chord tie merges the smallest gap first, so an isolated pair is not absorbed by a repeated one (fix batch 3 N, F-195)",
    "Dispersion routes: vocabulary pin and the dense elliptic maps (all five routes, agreement, cubic roots, labels)",
    "Dispersion routes: the (I1) cap is 1, so a floor that admits the zero graph certifies nothing (owner decision 14, 2026-12-05)",
    "Dispersion routes: maps with zero, roundoff or suppressed dispersion keep every route certified below the cap",
    "Dispersion routes: a certified graph states the error its (I1) floor admits, below the cap and at the zero graph (owner's answer 1, 2026-12-07)",
    "Dispersion routes: the stated error is the Newton-Kantorovich bound of the quadratic (I1) residual, unavailable where its condition fails (plan step 6, review lead R1-6)",
    "Dispersion routes: the a-posteriori error beside the guarantee, the error of h, the coasting eta's error, and :error_not_bounded (plan step 7, the owner's answers 10 and 11)",
    "Dispersion routes: the prescribed-h maps (every direct route returns the triple; h negative included)",
    "Dispersion routes: repeated betatron and the defective spectator (design row 3: the dispersion is unique)",
    "Dispersion routes: a Krein quartet contributes no trace, the projector route is blocked with the cluster's reason (stage 9, U5-2-3)",
    "Stage 9 audit: conditions beyond Float64, non-finite graphs and scaling quotients",
    "Dispersion routes: coasting maps, the weak cavity, and the DBA cell at delta = +-1e-4",
    "Dispersion routes: singular projection, isotropic graph, degeneracy rejection (theory 13.7, E9)",
    "Dispersion routes: non-definite longitudinal clusters (E9): indefinite, unit-eigenvalue, hyperbolic",
    "Dispersion routes: the trial-011 crab map against its analytic eta_+",
    "Dispersion routes: linear-map line versus matrix, and the DBA cell with RF and a thin crab cavity",
    "Dispersion routes: route selection, newton_max_iterations READ, rho_M1 READ, scaling (E13)",
    "Dispersion routes: an unconverged iterate is :not_invariant whatever the (I1) floor says (M1, 2026-09-13)",
    "Dispersion routes: argument errors, label ties, and the kernels' loud inputs",
    "Dispersion routes: a coasting map refuses a bad longitudinal index before its early return (F-178)",
    "Stage 4a chain: _canonical_separation(M, routes) and _transverse_optics_6d on dense, repeated-betatron and coasting maps (E1, E12a)",
    "Analysis object: constructor rules, option schema, exports, the status vocabulary (F1, F2)",
    "Dense 6D map: the default path is :degraded by the uncertified heuristic, certified it :passed (F3, F4, dossier row 1)",
    "Dense 4x4 map: no longitudinal notions, two normal modes, the 4D matched covariance, the presented form (F3 step 8, F7)",
    "Scaling: :none, :auto and an explicit tuple give the same physical quantities row by row (F3 step 11, F13)",
    "Linearized inputs: the :linearized form, the closed-orbit options, the finite-difference rule, the tuple form (F2, F3 steps 3 and 5)",
    "Coasting maps: the stage 4a fixture and the DBA cell run the same separation path, not degraded, route options inactive (F3, F4, F6)",
    "Coupled 6D assignment separates transverse ties and propagates the winning eigenplanes",
    "Prescribed h = 0.05: the heuristic is uncertified and degraded, the tune certifies and recovers the analytic triple (F4 amendment, row 7)",
    "Stage 9 follow-up (the DBA-ring example check): the heuristic's degradation message is unconditional and names the index semantics",
    "Reason table: one fixture per reason the pipeline can emit, the set seen equals DETERMINATION_REASONS minus :none and the three kernel-level reasons (F13)",
    "Verdict and strictness: the near-non-symplectic map fails, strict throws the same result, :flag degrades, :error throws (F4, row 11)",
    "Receipts: one probe per option, the requested value under the option's own name, absent where inactive (F5)",
    "Configuration report: the statuses per option on the four input forms, never :inactive (F6)",
    "Explicit partitions promise the grouping only; a forced resolution is a degradation (F3 steps 6-8, row 14)",
    "Resolved multi-member clusters (fix batch 2026-10-19 W): each mode names its own eigenvalue, longitudinal_mode = k selects it, the projector route keeps per-mode traces, the selection text quotes the selected mode (F-192, F-176, F-177)",
    "Analysis driver (fix batch 3 N): map_uncertainty folds through the scaling gain, the diagnostics list executed routes with Determined residuals, the coasting canonical area, Newton's cap inactive when blocked, the closed-orbit tolerance recorded, the tune domain mod 2pi, the 4x4 LinearizedMap refused (F-194, F-196 to F-199)",
    "4b-B probe fixtures: forms, determinism, coasting structure, exact provenance",
    "4b-B registry, description, snapshot lines, the real validate",   # contract-driven: _CENSUS_CONTRACT_DRIVEN
    # beam_core.jl
    "Particle tunes: fixed-label symplecticity and analytic phase-mixing response",
    # elements_tracking.jl
    "The strong beam's momentum dispersion is canonical: the builder forms the physical slope by (D7) and agrees with the Twiss analysis",
    # emittance_interface.jl
    "Emittance interface: a Gaussian Beam's emit is the geometric rms emittance of the point's decoupled modes, in its mode order, in both forms",
    # large_lattice_execution.jl
    "Large public tracking and optics use the same ordered maps",
    "Runtime entries are checked before the first call",
    # lattice_machine.jl
    "Machine description: a collision marker in a single-beam line is inert, counted, never an error",
    "Machine description: a Lattice wraps a line and is accepted where the line is",
    "Machine description: a Machine where a line is expected is refused by name, one lattice or several; the analysis conveniences keep the one-lattice machine",
)

# The suite blocks that reach a route only through a contract's `validate`, each by title, with whether the census
# selects it and why (the allow-list of the owner's answer 11 of 2026-12-07; route rows measured under the recorder,
# plan step 6, unit QA). A selected entry's title is also in `_CENSUS_SUITE_TITLES`; an unselected one is not.
const _CENSUS_CONTRACT_DRIVEN = (
    (title="4b-B registry, description, snapshot lines, the real validate", selected=true,
     reason="validate(AnalysisOptionEffectivenessContract()) runs analyze on the contract's fixtures, which no family " *
            "of the census runs otherwise (97 route rows, largest floor 3.4e-7)"),
    (title="Physics contracts", selected=false,
     reason="its Twiss validates are TwissDispersionIdentityContract() and TwissExternalReferenceContract() at their " *
            "defaults, the contracts family's own runs (575 route rows under the recorder, largest floor 3.8e6, the " *
            "identity contract's cap fixtures)"),
    (title="Stage 8: the external-reference tables' versions are read from their headers, and the fixture lists are tripwired against the scripts and the tables (F-144)",
     selected=false,
     reason="validate(TwissExternalReferenceContract()) at its default, the contracts family's own run, and on a " *
            "copied reference directory that fails at its header check (170 route rows, largest floor 5.2e-9)"),
    (title="Stage 6 registers TwissDispersionIdentityContract: description, supertype, export, docstring, registry, snapshot, kwarg rejection",
     selected=false, reason="its one validate is refused at an unknown keyword before any fixture runs (0 route rows)"),
    (title="Stage 8 registers TwissExternalReferenceContract: description, supertype, export, docstring, registry, snapshot, kwarg rejection, skipped path",
     selected=false, reason="its validates are an unknown-keyword refusal and the skipped path of an empty reference " *
                            "directory, neither of which reaches analyze (0 route rows)"),
)

# The route-reaching contracts, derived: the contract types (`struct X <: Abstract...Contract`) defined in a
# src/contracts file whose code names a route callee, as a call or as a value (AnalysisOptionEffectivenessContract
# passes `analyze` to its probe). Docstrings and comments are not code, so a file that only mentions `analyze` in
# prose does not count.
function _census_route_contracts(contracts_dir::AbstractString=joinpath(_CENSUS_ROOT, "src", "contracts"))
    names!(acc, x) = (x isa Symbol ? push!(acc, x) : x isa Expr ? foreach(a -> names!(acc, a), x.args) : nothing; acc)
    code(x) = x isa Expr && x.head === :macrocall && length(x.args) >= 4 && x.args[1] == GlobalRef(Core, Symbol("@doc")) ? code(x.args[4]) :
              x isa Expr ? Expr(x.head, (code(a) for a in x.args if !(a isa String))...) : x
    structname(x) = x isa Symbol ? x : x isa Expr && x.head in (:(<:), :curly) ? structname(x.args[1]) : nothing
    contracts!(acc, x) = x isa Expr ? (x.head === :struct ? (n = structname(x.args[2]); n isa Symbol && x.args[2] isa Expr &&
                                       x.args[2].head === :(<:) && endswith(string(x.args[2].args[2]), "Contract") && push!(acc, n)) :
                                       foreach(a -> contracts!(acc, a), x.args); acc) : acc
    found = Set{Symbol}()
    for f in sort(filter(f -> endswith(f, ".jl"), readdir(contracts_dir)))
        ex = code(Meta.parseall(read(joinpath(contracts_dir, f), String)))
        isdisjoint(names!(Set{Symbol}(), ex), _CENSUS_ROUTE_CALLEES) && continue
        contracts!(found, ex)
    end
    return found
end

_census_callee(f) = f isa Symbol ? f :
                    f isa Expr && f.head === :. && length(f.args) == 2 && f.args[2] isa QuoteNode ? f.args[2].value : nothing
# the functions an expression calls: `f(x)`, `M.f(x)`, `f.(x)`
function _census_calls!(acc::Set{Symbol}, x)
    x isa Expr || return acc
    x.head === :call && (c = _census_callee(x.args[1])) !== nothing && push!(acc, c)
    x.head === :. && length(x.args) == 2 && x.args[2] isa Expr && x.args[2].head === :tuple &&
        (c = _census_callee(x.args[1])) !== nothing && push!(acc, c)
    foreach(a -> _census_calls!(acc, a), x.args)
    return acc
end

# The listed titles, checked against the suite files under `suite_dir` through the parser (and the contract-driven
# blocks against the route-reaching contracts of `contracts_dir`); an error naming every disagreement otherwise.
function _census_suite_selection(suite_dir::AbstractString=joinpath(_CENSUS_ROOT, "test", "suite");
                                 contracts_dir::AbstractString=joinpath(_CENSUS_ROOT, "src", "contracts"))
    blocks = Tuple{String,Any}[]
    for f in sort(filter(f -> endswith(f, ".jl"), readdir(suite_dir)))
        for u in suite_units(read(joinpath(suite_dir, f), String); filename=f)
            u.kind in (:testset, :gated) && push!(blocks, (f, u))
        end
    end
    reaching = _census_route_contracts(contracts_dir)
    calls_route(u) = !isdisjoint(_census_calls!(Set{Symbol}(), u.expr), _CENSUS_ROUTE_CALLEES)
    # a block that calls `validate` and constructs a route-reaching contract reaches a route through the contract
    via_contract(u) = (c = _census_calls!(Set{Symbol}(), u.expr); :validate in c && !isdisjoint(c, reaching))
    entries = Dict(e.title => e for e in _CENSUS_CONTRACT_DRIVEN)
    problems = String[]
    allunique(_CENSUS_SUITE_TITLES) || push!(problems, "_CENSUS_SUITE_TITLES lists a title twice")
    allunique([e.title for e in _CENSUS_CONTRACT_DRIVEN]) || push!(problems, "_CENSUS_CONTRACT_DRIVEN lists a title twice")
    for t in _CENSUS_SUITE_TITLES
        hits = [(f, u) for (f, u) in blocks if u.name == t]
        if length(hits) != 1
            push!(problems, "listed title $(repr(t)): $(length(hits)) blocks under $(suite_dir) (renamed, removed or duplicated)")
        elseif !calls_route(hits[1][2]) && !(haskey(entries, t) && via_contract(hits[1][2]))
            push!(problems, "listed title $(repr(t)) ($(hits[1][1])): the block no longer calls a route" *
                            (via_contract(hits[1][2]) ? " directly; it reaches one through validate, so give it an entry in _CENSUS_CONTRACT_DRIVEN" : ""))
        end
    end
    for e in _CENSUS_CONTRACT_DRIVEN
        hits = [(f, u) for (f, u) in blocks if u.name == e.title]
        if length(hits) != 1
            push!(problems, "_CENSUS_CONTRACT_DRIVEN entry $(repr(e.title)): $(length(hits)) blocks under $(suite_dir) (renamed, removed or duplicated)")
        elseif !via_contract(hits[1][2])
            push!(problems, "_CENSUS_CONTRACT_DRIVEN entry $(repr(e.title)) ($(hits[1][1])): the block no longer calls validate on a route-reaching contract ($(join(sort(collect(reaching)), ", ")))")
        elseif calls_route(hits[1][2])
            push!(problems, "_CENSUS_CONTRACT_DRIVEN entry $(repr(e.title)) ($(hits[1][1])): the block calls a route directly, so the entry is stale (drop it)")
        end
        e.selected == (e.title in _CENSUS_SUITE_TITLES) ||
            push!(problems, "_CENSUS_CONTRACT_DRIVEN entry $(repr(e.title)): selected = $(e.selected) but the title is " *
                            (e.selected ? "not in" : "in") * " _CENSUS_SUITE_TITLES")
    end
    for (f, u) in blocks
        calls_route(u) && !(u.name in _CENSUS_SUITE_TITLES) &&
            push!(problems, "$(f):$(u.first) $(repr(u.name)) calls a route but is not in _CENSUS_SUITE_TITLES")
        !calls_route(u) && via_contract(u) && !haskey(entries, u.name) &&
            push!(problems, "$(f):$(u.first) $(repr(u.name)) reaches a route through validate of a route-reaching contract " *
                            "but has no entry in _CENSUS_CONTRACT_DRIVEN (select it or state why not)")
    end
    isempty(problems) || error("the census's suite selection disagrees with the suite files (list it or rename it in " *
                               "_CENSUS_SUITE_TITLES):\n  " * join(problems, "\n  "))
    return collect(String, _CENSUS_SUITE_TITLES)
end

function _census_family_suite(out)
    titles = _census_suite_selection()
    println("  suite: ", length(titles), " blocks reach a route")
    r = _census_subprocess("suite", out, vcat(["test/run_extracted_testsets.jl"], titles))
    # The runner's failing blocks, by name (R1-9): the known ones fail for reasons outside the census's question (see
    # the header) and are reported; any other is a failure of the family, since its rows after the failure are lost.
    log = joinpath(out, "suite.log")
    unexpected = _census_suite_failures(isfile(log) ? read(log, String) : "", r.ok)
    problems = (r.ran && !isempty(r.rows)) ? String[] : ["suite (no census table written)"]
    return r.rows, vcat(problems, ["suite block: " * t for t in unexpected])
end

# The extracted runner's failing blocks in its log (its "  FAILED: <title>" lines), each printed; returns the
# unexpected ones (not on `_CENSUS_SUITE_KNOWN_FAILURES`, or a non-zero exit that names no block).
function _census_suite_failures(log_text::AbstractString, runner_ok::Bool)
    failing = [String(m.captures[1]) for m in eachmatch(r"^  FAILED: (.*)$"m, log_text)]
    known = first.(_CENSUS_SUITE_KNOWN_FAILURES)
    for t in failing
        k = findfirst(==(t), known)
        println("  suite: block failed under the recorder ", k === nothing ? "(UNEXPECTED)" :
                "(known: " * last(_CENSUS_SUITE_KNOWN_FAILURES[k]) * ")", ": ", t)
    end
    for t in setdiff(known, failing)
        println("  suite: a known failing block passed this time (drop it from _CENSUS_SUITE_KNOWN_FAILURES): ", t)
    end
    unexpected = setdiff(failing, known)
    !runner_ok && isempty(failing) && push!(unexpected, "the extracted runner exited non-zero with no FAILED line")
    return unexpected
end

# The blocks known to fail under the recorder, with the reason (the header); measured on 93ecfd4 (plan step 5b).
const _CENSUS_SUITE_KNOWN_FAILURES = (
    "Analysis object: constructor rules, option schema, exports, the status vocabulary (F1, F2)" =>
        "reads the file of `first(methods(_analyze_matrix))`, which is this driver's recording method",
    "Particle tunes: fixed-label symplecticity and analytic phase-mixing response" =>
        "needs `pt_probe_optics`, which an earlier block of its file defines",
)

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
    "suite" in fams && _census_suite_selection()   # the suite family's selection judged before any family runs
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
