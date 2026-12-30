#=
GPU timing survey of every registered element kind against a drift baseline,
with the compiled instruction counts of each kind's fused kernel (plan step 7
(b), owner decision 16 of 2026-12-05; the form -- a committed table and this
script, NO timing or instruction-count pin in the suite, because both are
machine- and compiler-specific -- decided 2026-12-07).

WHAT IS MEASURED. Every registered element kind (`Octopus.ELEMENT_META_BY_KIND`,
never a hand list) is a row, or is excluded with its reason, derived from the
metadata: a stored kernel (`ElementMeta.stored_kernel_of`; `:thin_strong_beam`,
measured through its owner's row "gaussian_strong_beam ns=1") and a
task-managed kind (`_requires_tracking_task`; `:phase_space_reset`, which is
this survey's own per-turn restore). A coverage tripwire fails the run by name
unless the measured kinds plus the excluded kinds equal the kinds enumerated
independently through `registered_element_specs()` (shown red by
`OCTOPUS_SURVEY_DROP_KIND=<kind>`, the synthetic omission). The excluded kinds
and their reasons are printed and written to the TSV's `# excluded` lines.

Per kind the instance is the registry example (`ElementMeta.example`), K
copies of it, except where the example cannot stand K times in one pass: the
DOCUMENTED_INSTANCES table (today `:thin_accelerating_cavity`, whose equal
copies break the reference chain, so copy j declares the entry energy the
j - 1 before it left, on the survey beam's proton reference; and `:line`, a
one-quadrupole cell whose 16 equal copies are an unstable channel that loses
27 % of the beam in the pass, so even copies flip the quadrupole's sign) and the counter-RNG consumers (`ElementMeta.rng_consumer`,
today `:lumped_radiation`), whose copy j takes its own stream id 100 + j.
Extra rows, derived: every non-default tracking method of a kind
(`ElementMeta.tracking_methods`) and every runtime variant example
(`ElementMeta.variant_examples`). Extra rows, chosen (`option_rows`): the
BBSCL case L elements of docs/history/bbscl_comparison_2026_11_22.md section
9.2 -- drift 2 m, quadrupole 0.5 m k1 = 0.36, sextupole 0.2 m k2 = 1.0 at
nst = 1 order 2 and nst = 4 order 4, sector bend 3 m angle 2 pi/16 with its
hard-edge fringe (the default), without it, at nst = 4 order 4 and with
bend_model = :drift_kick -- the soft-edge quadrupole fringe (fringe = :all),
the one-slice strong beam, a flat strong beam crossing at 12.5 mrad in 7
slices (the elliptic field path at an EIC-like strength, with a crossing angle
and seven slices: since plan step 8 the registry example is itself the EIC
electron bunch, flat and head-on in 3 slices, kbb -9e-10 m, so this row keeps
the crossing angle and the slice count the example does not exercise; until
then the example was a round beam at a test strength, kbb = 1e-4 m), the
radiation element with its excitation on (the registry
example gives no emittance: it damps only, and its Diffusion6DMap row is the
identity), and, on a tree whose sbend schema has the key,
bend_fringe_model = :sad (plan step 7 (c); printed as absent otherwise).

THE FIXED POINT. Protons at E0 = 275 GeV, a matched Gaussian beam of beta =
(10, 10, 90) m, alpha = 0, emittances (1e-8, 1e-8, 0.06 x 6.6e-4) m (sigma_x =
sigma_y = 0.32 mm, sigma_z = 6 cm, sigma_delta = 6.6e-4), cut at 5 sigma,
built from seed 123456789 (philox) and rng_id 99, Float64. N = 1,048,576
particles and K = 16 copies by default (K as in
validation/bbscl_comparison/eltype/octopus_eltype.jl); CUDAExecutionPolicy()
with its default launch geometry.

THE METHOD. Every arm is a TrackingTask over (PhaseSpaceResetSpec(), K
elements) with record_turn_times = true, run by execute! on the CUDA backend
-- the entry a tracking run uses -- and read by turn_timings (which
synchronises the device at every turn boundary). The reset leads the line, so
every turn tracks the SAME initial beam through one pass: no ring, no per-kind
one-turn-map optics chosen for stability (the eltype route of the record),
nothing lost across turns, and a kind is timed at the beam it was given. Three
arms: B, the reset alone; D, K copies of DriftSpec(L = 2.0); X, the row's K
elements. Each measurement builds a fresh beam (same seed) and a fresh task,
tracks WARMUP + TURNS turns, drops the WARMUP turns (the first holds the
reset's capture) and takes the median of the rest. A round times B, then each
row X immediately followed by D (kind, drift, kind, drift ... in one
process); REPEATS rounds. Per row and round:

    ns per particle-element  x = (X - B) / (K N)
    the drift reference      d = (D - B) / (K N)
    ratio to the drift           (X - B) / (D - B)

(the brief's (X - D) / (K N) + d is the same number); the table gives the
median over the rounds with the minimum and maximum as the spread. A
single-pass row (a line holding an accelerating cavity may not re-traverse
it) is timed turn by turn from turn 0, `execute!(...; turns = 1, start_turn =
0)`, the reset restoring the beam each time, and its B and D are timed the
same way. Every arm is compiled once before the rounds (`prepare_arm`: the pass
that is digested, then a second window so the reset's restore path compiles
too), so no compile lands in a timed turn; a row whose one pass loses a particle or gives a
non-finite coordinate fails the run (the instance would time less than the
kernel).

THE DIGEST. After compiling, each row tracks ONE pass from turn 0 and the
coordinates are digested (FNV-1a 64 over the bit patterns of x, px, y, py, z,
pz, in order): two trees' runs of a row that should track the same physics
show the same digest; a row whose arithmetic changed shows another. A row
whose elements are the identity on this beam (the registry's identity
`linear6d`, `marker`, an aperture that cuts nothing, the example's
Diffusion6DMap row, which has no excitation and which the library warns
compiles to the identity) shows the digest of the untracked beam.

THE INSTRUCTION COUNTS (OCTOPUS_SURVEY_SASS=1, the default, CUDA only). The
first pass runs under `CUDA.@device_code_ptx io= dump_module=true`, so the
dump holds every function of the module, the extern `julia_fusedTrack_*` that
carries the physics included, not only the entry (the coordinator's note of
2026-11-22 and the record's section 9.7); the hook compiles every kernel of
the pass afresh, a type compiled before included. Each module whose job is a
tracking kernel, `cuda_track_*kernel*` (the fused `cuda_track_kernel!` and the
strong-beam kernels of src/track/strong_beam_track.jl), is assembled by CUDA.jl's own ptxas (CUDA_Compiler_jll's
`get_ptxas_path()`; override with OCTOPUS_SURVEY_PTXAS) with `-v -O3
--gpu-name sm_XY` of the device, and disassembled by its nvdisasm: registers,
stack frame and spill bytes from `ptxas -v`; static SASS instructions; the
FP64 class (DFMA, DMUL, DADD, DSETP, DMNMX, MUFU, the record's section 9.6
class); MUFU and its RCP64H (one per double division); CALL. A line split into
several fused segments gives several kernels: maxima of registers, stack and
spills, sums of the counts. `sass_per_element` = sass_total / K (the kernel's
fixed prologue, a few hundred instructions, shared out over the K copies);
the drift reference's is printed below the table. The modules, logs and SASS are
written to <OUT without .tsv>_kernels/, with each row's list of every job its
pass compiled (`<row>_jobs.txt`; the non-tracking ones are not counted). ptxas runs after the timing, so it
never shares the host with a timed turn.

OUTPUT. A printed table and a TSV (OCTOPUS_SURVEY_OUT, default
result/gpu_element_survey/survey.tsv): a `#` header line with the source tree,
its commit and whether its src/ was modified (both unknown for a source
archive outside version control), the device, the sizes and the
date; the `# excluded` lines; then one row per kind and option row: label,
kind, source (registry example / documented instance / tracking method /
variant example / option row), instance (the first copy's parameters), N, K,
mode (multi-turn / single-pass), ns_per_pe median/min/max, the drift's
ns_per_pe, the ratio to the drift, the row's and the baseline's ms per turn,
kernels, registers, stack_bytes, spill_stores, spill_loads, sass_total,
fp64_class, mufu, mufu_rcp64h, calls, sass_per_element_over_drift, compile_s
(the first execute!, compile included), the digest, rms_x and rms_pz after
the pass. The last line is the verdict, `SURVEY COMPLETE rows=...` or, with
OCTOPUS_SURVEY_ONLY, `SURVEY SUBSET rows=...`.

HOW THE TABLE MAPS TO THE RECORD. The record (plan step 7 (b), a history
file of the batch) carries, per row, ns_per_pe median [min, max], the ratio to
the drift, registers, spills, sass_total, fp64_class, mufu (rcp64h) and the
digest, for two trees run by this one copy of the script: the base and the
batch's merged tree (OCTOPUS_SRC=<tree>/src). Rows whose physics a batch
leaves bitwise unchanged show equal digests on both trees; their time and
instruction counts are the comparison. NO timing or instruction-count pin
enters the suite (owner, 2026-12-07): both are machine- and compiler-specific.

RUN (the recorded survey, on a quiet GPU, alone on the device):

    OCTOPUS_SRC=<tree>/src OCTOPUS_SURVEY_OUT=<record dir>/<tree tag>.tsv \
        julia --project=<tree> --threads=4 profiling/gpu_element_survey.jl

Switches (OCTOPUS_SURVEY_*): BACKEND (cuda | cpu: the plan and the physics on
the CPU, timings meaningless), N [1048576], K [16], TURNS [10], WARMUP [2],
REPEATS [5], SASS [1], ONLY (comma-separated row labels: a subset; the
verdict then says SUBSET), SEED [123456789], OUT, DROP_KIND (the tripwire's
synthetic omission), PTXAS and NVDISASM (tool overrides).

The gate's CUDA arm (validation/README.md, "The gate's CUDA arm") runs the
whole plan at a smoke size -- every row compiled and tracked on the device,
the tripwire and the digests exercised, no ptxas -- so the driver cannot rot
between recorded surveys; its timings are not measurements. Measured
2026-12-07 on the base tree (RTX 4500 Ada, --check-bounds=yes, --threads=4,
alone): 49 rows, 164 s after the package load (about 3 s a row, the compile),
over the one minute the unit's brief preferred; a smoke of the kind rows alone
would still take about 100 s, and a smoke that skipped rows would let the
skipped ones rot, so the whole plan runs:
GATE-CUDA-ARM: env OCTOPUS_SURVEY_N=4096 OCTOPUS_SURVEY_K=1 OCTOPUS_SURVEY_TURNS=1 OCTOPUS_SURVEY_WARMUP=1 OCTOPUS_SURVEY_REPEATS=1 OCTOPUS_SURVEY_SASS=0 OCTOPUS_SURVEY_OUT=@TMP@/gpu_element_survey.tsv ; verdict "SURVEY COMPLETE"
=#

# ---------------------------------------------------------------------------
# Loading: OCTOPUS_SRC (a tree's `src/` directory) if set, else the tree this
# script sits in; a process that already loaded Octopus (the gate's preload)
# keeps it. Resolve a relative request once, against the caller's working
# directory. A preloaded package reports its actual path regardless of ENV.
# ---------------------------------------------------------------------------
const OCTOPUS_SOURCE = if isdefined(Main, :Octopus)
    let p = pathof(Octopus)
        p === nothing ? nothing : dirname(p)
    end
else
    let src = abspath(get(ENV, "OCTOPUS_SRC", joinpath(@__DIR__, "..", "src")))
        include(joinpath(src, "Octopus.jl"))
        src
    end
end
using .Octopus
using Statistics, Printf
import CUDA

_survey_env(name, default) = get(ENV, "OCTOPUS_SURVEY_" * name, string(default))
_survey_int(name, default) = parse(Int, _survey_env(name, default))
_survey_list(name) = filter(!isempty, strip.(split(_survey_env(name, ""), ',')))

const SURVEY = (
    backend = Symbol(lowercase(_survey_env("BACKEND", "cuda"))),
    n = _survey_int("N", 1_048_576),
    k = _survey_int("K", 16),
    turns = _survey_int("TURNS", 10),
    warmup = _survey_int("WARMUP", 2),
    repeats = _survey_int("REPEATS", 5),
    sass = _survey_int("SASS", 1) == 1,
    only = _survey_list("ONLY"),
    drop_kind = _survey_env("DROP_KIND", ""),
    seed = UInt64(_survey_int("SEED", 123456789)),
    out = _survey_env("OUT", joinpath(@__DIR__, "..", "result", "gpu_element_survey", "survey.tsv")),
)
SURVEY.backend in (:cuda, :cpu) ||
    error("OCTOPUS_SURVEY_BACKEND must be cuda or cpu (a dry run of the plan and the physics), got $(SURVEY.backend)")
SURVEY.k >= 1 && SURVEY.n >= 1 && SURVEY.turns >= 1 && SURVEY.warmup >= 1 && SURVEY.repeats >= 1 ||
    error("OCTOPUS_SURVEY_K, _N, _TURNS, _WARMUP and _REPEATS must be at least 1 (WARMUP drops the capture turn)")
if SURVEY.backend === :cuda
    CUDA.functional(false) || error("gpu_element_survey: CUDA is not functional; the survey measures the CUDA backend " *
                                    "(OCTOPUS_SURVEY_BACKEND=cpu runs the plan and the physics on the CPU, untimed)")
end

# ---------------------------------------------------------------------------
# The plan: one row per registered kind (its registry example, or the
# documented instance below where the example cannot stand K times in one
# pass), extra rows for the kernel-changing options, and the excluded kinds
# with their reasons. The kinds come from the registry, never a hand list.
# ---------------------------------------------------------------------------
# The survey's beam (the header's fixed point).
const E0 = 275.0e9                        # a proton reference at 275 GeV (EIC hadron energy)
const BETA = (10.0, 10.0, 90.0)           # m; beta_z = sigma_z / sigma_delta
const EMIT = (1.0e-8, 1.0e-8, 0.06 * 6.6e-4)

struct SurveyRow
    label::String      # unique row label (the kind's name for its main row)
    kind::Symbol       # Octopus.kind of the element, read from the spec, not from the label
    source::String     # registry example | documented instance | option row | tracking method | variant example
    instance::String   # the element as built, one copy
    spec::Any          # the first copy
    make::Any          # k -> the K elements of the arm's line (after the reset): K copies of `spec` but for
                       # a documented instance that must change from copy to copy (a reference chain)
end
SurveyRow(label, kind, source, instance, spec) = SurveyRow(label, kind, source, instance, spec, k -> ntuple(_ -> spec, k))

_short(x; n=160) = (s = replace(repr(x), r"\s+" => " "); length(s) <= n ? s : first(s, n) * "...")
function _instance_text(spec)
    spec isa Octopus.ElementSpec || return _short(spec)
    params = spec.params
    keys_ = sort!([k for k in keys(params) if k !== :tracking_method || params[k] != Octopus.default_method(typeof(spec))]; by=string)
    return string(Octopus.kind(spec), "(", join(("$(k)=$(_short(params[k]; n=60))" for k in keys_), ", "), ")")
end

# A copy of a spec with some parameters replaced, through the flexible form
# every construction route passes (`ElementSpec{kind}(params)`).
_with(spec::Octopus.ElementSpec{K}, kv...) where {K} = Octopus.ElementSpec{K}(merge(copy(spec.params), Dict{Symbol,Any}(kv...)))

# The documented instances: kinds whose registry example cannot stand K times in
# one pass, keyed by kind: (k -> the K elements, the reason). Found by the CPU
# dry run (the header names each). A kind absent here uses its registry example.
#
# The accelerating cavity changes the reference: K equal copies break the
# line's reference chain (`_validate_reference_chain` refuses copy 2), so copy
# j declares the entry energy the j - 1 before it left, E0 + (j - 1) q V cos(phase),
# on the survey beam's own reference (275 GeV protons, the registry example's
# since plan step 8; until then it declared a 1 GeV electron, which the task
# tracked on the proton beam without a word: a cavity of another species or
# energy is refused by name since), with the example's voltage, frequency and phase.
function _accelerating_chain(k)
    ex = Octopus.ELEMENT_META_BY_KIND[:thin_accelerating_cavity].example
    p = ex.params
    gain = p[:voltage] * cos(p[:phase])
    return ntuple(j -> _with(ex, :e0 => E0 + (j - 1) * gain, :mc2 => PMASS_EV, :charge => 1), k)
end
# The line: the registry example is a one-quadrupole cell (since plan step 8's
# fix unit FX-CV a RHIC-class 71 T/m quadrupole, L = 1.11 m, k1 = 0.0776; until
# then L = 0.4 m, k1 = 1.7, whose sixteen copies were 6.4 m of one-signed
# quadrupole, defocusing in y by cosh(8.3), and the exact drift's domain lost
# 27 % of the beam in the pass: measured 2026-12-07, 1119 of 4096 dead at
# K = 16). Sixteen equal copies of the new cell are still one-signed, 17.8 m
# defocusing in y by cosh(4.95), about 70: even copies flip the sign of every
# entry's multipole strengths, a FODO-like channel, so the row times the cell
# on a beam that keeps its size.
_flip(spec) = _with(spec, :kn => .-spec.params[:kn])
function _alternating_line(k)
    ex = Octopus.ELEMENT_META_BY_KIND[:line].example
    even = BeamLine(ex.params[:name], (_flip(e.spec) for e in ex.params[:entries])...)
    return ntuple(j -> isodd(j) ? ex : even, k)
end
const DOCUMENTED_INSTANCES = Dict{Symbol,Tuple{Any,String}}(
    :line => (_alternating_line,
        "the registry example (a one-quadrupole cell), even copies with every entry's kn negated: " *
        "K equal copies are an unstable channel that loses particles in the pass"),
    :thin_accelerating_cavity => (_accelerating_chain,
        "the registry example's voltage, frequency and phase on the survey's 275 GeV proton reference, copy j " *
        "at entry energy E0 + (j - 1) q V cos(phase) (the reference chain); single-pass"),
)

# Rows that are not kinds: the options that change a kind's kernel. The BBSCL
# case L elements (docs/history/bbscl_comparison_2026_11_22.md, section 9.2)
# with and without their fringe and at both integrators; the soft-edge
# quadrupole fringe; the drift-kick bend model; the one-slice strong beam (the
# stored kernel `:thin_strong_beam` itself). A key a tree's schema lacks (the
# SAD-style bend fringe before plan step 7 (c)) is printed as absent, not run.
function option_rows()
    rows = SurveyRow[]
    push!(rows, SurveyRow("caseL drift 2 m", :drift, "option row", "", DriftSpec(L=2.0)))
    q = QuadrupoleSpec(L=0.5, k1=0.36)
    s = SextupoleSpec(L=0.2, k2=1.0)
    b = SBendSpec(L=3.0, angle=2pi / 16)
    for (name, spec) in (("caseL quad", q), ("caseL sext", s))
        push!(rows, SurveyRow(name * " nst1 o2", :x, "option row", "", spec))
        push!(rows, SurveyRow(name * " nst4 o4", :x, "option row", "", _with(spec, :nst => 4, :integrator_order => 4)))
    end
    push!(rows, SurveyRow("caseL bend fringe", :x, "option row", "", b))
    push!(rows, SurveyRow("caseL bend no fringe", :x, "option row", "", _with(b, :bend_fringe => false)))
    push!(rows, SurveyRow("caseL bend nst4 o4", :x, "option row", "", _with(b, :nst => 4, :integrator_order => 4)))
    push!(rows, SurveyRow("caseL bend drift_kick nst4", :x, "option row", "", _with(b, :bend_model => :drift_kick, :nst => 4)))
    if haskey(Octopus.parameter_schema(typeof(b)), :bend_fringe_model)
        push!(rows, SurveyRow("caseL bend sad fringe", :x, "option row", "", _with(b, :bend_fringe_model => :sad)))
    else
        println("option row \"caseL bend sad fringe\": absent (this tree's sbend schema has no bend_fringe_model)")
    end
    push!(rows, SurveyRow("caseL quad soft fringe", :x, "option row", "", _with(q, :fringe => :all)))
    # A flat strong beam crossing at 12.5 mrad (BBSCL case W's half angle), 7 slices, at the survey
    # beam's size (sigma_x 0.32 mm matched in x, 10:1 flat): the elliptic field path at a beam-beam
    # strength of the EIC's order with a crossing angle and seven slices, which the registry example (the EIC
    # electron bunch since plan step 8, flat but head-on in 3 slices) does not exercise.
    push!(rows, SurveyRow("gaussian_strong_beam flat crossing", :x, "option row", "",
                          GaussianStrongBeamSpec(; kbb=2.0e-9, klum=1.0, beta=(10.0, 1.0), alpha=(0.0, 0.0),
                                                 sigma=(3.16e-4, 3.16e-5), center=(0.0, 0.0, 0.0),
                                                 angle=(0.0125, 0.0, 0.0), ns=7, sigz=0.06)))
    # The radiation element with its excitation on (the registry example gives no emittance, so it
    # damps only and its diffusion row is the identity): the counter-RNG draws in the kernel.
    rad(j) = LumpedRadSpec(; damping_turns=(1000.0, 1000.0, 500.0), beta=BETA, alpha=(0.0, 0.0, 0.0),
                           emit=EMIT, rng_id=100 + j)
    push!(rows, SurveyRow("lumped_radiation excitation", :x, "option row, copy j on rng_id 100 + j", "",
                          rad(1), k -> ntuple(rad, k)))
    return rows
end

_finish(r::SurveyRow) = SurveyRow(r.label, Octopus.kind(r.spec), r.source, _instance_text(r.spec), r.spec, r.make)

"""
    survey_plan() -> (rows, excluded)

Every registered kind (`ELEMENT_META_BY_KIND`) as a measured row or an
excluded one with its reason; then the option rows. The exclusion reasons are
derived from the metadata (a stored kernel, a task-managed kind); a kind whose
example cannot run K times takes a documented instance instead of being dropped.
"""
function survey_plan()
    rows = SurveyRow[]
    excluded = Tuple{Symbol,String}[]
    for k in sort!(collect(keys(Octopus.ELEMENT_META_BY_KIND)); by=string)
        string(k) == SURVEY.drop_kind && continue          # the tripwire's synthetic omission
        meta = Octopus.ELEMENT_META_BY_KIND[k]
        if meta.stored_kernel_of !== nothing
            push!(excluded, (k, "the stored kernel of :$(meta.stored_kernel_of), refused standalone in a line " *
                                "(`_refuse_stored_kernel`); measured inside its owner, alone in the row " *
                                "\"$(meta.stored_kernel_of) ns=1\""))
            continue
        end
        if Octopus._requires_tracking_task(meta.spec_type)
            push!(excluded, (k, "task-managed (`_requires_tracking_task`): a task holds one, at its line's head, " *
                                "so K copies cannot be built" *
                                (k === Octopus.kind(PhaseSpaceResetSpec()) ?
                                 "; it is this survey's per-turn restore, present in every arm, and its turn is the baseline arm B" : "")))
            continue
        end
        if haskey(DOCUMENTED_INSTANCES, k)
            make, why = DOCUMENTED_INSTANCES[k]
            spec = first(make(1))
            push!(rows, SurveyRow(string(k), k, "documented instance: " * why, "", spec, make))
        elseif meta.rng_consumer !== nothing && haskey(meta.example.params, :rng_id)
            # A counter-RNG consumer (`ElementMeta.rng_consumer`): K copies sharing one stream id draw
            # identical kicks and the task warns; copy j takes its own id, 100 + j (the beam holds 99; the
            # registry example holds 1 for its class, which a beam on 1 would be warned about).
            spec = meta.example
            push!(rows, SurveyRow(string(k), k, "registry example, copy j on rng_id 100 + j", "", spec,
                                  kk -> ntuple(j -> _with(spec, :rng_id => 100 + j), kk)))
        else
            spec = meta.example
            push!(rows, SurveyRow(string(k), k, "registry example", "", spec))
        end
        # Every tracking method beyond the default is its own kernel (derived from the metadata).
        main = last(rows)
        if spec isa Octopus.ElementSpec
            for M in meta.tracking_methods
                M === typeof(Octopus.default_method(meta.spec_type)) && continue
                push!(rows, SurveyRow("$(k) $(nameof(M))", k, "tracking method; " * main.source, "",
                                      _with(spec, :tracking_method => M()),
                                      kk -> map(e -> _with(e, :tracking_method => M()), main.make(kk))))
            end
        end
        for (j, (v, ex)) in enumerate(pairs(meta.variant_examples))
            push!(rows, SurveyRow("$(k) variant $(j)", k, "variant example ($(_short(v; n=60)))", "", ex))
        end
    end
    gsb = Octopus.ELEMENT_META_BY_KIND[:gaussian_strong_beam]
    for r in option_rows()
        push!(rows, r)
    end
    if !isempty(gsb.example.params) && get(gsb.example.params, :ns, 1) != 1
        # the one-slice strong beam, the stored kernel alone (its owner's form since the API cleanup)
        push!(rows, SurveyRow("gaussian_strong_beam ns=1", :x, "option row", "",
                              GaussianStrongBeamSpec(; thin=gsb.example.params[:thin], ns=1)))
    end
    return map(_finish, rows), excluded
end

"""
    coverage_tripwire(rows, excluded)

The measured kinds (one main row per kind, labelled by the kind's name) plus
the excluded kinds must equal the registry's kinds, enumerated independently
through `registered_element_specs()` and each type's `kind`, with no kind both
measured and excluded and none twice. Fails the run by name otherwise (shown
red on the synthetic omission `OCTOPUS_SURVEY_DROP_KIND=<kind>`).
"""
function coverage_tripwire(rows, excluded)
    registry = Set{Symbol}(Octopus.kind(T) for T in Octopus.registered_element_specs())
    main = [r.kind for r in rows if r.label == string(r.kind)]
    excl = [k for (k, _) in excluded]
    measured = Set(main)
    problems = String[]
    length(main) == length(measured) || push!(problems, "a kind has two main rows")
    length(excl) == length(Set(excl)) || push!(problems, "a kind is excluded twice")
    both = intersect(measured, Set(excl))
    isempty(both) || push!(problems, "measured AND excluded: " * join(sort!(collect(both)), ", "))
    missing_ = setdiff(registry, union(measured, Set(excl)))
    isempty(missing_) || push!(problems, "registered but neither measured nor excluded: " * join(sort!(collect(missing_)), ", "))
    extra = setdiff(union(measured, Set(excl)), registry)
    isempty(extra) || push!(problems, "planned but not registered: " * join(sort!(collect(extra)), ", "))
    if !isempty(problems)
        error("SURVEY COVERAGE TRIPWIRE: the plan does not cover the registry (" * join(problems, "; ") *
              "). Every registered kind is measured or excluded with a reason.")
    end
    println("coverage tripwire: ", length(measured), " kinds measured + ", length(excl), " excluded = ",
            length(registry), " registered kinds (registered_element_specs)")
    return nothing
end

# ---------------------------------------------------------------------------
# The arms. Every arm is a fresh TrackingTask over (reset, K copies) and a
# fresh beam built from the same seed, so every timed turn tracks the same
# initial beam through one pass.
# ---------------------------------------------------------------------------
const POLICY = SURVEY.backend === :cuda ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy()

function survey_beam(n)
    set_global_rng!(seed=SURVEY.seed, method=:philox)
    return Beam(n, POLICY, Float64; optics=LinearOptics(; beta=BETA, alpha=(0.0, 0.0, 0.0)), emit=EMIT,
                cutoff=5.0, rng_id=99, charge=1.0, mc2=PMASS_EV, E0=E0, npart=1.0e11)
end

# `make` is a row's `make` (k -> K elements) or `nothing` for the baseline arm.
arm_line(make, k) = make === nothing ? (PhaseSpaceResetSpec(),) : (PhaseSpaceResetSpec(), make(k)...)
arm_task(line) = TrackingTask(line; policy=POLICY, record_turn_times=true, loss_report=true)

_sync() = SURVEY.backend === :cuda && CUDA.synchronize()

# FNV-1a over the bit patterns of the six coordinate arrays, in order: a stable
# digest (Base.hash is not) that two trees' runs of a row can be held equal by.
function coordinate_digest(beam)
    h = 0xcbf29ce484222325
    for a in coordinate_arrays(beam)
        for v in Array(a)
            u = reinterpret(UInt64, Float64(v))
            for s in 0:8:56
                h = (h ⊻ ((u >> s) & 0xff)) * 0x00000100000001b3
            end
        end
    end
    return string(h; base=16, pad=16)
end

# Compile and first pass of a row's arm, from turn 0: the PTX of every kernel
# compiled on the way (`dump_module=true`, so the callee holding the physics is
# in it, not only the entry), the compile wall time, the digest of the one-pass
# coordinates, the lost count and the x rms.
function prepare_arm(make, k)
    beam = survey_beam(SURVEY.n)
    entry = beam.reference
    task = arm_task(arm_line(make, k))
    io = IOBuffer()
    t0 = time()
    if SURVEY.backend === :cuda && SURVEY.sass
        CUDA.@device_code_ptx io=io dump_module=true execute!(task, beam; turns=1, start_turn=0)
    else
        execute!(task, beam; turns=1, start_turn=0)
    end
    _sync()
    compile_s = time() - t0
    stats = beam_statistics(beam)
    single_pass = getfield(task, :has_accelerating_cavity)
    result = (; compile_s, ptx=String(take!(io)), single_pass, digest=coordinate_digest(beam),
              dead=count_dead(beam), rms_x=stats.rms[1], rms_pz=stats.rms[6])
    # A second window, so the restore path compiles here too and no compile lands in a timed turn
    # (measured: without it the process's first timed turn after the capture held a compile,
    # 13.5 ms against 0.09 ms, in the 2026-12-07 smoke).
    single_pass ? execute_from_entry!(task, beam, entry) : execute!(task, beam; turns=2)
    _sync()
    return result
end

# A single-pass window from turn 0 on a beam the reset restores: the reset restores the coordinates, not the
# reference, and the executor moved the beam's reference to the chain's exit after the previous pass, so the entry
# reference is put back first (the coordinates the reset restores are normalized to it). Since plan step 8 a
# cavity's declared reference is checked against the executing beam's (the owner's answer 9), and a beam left at the
# exit is refused by name at the first cavity; before, it tracked at the exit reference unnoticed.
function execute_from_entry!(task, beam, entry)
    beam.reference === entry || Octopus._transition_reference!(beam, entry)
    return execute!(task, beam; turns=1, start_turn=0)
end

# One timed measurement of an arm: a fresh task and beam, WARMUP turns dropped
# (the first holds the reset's capture), the median of the next TURNS turns as
# `turn_timings` records them. A single-pass line (an accelerating cavity: a
# window may not re-traverse it) runs turn by turn from turn 0, the reset
# restoring the same beam each time; its pair arms are measured the same way.
function time_arm(make, k, single_pass::Bool)
    beam = survey_beam(SURVEY.n)
    entry = beam.reference
    task = arm_task(arm_line(make, k))
    nt = SURVEY.warmup + SURVEY.turns
    if single_pass
        tt = Float64[]
        for _ in 1:nt
            execute_from_entry!(task, beam, entry)
            _sync()
            push!(tt, only(turn_timings(task)))
        end
    else
        execute!(task, beam; turns=nt)
        _sync()
        tt = turn_timings(task)
    end
    length(tt) == nt || error("time_arm: turn_timings returned $(length(tt)) turns for $(nt) tracked")
    return median(tt[(SURVEY.warmup + 1):end])
end

# ---------------------------------------------------------------------------
# Static instruction counts: the PTX modules holding `cuda_track_kernel`,
# assembled by CUDA.jl's own ptxas (CUDA_Compiler_jll) with -v, disassembled
# by its nvdisasm.
# ---------------------------------------------------------------------------
function _compiler_tool(name)
    override = get(ENV, "OCTOPUS_SURVEY_" * uppercase(name), "")
    isempty(override) || return override
    jll = only(m for m in Base.loaded_modules_array() if nameof(m) === :CUDA_Compiler_jll)
    return Base.invokelatest(getfield(jll, Symbol("get_", name, "_path")))
end

# Every PTX module of a dump, by its CompilerJob header line; the tracking
# kernels are the jobs named `cuda_track_*kernel*` (the fused kernel
# `cuda_track_kernel!` and the strong-beam kernels of src/track/strong_beam_track.jl);
# the other jobs of the pass (the reset's copies, reductions) are listed, not counted.
function ptx_modules(ptx::AbstractString)
    parts = split(ptx, r"(?m)^(?=// PTX CompilerJob of MethodInstance for )")
    return [(first(split(p, '\n'; limit=2)), String(p)) for p in parts if startswith(p, "// PTX CompilerJob")]
end
_is_track_kernel(header) = occursin(r"cuda_track_\w*kernel", header)
track_kernel_modules(ptx::AbstractString) = [m for (h, m) in ptx_modules(ptx) if _is_track_kernel(h)]

const FP64_CLASS = ("DFMA", "DMUL", "DADD", "DSETP", "DMNMX", "MUFU")   # the record's class (section 9.6)

function analyze_module(ptx::String, path::String, arch::String)
    write(path * ".ptx", ptx)
    log = IOBuffer()
    run(pipeline(`$(_compiler_tool("ptxas")) -v -O3 --gpu-name $(arch) $(path).ptx -o $(path).cubin`; stdout=log, stderr=log))
    v = String(take!(log))
    write(path * ".ptxas_v.log", v)
    sass = read(`$(_compiler_tool("nvdisasm")) -c $(path).cubin`, String)
    write(path * ".sass", sass)
    # The entry's registers and cumulative stack (its callees' frames included) from its `Used` line;
    # spill bytes summed over every function of the module (the entry and its .func callees).
    grab(re) = (m = match(re, v); m === nothing ? -1 : parse(Int, m.captures[1]))
    total_of(re) = sum((parse(Int, m.captures[1]) for m in eachmatch(re, v)); init=0)
    counts = Dict{String,Int}()
    rcp = 0
    total = 0
    for ln in eachline(IOBuffer(sass))
        m = match(r"^\s*/\*[0-9a-f]+\*/\s+(?:@!?U?P\w+\s+)?([A-Z0-9_]+)((?:\.[A-Z0-9_]+)*)", ln)
        m === nothing && continue
        total += 1
        counts[m.captures[1]] = get(counts, m.captures[1], 0) + 1
        m.captures[1] == "MUFU" && startswith(m.captures[2], ".RCP64H") && (rcp += 1)
    end
    return (; registers=grab(r"Used (\d+) registers"), stack=grab(r"(\d+) bytes cumulative stack size"),
            spill_stores=total_of(r"(\d+) bytes spill stores"), spill_loads=total_of(r"(\d+) bytes spill loads"),
            sass=total, fp64=sum(get(counts, o, 0) for o in FP64_CLASS), mufu=get(counts, "MUFU", 0), rcp64h=rcp,
            calls=get(counts, "CALL", 0))
end

# Several fused segments (a line split around a non-fusable element) give
# several track kernels: registers, stack and spills are their maxima, the
# instruction counts their sums.
function combine_modules(results)
    isempty(results) && return nothing
    mx(f) = maximum(getfield(r, f) for r in results)
    sm(f) = sum(getfield(r, f) for r in results)
    return (; kernels=length(results), registers=mx(:registers), stack=mx(:stack), spill_stores=mx(:spill_stores),
            spill_loads=mx(:spill_loads), sass=sm(:sass), fp64=sm(:fp64), mufu=sm(:mufu), rcp64h=sm(:rcp64h), calls=sm(:calls))
end

# ---------------------------------------------------------------------------
# The run.
# ---------------------------------------------------------------------------
_slug(s) = replace(lowercase(s), r"[^a-z0-9]+" => "_")
function _survey_revision(source)
    source === nothing && return ("unknown", "unknown")
    # source is the loaded src/ itself. An archive under result/ can
    # inherit a parent checkout whose HEAD says nothing about that copy.
    git(args...) = readchomp(`git -C $source $args`)
    try
        git("ls-files", "--", "Octopus.jl") == "Octopus.jl" || return ("unknown", "unknown")
        head = git("rev-parse", "HEAD")
        status = git("status", "--porcelain", "--", ".")
        return head, isempty(status) ? "clean" : "MODIFIED"
    catch err
        err isa InterruptException && rethrow()
        return ("unknown", "unknown")
    end
end

function run_survey()
    t_start = time()
    commit, dirty = _survey_revision(OCTOPUS_SOURCE)
    println("gpu_element_survey: Octopus from ", something(OCTOPUS_SOURCE, "unknown"), " (commit ", commit, ", src/ ", dirty, ")")
    println("backend=", SURVEY.backend, " N=", SURVEY.n, " K=", SURVEY.k, " turns=", SURVEY.turns, " warmup=",
            SURVEY.warmup, " repeats=", SURVEY.repeats, " sass=", SURVEY.sass, " seed=", SURVEY.seed,
            " threads=", Threads.nthreads())
    rows, excluded = survey_plan()
    coverage_tripwire(rows, excluded)
    for (k, why) in excluded
        println("  excluded ", k, ": ", why)
    end
    subset = !isempty(SURVEY.only)
    if subset
        unknown = setdiff(SURVEY.only, [r.label for r in rows])
        isempty(unknown) || error("OCTOPUS_SURVEY_ONLY names rows the plan does not have: " * join(unknown, ", ") *
                                  "; the rows are: " * join((r.label for r in rows), ", "))
        rows = [r for r in rows if r.label in SURVEY.only]
    end
    labels = [r.label for r in rows]
    length(labels) == length(Set(labels)) || error("survey_plan: duplicate row labels")

    K = SURVEY.k
    drift_spec = DriftSpec(L=2.0)
    drift = k -> ntuple(_ -> drift_spec, k)
    arch = SURVEY.backend === :cuda ? "sm_" * join(split(string(CUDA.capability(CUDA.device())), '.')[1:2]) : ""
    device = SURVEY.backend === :cuda ? CUDA.name(CUDA.device()) : "cpu"
    dumpdir = splitext(SURVEY.out)[1] * "_kernels"
    mkpath(dirname(abspath(SURVEY.out)))
    SURVEY.sass && SURVEY.backend === :cuda && mkpath(dumpdir)

    # Compile every arm (the drift reference first), with its PTX.
    function prep(label, make)
        p = prepare_arm(make, K)
        jobs = ptx_modules(p.ptx)
        mods = [m for (h, m) in jobs if _is_track_kernel(h)]
        if SURVEY.sass && SURVEY.backend === :cuda
            write(joinpath(dumpdir, _slug(label) * "_jobs.txt"),
                  join((string(_is_track_kernel(h) ? "counted  " : "listed   ", h) for (h, _) in jobs), '\n') * "\n")
            make === nothing || !isempty(mods) ||
                @warn "row \"$(label)\": its pass compiled no tracking kernel; its instruction counts are absent" jobs=length(jobs)
        end
        isfinite(p.rms_x) || error("row \"$(label)\": non-finite coordinates after one pass of $(K) copies")
        p.dead == 0 || error("row \"$(label)\": $(p.dead) of $(SURVEY.n) particles lost in one pass of $(K) copies; " *
                             "the instance is not at a point where the survey times the whole kernel " *
                             "(give the kind a documented instance)")
        @printf("  compiled %-34s %7.1f s  digest %s  rms_x %.4e  rms_pz %.4e%s\n", label, p.compile_s, p.digest,
                p.rms_x, p.rms_pz, p.single_pass ? "  (single-pass)" : "")
        flush(stdout)
        return merge(p, (; mods))
    end
    println("compiling the arms (reset alone, the drift reference, then every row):")
    prep_b = prep("baseline B (reset alone)", nothing)
    prep_d = prep("drift reference D (L=2 m)", drift)
    preps = [prep(r.label, r.make) for r in rows]
    any_single = any(p.single_pass for p in preps)

    # The timing rounds: per round the baseline, then each row followed by the
    # drift reference, interleaved in one process.
    nrow = length(rows)
    X = fill(NaN, nrow, SURVEY.repeats); D = fill(NaN, nrow, SURVEY.repeats)
    B = Dict(false => fill(NaN, SURVEY.repeats), true => fill(NaN, SURVEY.repeats))
    println("timing: ", SURVEY.repeats, " rounds of ", nrow, " rows, each followed by the drift reference")
    for r in 1:SURVEY.repeats
        B[false][r] = time_arm(nothing, K, false)
        any_single && (B[true][r] = time_arm(nothing, K, true))
        for (i, (row, p)) in enumerate(zip(rows, preps))
            X[i, r] = time_arm(row.make, K, p.single_pass)
            D[i, r] = time_arm(drift, K, p.single_pass)
        end
        @printf("  round %d done (baseline %.4f ms/turn)\n", r, 1e3 * B[false][r])
        flush(stdout)
    end
    return (; rows, excluded, preps, prep_b, prep_d, X, D, B, arch, device, dumpdir, commit, dirty, subset, t_start)
end

function report_survey(s)
    K, N = SURVEY.k, SURVEY.n
    scale = 1.0e9 / (K * N)                              # seconds per turn -> ns per particle-element
    # Static counts (CPU work after the timing, so ptxas never shares the host with a timed turn).
    analyses = Vector{Any}(nothing, length(s.rows))
    if SURVEY.sass && SURVEY.backend === :cuda
        jobs = [(i, j, m) for (i, p) in enumerate(s.preps) for (j, m) in enumerate(p.mods)]
        drift_jobs = [(0, j, m) for (j, m) in enumerate(s.prep_d.mods)]
        println("static counts: ptxas -v and nvdisasm on ", length(jobs) + length(drift_jobs), " kernel module(s), arch ", s.arch)
        results = Dict{Tuple{Int,Int},Any}()
        lk = ReentrantLock()
        asyncmap(vcat(drift_jobs, jobs); ntasks=max(1, min(8, Sys.CPU_THREADS ÷ 2))) do (i, j, m)
            name = i == 0 ? "drift_reference" : _slug(s.rows[i].label)
            a = analyze_module(m, joinpath(s.dumpdir, "$(name)_m$(j)"), s.arch)
            lock(() -> (results[(i, j)] = a), lk)
        end
        drift_counts = combine_modules([results[(0, j)] for j in eachindex(s.prep_d.mods)])
        for i in eachindex(s.rows)
            analyses[i] = combine_modules([results[(i, j)] for j in eachindex(s.preps[i].mods)])
        end
    else
        drift_counts = nothing
    end
    cols = ["label", "kind", "source", "instance", "N", "K", "mode", "ns_per_pe_median", "ns_per_pe_min",
            "ns_per_pe_max", "drift_ns_per_pe_median", "ratio_to_drift_median", "turn_ms_median", "baseline_ms_median",
            "kernels", "registers", "stack_bytes", "spill_stores", "spill_loads", "sass_total", "fp64_class", "mufu",
            "mufu_rcp64h", "calls", "sass_per_element", "compile_s", "digest", "rms_x", "rms_pz"]
    out = IOBuffer()
    println(out, "# gpu_element_survey octopus_source=", something(OCTOPUS_SOURCE, "unknown"), " commit=", s.commit, " src=", s.dirty,
            " device=", s.device, " arch=", s.arch, " backend=", SURVEY.backend, " N=", N, " K=", K,
            " turns=", SURVEY.turns, " warmup=", SURVEY.warmup, " repeats=", SURVEY.repeats, " seed=", SURVEY.seed,
            " threads=", Threads.nthreads(), " julia=", VERSION, " date=", Libc.strftime("%Y-%m-%dT%H:%M:%S", time()))
    for (k, why) in s.excluded
        println(out, "# excluded\t", k, "\t", why)
    end
    println(out, join(cols, '\t'))
    println()
    @printf("%-34s %-22s %9s %19s %7s %5s %6s %8s %7s %5s %8s %8s  %s\n", "row", "kind", "ns/pe", "[min, max]",
            "x/drift", "regs", "spill", "SASS", "FP64", "MUFU", "SASS/el", "compile", "digest")
    flush(stdout)
    for (i, (row, p)) in enumerate(zip(s.rows, s.preps))
        b = s.B[p.single_pass]
        xs = (s.X[i, :] .- b) .* scale
        ds = (s.D[i, :] .- b) .* scale
        ratio = median(xs ./ ds)
        a = analyses[i]
        per_el = a === nothing ? NaN : a.sass / K
        g(f) = a === nothing ? -1 : getfield(a, f)
        vals = Any[row.label, row.kind, row.source, row.instance, N, K, p.single_pass ? "single-pass" : "multi-turn",
                   median(xs), minimum(xs), maximum(xs), median(ds), ratio, 1e3 * median(s.X[i, :]), 1e3 * median(b),
                   g(:kernels), g(:registers), g(:stack), g(:spill_stores), g(:spill_loads), g(:sass), g(:fp64), g(:mufu),
                   g(:rcp64h), g(:calls), per_el, p.compile_s, p.digest, p.rms_x, p.rms_pz]
        println(out, join((v isa AbstractFloat ? @sprintf("%.6g", v) : string(v) for v in vals), '\t'))
        @printf("%-34s %-22s %9.4f [%8.4f, %8.4f] %7.2f %5d %6d %8d %7d %5d %8.1f %7.1fs  %s\n", first(row.label, 34),
                row.kind, median(xs), minimum(xs), maximum(xs), ratio, g(:registers),
                max(g(:spill_stores), g(:spill_loads)), g(:sass), g(:fp64), g(:mufu), per_el, p.compile_s, p.digest)
    end
    write(SURVEY.out, take!(out))
    dmed = median((s.D .- s.B[false]') .* scale)
    @printf("\ndrift reference (DriftSpec(L=2.0)): %.4f ns per particle-element (median over every pair)\n", dmed)
    @printf("baseline B (the reset alone): %.4f ms per turn (median over rounds)\n", 1e3 * median(s.B[false]))
    drift_counts === nothing ||
        @printf("drift reference kernel: %d registers, %d SASS (%.1f per element), %d FP64-class, %d MUFU\n",
                drift_counts.registers, drift_counts.sass, drift_counts.sass / K, drift_counts.fp64, drift_counts.mufu)
    println("TSV -> ", abspath(SURVEY.out))
    SURVEY.sass && SURVEY.backend === :cuda && println("kernels -> ", abspath(s.dumpdir))
    @printf("wall %.1f s\n", time() - s.t_start)
    nkinds = count(r -> r.label == string(r.kind), s.rows)
    word = s.subset ? "SURVEY SUBSET" : "SURVEY COMPLETE"
    println(word, " rows=", length(s.rows), " kinds_measured=", nkinds, " kinds_excluded=", length(s.excluded),
            " backend=", SURVEY.backend, " N=", N, " K=", K)
    return nothing
end

report_survey(run_survey())
