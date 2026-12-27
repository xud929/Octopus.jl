#=
Run suite testsets EXTRACTED from the suite's files, by title, before the full
gate. A development checkpoint, never the finish line (AGENTS.md: the gate the
verification matrix names runs on the final tree); it exists because the
suite's sweeps and a campaign's own testsets run in seconds after `using
Octopus`, while the full lane takes about a hundred minutes, and because a
block that fails extracted fails for a reason the gate would only report later
(the 2026-10 lesson: the Core.Box sweep and the detached-docstring sweep killed
two gate attempts that this would have caught first). Since the 2026-11-27
split, `Pkg.test(test_args=["only=<file>"])` runs a whole suite file under the
driver's tripwire (docs/design/testing_lanes.md, section 1); this tool is the
finer grain, one block.

Run from the project root (the main project, so `using Octopus` resolves):

    julia --project=. --threads=4 test/run_extracted_testsets.jl \
        "Every export is documented" "No docstring is detached by comment lines"

It lives at the test root beside the suite's probe files, not under
test/examples/: every `.jl` there is a HARNESS the suite runs and requires to
write under OCTOPUS_RESULT_DIR ("Every example script runs against the
current interface"), which this tool, a runner of suite blocks, is not.

Each block is found in the suite's files (`test/suite/*.jl`) by its title --
a column-0 `@testset "<title>"` or a lane-gated `if _lane_gate("<title>")`
block -- through the parser (`test/suite_structure.jl`), and evaluated in
Main with `_lane_full()` and `_lane_gate(...)` answering true, after
`test/suite/common.jl` (what every suite file may reach for) and the
file-level definitions of the block's own file that the block mentions,
transitively (a helper's helpers, a test observer's `Octopus.` methods), in
source order. Each definition runs once per source unit, even when several
methods share a name or the same testset is selected twice. That resolution is what the single-file runner lacked: it
evaluated the test observers only, and a block naming another helper errored
with `UndefVarError` here and was left to the gate.

Each block runs inside the suite's bracket (`_SUITE_BRACKET`, common.jl: the
global RNG state saved before it and restored after it, as both forms of the
suite run a unit). Limits, stated so a reader does not mistake an extracted
error for a suite failure: state an earlier testset of the same file leaves behind (a registry
claim, a file under the result directory, a global a `let` block at file level
assigned) is absent here, and `OCTOPUS_EXTRACT_PRELUDE=<file>` includes a
Julia file first (a place for one run's own definitions). Exit status: 1 when
any block failed, else 0; the log is the evidence, read it.
=#
# The modules a block may name are the driver's: its top-level `using` and `import` statements
# (test/runtests.jl), read through the parser and evaluated here in its order, so this list cannot
# drift from the driver's. It did: a hand-written `using Octopus, Test, LinearAlgebra, Random` lacked
# the driver's `using Logging`, and every block reading `Logging.Warn` or `with_logger` errored here
# with `UndefVarError` while it passed under the driver (plan step 4, A2 candidate 6; red/green in
# plan step 5b's record). The runner runs under `--project=.`, the package's own environment, where
# a test-only dependency outside the default environments (ForwardDiff, MPICH_jll) does not resolve:
# such an import is NAMED, not loaded, and a block that needs it errors here and runs under
# `only=<file>` instead. A statement found but not bound afterwards is an error, as is a driver in
# which the parser finds no `using Octopus` (the derivation lost its source).
function _driver_imports()
    top = Meta.parseall(read(joinpath(@__DIR__, "runtests.jl"), String); filename="runtests.jl")
    root(a) = a isa Expr && a.head === :(:) ? root(a.args[1]) :
              a isa Expr && a.head === :. && a.args[1] isa Symbol && a.args[1] !== :. ? a.args[1] : nothing
    found = [(ex, Symbol[root(a) for a in ex.args]) for ex in top.args if ex isa Expr && ex.head in (:using, :import)]
    any(r -> :Octopus in r[2], found) ||
        error("run_extracted_testsets.jl: no top-level `using Octopus` found in test/runtests.jl; the driver's imports moved")
    return found
end
const _DRIVER_IMPORTS = _driver_imports()
const _IMPORTS_NOT_LOADED = Symbol[]
for (ex, roots) in _DRIVER_IMPORTS
    if all(r -> r !== nothing && Base.find_package(String(r)) !== nothing, roots)
        Core.eval(Main, ex)
        all(r -> isdefined(Main, r), roots) || error("run_extracted_testsets.jl: `$(ex)` ran but left $(roots) unbound in Main")
    else
        append!(_IMPORTS_NOT_LOADED, something.(roots, Symbol("?")))
    end
end
isempty(_IMPORTS_NOT_LOADED) ||
    println("=== the driver's imports this environment cannot resolve, NOT loaded: ", join(_IMPORTS_NOT_LOADED, ", "),
            " (a block naming them errors here; run its file with only=<file>) ===")
const _HAS_CUDA = Octopus._HAS_CUDA
_lane_full() = true
_lane_gate(name::AbstractString) = true
include(joinpath(@__DIR__, "suite_structure.jl"))
include(joinpath(@__DIR__, "parallel_driver.jl"))      # the driver core.jl's self-test drives, as the driver includes it
include(joinpath(@__DIR__, "suite", "common.jl"))      # _SUITE_FILES, CUDA_TESTS_ACTIVE, the shared helpers
let prelude = get(ENV, "OCTOPUS_EXTRACT_PRELUDE", "")
    isempty(prelude) || (println("=== prelude: ", prelude, " ==="); Base.include(Main, prelude))
end
const SUITE = Dict(f => let text = read(joinpath(_suite_dir(), f), String)
                            (lines=split(text, '\n'; keepempty=true), units=suite_units(text; filename=f))
                        end for f in _SUITE_FILES)
# the block by title: exactly one across the files
function find_block(title)
    hits = [(f, u) for f in _SUITE_FILES for u in SUITE[f].units if u.kind in (:testset, :gated) && u.name == title]
    length(hits) == 1 || error("title $(repr(title)): $(length(hits)) blocks across " * join(_SUITE_FILES, ", "))
    return hits[1]
end
# the file-level definitions of `f` the block reaches, transitively, in source order
function needed_unit_indices(f, block::SuiteUnit)
    units = SUITE[f].units
    frontier = unit_symbols(block)
    chosen = Set{Int}()
    while true
        before = length(chosen)
        defined = Set(Symbol(n) for k in chosen if units[k].kind === :def for n in unit_names(units[k]))
        for (k, u) in enumerate(units)
            k in chosen && continue
            take = (u.kind === :def && any(Symbol(n) in frontier for n in unit_names(u))) ||
                   (u.kind === :method && !isdisjoint(unit_symbols(u), defined))
            take || continue
            push!(chosen, k)
            union!(frontier, unit_symbols(u))
        end
        length(chosen) == before && break
    end
    return sort!(collect(chosen))
end
const LOADED_UNITS = Set{Tuple{String,Int}}()
const FAILED = String[]
for title in ARGS
    f, block = find_block(title)
    lines = SUITE[f].lines
    for k in needed_unit_indices(f, block)
        (f, k) in LOADED_UNITS && continue
        u = SUITE[f].units[k]
        Core.eval(Main, Meta.parseall(unit_text(lines, u); filename="$(f)[def $(u.name)]"))
        push!(LOADED_UNITS, (f, k))
    end
    println("=== extracted: ", title, " (", f, ") ===")
    saved = _suite_rng_save()            # the driver's bracket, as both forms of the suite run a unit
    try
        Core.eval(Main, Meta.parseall(unit_text(lines, block); filename="$(f)[$(title)]"))
    catch e
        push!(FAILED, title)
        println("!!! block failed: ", title, " -- ", sprint(showerror, e)[1:min(end, 400)])
    finally
        _suite_rng_restore(saved)
    end
end
println("=== extracted run finished; failed blocks: ", length(FAILED), " ===")
foreach(t -> println("  FAILED: ", t), FAILED)
isempty(FAILED) || exit(1)
