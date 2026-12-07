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
cross-backend rounding classes' unit). Tolerances, each four times the
measurement of 2026-12-07 rounded up to a power of two:

- the faces, Octopus against BBSCL's extracted lines: 4 ulps (measured 1.0);
- the whole bend, Octopus against BBSCL: 32 ulps without pole faces (measured
  5.0), 2048 with them (measured 507.0, px of the 1.1 m bend with faces at
  beam amplitudes);
- the whole bend, BBSCL against Octopus's `:sad` map evaluated at 256 bits
  (the same map in near-exact arithmetic): 256 ulps (measured 38.7, z of the
  rectangular bend at beam amplitudes, BBSCL's own rounding).

The 256-bit arm attributes the pole-face rows: Octopus's Float64 bend is 507.5
ulps of px's scale from its own 256-bit evaluation there, BBSCL 1.5, so the
difference is Octopus's angled-face composition (`_rot_xz(e)` then
`_wedge(-e, b1)`, the cancellation the cross-backend face classes describe),
which is the fringe model's neighbour and not the fringe: the `:exact` model
carries it alike. The exact map's own distance from BBSCL is printed beside
the judged arms, the size of the model difference the option removes, and so
is the step-5 reading with the physical px fed unchanged (wrong by the
fringe's size), which is how the body-frame reading was measured.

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

Regenerate the table (needs the BBSCL checkout and a CUDA toolkit's nvcc):
    sh validation/sad_fringe_bbscl/build.sh <bbscl dir> <build dir>
    SAD_FRINGE_HARNESS=<build dir>/sad_fringe_harness \
        julia --project=. validation/sad_fringe_bbscl_comparison.jl

Environment
-----------
    SAD_FRINGE_HARNESS   the built harness; when set, the input rows are
                         regenerated, run through it, and the table rewritten
                         before the comparison (default: compare the table)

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
const FACE_ULP_TOL = 4
const BEND_ULP_TOL = 32
const BEND_FACES_ULP_TOL = 2048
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
# Verdict
# ---------------------------------------------------------------------------
println()
for arm in ARMS
    @printf("worst %-72s %8.1f ulps of scale\n", arm.name, worst[arm.name])
end
for (label, r) in sort(collect(symp))
    @printf("worst symplecticity residual, %-16s %.3e (tolerance %.0e)\n", label, r, SYMPLECTIC_TOL)
end
@printf("worst |measured / predicted - 1| on the order scan: %.2e (tolerance 2e-2)\n", order_worst)
if isempty(failures)
    println("SAD FRINGE AGREES WITH BBSCL, SYMPLECTIC, LEADING ORDERS AS DERIVED")
else
    println("FAILURES:"); foreach(f -> println("  ", f), failures)
    exit(1)
end
