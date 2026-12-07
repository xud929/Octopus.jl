"""
FODO, DBA and TBA cells built from the lattice magnets, checked for
symplecticity, closure and CPU/CUDA consistency.

Reference model
---------------
No external reference: this script checks the *cells* rather than the element
maps, which are validated against PTC by `PTCConsistencyContract` (see
`validation/generate_ptc_reference.jl`). What is checked here is that magnets
compose into working lattices and that the composed line tracks identically on
CPU and CUDA.

Error metric
------------
- one-turn Jacobian residual `max|J' S J - S|` by the `one_turn_matrix` helper's
  complex-step linearization (src/analysis/one_turn_matrix.jl);
- linear stability `|trace(M_2x2)| < 2` per transverse plane, which is what
  makes the cell a usable lattice rather than an arbitrary sequence;
- long-term Courant-Snyder invariant drift over many turns, which catches a map
  that is symplectic once but not stably so. Measured **on momentum**: cells
  containing bends have dispersion, so an off-momentum particle oscillates about
  the dispersion orbit and the on-axis invariant is not conserved for it;
- `max|coordinate|` between CPU and CUDA tracking of the same particles, and the
  cell's declared cross-backend rounding class (`CrossBackendRounding`), JUDGED:
  the leg runs at the classes' measurement point (the element contract's
  default particle count, a measured one, no more turns than the class states,
  the point's seed), and a class not judged there fails the run.

Cells
-----
FODO  focus-drift-defocus-drift.
DBA   double-bend achromat: two sector bends with a focusing quadrupole between,
      wrapped in defocusing quads -- a bare Chasman-Green cell has no vertical
      focusing at all and is unstable.
TBA   triple-bend achromat: three sector bends, focusing between them.

Quadrupole strengths are not hand-tuned: the script scans a small grid for a
working point stable in both planes and reports the one it picked.

Outputs (under `result/`)
-------------------------
`lattice_cells.tsv` -- one row per cell with every metric above.

Run
---
    julia --project=. validation/lattice_cells.jl

Environment
-----------
    OCTOPUS_LATTICE_N       particles for the backend comparison: a count or the
                            name of a default reader of the rounding classes,
                            resolved in Octopus (`_cross_backend_particles`);
                            default `contract`, the element contract's default
                            (1024), a measured count, so the CPU/CUDA leg judges
                            each cell's class (the owner's answer of 2026-12-07
                            to plan step 6's question 9b; 4096 until then, where
                            the class was NOT JUDGED)
    OCTOPUS_LATTICE_TURNS   turns for the backend comparison (default `class`:
                            each cell's class's turns, `_tracked_rounding_class`;
                            4 until plan step 7, above every class's point)
    OCTOPUS_LATTICE_LONG    turns for the invariant-drift check (default 2000)
    OCTOPUS_REQUIRE_GPU_CONTRACT=1
                            the CPU/CUDA leg must RUN: a skipped CUDA contract
                            (no device) fails the run instead of printing
                            `cpu/cuda skipped` and closing with
                            "backend-consistent" (which it did until
                            2026-10-20; comprehensive audit 2026-10-18,
                            F-229). Without it the skip stays visible in the
                            table and the TSV, and the closing line says
                            which legs ran. The one parser is
                            `Octopus._require_gpu_contract()`.

The gate's CUDA arm runs this script with the leg required (the testset
"CUDA-requiring validation scripts run in the gate's CUDA arm" in
the suite reads the line below; validation/README.md):

GATE-CUDA-ARM: env OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_LATTICE_N=contract OCTOPUS_LATTICE_TURNS=2 OCTOPUS_LATTICE_LONG=200 ; verdict "backend-consistent on CPU/CPU and CPU/CUDA" ; outputs result/lattice_cells.tsv
"""

# Guarded like every other script in `validation/`: without it this file
# cannot be `include`d after any sibling in one process, which is how the
# audit harnesses drive them. `@__DIR__` rather than a cwd-relative path,
# for the same reason (2026-08-05_b audit, U25-14 -- which named one
# script; six were unguarded).
if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus
using LinearAlgebra
using Printf

const N = Octopus._cross_backend_particles(get(ENV, "OCTOPUS_LATTICE_N", "contract"))
const TURNS_SETTING = strip(get(ENV, "OCTOPUS_LATTICE_TURNS", "class"))
# The backend comparison's turns for a cell: its class's (the point) unless a count is given.
cell_turns(cell) = TURNS_SETTING == "class" ? Octopus._tracked_rounding_class(cell).turns : parse(Int, TURNS_SETTING)
const LONG = parse(Int, get(ENV, "OCTOPUS_LATTICE_LONG", "2000"))
# the cells' magnets' settings, read off the one source for the header (`Octopus._lattice_cell_specs`)
const NST = first(Octopus._lattice_cell_specs(:fodo)).params[:nst]
const ORDER = first(Octopus._lattice_cell_specs(:fodo)).params[:integrator_order]

# The cells are built in ONE place, `Octopus._lattice_cell_specs` (nst 4, integrator order 4 on every
# magnet), so the cells this script judges on the CPU/CUDA leg are the rows the regime table measures as
# lines (`_cross_backend_regime_instances`, fix unit FXB: a line of several rounding members is judged only
# where a row measures it). Compiled here into runtime tuples for the scan, the Jacobian and the tracking.
cell_of(name, point; sextupole=false) = map(compile_runtime, Octopus._lattice_cell_specs(name, point; sextupole=sextupole))

"FODO cell: focusing quad, drift, defocusing quad, drift."
fodo_cell(kq) = cell_of(:fodo, (kq=kq,))

"""
Double-bend achromat. A bare Chasman-Green cell (two bends and one focusing
quad) has no vertical focusing at all, so the cell is wrapped in a defocusing
quad on each side -- this is why `kd` exists rather than being an embellishment.
"""
dba_cell(kf, kd) = cell_of(:dba, (kf=kf, kd=kd))

"Triple-bend achromat: three bends, focusing between them, defocusing outside."
tba_cell(kf, kd) = cell_of(:tba, (kf=kf, kd=kd))

"""A cell with the chromaticity-correcting sextupole appended (L = 0.2, k2 = 8), exercising a nonlinear element."""
with_sextupole(name, point) = cell_of(name, point; sextupole=true)

track_cell(cell, u) = foldl((c, e) -> e(c...), cell; init=u)

const S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])

# Jacobian from the `one_turn_matrix` helper (src/analysis/one_turn_matrix.jl):
# its default complex step folds a Tuple of runtime maps in `track_cell` order.
# The suite's testset "Lattice cells track and stay symplectic" keeps this
# script's pre-stage-7 closure verbatim as the helper's independent witness.
one_turn_jacobian(cell, u0) = one_turn_matrix(cell; point=u0).matrix

traces(J) = (abs(J[1, 1] + J[2, 2]), abs(J[3, 3] + J[4, 4]))

"""
Courant-Snyder parameters of a stable 2x2 block. Returns `nothing` when the
block is unstable, which is what makes the scan below a stability search rather
than a guess.
"""
function twiss(M)
    tr = M[1, 1] + M[2, 2]
    abs(tr) >= 2 && return nothing
    smu = sign(M[1, 2]) * sqrt(1 - (tr / 2)^2)
    smu == 0 && return nothing
    return M[1, 2] / smu, (M[1, 1] - M[2, 2]) / (2smu)   # beta, alpha
end

"Search a small grid for a working point stable in both planes."
function find_stable(build, kfs, kds)
    best = nothing
    for kf in kfs, kd in kds
        cell = build(kf, kd)
        J = try
            one_turn_jacobian(cell, (1.0e-6, 0.0, 1.0e-6, 0.0, 0.0, 0.0))
        catch
            continue
        end
        all(isfinite, J) || continue
        tx, ty = traces(J)
        (tx < 2 && ty < 2) || continue
        score = max(tx, ty)                    # prefer the most stable point
        (best === nothing || score < best[3]) && (best = (kf, kd, score))
    end
    return best
end

"""
Relative drift of the Courant-Snyder invariant over `turns` turns. A map that is
symplectic once but not stably so shows up here and not in the Jacobian check.
"""
function invariant_drift(cell, u0, turns)
    # Linearize at the SAME point that is tracked: Twiss taken at a different
    # momentum describes a different ellipse and the invariant would drift for
    # that reason alone.
    J = one_turn_jacobian(cell, u0)
    tx = twiss(J[1:2, 1:2]); ty = twiss(J[3:4, 3:4])
    (tx === nothing || ty === nothing) && return NaN
    bx, ax = tx; by, ay = ty
    inv(u) = (u[1]^2 + (ax * u[1] + bx * u[2])^2) / bx +
             (u[3]^2 + (ay * u[3] + by * u[4])^2) / by
    u = u0
    i0 = inv(u0)
    worst = 0.0
    for _ in 1:turns
        u = try
            track_cell(cell, u)
        catch
            return NaN
        end
        all(isfinite, u) || return NaN
        worst = max(worst, abs(inv(u) - i0) / i0)
    end
    return worst
end

fodo_k = find_stable((kf, _) -> fodo_cell(kf), 0.3:0.05:1.6, (0.0,))
dba_k = find_stable(dba_cell, 0.6:0.1:3.0, -3.0:0.1:-0.2)
tba_k = find_stable(tba_cell, 0.6:0.1:3.0, -3.0:0.1:-0.2)
for (nm, k) in (("FODO", fodo_k), ("DBA", dba_k), ("TBA", tba_k))
    k === nothing && error("no stable working point found for $nm")
end
@printf("stable working points: FODO kq=%.2f | DBA kf=%.2f kd=%.2f | TBA kf=%.2f kd=%.2f\n\n",
        fodo_k[1], dba_k[1], dba_k[2], tba_k[1], tba_k[2])

# The scan must find the working points the regime table measures the cells at
# (`Octopus._LATTICE_CELL_WORKING_POINTS`): the cells' rounding classes are measured as lines there, and a
# cell at another point is a line no row measures (NOT JUDGED). A moved scan fails here by name.
scanned = (fodo=(kq=fodo_k[1],), dba=(kf=dba_k[1], kd=dba_k[2]), tba=(kf=tba_k[1], kd=tba_k[2]))
scanned == Octopus._LATTICE_CELL_WORKING_POINTS || error(
    "the stability scan found $(scanned), not the working points the cells are measured at as rows of the " *
    "rounding-class table, Octopus._LATTICE_CELL_WORKING_POINTS = $(Octopus._LATTICE_CELL_WORKING_POINTS): " *
    "re-measure the cells' rows (_cross_backend_regime_instances, line_bound) at the new points")
const POINTS = Octopus._LATTICE_CELL_WORKING_POINTS
const CELLS = (
    ("FODO", cell_of(:fodo, POINTS.fodo)),
    ("FODO+sext", with_sextupole(:fodo, POINTS.fodo)),
    ("DBA", cell_of(:dba, POINTS.dba)),
    ("DBA+sext", with_sextupole(:dba, POINTS.dba)),
    ("TBA", cell_of(:tba, POINTS.tba)),
    ("TBA+sext", with_sextupole(:tba, POINTS.tba)),
)

u0 = (1.0e-4, 2.0e-5, -0.8e-4, -1.5e-5, 1.0e-3, 2.0e-4)

println("Lattice cells built from LatticeMagnet elements")
println("nst = $NST, integrator_order = $ORDER, particles = $N, backend turns = $TURNS_SETTING\n")
@printf("%-10s %8s %12s %8s %8s %12s\n",
        "cell", "elems", "symplectic", "|tr_x|", "|tr_y|", "inv drift")
rows = Tuple[]
for (name, cell) in CELLS
    J = one_turn_jacobian(cell, u0)
    sy = maximum(abs, J' * S6 * J - S6)
    tx, ty = traces(J)
    dr = invariant_drift(cell, (u0[1], u0[2], u0[3], u0[4], 0.0, 0.0), LONG)
    @printf("%-10s %8d %12.2e %8.4f %8.4f %12.2e\n", name, length(cell), sy, tx, ty, dr)
    push!(rows, (name, length(cell), sy, tx, ty, dr))
end

println("\nCPU/CUDA consistency (ElementTrackingBackendConsistencyContract)")
backend_rows = Tuple[]
# What this arm checks: the stated tolerance (atol = rtol = 1e-10 on CPU/CUDA, 1e-12 on CPU/CPU) AND the
# cell's cross-backend rounding class, which the contract judges at the class's point (plan step 7, the
# owner's answer of 2026-12-07 to plan step 6's question 9b): this script's defaults put the leg there (the
# element contract's default particle count, a measured one; each cell's class's turns; the point's seed,
# the contract's default), so the class must come back JUDGED (`metrics[:rounding_class_judged]`) and
# within its bound, or the run fails; a run outside the point (another count or more turns given in the
# environment) says NOT JUDGED and checks the stated tolerance only.
for (name, cell) in CELLS
    nturns = cell_turns(cell)
    cpu = validate(ElementTrackingBackendConsistencyContract(;
        line=cell, n_particles=N, turns=nturns,
        backend_a=CPUThreadsBackend, backend_b=CPUThreadsBackend,
        atol=1.0e-12, rtol=1.0e-12))
    gpu = validate(ElementTrackingBackendConsistencyContract(;
        line=cell, n_particles=N, turns=nturns,
        backend_a=CPUThreadsBackend, backend_b=CUDABackend,
        atol=1.0e-10, rtol=1.0e-10))
    gd = get(gpu.metrics, :max_abs_error, NaN)
    judged = get(gpu.metrics, :rounding_class_judged, false)
    class = Octopus._tracked_rounding_class(cell)
    at_point = nturns <= class.turns && N in Octopus._cross_backend_measured_particles()
    @printf("  %-10s cpu/cpu %-8s  cpu/cuda %-8s  max|Δ| = %s  turns = %d  (rounding class %s)\n",
            name, cpu.status, gpu.status,
            gpu.status === :skipped ? "n/a" : @sprintf("%.3e", gd), nturns,
            gpu.status === :skipped ? "n/a" : judged ? "JUDGED: " * gpu.metrics[:rounding_class_summary] :
                                                  "NOT JUDGED: " * get(gpu.metrics, :rounding_class_note, ""))
    gpu.status === :skipped || !at_point || judged || error(
        "cell $(name): the CPU/CUDA leg ran at its rounding class's point ($(N) particles, $(nturns) turn(s), " *
        "the class measured at $(class.turns)) but the class was NOT JUDGED: " * get(gpu.metrics, :rounding_class_note, ""))
    push!(backend_rows, (name, string(cpu.status), string(gpu.status), gd))
end

resultdir = normpath(joinpath(@__DIR__, "..", "result"))
mkpath(resultdir)
open(joinpath(resultdir, "lattice_cells.tsv"), "w") do io
    println(io, "cell\telements\tsymplectic_residual\ttrace_x\ttrace_y\tinvariant_drift\tcpu_cpu\tcpu_cuda\tcuda_max_diff")
    for (r, b) in zip(rows, backend_rows)
        @printf(io, "%s\t%d\t%.8e\t%.8f\t%.8f\t%.8e\t%s\t%s\t%.8e\n",
                r[1], r[2], r[3], r[4], r[5], r[6], b[2], b[3], b[4])
    end
end
println("\nTSV written to result/lattice_cells.tsv")

# Gate, not just print (2026-08-05 audit, U21-3): a :failed backend contract
# or a non-symplectic cell exited 0 and looked green in any driver.
#
# All FOUR declared metrics are gated (2026-08-05_b audit, U24-2). The first
# version covered 2 of 4: linear stability and the Courant-Snyder invariant
# drift were pushed, printed and written to the TSV but never compared -- and
# the drift is the metric introduced precisely to catch what the one-turn
# residual cannot, "a map that is symplectic once but not stably so". It also
# returns NaN on three paths (unstable Twiss, a tracking throw, non-finite
# coordinates), and NaN propagated to the column and the TSV while the script
# exited 0. `|tr| < 2` was enforced only inside `find_stable`, on the BARE
# cells, so the three `+sext` variants were never re-tested for stability even
# though a thick sextupole changes the one-turn map.
#
# Thresholds from measurement, not taste. Drifts today: FODO 3.56e-9,
# FODO+sext 8.29e-4, DBA 9.39e-5, DBA+sext 7.24e-4, TBA 7.35e-5, TBA+sext
# 1.40e-3 -- so 5e-3 clears the worst by ~3.5x while a map that is not stably
# symplectic departs by orders of magnitude. Traces run 0.0066 to 1.5510
# against the hard physical bound of 2.
const INVARIANT_DRIFT_MAX = 5.0e-3
for (r, b) in zip(rows, backend_rows)
    r[3] <= 5.0e-7 || error("cell $(r[1]) symplecticity residual $(r[3]) exceeds 5e-7")
    for (plane, tr) in (("x", r[4]), ("y", r[5]))
        isfinite(tr) ||
            error("cell $(r[1]) |trace| in $plane is $tr, not finite")
        tr < 2 ||
            error("cell $(r[1]) is linearly UNSTABLE in $plane: |trace| = $tr >= 2")
    end
    isfinite(r[6]) ||
        error("cell $(r[1]) Courant-Snyder invariant drift is $(r[6]): the tracking " *
              "or the Twiss solve failed, and a non-finite drift used to print and pass")
    r[6] <= INVARIANT_DRIFT_MAX ||
        error("cell $(r[1]) Courant-Snyder invariant drift $(r[6]) exceeds " *
              "$(INVARIANT_DRIFT_MAX): the map is symplectic per turn but not stably so")
    b[2] == "passed" || error("cell $(r[1]) CPU/CPU backend contract: $(b[2])")
    b[3] in ("passed", "skipped") || error("cell $(r[1]) CPU/CUDA backend contract: $(b[3])")
    # Assertable, not just visible: with OCTOPUS_REQUIRE_GPU_CONTRACT=1 a
    # skipped CUDA leg is a failure, not a row (header; U25-10's rule, which
    # this script did not apply until 2026-10-20).
    b[3] == "skipped" && Octopus._require_gpu_contract() && error(
        "cell $(r[1]) CPU/CUDA backend contract was required (OCTOPUS_REQUIRE_GPU_CONTRACT=1) " *
        "but skipped: no CUDA device is visible to this process")
end
cuda_legs_ran = all(b -> b[3] == "passed", backend_rows)
println("all cells gated: symplectic, linearly stable, invariant-conserving, ",
        "and backend-consistent ", cuda_legs_ran ? "on CPU/CPU and CPU/CUDA" :
        "on CPU/CPU (the CPU/CUDA leg was skipped: no device)", " to the stated tolerance")
