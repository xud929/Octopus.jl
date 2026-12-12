#=
SAD's hard-edge dipole fringe (`bend_fringe_model = :sad`, plan step 7 (c))
against BBSCL's own implementation, particle by particle, with its
symplecticity and its difference from PTC's exact map by order.

Reference model
---------------
BBSCL (`/home/cfsd/dxu/Library/AcceleratorCodes/bbscl`, commit 24b5eaffb9e0)
applies SAD's hard-edge dipole fringe inline in its sector bend core
`mbcore_KO` (`MAP_bend.cu`, step 3 at the entrance, step 5 at the exit). The
host harness in `validation/sad_fringe_bbscl/` compiles BBSCL's own
translation units, unmodified, and runs two arms per input row: the WHOLE bend
(`mbcore_KO` called as `bend_map` calls it, momenta over 1 + delta inside) and
the two faces alone (the step-3 and step-5 lines extracted verbatim by line
range, the bounding markers checked; sha256 of the extracts below). Its outputs
are stored in `validation/reference/sad_fringe_bbscl_24b5eaf.tsv` (CI has no
nvcc), and this script compares Octopus against the table. Conventions were
matched by measurement, not by reading (docs/experiences.md, "External codes:
measure their conventions, never read them"): SAD's E1/E2 are fractions of the
bend angle (Octopus e1 = E1 * ANGLE); its K0 is an integrated field error
(Octopus h = ANGLE / L, b0 = (ANGLE + K0) / L); its z is Octopus's z = s - l
once the body's velocity term is switched off (gg0 = 1e300, FSHIFT = 0); and
its step-5 px is the body frame's, of the opposite sign to the exit face's
physical px (section 1b measures both readings).

Error metric
------------
Per arm and per coordinate, the largest |test - reference| over the rows of a
(bend, amplitude class) group, in ulps of the coordinate's scale (the spacing
`eps(scale)` at `scale = max |reference coordinate|` over the group, the
rounding rule's unit, `_rounding_distance`). Tolerances, each four times the
measurement of 2026-12-07 rounded up to a power of two:

- the faces, Octopus against BBSCL's extracted lines: 4 ulps (measured 1.0);
- the whole bend, Octopus against BBSCL: 32 ulps without pole faces (measured
  5.0), 256 with them (measured 38.8, z of the rectangular bend with a field
  error at beam amplitudes, BBSCL's own rounding: 38.7 between BBSCL and the
  256-bit map on the same row; 2048 from 507.0 until plan step 8's fix unit
  FX-KR re-measured it, see below);
- the whole bend, BBSCL against Octopus's `:sad` map evaluated at 256 bits
  (the same map in near-exact arithmetic): 256 ulps (measured 38.7, z of the
  rectangular bend at beam amplitudes, BBSCL's own rounding).

The 256-bit arm attributes the pole-face rows. On 2026-12-07 Octopus's Float64
bend was 507.5 ulps of px's scale from its own 256-bit evaluation there, BBSCL
1.5: Octopus's angled-face composition (`_rot_xz(e)` then `_wedge(-e, b1)`),
the fringe model's neighbour and not the fringe. Plan step 8 (unit KR, the
faces' composed momentum `_composed_px`) removed that cancellation: on the
batch tree the faced rows measure at most 4.0 ulps of Octopus's own 256-bit
value and 4.0 against BBSCL (z, extreme amplitudes), except the rectangular
bend's z at beam amplitudes, 38.8, which is BBSCL's rounding (38.7 between
BBSCL and the 256-bit map), so the faced tolerance follows that row. The exact map's own distance from BBSCL is printed beside
the judged arms, the size of the model difference the option removes, and so
is the step-5 reading with the physical px fed unchanged (wrong by the
fringe's size), which is how the body-frame reading was measured.

SAD's soft edge (plan step 8, the owner's answer 10 of 2026-12-08)
-----------------------------------------------------------------
Under `:sad` a running face whose `fint * hgap` is nonzero carries SAD's linear
soft-edge dipole fringe of extent F_B = 12 FINT HGAP beside the hard edge
(`_fringe_dipole_sad_soft`; BBSCL's `mbcore_KO` steps 2 and 6 with FRINGE = 3,
F1 = 0, FB1/FB2 = F_B, DISFRIN = 0). The second host harness
(`sad_fringe_bbscl/sad_soft_edge_harness.cu`, the step-2 and step-6 lines and
their coefficient blocks extracted verbatim beside steps 3 and 5) runs six arms
per row, stored in `validation/reference/sad_fringe_bbscl_soft_24b5eaf.tsv`:
the whole core with Ls = L, the whole core with BBSCL's soft-edge body length
Ls = Lpr (bend.cu's `BendParamSet`, which `bend_map` hands the core; Octopus
keeps the element's body, so that arm is printed, not judged), each soft face
alone, and each face's soft and hard edge chained as `mbcore_KO` chains them.
Conventions measured (not read): step 6's px is the body frame's, as step 5's
(fed the physical px the soft exit is off by up to 1.9e-5 on these rows); the constant
`- dxfr sin(psi)` cancels the face frame's reference momentum, so the reference
particle leaves BBSCL's whole soft-edged bend at exactly zero (section 4 below
checks Octopus's does too). Tolerances, each four times the measurement of
2026-12-08 rounded up to a power of two:

- each soft face, and each face's soft and hard edge chained, against BBSCL's
  lines: 8 ulps of the coordinate's scale (measured 2.0);
- the whole soft-edged bend against the core: 64 ulps without pole faces
  (measured 9.0), 256 with them (measured 48.6, z of the rectangular bend with
  a field error at beam amplitudes, BBSCL's own rounding: 48.2 between BBSCL and
  the 256-bit map; 1024 from 173.0, Octopus's angled-face rounding, until plan
  step 8's composed face momentum, the other faced rows at most 6.5 since);
  BBSCL against Octopus's map at 256 bits: 256 (measured 48.2).

Section 5 pins the soft edge's departures from PTC's exact map at FINT*HGAP
!= 0 on the vertical axis (x = px = py = 0, where both maps are closed forms):
the exact map minus SAD's, per face, against the theory note's expressions
(Section 6.3.3), to 1e-9 relative.

Also checked here (CPU, no external input):
- symplecticity of the SAD face and of a whole `:sad` bend, by the complex-step
  Jacobian (`one_turn_matrix`) at every input row: `max |J' S J - S|` against
  1e-13 (measured at most 1.7e-18 for a face, 1.9e-14 for a whole bend);
- the exact map minus the SAD map, per face, on an amplitude scan: the
  log-log slope of each coordinate's difference against the leading-order
  prediction of the theory note (Section 6.3.3), slope 4 in x, y, py and 5 in
  z (measured 4.00 and 5.00 to the printed digits), and the ratio
  measured/predicted at the smallest resolved amplitude within 2% of 1
  (measured within 5.1e-4).

Run
---
    julia --project=. validation/sad_fringe_bbscl_comparison.jl

Regenerate the tables (needs the BBSCL checkout and a CUDA toolkit's nvcc):
    sh validation/sad_fringe_bbscl/build.sh <bbscl dir> <build dir>
    SAD_FRINGE_HARNESS=<build dir>/sad_fringe_harness \
    SAD_SOFT_EDGE_HARNESS=<build dir>/sad_soft_edge_harness \
        julia --project=. validation/sad_fringe_bbscl_comparison.jl

Environment
-----------
    SAD_FRINGE_HARNESS   the built harness; when set, the input rows are
                         regenerated, run through it, and the table rewritten
                         before the comparison (default: compare the table)
    SAD_SOFT_EDGE_HARNESS  the same for the soft-edge harness and its table

CPU only: no CUDA leg, so the gate's CUDA arm does not run it.
=#
if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus
using Printf, Random, LinearAlgebra
const O = Octopus

const TABLE = joinpath(@__DIR__, "reference", "sad_fringe_bbscl_24b5eaf.tsv")
const HARNESS = get(ENV, "SAD_FRINGE_HARNESS", "")
# The extracts' digests, as `extract_faces.sh` prints them for commit 24b5eaffb9e0.
const FACE_SHA256 = ("492f6c5cb74c80bcfb0376e7c540e1055d31f8b3cb3cf05a8b58ece2867bf719",   # step 3, lines 1040-1049
                     "5d171aaaf75eaeb1378a98e74200222e531c85bcc2d4cfbd931e60a52105938e")   # step 5, lines 1080-1088
const SOFT_SHA256 = ("6eca86f262d2e94c9779bfa0107ca40881167c38a5fb478dd0e0866e25e7f270",   # coefficients, lines 1000-1017
                     "6d27d302aa9b1814c483130f7bd6c157935fb54328b49eb571ba8a732873eb5e",   # step 2, lines 1034-1038
                     "9dcbae88a2954da8de0faa3ae400f9341ea77b7175016cdb99970babc3d48d25",   # step 6, lines 1090-1094
                     "fa82e9b1c06ac16377e3746b8f33c3e62928cf2a4f142ac32a417fd8e56652ff")   # bend.cu Lpr, lines 108-113
const SOFT_TABLE = joinpath(@__DIR__, "reference", "sad_fringe_bbscl_soft_24b5eaf.tsv")
const SOFT_HARNESS = get(ENV, "SAD_SOFT_EDGE_HARNESS", "")
const COEFF_RTOL = 1.0e-9
# The soft-edge arms' tolerances, four times the measurement of 2026-12-08 rounded up to a power of
# two: each soft face and each chained face 8 (measured 2.0), the soft-edged bend 64 without pole
# faces (measured 9.0, z of the case L bend at extreme amplitudes) and 256 with them (48.6, z of the
# rectangular bend with a field error at beam amplitudes, BBSCL's own rounding, 48.2 from the 256-bit
# map; 1024 from Octopus's angled-face 173.0 until plan step 8's composed face momentum), BBSCL
# against the 256-bit map 256 (48.2). The hard-edge faced bend 256 likewise (38.8 on the same row,
# 38.7 BBSCL's; 2048 from 507.0 until plan step 8; fix unit FX-KR, the review's lead R1-2).
const SOFT_FACE_ULP_TOL = 8
const SOFT_BEND_ULP_TOL = 64
const SOFT_BEND_FACES_ULP_TOL = 256
const SOFT_BIG_ULP_TOL = 256
const FACE_ULP_TOL = 4
const BEND_ULP_TOL = 32
const BEND_FACES_ULP_TOL = 256
const BIG_ULP_TOL = 256
const SYMPLECTIC_TOL = 1.0e-13

# The bends, in SAD's spelling (L, ANGLE, K0, E1, E2), and their Octopus specs.
const BENDS = (
    (name="case L bend, 3 m, 22.5 deg", L=3.0, ANGLE=2pi / 16, K0=0.0, E1=0.0, E2=0.0),
    (name="short strong bend with faces", L=1.1, ANGLE=0.198, K0=0.0, E1=0.25, E2=0.4),
    (name="rectangular, field error h != b0", L=2.0, ANGLE=0.05, K0=0.004, E1=0.5, E2=0.5),
    (name="negative bend, mixed faces", L=0.8, ANGLE=-0.12, K0=0.0, E1=-0.3, E2=0.2),
)
octopus_bend(b, model) = SBendSpec(L=b.L, h=b.ANGLE / b.L, b0=(b.ANGLE + b.K0) / b.L,
                                   e1=b.E1 * b.ANGLE, e2=b.E2 * b.ANGLE, bend_fringe_model=model)
# Amplitude classes: half-widths of the uniform draws of (x, px, y, py, z, delta).
const CLASSES = (
    (name="beam", w=(2.0e-3, 2.0e-4, 2.0e-3, 2.0e-4, 1.0e-2, 2.0e-3)),
    (name="large", w=(2.0e-2, 5.0e-3, 2.0e-2, 5.0e-3, 5.0e-2, 2.0e-2)),
    (name="extreme", w=(5.0e-2, 5.0e-2, 5.0e-2, 5.0e-2, 1.0e-1, 1.0e-1)),
)
const PER_CLASS = 24
const COORDS = ("x", "px", "y", "py", "z", "pz")

# ---------------------------------------------------------------------------
# The table: regenerate (with the harness) or read
# ---------------------------------------------------------------------------
function input_rows()
    rng = Xoshiro(20261207)
    rows = NTuple{11,Float64}[]
    for b in BENDS, c in CLASSES, _ in 1:PER_CLASS
        u = ntuple(k -> c.w[k] * (2 * rand(rng) - 1), 6)
        push!(rows, (b.L, b.ANGLE, b.K0, b.E1, b.E2, u...))
    end
    return rows
end

function regenerate_table(harness)
    rows = input_rows()
    input = tempname()
    open(input, "w") do io
        for r in rows
            println(io, join((@sprintf("%.17e", v) for v in r), " "))
        end
    end
    lines = readlines(`$harness $input`)
    length(lines) == length(rows) || error("the harness returned $(length(lines)) rows for $(length(rows))")
    open(TABLE, "w") do io
        println(io, "# SAD hard-edge dipole fringe, BBSCL commit 24b5eaffb9e0, host harness validation/sad_fringe_bbscl/")
        println(io, "# face extracts sha256: step 3 $(FACE_SHA256[1]); step 5 $(FACE_SHA256[2])")
        println(io, "# rows: $(length(rows)) = $(length(BENDS)) bends x $(length(CLASSES)) amplitude classes x $(PER_CLASS); seed Xoshiro(20261207)")
        println(io, "# columns: L ANGLE K0 E1 E2 | input x px y py z g | bend arm (6) | entrance face arm (6) | exit face arm (6); every number %.17e")
        for line in lines
            println(io, join(split(line), '\t'))
        end
    end
    println("table rewritten: $(TABLE) ($(length(lines)) rows from $(harness))")
end

function read_table()
    rows = Vector{Vector{Float64}}()
    for line in eachline(TABLE)
        startswith(line, "#") && continue
        v = parse.(Float64, split(line, '\t'))
        length(v) == 29 || error("a table row has $(length(v)) columns, 29 expected")
        push!(rows, v)
    end
    return rows
end

isempty(HARNESS) || regenerate_table(HARNESS)
const ROWS = read_table()
length(ROWS) == length(BENDS) * length(CLASSES) * PER_CLASS ||
    error("the table holds $(length(ROWS)) rows, $(length(BENDS) * length(CLASSES) * PER_CLASS) expected")
println("table: $(TABLE), $(length(ROWS)) rows")

# ---------------------------------------------------------------------------
# 1. Octopus against BBSCL, particle by particle
# ---------------------------------------------------------------------------
ulps(d, scale) = iszero(d) ? 0.0 : d / eps(scale)

# The largest difference per coordinate over a group, in ulps of the BBSCL
# coordinate's scale over the group, and as an absolute number.
function group_metric(oct::Vector{NTuple{6,Float64}}, ref::Vector{NTuple{6,Float64}})
    u = zeros(6); a = zeros(6)
    for k in 1:6
        scale = maximum(r -> abs(r[k]), ref)
        d = maximum(i -> abs(oct[i][k] - ref[i][k]), eachindex(ref))
        a[k] = d
        u[k] = iszero(scale) ? (iszero(d) ? 0.0 : Inf) : ulps(d, scale)
    end
    return u, a
end

entrance_face(b1, q) = O._fringe_dipole_sad(b1, 1.0, q...)
# Measured reading of BBSCL's step 5: its px is the body frame's, opposite in
# sign to the exit face's physical px; the "as written" reading feeds it the
# physical px unchanged, to show the two readings apart.
function exit_face_body_frame(b1, q)
    r = O._fringe_dipole_sad(b1, -1.0, q[1], -q[2], q[3], q[4], q[5], q[6])
    return (r[1], -r[2], r[3], r[4], r[5], r[6])
end
exit_face_as_written(b1, q) = O._fringe_dipole_sad(b1, -1.0, q...)

# Octopus's `:sad` bend at 256 bits, the exact arithmetic both codes round:
# BBSCL against it shows the two codes implement the same map, Octopus's
# Float64 against it attributes what rounding remains to the code it is in.
setprecision(BigFloat, 256)
big_bend(b) = (e = O._lattice_magnet(octopus_bend(b, :sad), Symplectic6DMap(), BigFloat);
               q -> NTuple{6,Float64}(Float64.(e(BigFloat.(q)...))))
f64_bend(b) = (e = compile_runtime(octopus_bend(b, :sad)); q -> NTuple{6,Float64}(e(q...)))
has_faces(b) = !iszero(b.E1) || !iszero(b.E2)

# Each arm: a name, the tolerance for a bend (in ulps of scale), the map under
# test and the reference, each built per bend and applied to a row's inputs
# (columns 6:11) or read from the row's BBSCL columns.
bbscl(cols) = b -> (row -> Tuple(row[cols]))
on_inputs(f) = b -> (g = f(b); row -> g(Tuple(row[6:11])))
const ARMS = (
    (name="entrance face, Octopus vs BBSCL step 3", tol=b -> FACE_ULP_TOL,
     test=on_inputs(b -> q -> entrance_face((b.ANGLE + b.K0) / b.L, q)), ref=bbscl(18:23)),
    (name="exit face, Octopus vs BBSCL step 5 (body-frame px)", tol=b -> FACE_ULP_TOL,
     test=on_inputs(b -> q -> exit_face_body_frame((b.ANGLE + b.K0) / b.L, q)), ref=bbscl(24:29)),
    (name="whole bend, Octopus :sad vs BBSCL mbcore_KO", tol=b -> has_faces(b) ? BEND_FACES_ULP_TOL : BEND_ULP_TOL,
     test=on_inputs(f64_bend), ref=bbscl(12:17)),
    (name="whole bend, BBSCL vs Octopus :sad at 256 bits", tol=b -> BIG_ULP_TOL,
     test=bbscl(12:17), ref=on_inputs(big_bend)),
    (name="whole bend, Octopus :sad (Float64) vs itself at 256 bits (not judged)", tol=b -> Inf,
     test=on_inputs(f64_bend), ref=on_inputs(big_bend)),
)

failures = String[]
worst = Dict{String,Float64}()
for arm in ARMS
    println("\n", arm.name, ": max difference in ulps of the coordinate's scale")
    @printf("  %-36s %-8s %9s %9s %9s %9s %9s %9s %10s\n", "bend", "class", COORDS..., "tolerance")
    for (ib, b) in enumerate(BENDS)
        test, ref = arm.test(b), arm.ref(b)
        for (ic, c) in enumerate(CLASSES)
            first_row = ((ib - 1) * length(CLASSES) + (ic - 1)) * PER_CLASS + 1
            group = ROWS[first_row:first_row + PER_CLASS - 1]
            u, _ = group_metric([test(r) for r in group], [ref(r) for r in group])
            @printf("  %-36s %-8s %9.1f %9.1f %9.1f %9.1f %9.1f %9.1f %10.0f\n", b.name, c.name, u..., arm.tol(b))
            worst[arm.name] = max(get(worst, arm.name, 0.0), maximum(u))
            maximum(u) <= arm.tol(b) || push!(failures, "$(arm.name), $(b.name), $(c.name): $(maximum(u)) ulps")
        end
    end
end

# The two readings of BBSCL's step 5 told apart, and the exact map's own
# distance from BBSCL's whole bend: the model difference the option removes.
println("\nfor comparison (not judged): absolute max |Octopus - BBSCL|")
@printf("  %-36s %-8s %11s %11s %11s %11s %11s\n", "bend", "class", "exit as-is", "exact x", "exact px", "exact y", "exact py")
for (ib, b) in enumerate(BENDS)
    b1 = (b.ANGLE + b.K0) / b.L
    exact = compile_runtime(octopus_bend(b, :exact))
    for (ic, c) in enumerate(CLASSES)
        first_row = ((ib - 1) * length(CLASSES) + (ic - 1)) * PER_CLASS + 1
        group = ROWS[first_row:first_row + PER_CLASS - 1]
        _, a_exit = group_metric([NTuple{6,Float64}(exit_face_as_written(b1, Tuple(r[6:11]))) for r in group],
                                 [Tuple(r[24:29]) for r in group])
        _, a_exact = group_metric([NTuple{6,Float64}(exact(r[6:11]...)) for r in group],
                                  [Tuple(r[12:17]) for r in group])
        @printf("  %-36s %-8s %11.3e %11.3e %11.3e %11.3e %11.3e\n", b.name, c.name,
                maximum(a_exit), a_exact[1], a_exact[2], a_exact[3], a_exact[4])
    end
end

# ---------------------------------------------------------------------------
# 2. Symplecticity: the complex-step Jacobian at every input row
# ---------------------------------------------------------------------------
const S6 = let S = zeros(6, 6)
    for (q, p) in ((1, 2), (3, 4), (5, 6))
        S[q, p] = 1.0; S[p, q] = -1.0
    end
    S
end
symplectic_residual(f, q) = (J = one_turn_matrix(f; point=q).matrix; maximum(abs, J' * S6 * J - S6))

println("\nsymplecticity, max |J' S J - S| of the complex-step Jacobian over the $(length(ROWS)) input rows (tolerance $(SYMPLECTIC_TOL)):")
symp = Dict{String,Float64}()
for (ib, b) in enumerate(BENDS)
    b1 = (b.ANGLE + b.K0) / b.L
    bend = compile_runtime(octopus_bend(b, :sad))
    rows = ROWS[(ib - 1) * length(CLASSES) * PER_CLASS + 1:ib * length(CLASSES) * PER_CLASS]
    for (label, f) in (("entrance face", (q...) -> O._fringe_dipole_sad(b1, 1.0, q...)),
                       ("exit face", (q...) -> O._fringe_dipole_sad(b1, -1.0, q...)),
                       ("whole :sad bend", bend))
        r = maximum(row -> symplectic_residual(f, Tuple(row[6:11])), rows)
        @printf("  %-36s %-16s %.3e\n", b.name, label, r)
        symp[label] = max(get(symp, label, 0.0), r)
        r <= SYMPLECTIC_TOL || push!(failures, "symplecticity, $(b.name), $(label): $(r)")
    end
end

# ---------------------------------------------------------------------------
# 3. The exact map minus the SAD map, per face, against the leading orders
# ---------------------------------------------------------------------------
# Section 6.3.3 of docs/theory/lattice_hamiltonian_and_conventions.md: with
# b = sigma b1 and p = 1 + delta, at fint * hgap = 0, the exact map minus the
# SAD map is, to leading order in the transverse coordinates,
#   dx  = -(b/4) y^2 py^2 / p^3 + (b b1^2 / 24) y^4 / p
#   dy  = -(b/2) px py y^2 / p^3
#   dpy =  (b/2) px py^2 y / p^3 - (b b1^2 / 6) px y^3 / p
#   dz  =  (3b/4) px py^2 y^2 / p^4 - (b b1^2 / 24) px y^4 / p^2
# (dpx = dpz = 0): fourth order in x, y, py, fifth in z, exact in delta.
function predicted_difference(b1, σ, x, px, y, py, z, pz)
    b = σ * b1; p = 1 + pz
    return (-(b / 4) * y^2 * py^2 / p^3 + (b * b1^2 / 24) * y^4 / p,
            0.0,
            -(b / 2) * px * py * y^2 / p^3,
            (b / 2) * px * py^2 * y / p^3 - (b * b1^2 / 6) * px * y^3 / p,
            (3b / 4) * px * py^2 * y^2 / p^4 - (b * b1^2 / 24) * px * y^4 / p^2,
            0.0)
end
measured_difference(b1, σ, q) = O._fringe_dipole_exact(b1, 0.0, 0.0, σ, q...) .- O._fringe_dipole_sad(b1, σ, q...)

const LAMBDAS = 10.0 .^ (-4:0.25:-1)
const DIRECTIONS = ((name="py != 0", d=(0.7, 0.9, -0.8, 0.6)),
                    (name="py = 0 (the b1^2 terms alone)", d=(0.7, 0.9, -0.8, 0.0)))
println("\nexact minus SAD per face on an amplitude scan (x, px, y, py) = lambda d, z = 0:")
println("  slope = log10 ratio of |difference| over lambda 1e-3 -> 1e-2 (expected 4 in x, y, py; 5 in z);")
println("  ratio = measured / leading-order prediction at the smallest lambda whose difference is above 1e4 ulps of scale")
@printf("  %-28s %-6s %-6s %-30s %6s %10s\n", "bend", "face", "delta", "direction", "coord", "slope/ratio")
order_worst = 0.0
for b in BENDS[1:2], σ in (1.0, -1.0), delta in (0.0, 0.05, -0.05), dir in DIRECTIONS
    b1 = (b.ANGLE + b.K0) / b.L
    point(λ) = (λ * dir.d[1], λ * dir.d[2], λ * dir.d[3], λ * dir.d[4], 0.0, delta)
    for (k, name) in ((1, "x"), (3, "y"), (4, "py"), (5, "z"))
        all(λ -> iszero(predicted_difference(b1, σ, point(λ)...)[k]), LAMBDAS) && continue
        m(λ) = abs(measured_difference(b1, σ, point(λ))[k])
        slope = log10(m(1.0e-2) / m(1.0e-3))
        resolved = [λ for λ in LAMBDAS if m(λ) > 1.0e4 * eps(max(abs(point(λ)[k]), abs(λ)))]
        λmin = isempty(resolved) ? 1.0e-2 : minimum(resolved)
        ratio = measured_difference(b1, σ, point(λmin))[k] / predicted_difference(b1, σ, point(λmin)...)[k]
        @printf("  %-28s %-6s %-6.2f %-30s %6s %5.2f / %.6f (lambda %.1e)\n", b.name[1:min(end, 28)],
                σ > 0 ? "entry" : "exit", delta, dir.name, name, slope, ratio, λmin)
        expected = k == 5 ? 5 : 4
        abs(slope - expected) < 0.05 || push!(failures, "order scan $(b.name) $(name): slope $(slope), expected $(expected)")
        global order_worst = max(order_worst, abs(ratio - 1))
        abs(ratio - 1) < 0.02 || push!(failures, "order scan $(b.name) $(name): ratio $(ratio)")
    end
end

# ---------------------------------------------------------------------------
# 4. SAD's soft edge (F_B = 12 FINT HGAP) against BBSCL, particle by particle
# ---------------------------------------------------------------------------
# Each bend of section 1 with integrals on its faces: (fint1, hgap1, fint2, hgap2). The third
# carries none at its exit (SAD's FB2 = 0 skips the face, as Octopus's extent of zero does).
const SOFT_GAPS = ((0.5, 0.03, 0.5, 0.03), (0.5, 0.03, 0.4, 0.02), (0.6, 0.025, 0.0, 0.03), (0.7, 0.04, 0.45, 0.025))
octopus_soft_bend(b, g, model=:sad) = SBendSpec(L=b.L, h=b.ANGLE / b.L, b0=(b.ANGLE + b.K0) / b.L,
                                                e1=b.E1 * b.ANGLE, e2=b.E2 * b.ANGLE, fint1=g[1], hgap1=g[2],
                                                fint2=g[3], hgap2=g[4], bend_fringe_model=model)
soft_extents(g) = (O._sad_soft_edge_extent(g[1], g[2]), O._sad_soft_edge_extent(g[3], g[4]))

function soft_input_rows()
    rng = Xoshiro(20261208)
    rows = NTuple{13,Float64}[]
    for (b, g) in zip(BENDS, SOFT_GAPS), c in CLASSES, _ in 1:PER_CLASS
        u = ntuple(k -> c.w[k] * (2 * rand(rng) - 1), 6)
        push!(rows, (b.L, b.ANGLE, b.K0, b.E1, b.E2, soft_extents(g)..., u...))
    end
    return rows
end

function regenerate_soft_table(harness)
    rows = soft_input_rows()
    input = tempname()
    open(input, "w") do io
        for r in rows
            println(io, join((@sprintf("%.17e", v) for v in r), " "))
        end
    end
    lines = readlines(`$harness $input`)
    length(lines) == length(rows) || error("the soft-edge harness returned $(length(lines)) rows for $(length(rows))")
    open(SOFT_TABLE, "w") do io
        println(io, "# SAD soft-edge dipole fringe beside the hard edge, BBSCL commit 24b5eaffb9e0, host harness validation/sad_fringe_bbscl/sad_soft_edge_harness.cu")
        println(io, "# extracts sha256: hard step 3 $(FACE_SHA256[1]); hard step 5 $(FACE_SHA256[2]); soft coefficients $(SOFT_SHA256[1]); soft step 2 $(SOFT_SHA256[2]); soft step 6 $(SOFT_SHA256[3]); bend.cu Lpr $(SOFT_SHA256[4])")
        println(io, "# rows: $(length(rows)) = $(length(BENDS)) bends x $(length(CLASSES)) amplitude classes x $(PER_CLASS); seed Xoshiro(20261208); FRINGE = 3, F1 = 0, DISFRIN = 0, DISRAD = 1; FB = 12 FINT HGAP")
        println(io, "# columns: L ANGLE K0 E1 E2 FB1 FB2 | input x px y py z g | core Ls = L (6) | core Ls = Lpr, bend_map's (6) | soft entrance step 2 (6) | soft exit step 6 (6) | entrance steps 2+3 (6) | exit steps 5+6 (6); every number %.17e")
        for line in lines
            println(io, join(split(line), '\t'))
        end
    end
    println("soft-edge table rewritten: $(SOFT_TABLE) ($(length(lines)) rows from $(harness))")
end

isempty(SOFT_HARNESS) || regenerate_soft_table(SOFT_HARNESS)
const SOFT_ROWS = let rows = Vector{Vector{Float64}}()
    for line in eachline(SOFT_TABLE)
        startswith(line, "#") && continue
        v = parse.(Float64, split(line, '\t'))
        length(v) == 49 || error("a soft-edge table row has $(length(v)) columns, 49 expected")
        push!(rows, v)
    end
    rows
end
length(SOFT_ROWS) == length(BENDS) * length(CLASSES) * PER_CLASS ||
    error("the soft-edge table holds $(length(SOFT_ROWS)) rows")
# The table's extents are Octopus's own rule's, bit for bit (the harness was fed them).
for (ib, g) in enumerate(SOFT_GAPS), r in SOFT_ROWS[(ib - 1) * length(CLASSES) * PER_CLASS + 1:ib * length(CLASSES) * PER_CLASS]
    (r[6], r[7]) === soft_extents(g) || error("a soft-edge table row's extents are not 12 fint hgap of its bend")
end
println("\nsoft-edge table: $(SOFT_TABLE), $(length(SOFT_ROWS)) rows")

flip_px(q) = (q[1], -q[2], q[3], q[4], q[5], q[6])
soft_in(row) = Tuple(row[8:13])
sb1(b) = (b.ANGLE + b.K0) / b.L
soft_face_entrance(b, fb, q) = O._fringe_dipole_sad_soft(sb1(b), fb, b.E1 * b.ANGLE, 1.0, q...)
soft_face_exit(b, fb, q) = flip_px(O._fringe_dipole_sad_soft(sb1(b), fb, b.E2 * b.ANGLE, -1.0, flip_px(q)...))
chained_entrance(b, fb, q) = O._fringe_dipole_sad(sb1(b), 1.0, soft_face_entrance(b, fb, q)...)
chained_exit(b, fb, q) = flip_px(O._fringe_dipole_sad_soft(sb1(b), fb, b.E2 * b.ANGLE, -1.0,
                                                           O._fringe_dipole_sad(sb1(b), -1.0, flip_px(q)...)...))
soft_f64(b, g) = (e = compile_runtime(octopus_soft_bend(b, g)); q -> NTuple{6,Float64}(e(q...)))
soft_big(b, g) = (e = O._lattice_magnet(octopus_soft_bend(b, g), Symplectic6DMap(), BigFloat);
                  q -> NTuple{6,Float64}(Float64.(e(BigFloat.(q)...))))
const SOFT_ARMS = (
    (name="soft entrance, Octopus vs BBSCL step 2", tol=b -> SOFT_FACE_ULP_TOL,
     test=(b, g) -> row -> soft_face_entrance(b, row[6], soft_in(row)), ref=26:31),
    (name="soft exit, Octopus vs BBSCL step 6 (body-frame px)", tol=b -> SOFT_FACE_ULP_TOL,
     test=(b, g) -> row -> soft_face_exit(b, row[7], soft_in(row)), ref=32:37),
    (name="entrance face, soft + hard vs BBSCL steps 2 + 3", tol=b -> SOFT_FACE_ULP_TOL,
     test=(b, g) -> row -> chained_entrance(b, row[6], soft_in(row)), ref=38:43),
    (name="exit face, hard + soft vs BBSCL steps 5 + 6", tol=b -> SOFT_FACE_ULP_TOL,
     test=(b, g) -> row -> chained_exit(b, row[7], soft_in(row)), ref=44:49),
    (name="soft-edged bend, Octopus :sad vs BBSCL mbcore_KO (Ls = L)", tol=b -> has_faces(b) ? SOFT_BEND_FACES_ULP_TOL : SOFT_BEND_ULP_TOL,
     test=(b, g) -> (f = soft_f64(b, g); row -> f(soft_in(row))), ref=14:19),
    (name="soft-edged bend, BBSCL vs Octopus :sad at 256 bits", tol=b -> SOFT_BIG_ULP_TOL,
     test=(b, g) -> row -> Tuple(row[14:19]), ref=(b, g) -> (f = soft_big(b, g); row -> f(soft_in(row)))),
    (name="soft-edged bend, Octopus :sad (Float64) vs itself at 256 bits (not judged)", tol=b -> Inf,
     test=(b, g) -> (f = soft_f64(b, g); row -> f(soft_in(row))), ref=(b, g) -> (f = soft_big(b, g); row -> f(soft_in(row)))),
)
for arm in SOFT_ARMS
    println("\n", arm.name, ": max difference in ulps of the coordinate's scale")
    @printf("  %-36s %-8s %9s %9s %9s %9s %9s %9s %10s\n", "bend", "class", COORDS..., "tolerance")
    for (ib, (b, g)) in enumerate(zip(BENDS, SOFT_GAPS))
        test = arm.test(b, g)
        ref = arm.ref isa UnitRange ? (row -> Tuple(row[arm.ref])) : arm.ref(b, g)
        for (ic, c) in enumerate(CLASSES)
            first_row = ((ib - 1) * length(CLASSES) + (ic - 1)) * PER_CLASS + 1
            group = SOFT_ROWS[first_row:first_row + PER_CLASS - 1]
            u, _ = group_metric([NTuple{6,Float64}(test(r)) for r in group], [NTuple{6,Float64}(ref(r)) for r in group])
            @printf("  %-36s %-8s %9.1f %9.1f %9.1f %9.1f %9.1f %9.1f %10.0f\n", b.name, c.name, u..., arm.tol(b))
            worst[arm.name] = max(get(worst, arm.name, 0.0), maximum(u))
            maximum(u) <= arm.tol(b) || push!(failures, "$(arm.name), $(b.name), $(c.name): $(maximum(u)) ulps")
        end
    end
end

# Not judged: the soft step 6 read with the physical px (how the body-frame reading was measured),
# BBSCL's bend_map route (Ls = Lpr, the body SAD shortens and Octopus does not) against its core
# with Ls = L, and PTC's exact map with the same integrals against the soft-edged core: the model
# difference the soft edge leaves.
println("\nfor comparison (not judged): absolute max differences per group")
@printf("  %-36s %-8s %12s %12s %12s %12s %12s\n", "bend", "class", "step6 as-is", "Lpr - core", "exact x", "exact py", "exact z")
for (ib, (b, g)) in enumerate(zip(BENDS, SOFT_GAPS))
    exact = compile_runtime(octopus_soft_bend(b, g, :exact))
    for (ic, c) in enumerate(CLASSES)
        first_row = ((ib - 1) * length(CLASSES) + (ic - 1)) * PER_CLASS + 1
        group = SOFT_ROWS[first_row:first_row + PER_CLASS - 1]
        _, a_as = group_metric([NTuple{6,Float64}(O._fringe_dipole_sad_soft(sb1(b), r[7], b.E2 * b.ANGLE, -1.0, soft_in(r)...)) for r in group],
                               [Tuple(r[32:37]) for r in group])
        _, a_lpr = group_metric([Tuple(r[20:25]) for r in group], [Tuple(r[14:19]) for r in group])
        _, a_ex = group_metric([NTuple{6,Float64}(exact(soft_in(r)...)) for r in group], [Tuple(r[14:19]) for r in group])
        @printf("  %-36s %-8s %12.3e %12.3e %12.3e %12.3e %12.3e\n", b.name, c.name, maximum(a_as), maximum(a_lpr),
                a_ex[1], a_ex[4], a_ex[5])
    end
end

# The reference particle leaves every soft-edged bend unmoved (the constant - dxfr sin(e)
# cancels the face frame's reference momentum; BBSCL's core leaves it at exactly zero too) --
# on the bends whose field is the frame's (K0 = 0): with a field error the reference particle
# leaves any bend off axis, soft edge or none.
const REFERENCE_TOL = 1.0e-18
println("\nthe reference particle through each soft-edged :sad bend with K0 = 0 (tolerance $(REFERENCE_TOL) absolute):")
reference_worst = 0.0
for (b, g) in zip(BENDS, SOFT_GAPS)
    iszero(b.K0) || continue
    out = compile_runtime(octopus_soft_bend(b, g))(0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
    @printf("  %-36s max |coordinate| %.3e\n", b.name, maximum(abs, out))
    global reference_worst = max(reference_worst, maximum(abs, out))
    maximum(abs, out) <= REFERENCE_TOL || push!(failures, "reference particle through $(b.name): $(out)")
end

println("\nsymplecticity of the soft edge, max |J' S J - S| over the $(length(SOFT_ROWS)) soft-edge input rows (tolerance $(SYMPLECTIC_TOL)):")
for (ib, (b, g)) in enumerate(zip(BENDS, SOFT_GAPS))
    fb1, fb2 = soft_extents(g)
    bend = compile_runtime(octopus_soft_bend(b, g))
    rows = SOFT_ROWS[(ib - 1) * length(CLASSES) * PER_CLASS + 1:ib * length(CLASSES) * PER_CLASS]
    for (label, f) in (("soft entrance", (q...) -> O._fringe_dipole_sad_soft(sb1(b), fb1, b.E1 * b.ANGLE, 1.0, q...)),
                       ("soft exit", (q...) -> O._fringe_dipole_sad_soft(sb1(b), fb2, b.E2 * b.ANGLE, -1.0, q...)),
                       ("soft-edged bend", bend))
        r = maximum(row -> symplectic_residual(f, soft_in(row)), rows)
        @printf("  %-36s %-16s %.3e\n", b.name, label, r)
        symp[label] = max(get(symp, label, 0.0), r)
        r <= SYMPLECTIC_TOL || push!(failures, "symplecticity, $(b.name), $(label): $(r)")
    end
end

# ---------------------------------------------------------------------------
# 5. The exact map minus SAD's at FINT*HGAP != 0, on the vertical axis
# ---------------------------------------------------------------------------
# At x = px = py = 0 both faces are closed forms (theory note, Section 6.3.3): with b = sigma b1,
# p = 1 + delta, FG = fint hgap, PHI = 2 b FG p (PTC's entrance angle there is -PHI) and
# dxfr = (12 FG)^2 b1 / 24, the exact face (with its FINT/HGAP) minus SAD's soft and hard edge is
#   dx  = b y^2 tan(PHI)^2 / (2p) + b b1^2 y^4 / (24 p) - sigma dxfr delta / p
#   dpy = y (b tan(PHI) - 2 b1^2 FG / p)                 (the cubics are equal and cancel)
#   dz  = -b^2 FG y^2 (1 / cos(PHI)^2 + 1 / p^2)          (the quartics are equal and cancel)
# (dpx = ddelta = dy = 0): the linear vertical terms agree at delta = 0 to O(FG^3) and part at first
# order in delta (PTC's grows with p, SAD's falls as 1/p), the z partner of each has the sign of its
# chromatic scaling, and SAD's horizontal term is its alone. The prediction is evaluated at 256
# bits (its py at delta = 0 is the cancellation tan(PHI) - PHI); judged to COEFF_RTOL of it plus 8
# ulps of the largest term either map forms in that coordinate (the rounding the difference keeps).
function predicted_soft_difference(b1, σ, fint, hgap, y, delta)
    b1, σ, fint, hgap, y, delta = big.((b1, σ, fint, hgap, y, delta))
    b = σ * b1; p = 1 + delta; fg = fint * hgap; Φ = 2 * b * fg * p
    dxfr = (12 * fg)^2 * b1 / 24
    return Float64.((b * y^2 * tan(Φ)^2 / (2p) + b * b1^2 * y^4 / (24p) - σ * dxfr * delta / p, 0, 0,
                     y * (b * tan(Φ) - 2 * b1^2 * fg / p), -b^2 * fg * y^2 * (1 / cos(Φ)^2 + 1 / p^2), 0))
end
# the largest term each map forms per coordinate there: x the hard edge's b y^2 / (2p) and the soft
# edge's dxfr delta / p; py the linear and the cubic kick; z the y^2 and y^4 terms
function soft_term_scale(b1, fint, hgap, y, delta)
    p = 1 + delta; fg = fint * hgap; dxfr = O._sad_soft_edge_extent(fint, hgap)^2 * abs(b1) / 24
    return (max(abs(b1) * y^2 / (2p), dxfr * abs(delta) / p), 0.0, abs(y),
            max(2 * b1^2 * fg * abs(y), b1^2 * abs(y)^3 / (18 * fg * p)), max(b1^2 * fg * y^2, b1^2 * y^4 / (72 * fg * p^2)), abs(delta))
end
function measured_soft_difference(b1, σ, fint, hgap, y, delta)
    q = (0.0, 0.0, y, 0.0, 0.0, delta)
    fb = O._sad_soft_edge_extent(fint, hgap)
    exact = O._fringe_dipole_exact(b1, fint, hgap, σ, q...)
    sad = σ > 0 ? O._fringe_dipole_sad(b1, σ, O._fringe_dipole_sad_soft(b1, fb, 0.0, σ, q...)...) :
                  O._fringe_dipole_sad_soft(b1, fb, 0.0, σ, O._fringe_dipole_sad(b1, σ, q...)...)
    return exact, sad, exact .- sad
end
println("\nexact minus SAD (soft + hard edge) per face at x = px = py = 0 against Section 6.3.3's closed forms (tolerance $(COEFF_RTOL) relative):")
@printf("  %-8s %-12s %-6s %-6s %-8s %12s %12s %12s %10s\n", "b1", "fint, hgap", "face", "delta", "y", "dx", "dpy", "dz", "of tol")
coeff_worst = 0.0
for b1 in (0.1309, -0.18), (fint, hgap) in ((0.5, 0.03), (0.4, 0.006)), σ in (1.0, -1.0), delta in (0.0, 0.05, -0.05), y in (1.0e-3, 2.0e-2)
    exact, sad, m = measured_soft_difference(b1, σ, fint, hgap, y, delta)
    pr = predicted_soft_difference(b1, σ, fint, hgap, y, delta)
    terms = soft_term_scale(b1, fint, hgap, y, delta)
    rel = 0.0
    for k in 1:6
        slack = 8 * eps(max(abs(exact[k]), abs(sad[k]), terms[k]))
        err = abs(m[k] - pr[k])
        err <= COEFF_RTOL * abs(pr[k]) + slack ||
            push!(failures, "soft-edge closed forms b1 $(b1) fg $(fint * hgap) sigma $(σ) delta $(delta) y $(y) coordinate $(k): measured $(m[k]) predicted $(pr[k])")
        rel = max(rel, err / (COEFF_RTOL * abs(pr[k]) + slack))
    end
    @printf("  %-8.4f %-12s %-6s %-6.2f %-8.1e %12.4e %12.4e %12.4e %10.2e\n", b1, "$(fint), $(hgap)", σ > 0 ? "entry" : "exit",
            delta, y, m[1], m[4], m[5], rel)
    global coeff_worst = max(coeff_worst, rel)
end

# ---------------------------------------------------------------------------
# Verdict
# ---------------------------------------------------------------------------
println()
for arm in (ARMS..., SOFT_ARMS...)
    @printf("worst %-74s %8.1f ulps of scale\n", arm.name, worst[arm.name])
end
for (label, r) in sort(collect(symp))
    @printf("worst symplecticity residual, %-16s %.3e (tolerance %.0e)\n", label, r, SYMPLECTIC_TOL)
end
@printf("worst |measured / predicted - 1| on the order scan: %.2e (tolerance 2e-2)\n", order_worst)
@printf("worst reference-particle excursion through a soft-edged bend: %.3e (tolerance %.0e)\n", reference_worst, REFERENCE_TOL)
@printf("worst departure from the closed forms at FINT*HGAP != 0: %.2f of its tolerance (%.0e relative plus 8 ulps of the largest term)\n", coeff_worst, COEFF_RTOL)
if isempty(failures)
    println("SAD FRINGE AGREES WITH BBSCL (HARD AND SOFT EDGE), SYMPLECTIC, LEADING ORDERS AS DERIVED")
else
    println("FAILURES:"); foreach(f -> println("  ", f), failures)
    exit(1)
end
