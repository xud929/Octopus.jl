# Run at the repository root with julia --project=. --threads=4 ring_rounding.jl
# Diagnostic of the frozen gradient.jl case. No tracking methods are replaced.
using Octopus, LinearAlgebra
const O = Octopus
const NCELLS = 8
const GRID = unique(parse(Int, first(split(row))) for row in
    eachline(joinpath(pkgdir(O), "docs/history/numerical_2026_12_26_evidence/gradient.tsv")))

# At the origin the two planes decouple. A horizontal sector substep is
# p' = cp*p - b*x, x' = x + a*(p'+p). Its determinant is cp + a*b.
# With c=cos(hd), C=sin(hd)/h, a=C/(1+c), b=h^2*C, this is exactly
# 1 + (cp-c). Each substep length occurs twice per step in both magnets.
# The :momentum case rounds ONLY cp. :other uses unrounded cp and the
# rounded C, denominator cosine and h*h. :stored combines both. This
# models coefficient rounding only, with real arithmetic in 256 bits.
function split_map(op, gap, variant)
    h = BigFloat(op.h)
    d1, d2, k1, k2 = BigFloat.(O._forest_ruth_coefficients(Float64)) ./ op.nst
    function sector(i, d)
        s, c = sincos(h*d)
        ds = op.design[i]
        @assert ds.c == Float64(c) && ds.C1 == Float64(s/h)
        if variant === :analytic
            return BigFloat[c s/h; -h*s c]
        end
        cp = variant in (:momentum, :stored) ? BigFloat(ds.c) : c
        other = variant in (:other, :stored)
        a = other ? BigFloat(ds.C1)/(1+BigFloat(ds.c)) : (s/h)/(1+c)
        b = other ? BigFloat(op.b0*op.h)*BigFloat(ds.C1) : h*s
        return BigFloat[1-a*b a*(1+cp); -b cp]
    end
    drift(d) = BigFloat[1 d; 0 1]
    function plane(horizontal)
        D1, D2 = horizontal ? (sector(1,d1), sector(2,d2)) : (drift(d1), drift(d2))
        function magnet(g)
            kick(k) = BigFloat[1 0; (horizontal ? -g : g)*k 1]
            K1, K2 = kick(k1), kick(k2)
            return (D1*K1*D2*K2*D2*K1*D1)^op.nst
        end
        g, D = op.kn[2], drift(gap)
        return (D*magnet(-g)*D*magnet(g))^NCELLS
    end
    return cat(plane(true), plane(false); dims=(1,2))
end

# Retain the arithmetic order of _lattice_bend for the imaginary horizontal
# components, including its complex division and the separately rounded opc.
# The faces are identity at linear order here. Check that this reduction
# reproduces the measured Float64 block before varying a single product.
function replay(op, gap, ncells, wide)
    d1, d2, k1, k2 = O._forest_ruth_coefficients(Float64) .* (op.L/op.nst)
    cosines = cos.(BigFloat(op.h) .* (d1,d2))
    function body(x, p, i)
        ds = op.design[i]
        pc = wide ? complex(0.0, Float64(BigFloat(imag(p))*cosines[i])) : p*ds.c
        pn = pc - op.b0*op.h*x*ds.C1
        xn = x + ds.C1*(pn+p)*ds.opc / complex((1+ds.c)*ds.opc)
        return xn, pn
    end
    Q = zeros(2,2)
    dt = O._COMPLEX_STEP
    for j in 1:2
        x, p = j == 1 ? (dt*im, 0.0im) : (0.0im, dt*im)
        for _ in 1:ncells, g in (op.kn[2], -op.kn[2])
            for _ in 1:op.nst
                x, p = body(x,p,1)
                p += k1*(-g*x)
                x, p = body(x,p,2)
                p += k2*(-g*x)
                x, p = body(x,p,2)
                p += k1*(-g*x)
                x, p = body(x,p,1)
            end
            x += gap*p
        end
        Q[:,j] .= (imag(x)/dt, imag(p)/dt)
    end
    return Q
end

function probe(n)
    b(g) = SBendSpec(L=1.0, angle=pi/8, k1=g, integrator_order=4, nst=n, bend_model=:exact)
    d = DriftSpec(L=0.25)
    cell = (b(0.75), d, b(-0.75), d)
    op, gap = compile_runtime(first(cell)), compile_runtime(d).L
    @assert op isa LatticeMagnet{Symplectic6DMap,Float64,2,4}
    @assert op.nst == n && op.L == 1 && op.h == op.b0 == pi/8 && op.kn == (0.,0.75)
    @assert length(op.design) == 2 && gap == 0.25
    function measured(t)
        lm = one_turn_matrix(BeamLine("CF", ntuple(i -> cell[mod1(i,4)], 4*t)...))
        @assert lm.provenance.method isa ComplexStepLinearization
        @assert all(iszero, lm.provenance.point) && all(iszero, lm.provenance.fixed_point_residual)
        A = lm.matrix[1:4,1:4]
        @assert iszero(A[1:2,3:4]) && iszero(A[3:4,1:2])
        @assert A[1:2,1:2] == replay(op, gap, t, false)
        W = copy(A)
        W[1:2,1:2] .= replay(op, gap, t, true)
        return A, W
    end
    full, wide = measured(NCELLS)
    cell64, cellwide = measured(1)
    ideal = split_map(op, gap, :analytic)
    S = BigFloat.(O._symplectic_form(4))
    @assert norm(ideal'*S*ideal-S) < big"1e-65"
    ds = O._forest_ruth_coefficients(Float64)[1:2] ./ n
    dc = BigFloat.(getproperty.(op.design, :c)) .- cos.(BigFloat(op.h) .* ds)
    momentum = split_map(op, gap, :momentum)
    predicted = prod(1 .+ dc)^(4*NCELLS*n) - 1
    @assert abs(det(momentum[1:2,1:2])-1-predicted) < big"1e-65"
    function report(name, M)
        A = Float64.(M)
        defect = O._symplectic_defect(O._scale_map(O._reciprocal_scaling(A,:auto), A))
        # det before the final Float64 cast, evaluated in 256 bits even for a measured block.
        xdet = det(BigFloat.(M[1:2,1:2]))-1
        ydet = det(BigFloat.(M[3:4,3:4]))-1
        dx = maximum(abs, BigFloat.(A[1:2,1:2]) - ideal[1:2,1:2])
        println(join((n, name, defect.row_ratio, defect.row_residual, defect.row_tolerance,
                      defect.frobenius, Float64(xdet), Float64(ydet), Float64(dx), Float64.(dc)...), '\t'))
        return defect.row_ratio
    end
    actual = report(:full, full)
    report(:power, BigFloat.(cell64)^NCELLS)
    report(:analytic, ideal)
    injected = report(:momentum, momentum)
    other = report(:other, split_map(op, gap, :other))
    report(:stored, split_map(op, gap, :stored))
    widened = report(:wide_product, wide)
    report(:wide_power, BigFloat.(cellwide)^NCELLS)
    if n == 8
        @assert actual > 1 && injected > 1 && other <= 1 && widened <= 1
    end
end

setprecision(BigFloat, 256) do
    @assert 8 in GRID
    println("nst\tvariant\trow_ratio\trow_residual\trow_tolerance\tfrobenius\tdet_x_minus_1\tdet_y_minus_1\tmax_dx_from_ideal\tdc1\tdc2")
    foreach(probe, GRID)
end
