# Stage 5C-1, the run-time census of the retired Machine-taking task constructors (OCTOPUS_EXTRACT_PRELUDE for
# test/run_extracted_testsets.jl; nothing in src/ changes). `_deprecated` is redefined with its own body plus a
# record of (spelling, the outermost testset title, the first test/ frame) for every call, so a retired call the
# static census cannot see (a helper, a splat, a variable holding a machine) is named by the testset that ran it.
# Counts per key are written at exit to ENV["OCTOPUS_CENSUS_OUT"]; a positive control registers each of the four
# new spellings and then resets the counters.
using Octopus, Test
const _CENSUS = Dict{String,Int}()
const _CENSUS_LOCK = ReentrantLock()
_census!(key) = lock(() -> (_CENSUS[key] = get(_CENSUS, key, 0) + 1), _CENSUS_LOCK)
function _census_site()
    for fr in stacktrace()
        f = string(fr.file)
        occursin("/test/", f) || occursin("task_selection.jl[", f) || occursin(".jl[", f) || continue
        return string(replace(f, r"^.*?/test/" => "test/"), ":", fr.line)
    end
    return "unknown"
end
function _census_testset()
    stack = get(task_local_storage(), :__BASETESTNEXT__, nothing)
    stack === nothing || isempty(stack) ? "(no testset)" : first(string(first(stack).description), 110)
end
@eval Octopus function _deprecated(spelling::Symbol; detail::AbstractString="")
    Main._census!("$(spelling) | $(Main._census_testset()) | $(Main._census_site())")
    _SILENCE_DEPRECATIONS[] && return nothing
    d = _DEPRECATIONS[spelling]
    here = isempty(detail) ? "" : "; here: $(detail)"
    @warn "$(d.what) $(d.plural ? "are deprecated spellings" : "is a deprecated spelling") of $(d.subject), kept for " *
          "existing scripts; prefer $(d.replacement)$(here) ($(d.source); this message prints once per process)" maxlog=1 _id=Symbol(:deprecated_, spelling)
    return nothing
end
atexit() do
    out = get(ENV, "OCTOPUS_CENSUS_OUT", "")
    isempty(out) && return
    open(out, "w") do io
        for (k, v) in sort!(collect(_CENSUS); by=first)
            println(io, v, " | ", k)
        end
    end
end
# Positive control: each new spelling registers, then the counters are reset.
let l(n) = Lattice(BeamLine(n, DriftSpec(L=1.0)))
    m2 = Machine("CENSUS2"; lattices=(l("CA"), l("CB")))
    Octopus._silence_deprecations() do
        TrackingTask(Machine("CENSUS1"; lattices=(l("CW"),)))
        StrongStrongTask(m2); StrongStrongTask(m2, :CA, :CB); StrongStrongTask(Machine(l("CE")), Machine(l("CF")))
    end
    hits = map(s -> any(k -> startswith(k, string(s, " |")), keys(_CENSUS)),
               (:TrackingTask_machine, :StrongStrongTask_machine, :StrongStrongTask_machine_names, :StrongStrongTask_machines))
    println("CENSUS POSITIVE CONTROL: ", all(hits) ? "ok" : "FAILED", " ", hits, " keys=", length(_CENSUS))
    empty!(_CENSUS)
end
