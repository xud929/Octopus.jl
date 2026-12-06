#=
Device-time decomposition of the production CUDA turn (Table 6, Sec. 6.3).

This is test/examples/strong_strong_tracking.jl with the single execute! call
replaced by: warm-up turns, an uninstrumented steady-state window for the
wall-clock reference, and the same window again under CUDA.jl's in-process
CUPTI profiler (`CUDA.@profile`).  Protocol matches Sec. 6.1's solver-only
benchmark: 20 warm-up turns discarded, 10 steady-state turns measured.

The two execute! calls restart the task turn counter, which replays the
stochastic stream in the profiled segment.  That changes the physics of those
turns but not which kernels run or how long they take, and the profiled
segment's physics is discarded.  (See data/multiturn_deferred/README.md in the paper repository,
https://github.com/xud929/2026_octopus_cpc,
for why the restart matters when physics IS the output.)

Run (production point):
  OCTOPUS_USE_GPU=1 OCTOPUS_N_MACRO_ELE=2560000 OCTOPUS_N_MACRO_PRO=1024000 \
  OCTOPUS_DISABLE_MOMENTS=1 OCTOPUS_DISABLE_LUMINOSITY_OUTPUT=1 \
  PROF_WARMUP=20 PROF_TURNS=10 \
  julia --startup-file=no --project=. profiling/cuda_device_profile.jl

Do not run this while another job is using the GPU.

Not run by the gate's CUDA arm (the testset "CUDA-requiring validation scripts
run in the gate's CUDA arm" in the suite reads the line below): a
CUPTI-profiled fork of the strong-strong harness frozen at the paper's
production point, whose drift from the harness is priced in the ledger
(comprehensive audit 2026-10-18, F-201).

GATE-CUDA-ARM: excluded -- a CUDA.@profile fork of the strong-strong harness frozen at the paper's production point (F-201)
=#

#=
Strong-strong tracking example with two live beams.

This is the CONFIGURABLE development/testing harness: it exposes the solver
A/B selection, CUDA launch tuning, per-phase timing, and diagnostic/output
toggles through OCTOPUS_* environment variables, for use while developing the
solvers. For the clean, production-shaped example meant as a user guideline
(a small edit-these config block, no environment variables), see
examples/strong_strong_tracking.jl.

Run from the Octopus project root:

    julia --project=. test/examples/strong_strong_tracking.jl

This script is direct Julia construction of a realistic crab-crossing
electron-proton strong-strong case. The default run is intentionally small for
interactive testing. Use environment variables for larger runs:

    OCTOPUS_TURNS=100 OCTOPUS_N_MACRO_ELE=2560000 OCTOPUS_N_MACRO_PRO=1024000 julia --project=. test/examples/strong_strong_tracking.jl

Use CUDA for beam construction and tracking:

    OCTOPUS_USE_GPU=1 julia --project=. test/examples/strong_strong_tracking.jl

Select a CUDA device explicitly:

    OCTOPUS_USE_GPU=1 OCTOPUS_CUDA_DEVICE=1 julia --project=. test/examples/strong_strong_tracking.jl

This example uses the PIC solver by default. Select the Poisson solver with
OCTOPUS_SOLVER (pic | spectral | gaussian | gaussian_pic); an unrecognized name
is an error. The spectral grid/box can be overridden with
OCTOPUS_SPECTRAL_GRID="nx,ny" and OCTOPUS_SPECTRAL_DOMAIN_FACTOR for A/B timing:

    OCTOPUS_USE_GPU=1 OCTOPUS_SOLVER=spectral OCTOPUS_N_MACRO_ELE=2560000 OCTOPUS_N_MACRO_PRO=1024000 OCTOPUS_RECORD_TURN_TIMES=1 julia --project=. test/examples/strong_strong_tracking.jl

The soft-Gaussian solver is also available as a commented alternative below the
solver construction.

Run the high-energy weak-strong limiting case by making the electron beam
effectively rigid. Energies are supplied in GeV for these convenience knobs:

    OCTOPUS_WEAK_STRONG_LIMIT=1 julia --project=. test/examples/strong_strong_tracking.jl
    OCTOPUS_ELECTRON_ENERGY_GEV=1e100 julia --project=. test/examples/strong_strong_tracking.jl

Disable the beam-beam collision while retaining both complete ring lines:

    OCTOPUS_DISABLE_COLLISION=1 julia --project=. test/examples/strong_strong_tracking.jl

Control the PIC longitudinal potential-difference kick. It is enabled by default:

    OCTOPUS_PIC_LONGITUDINAL_KICK=1 julia --project=. test/examples/strong_strong_tracking.jl
    OCTOPUS_PIC_LONGITUDINAL_KICK=0 julia --project=. test/examples/strong_strong_tracking.jl

Select the slice-pair schedule -- every solver's `batch_mode`, read on CPU and CUDA
(the spectral 6D loop reads it on CPU; its CUDA route has one schedule and says so):

    OCTOPUS_PIC_BATCH_MODE=sequential julia --project=. test/examples/strong_strong_tracking.jl
    OCTOPUS_PIC_BATCH_MODE=wavefront julia --project=. test/examples/strong_strong_tracking.jl

Compute PIC luminosity every N turns. Use 0 to disable luminosity computation:

    OCTOPUS_PIC_LUMINOSITY_EVERY=10 julia --project=. test/examples/strong_strong_tracking.jl

Select an independent luminosity grid or deposition method. `INHERIT` (the
default) follows the force `deposit_method`; `CIC` and `TSC` override it:

    OCTOPUS_PIC_LUMINOSITY_GRID=128,128 OCTOPUS_PIC_LUMINOSITY_DEPOSIT_METHOD=TSC julia --project=. test/examples/strong_strong_tracking.jl

The persistent slice-pair Green cache is the default for CPU and CUDA task
execution. Disable it to run an uncached reference comparison:

    OCTOPUS_PIC_GREEN_CACHE=true julia --project=. test/examples/strong_strong_tracking.jl
    OCTOPUS_PIC_GREEN_CACHE=false julia --project=. test/examples/strong_strong_tracking.jl

Tune the slice-pair Green cache. `GROWTH=0.20` builds cached
grids 1.20 times larger than the current request:

    OCTOPUS_PIC_GREEN_CACHE=true OCTOPUS_PIC_GREEN_CACHE_MIN_RATIO=0.50 OCTOPUS_PIC_GREEN_CACHE_GROWTH=0.20 julia --project=. test/examples/strong_strong_tracking.jl

Disable CUDA PIC asynchronous field solves for comparison:

    OCTOPUS_USE_GPU=1 OCTOPUS_CUDA_PIC_ASYNC=0 julia --project=. test/examples/strong_strong_tracking.jl

Disable CUDA PIC batched FFT field solves for comparison:

    OCTOPUS_USE_GPU=1 OCTOPUS_CUDA_PIC_BATCH_FFT=0 julia --project=. test/examples/strong_strong_tracking.jl

Disable CUDA PIC wavefront-level batched FFTs for comparison:

    OCTOPUS_USE_GPU=1 OCTOPUS_PIC_BATCH_MODE=wavefront OCTOPUS_CUDA_PIC_WAVEFRONT_FFT=0 julia --project=. test/examples/strong_strong_tracking.jl

Print statistics for the default slice-pair Green cache:

    OCTOPUS_USE_GPU=1 OCTOPUS_PIC_BATCH_MODE=wavefront OCTOPUS_PIC_GREEN_CACHE=true OCTOPUS_PIC_CACHE_STATS=1 julia --project=. test/examples/strong_strong_tracking.jl

Test the indexed CUDA wavefront path. It skips compact gather/scatter and
deposits/kicks through slice index vectors while leaving canonical particle
order unchanged:

    OCTOPUS_USE_GPU=1 OCTOPUS_PIC_BATCH_MODE=wavefront OCTOPUS_CUDA_PIC_INDEXED_WAVEFRONT=1 julia --project=. test/examples/strong_strong_tracking.jl

Log CUDA memory every N turns:

    OCTOPUS_USE_GPU=1 OCTOPUS_CUDA_MEMORY_LOG_EVERY=10 julia --project=. test/examples/strong_strong_tracking.jl

Print CUDA PIC phase timings:

    OCTOPUS_USE_GPU=1 OCTOPUS_CUDA_PIC_TIMING=1 julia --project=. test/examples/strong_strong_tracking.jl

Record synchronized complete-turn timings and optionally write them as TSV:

    OCTOPUS_USE_GPU=1 OCTOPUS_RECORD_TURN_TIMES=1 OCTOPUS_TURN_TIMING_PATH=result/pic_turn_times.tsv julia --project=. test/examples/strong_strong_tracking.jl

Benchmark fused CUDA launch geometry through the public policy interface. PIC
family overrides are optional and otherwise inherit `CUDA_THREADS`:

    OCTOPUS_USE_GPU=1 OCTOPUS_CUDA_THREADS=256 OCTOPUS_CUDA_BLOCKS=auto julia --project=. test/examples/strong_strong_tracking.jl
    OCTOPUS_USE_GPU=1 OCTOPUS_CUDA_PIC_DEPOSITION_THREADS=128 julia --project=. test/examples/strong_strong_tracking.jl

Print additive field subphase timings. This disables async PIC field solves for
diagnosis:

    OCTOPUS_USE_GPU=1 OCTOPUS_CUDA_PIC_TIMING=1 OCTOPUS_CUDA_PIC_TIMING_DETAIL=1 julia --project=. test/examples/strong_strong_tracking.jl

Output is ONE run artifact, `result/pic_hcc.h5` (`/luminosity/ip`,
`/moments/electron`, `/moments/proton`; read with `TaskOutput(path)` or
`MomentOutput(path; name = ...)`), unless both outputs are disabled. Artifact
form since 2026-10-19 (fix batch unit X): the per-observer moment files and
the `luminosity_path` keyword this copy still used were retired 2026-08-17/18,
so until then only the documented both-outputs-disabled invocation could run
(comprehensive audit 2026-10-18, F-201).
=#

if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
using CUDA
end
using .Octopus

input = (
    case_name = "pic_hcc",
    result_dir = joinpath(@__DIR__, "..", "result"),
    seed = 123456789,
    total_turns = 50000,
    default_demo_macroparticles = 200,
    crossing_angle = 12.5e-3,

    electron = (
        charge = -1.0,
        mass = EMASS_EV,
        energy = 10.0e9,
        n_particle = 1.7203e11,
        n_macro = 2560000,
        cutoff = 5.0,
        sigma = (106.0e-6, 9.5e-6, 0.7e-2),
        beta = (0.55, 0.056, 0.7e-2 / 5.5e-4),
        alpha = (0.0, 0.0, 0.0),
        crab_beta = (150.0, 30.0, 0.7e-2 / 5.5e-4),
        tune = (0.08, 0.14, -0.069),
        chromaticity = (1.0, 1.0),
        crab_frequency = 394.0e6,
        crab_strength_x = (tan(12.5e-3) / sqrt(150.0 * 0.55), 0.0, 0.0),
        crab_strength_y = (0.0, 0.0, 0.0),
        crab_phase = (0.0, 0.0, 0.0),
        radiation_damping_turns = (4000.0, 4000.0, 2000.0),
    ),

    proton = (
        charge = 1.0,
        mass = PMASS_EV,
        energy = 275.0e9,
        n_particle = 0.6881e11,
        n_macro = 1024000,
        cutoff = 5.0,
        sigma = (95.0e-6, 8.5e-6, 6.0e-2),
        beta = (0.8, 0.072, 6.0e-2 / 6.6e-4),
        alpha = (0.0, 0.0, 0.0),
        crab_beta = (1300.0, 30.0, 6.0e-2 / 6.6e-4),
        tune = (0.228, 0.210, -0.01),
        chromaticity = (2.0, 2.0),
        crab_frequency = 197.0e6,
        crab_strength_x = (
            tan(12.5e-3) / sqrt(1300.0 * 0.8) * 4.0 / 3.0,
            -tan(12.5e-3) / sqrt(1300.0 * 0.8) / 3.0,
            0.0,
        ),
        crab_strength_y = (0.0, 0.0, 0.0),
        crab_phase = (0.0, 0.0, 0.0),
    ),

    slicing = (
        zslice = 15,
        center = :centroid,
    ),

    solver = (
        pic_grid = (128, 128),
        pic_deposit_method = :CIC,
        pic_luminosity_deposit_method = nothing,
        pic_green_type = :integrated,
        pic_green_cache_min_ratio = 0.50,
        pic_green_cache_growth = 0.25,
        min_sigma = 1.0e-12,
        luminosity_scale = nothing,
    ),

    output = (
        artifact_file = "pic_hcc.h5",
        moment_start = 0,
        moment_step = 1,
        moment_capacity = 100,
    ),
)

turns = parse(Int, get(ENV, "OCTOPUS_TURNS", "2"))
common_n_macro = get(ENV, "OCTOPUS_N_MACRO", "")
n_macro_ele = parse(Int, get(ENV, "OCTOPUS_N_MACRO_ELE",
                             isempty(common_n_macro) ? string(input.default_demo_macroparticles) : common_n_macro))
n_macro_pro = parse(Int, get(ENV, "OCTOPUS_N_MACRO_PRO",
                             isempty(common_n_macro) ? string(input.default_demo_macroparticles) : common_n_macro))

use_gpu = get(ENV, "OCTOPUS_USE_GPU", "0") == "1"
if use_gpu
    import CUDA
    CUDA.functional(false) || error("OCTOPUS_USE_GPU=1 requested, but CUDA.functional(false) is false.")
end
policy = if use_gpu
    cuda_device_env = get(ENV, "OCTOPUS_CUDA_DEVICE", "")
    cuda_device = isempty(cuda_device_env) ? nothing : parse(Int, cuda_device_env)
    cuda_threads = parse(Int, get(ENV, "OCTOPUS_CUDA_THREADS", "256"))
    cuda_blocks_text = lowercase(get(ENV, "OCTOPUS_CUDA_BLOCKS", "auto"))
    cuda_blocks = cuda_blocks_text == "auto" ? :auto : parse(Int, cuda_blocks_text)
    CUDAExecutionPolicy(device = cuda_device,
        launch = CUDALaunchConfig(threads = cuda_threads, blocks = cuda_blocks))
else
    cpu_threads_text = lowercase(get(ENV, "OCTOPUS_CPU_THREADS", "auto"))
    cpu_threads = cpu_threads_text == "auto" ? :auto : parse(Int, cpu_threads_text)
    CPUThreadsExecutionPolicy(threads = cpu_threads)
end
set_global_rng!(seed = input.seed, method = :philox)

ele = input.electron
pro = input.proton
weak_strong_limit = get(ENV, "OCTOPUS_WEAK_STRONG_LIMIT", "0") in
                    ("1", "true", "TRUE", "yes", "YES")
electron_energy = if haskey(ENV, "OCTOPUS_ELECTRON_ENERGY_GEV")
    parse(Float64, ENV["OCTOPUS_ELECTRON_ENERGY_GEV"]) * 1.0e9
elseif weak_strong_limit
    1.0e100 * 1.0e9
else
    ele.energy
end
proton_energy = haskey(ENV, "OCTOPUS_PROTON_ENERGY_GEV") ?
    parse(Float64, ENV["OCTOPUS_PROTON_ENERGY_GEV"]) * 1.0e9 :
    pro.energy

beam_ele = Beam(n_macro_ele, policy, Float64;
    beta = ele.beta,
    alpha = ele.alpha,
    emit = ele.sigma .^ 2 ./ ele.beta,
    cutoff = ele.cutoff,
    rng_id = 1,
    charge = ele.charge,
    mc2 = ele.mass,
    E0 = electron_energy,
    npart = ele.n_particle,
)

beam_pro = Beam(n_macro_pro, policy, Float64;
    beta = pro.beta,
    alpha = pro.alpha,
    emit = pro.sigma .^ 2 ./ pro.beta,
    cutoff = pro.cutoff,
    rng_id = 2,
    charge = pro.charge,
    mc2 = pro.mass,
    E0 = proton_energy,
    npart = pro.n_particle,
)

eltype(beam_ele.rep.x) === Float64 || error("electron beam tracking arrays must be Float64")
eltype(beam_pro.rep.x) === Float64 || error("proton beam tracking arrays must be Float64")

slicing = LongitudinalSlicing(;
    method = :normal_quantile,
    nslices = input.slicing.zslice,
    center_position = input.slicing.center,
)

# OCTOPUS_PIC_GREEN_CACHE is true or false since plan step 5 (owner decision 19);
# its removed words and the removed knob variables are refused by name, never
# ignored.
for old in ("OCTOPUS_PIC_SLICE_PAIR_GREEN_MIN_RATIO", "OCTOPUS_CUDA_PIC_SLICE_PAIR_GREEN_MIN_RATIO",
            "OCTOPUS_PIC_SLICE_PAIR_GREEN_GROWTH", "OCTOPUS_CUDA_PIC_SLICE_PAIR_GREEN_GROWTH")
    haskey(ENV, old) && error("$(old) was removed with the green_cache switch (owner decision 19); set " *
                              replace(old, "SLICE_PAIR_GREEN" => "GREEN_CACHE") * " instead")
end
pic_green_cache = let word = lowercase(get(ENV, "OCTOPUS_PIC_GREEN_CACHE", "true"))
    word in ("slice_pair", "none") && error("OCTOPUS_PIC_GREEN_CACHE=$(word) was removed with the green_cache " *
        "switch (owner decision 19); set OCTOPUS_PIC_GREEN_CACHE=$(word == "none" ? "false" : "true")")
    word in ("true", "false") || error("OCTOPUS_PIC_GREEN_CACHE must be true or false; got $(repr(word))")
    word == "true"
end
pic_green_cache_min_ratio = parse(Float64, get(ENV, "OCTOPUS_PIC_GREEN_CACHE_MIN_RATIO",
                                                    get(ENV, "OCTOPUS_CUDA_PIC_GREEN_CACHE_MIN_RATIO",
                                                        string(input.solver.pic_green_cache_min_ratio))))
pic_green_cache_growth = parse(Float64, get(ENV, "OCTOPUS_PIC_GREEN_CACHE_GROWTH",
                                                 get(ENV, "OCTOPUS_CUDA_PIC_GREEN_CACHE_GROWTH",
                                                     string(input.solver.pic_green_cache_growth))))
pic_longitudinal_kick = get(ENV, "OCTOPUS_PIC_LONGITUDINAL_KICK", "1") in ("1", "true", "TRUE", "yes", "YES")
pic_batch_mode = Symbol(lowercase(get(ENV, "OCTOPUS_PIC_BATCH_MODE", "wavefront")))
cuda_pic_async = get(ENV, "OCTOPUS_CUDA_PIC_ASYNC", "1") in ("1", "true", "TRUE", "yes", "YES")
cuda_pic_batch_fft = get(ENV, "OCTOPUS_CUDA_PIC_BATCH_FFT", "1") in ("1", "true", "TRUE", "yes", "YES")
cuda_pic_wavefront_fft = get(ENV, "OCTOPUS_CUDA_PIC_WAVEFRONT_FFT", "1") in ("1", "true", "TRUE", "yes", "YES")
cuda_pic_indexed_wavefront = get(ENV, "OCTOPUS_CUDA_PIC_INDEXED_WAVEFRONT", "1") in ("1", "true", "TRUE", "yes", "YES")
pic_luminosity_every = parse(Int, get(ENV, "OCTOPUS_PIC_LUMINOSITY_EVERY", "1"))
pic_luminosity_grid = if haskey(ENV, "OCTOPUS_PIC_LUMINOSITY_GRID")
    values = parse.(Int, split(ENV["OCTOPUS_PIC_LUMINOSITY_GRID"], ','))
    length(values) == 2 || error("OCTOPUS_PIC_LUMINOSITY_GRID must be nx,ny")
    (values[1], values[2])
else
    nothing
end
pic_luminosity_deposit_method = if haskey(ENV, "OCTOPUS_PIC_LUMINOSITY_DEPOSIT_METHOD")
    value = uppercase(ENV["OCTOPUS_PIC_LUMINOSITY_DEPOSIT_METHOD"])
    value == "INHERIT" ? nothing : Symbol(value)
else
    input.solver.pic_luminosity_deposit_method
end
pic_luminosity_schedule =
    pic_luminosity_every < 0 ? error("OCTOPUS_PIC_LUMINOSITY_EVERY must be >= 0") :
    pic_luminosity_every == 0 ? AtTurns(Int[]) :
    pic_luminosity_every == 1 ? nothing :
    EveryNSteps(step = pic_luminosity_every)
record_turn_times = get(ENV, "OCTOPUS_RECORD_TURN_TIMES", "0") in
                    ("1", "true", "TRUE", "yes", "YES")
diagnostics = StrongStrongDiagnostics(;
    record_turn_times,
    memory_log_every = parse(Int, get(ENV, "OCTOPUS_CUDA_MEMORY_LOG_EVERY", "0")),
    pic_timing = get(ENV, "OCTOPUS_CUDA_PIC_TIMING", "0") in
                 ("1", "true", "TRUE", "yes", "YES"),
    pic_timing_detail = get(ENV, "OCTOPUS_CUDA_PIC_TIMING_DETAIL", "0") in
                        ("1", "true", "TRUE", "yes", "YES"),
    cache_stats = get(ENV, "OCTOPUS_PIC_CACHE_STATS", "0") in
                  ("1", "true", "TRUE", "yes", "YES"),
    nvtx = get(ENV, "OCTOPUS_CUDA_NVTX", "0") in
           ("1", "true", "TRUE", "yes", "YES"),
)
disable_moments = get(ENV, "OCTOPUS_DISABLE_MOMENTS", "0") in
                  ("1", "true", "TRUE", "yes", "YES")
disable_luminosity_output = get(ENV, "OCTOPUS_DISABLE_LUMINOSITY_OUTPUT", "0") in
                            ("1", "true", "TRUE", "yes", "YES")
disable_collision = get(ENV, "OCTOPUS_DISABLE_COLLISION", "0") in
                    ("1", "true", "TRUE", "yes", "YES")
moment_capacity = parse(Int, get(ENV, "OCTOPUS_MOMENT_CAPACITY",
                                 string(input.output.moment_capacity)))
optional_cuda_pic_threads(key) = haskey(ENV, key) ? parse(Int, ENV[key]) : nothing
cuda_pic_launch = CUDAPICLaunchConfig(
    gather_scatter_threads = optional_cuda_pic_threads("OCTOPUS_CUDA_PIC_GATHER_SCATTER_THREADS"),
    deposition_threads = optional_cuda_pic_threads("OCTOPUS_CUDA_PIC_DEPOSITION_THREADS"),
    kick_threads = optional_cuda_pic_threads("OCTOPUS_CUDA_PIC_KICK_THREADS"),
    field_threads = optional_cuda_pic_threads("OCTOPUS_CUDA_PIC_FIELD_THREADS"),
    spectral_threads = optional_cuda_pic_threads("OCTOPUS_CUDA_PIC_SPECTRAL_THREADS"),
    green_threads = optional_cuda_pic_threads("OCTOPUS_CUDA_PIC_GREEN_THREADS"),
    luminosity_threads = optional_cuda_pic_threads("OCTOPUS_CUDA_PIC_LUMINOSITY_THREADS"),
)
cuda_pic_backend_configurations = use_gpu ? (cuda_pic_launch,) : ()
# PIC is the default solver. To use the soft-Gaussian solver instead, comment
# out the PICPoissonSolver construction below and uncomment this block. It
# replaces the grid PIC field solve with sliced Gaussian moments and a
# closed-form Bassetti-Erskine kick; see docs/theory/beam_beam_longitudinal_kick.md.
#
# solver = GaussianPoissonSolver(;
#     slicing = slicing,
#     min_sigma = input.solver.min_sigma,
#     luminosity_scale = input.solver.luminosity_scale,
#     longitudinal_kick = true,
#     virtual_drift = :hirata,      # :hirata, :chromatic, or :exact
#     include_sigma_xy = false,     # true for the full coupled transverse covariance
#     batch_mode = :wavefront,      # :wavefront or :sequential
# )
#
# Or the spectral sine-series solver (Dirichlet box + DST/DCT field solve). The
# grid follows N_thin ~ 5*domain_factor*sigma_x/sigma_y for flat beams (see
# docs/theory/spectral_sine_poisson_solver.md). With `longitudinal_kick=true` it applies
# the same synchro-beam drift and potential-difference pz structure as the PIC
# path. CUDA supports method=:grid only; method=:grid_free is CPU-only.
#
# Recommended CUDA production setting for the ~11:1 flat beams: grid=(127, 383),
# domain_factor=8. This matches the analytic/PIC kick to ~1% (both beams, all of
# x/y/z) and is ~6x faster than grid=(128,1024)/16 on GPU. Through the full example
# beamline at the production case it is ~1.5x the PIC solver (0.46 vs 0.31 s/turn on
# an RTX 4500 Ada), comparable but not at parity. The odd sizes are deliberate: a grid dimension
# N gives a DST/DCT extension of length 2(N+1), so N = 2^k-1 (127, 383, 511, ...)
# makes that a power of two and the CUDA real-FFT optimal. See the optimization
# history for the CPU/CUDA performance campaign.
#
# solver = SpectralPoissonSolver(;
#     slicing = slicing,
#     luminosity_scale = input.solver.luminosity_scale,
#     grid = (127, 383),            # ~11:1 flat production beams; (127,127) for round
#     domain_factor = 8.0,
#     method = :grid,               # :grid (fast, CUDA) or :grid_free (CPU only)
#     longitudinal_kick = true,
# )

# Solver selection via OCTOPUS_SOLVER (pic | spectral | gaussian | gaussian_pic);
# defaults to pic. An unrecognized name is an error rather than a silent fallback.
# The spectral grid/domain_factor can be overridden with OCTOPUS_SPECTRAL_GRID
# ("nx,ny") and OCTOPUS_SPECTRAL_DOMAIN_FACTOR for A/B benchmarking; the
# Gaussian-subtracted PIC grid with OCTOPUS_GPIC_GRID ("nx,ny").
solver_name = lowercase(get(ENV, "OCTOPUS_SOLVER", "pic"))
solver_name in ("pic", "spectral", "gaussian", "gaussian_pic") || error(
    "OCTOPUS_SOLVER must be one of pic, spectral, gaussian, gaussian_pic; got $(repr(solver_name))")
spectral_grid = let v = get(ENV, "OCTOPUS_SPECTRAL_GRID", "127,383")
    parts = parse.(Int, split(v, ',')); (parts[1], parts[2])
end
spectral_domain_factor = parse(Float64, get(ENV, "OCTOPUS_SPECTRAL_DOMAIN_FACTOR", "8.0"))
spectral_field_precision = Symbol(lowercase(get(ENV, "OCTOPUS_SPECTRAL_FIELD_PRECISION", "double")))
gpic_grid = let v = get(ENV, "OCTOPUS_GPIC_GRID", "64,64")
    parts = parse.(Int, split(v, ',')); (parts[1], parts[2])
end

solver = if solver_name == "spectral"
    SpectralPoissonSolver(;
        slicing = slicing,
        luminosity_scale = input.solver.luminosity_scale,
        grid = spectral_grid,
        domain_factor = spectral_domain_factor,
        method = :grid,
        field_precision = spectral_field_precision,
        longitudinal_kick = pic_longitudinal_kick,
        # The solvers' one schedule keyword (2026-09-04); the spectral 6D loop
        # reads it on CPU, the CUDA route records that it has one schedule.
        batch_mode = pic_batch_mode,
    )
elseif solver_name == "gaussian"
    GaussianPoissonSolver(;
        slicing = slicing,
        min_sigma = input.solver.min_sigma,
        luminosity_scale = input.solver.luminosity_scale,
        longitudinal_kick = pic_longitudinal_kick,
        batch_mode = pic_batch_mode,
    )
elseif solver_name == "gaussian_pic"
    GaussianPICPoissonSolver(;
        slicing = slicing,
        luminosity_scale = input.solver.luminosity_scale,
        grid = gpic_grid,
        deposit_method = input.solver.pic_deposit_method,
        green_type = input.solver.pic_green_type,
        green_cache = pic_green_cache,
        longitudinal_kick = pic_longitudinal_kick,
        batch_mode = pic_batch_mode,
        cuda_async = cuda_pic_async,
        cuda_batch_fft = cuda_pic_batch_fft,
        cuda_wavefront_fft = cuda_pic_wavefront_fft,
        cuda_indexed_wavefront = cuda_pic_indexed_wavefront,
        luminosity_schedule = pic_luminosity_schedule,
        backend_configurations = cuda_pic_backend_configurations,
    )
else
    PICPoissonSolver(;
        slicing = slicing,
        luminosity_scale = input.solver.luminosity_scale,
        grid = input.solver.pic_grid,
        deposit_method = input.solver.pic_deposit_method,
        green_type = input.solver.pic_green_type,
        green_cache = pic_green_cache,
        green_cache_min_ratio = pic_green_cache_min_ratio,
        green_cache_growth = pic_green_cache_growth,
        longitudinal_kick = pic_longitudinal_kick,
        batch_mode = pic_batch_mode,
        cuda_async = cuda_pic_async,
        cuda_batch_fft = cuda_pic_batch_fft,
        cuda_wavefront_fft = cuda_pic_wavefront_fft,
        cuda_indexed_wavefront = cuda_pic_indexed_wavefront,
        luminosity_schedule = pic_luminosity_schedule,
        luminosity_grid = pic_luminosity_grid,
        luminosity_deposit_method = pic_luminosity_deposit_method,
        backend_configurations = cuda_pic_backend_configurations,
    )
end

electron_tccb2ip = Linear6DSpec{Float64}(;
    beta1 = ele.crab_beta,
    beta2 = ele.beta,
    alpha1 = ele.alpha,
    alpha2 = ele.alpha,
    dmu = (pi / 2.0, 0.0, 0.0),
)
electron_tccb2ip_inv = Linear6DSpec{Float64}(matrix = inv(Matrix(Linear6D(electron_tccb2ip))))

electron_ip2tcca = Linear6DSpec{Float64}(;
    beta1 = ele.beta,
    beta2 = ele.crab_beta,
    alpha1 = ele.alpha,
    alpha2 = ele.alpha,
    dmu = (pi / 2.0, 0.0, 0.0),
)
electron_ip2tcca_inv = Linear6DSpec{Float64}(matrix = inv(Matrix(Linear6D(electron_ip2tcca))))

electron_tccb = ThinCrabCavitySpec{3}(ele.crab_frequency;
    strengthX = ele.crab_strength_x,
    strengthY = ele.crab_strength_y,
    phase = ele.crab_phase,
)
electron_tcca = ThinCrabCavitySpec{3}(ele.crab_frequency;
    strengthX = ele.crab_strength_x,
    strengthY = ele.crab_strength_y,
    phase = ele.crab_phase,
)

electron_one_turn = Linear6DSpec{Float64}(;
    beta1 = ele.beta,
    beta2 = ele.beta,
    alpha1 = ele.alpha,
    alpha2 = ele.alpha,
    dmu = 2pi .* ele.tune,
)
electron_chrom = ChromaticityKickSpec{Float64}(;
    xi = ele.chromaticity,
    beta = ele.beta,
    alpha = ele.alpha,
)
electron_rad = LumpedRadSpec{Float64}(;
    damping_turns = ele.radiation_damping_turns,
    beta = ele.beta,
    alpha = ele.alpha,
    emit = ele.sigma .^ 2 ./ ele.beta,
    is_damping = true,
    is_excitation = true,
    rng_id = 3,
)

proton_tccb2ip = Linear6DSpec{Float64}(;
    beta1 = pro.crab_beta,
    beta2 = pro.beta,
    alpha1 = pro.alpha,
    alpha2 = pro.alpha,
    dmu = (pi / 2.0, 0.0, 0.0),
)
proton_tccb2ip_inv = Linear6DSpec{Float64}(matrix = inv(Matrix(Linear6D(proton_tccb2ip))))

proton_ip2tcca = Linear6DSpec{Float64}(;
    beta1 = pro.beta,
    beta2 = pro.crab_beta,
    alpha1 = pro.alpha,
    alpha2 = pro.alpha,
    dmu = (pi / 2.0, 0.0, 0.0),
)
proton_ip2tcca_inv = Linear6DSpec{Float64}(matrix = inv(Matrix(Linear6D(proton_ip2tcca))))

proton_tccb = ThinCrabCavitySpec{3}(pro.crab_frequency;
    strengthX = pro.crab_strength_x,
    strengthY = pro.crab_strength_y,
    phase = pro.crab_phase,
)
proton_tcca = ThinCrabCavitySpec{3}(pro.crab_frequency;
    strengthX = pro.crab_strength_x,
    strengthY = pro.crab_strength_y,
    phase = pro.crab_phase,
)

proton_one_turn = Linear6DSpec{Float64}(;
    beta1 = pro.beta,
    beta2 = pro.beta,
    alpha1 = pro.alpha,
    alpha2 = pro.alpha,
    dmu = 2pi .* pro.tune,
)
proton_chrom = ChromaticityKickSpec{Float64}(;
    xi = pro.chromaticity,
    beta = pro.beta,
    alpha = pro.alpha,
)

lb = LorentzBoostSpec(input.crossing_angle)
rlb = RevLorentzBoostSpec(input.crossing_angle)
ip = StrongStrongCollision(:ip; poisson_solver = solver)
collision_elements = disable_collision ? () : (ip,)

mkpath(input.result_dir)
artifact_path = joinpath(input.result_dir, input.output.artifact_file)
moment_schedule = EveryNSteps(;
    start = input.output.moment_start,
    stop = input.total_turns,
    step = input.output.moment_step,
)
electron_observers = disable_moments ? () : (
    ScheduledObserver(MomentObserver(; name = "electron"), moment_schedule),
)
proton_observers = disable_moments ? () : (
    ScheduledObserver(MomentObserver(; name = "proton"), moment_schedule),
)
# The harness's rule, copied with the artifact form: with both outputs off
# nothing needs the artifact and it is dropped whole; with the moment views on
# the artifact exists and the luminosity channel writes whenever the collision
# evaluates, so suppressing only the luminosity rows is honest only when
# luminosity evaluation itself is off.
disable_artifact = disable_luminosity_output && disable_moments
if disable_luminosity_output && !disable_moments && pic_luminosity_every != 0
    error("OCTOPUS_DISABLE_LUMINOSITY_OUTPUT=1 cannot suppress the " *
          "luminosity channel while the artifact exists for the moment " *
          "views and the collision still evaluates luminosity: also set " *
          "OCTOPUS_PIC_LUMINOSITY_EVERY=0, or OCTOPUS_DISABLE_MOMENTS=1 " *
          "to drop the artifact whole.")
end

line_ele = (
    electron_tccb2ip_inv,
    electron_tccb,
    electron_tccb2ip,
    lb,
    collision_elements...,
    rlb,
    electron_ip2tcca,
    electron_tcca,
    electron_ip2tcca_inv,
    electron_one_turn,
    electron_chrom,
    electron_rad,
    electron_observers...,
)

line_pro = (
    proton_tccb2ip_inv,
    proton_tccb,
    proton_tccb2ip,
    lb,
    collision_elements...,
    rlb,
    proton_ip2tcca,
    proton_tcca,
    proton_ip2tcca_inv,
    proton_one_turn,
    proton_chrom,
    proton_observers...,
)

task = StrongStrongTask(line_ele, line_pro;
    artifact = disable_artifact ? nothing :
               RunArtifact(artifact_path; capacity = moment_capacity),
    diagnostics,
)
# --- device-time decomposition (CUDA.jl in-process CUPTI profiler) ---
# Protocol mirrors Sec 6.1's solver-only benchmark: discard warm-up turns,
# profile the steady-state turns.  The two calls restart the task turn counter,
# which replays the stochastic stream in the profiled segment; that changes the
# physics of those turns but not which kernels run or how long they take, and
# the profiled segment's physics is discarded.
let warm = parse(Int, get(ENV, "PROF_WARMUP", "20")),
    nprof = parse(Int, get(ENV, "PROF_TURNS", "10"))

    execute!(task, beam_ele, beam_pro; turns = warm)

    # wall-clock reference for the same steady-state window, uninstrumented
    CUDA.synchronize()
    t0 = time_ns()
    execute!(task, beam_ele, beam_pro; turns = nprof)
    CUDA.synchronize()
    wall = (time_ns() - t0) / 1e9
    println("PROFILE_WALL_UNINSTRUMENTED_S_PER_TURN = ", wall / nprof)

    prof = CUDA.@profile trace=true execute!(task, beam_ele, beam_pro; turns = nprof)
    println("PROFILE_TURNS = ", nprof)

    # Full-precision per-activity records.  The PRINTED trace table rounds the
    # start column far coarser than a typical kernel duration, so a union of
    # busy intervals can only be computed from these vectors, not from the
    # printed table.  CUDA.jl's own "GPU was busy" figure is sum(stop-start),
    # which over-counts wherever activities on different streams overlap.
    d = prof.device
    open(get(ENV, "PROF_DEVICE_TSV",
             joinpath(@__DIR__, "..", "result", "cuda_device_activities.tsv")), "w") do io
        println(io, "start_s\tstop_s\tstream\tname")
        for i in eachindex(d.start)
            println(io, d.start[i], '\t', d.stop[i], '\t', d.stream[i], '\t', d.name[i])
        end
    end
    total = sum(d.stop .- d.start)
    ord = sortperm(d.start)
    union_s = 0.0; cs = d.start[ord[1]]; ce = d.stop[ord[1]]
    for i in ord[2:end]
        if d.start[i] > ce
            union_s += ce - cs; cs = d.start[i]; ce = d.stop[i]
        else
            ce = max(ce, d.stop[i])
        end
    end
    union_s += ce - cs
    println("DEVICE_SUM_S = ", total)
    println("DEVICE_UNION_S = ", union_s)
    println("DEVICE_OVERCOUNT_FRAC = ", total / union_s - 1)
    println("N_ACTIVITIES = ", length(d.start))
    println("N_STREAMS = ", length(unique(d.stream)))
end


if record_turn_times
    timings = turn_timings(task)
    println("turn_timings_seconds = ", join(timings, ','))
    timing_path = get(ENV, "OCTOPUS_TURN_TIMING_PATH", "")
    if !isempty(timing_path)
        mkpath(dirname(timing_path))
        open(timing_path, "w") do io
            println(io, "turn\tseconds")
            for (turn, seconds) in enumerate(timings)
                println(io, turn - 1, '\t', seconds)
            end
        end
    end
end

stats_ele = beam_statistics(beam_ele)
stats_pro = beam_statistics(beam_pro)
println("turns = ", turns)
println("n_macro_ele = ", n_macro_ele)
println("n_macro_pro = ", n_macro_pro)
println("poisson_solver = ", nameof(typeof(solver)))
println("beam_beam_collision = ", disable_collision ? "disabled" : "enabled")
println("weak_strong_limit = ", weak_strong_limit)
println("electron_energy_GeV = ", electron_energy / 1.0e9)
println("proton_energy_GeV = ", proton_energy / 1.0e9)
println("pic_longitudinal_kick = ", pic_longitudinal_kick)
println("pic_batch_mode = ", pic_batch_mode)
println("cuda_pic_async = ", cuda_pic_async)
println("cuda_pic_batch_fft = ", cuda_pic_batch_fft)
println("cuda_pic_wavefront_fft = ", cuda_pic_wavefront_fft)
println("cuda_pic_indexed_wavefront = ", cuda_pic_indexed_wavefront)
println("pic_green_cache = ", pic_green_cache)
println("pic_green_cache_min_ratio = ", pic_green_cache_min_ratio)
println("pic_green_cache_growth = ", pic_green_cache_growth)
println("pic_luminosity_every = ", pic_luminosity_every)
println("pic_luminosity_grid = ",
        pic_luminosity_grid === nothing ? input.solver.pic_grid : pic_luminosity_grid)
println("pic_luminosity_deposit_method = ",
        pic_luminosity_deposit_method === nothing ? "inherit" : pic_luminosity_deposit_method)
# Only the PIC-family solvers expose a resolved luminosity deposit method; the
# spectral and soft-Gaussian configurations have no such field.
let resolved = solver_configuration(solver)
    hasproperty(resolved, :resolved_luminosity_deposit_method) &&
        println("pic_luminosity_deposit_method_resolved = ",
                resolved.resolved_luminosity_deposit_method)
end
println("artifact = ", disable_artifact ? "disabled" : artifact_path)
println("luminosity = ", disable_luminosity_output ? "disabled" : artifact_path * ":/luminosity/ip")
println("electron moments = ", disable_moments ? "disabled" : artifact_path * ":/moments/electron")
println("proton moments = ", disable_moments ? "disabled" : artifact_path * ":/moments/proton")
println("electron rms = ", stats_ele.rms)
println("proton rms = ", stats_pro.rms)
