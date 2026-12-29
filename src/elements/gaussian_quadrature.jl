# Shared by the weak-strong element and both analytic collision solvers.
const _GAUSSIAN_FIELDS = (:standard, :quadrature)
const _DEFAULT_GAUSSIAN_FIELD = first(_GAUSSIAN_FIELDS)
const _GAUSSIAN_FIELD_HELP =
    "Gaussian kick on CPU and CUDA. :standard (default) uses Bassetti-Erskine with " *
    "a cancellation-free Float64 core. :quadrature integrates a smooth potential " *
    "with 16 nodes per panel. Flat beams and tails need extra panels. " *
    "Float32 covariance errors can be larger with quadrature. " *
    "BigFloat references use :standard. See docs/history/audit_gaussian_standard_2026_12_29.md."

function _check_gaussian_field(name)
    name isa Symbol && name in _GAUSSIAN_FIELDS || throw(ArgumentError(
        "field_evaluator must be one of $(_GAUSSIAN_FIELDS), got $(repr(name))"))
    return name
end

function _gaussian_field_tag(requested, ::Type{T}) where {T}
    name = _check_gaussian_field(requested)
    name === :standard && return Val(:standard)
    P = typeof(_primal(zero(T)))
    P === BigFloat && return Val(:standard)
    P in (Float32, Float64) || throw(ArgumentError(
        "field_evaluator=:quadrature requires Float32 or Float64, got $T"))
    return Val(:quadrature)
end
_field_name(::Val{E}) where {E} = E

# See docs/theory/near_round_bassetti_erskine_switch.md, section 12.
# Newton iteration for P_n on [-1,1]. The affine transformation to [0,1]
# cancels the two in the usual weights. Build the table once on the host.
function _gaussian_legendre_rule(n)
    setprecision(BigFloat, 256) do
        ntuple(n) do i
            u = cospi(BigFloat(4i - 1)/(4n + 2))
            d = zero(u)
            for step in 1:12
                p, q = one(u), u
                for k in 2:n
                    p, q = q, ((2k-1)*u*q - (k-1)*p)/k
                end
                d = n*(p-u*q)/(1-u*u)
                abs(q) < 128eps(one(u)) && break
                step == 12 && error("Gaussian quadrature node did not converge")
                u -= q/d
            end
            (Float64((1-u)/2), Float64(inv((1-u*u)*d*d)))
        end
    end
end
const _GAUSSIAN_GL = _gaussian_legendre_rule(16)

# Components of a panel of the potential in the gauge -log(v) + ∫(ρ-1)/t.
# Return -U_X/X, -U_Y/Y, U_η, the rotation integral, and (only in an
# overlap) U itself. On the right measure distance from t=1 directly.
@inline function _gaussian_panel(rule, X2, Y2, eta, b, offset, h, right, potential)
    ix = iy = de = rot = u = zero(X2)
    for (node, weight) in rule
        r = offset + h*oftype(h,node)
        t = right ? 1-r : r
        a = 1 + eta*t
        c = right ? b + eta*r : 1 - eta*t
        iac = inv(a*c)
        ia, ic = c*iac, a*iac
        rho = exp(-t*(X2*ia + Y2*ic)/2)*sqrt(iac)
        w = h*oftype(h,weight)
        p = w*rho
        ix += p*ia
        iy += p*ic
        rot += p*t*iac
        de += p*t*(2eta*iac + X2*ia*ia - Y2*ic*ic)
        if potential
            u += w*(rho-1)/t
        end
    end
    return ix, iy, de/2, rot, u
end

# Quintic partition with zero first and second derivatives at both ends.
@inline function _panel_weight(t)
    t <= 0 && return zero(t), zero(t)
    t >= 1 && return one(t), zero(t)
    return t*t*t*(10+t*(-15+6t)), 30*t*t*(1-t)*(1-t)
end

@inline function _blend_gaussian_panels(lo, hi, w, wq, we)
    # The radial weight affects both force integrals and hence v*U_v.
    # Rotation leaves both q and eta fixed.
    a = lo .+ w .* (hi .- lo)
    dU = hi[5] - lo[5]
    return a[1]-wq*dU, a[2]-wq*dU, a[3]+we*dU, a[4], a[5]
end

# Split only the end panel. The outer half is accepted, the inner
# continues towards the endpoint. Adjacent overlaps do not intersect.
@inline function _gaussian_half(rule, X2, Y2, eta, b, q, right, potential)
    h = oftype(b,0.5)
    z = zero(h)
    total = (z,z,z,z,z)
    while true
        t = right ? (2h*eta-b)/b : (h*q-oftype(q,7))/oftype(q,3)
        if t <= 0
            return total .+ _gaussian_panel(rule,X2,Y2,eta,b,z,h,right,potential)
        end
        if t < 1
            lo = _gaussian_panel(rule,X2,Y2,eta,b,z,h,right,true)
            hi = _gaussian_panel(rule,X2,Y2,eta,b,z,h/2,right,true) .+
                 _gaussian_panel(rule,X2,Y2,eta,b,h/2,h/2,right,true)
            w, dw = _panel_weight(t)
            wq = right ? z : dw*h/oftype(q,3)
            we = right ? dw*2h/b/b : z
            return total .+ _blend_gaussian_panels(lo,hi,w,wq,we)
        end
        h /= 2
        total = total .+ _gaussian_panel(rule,X2,Y2,eta,b,h,h,right,potential)
    end
end

@inline function _gaussian_integral(rule, X2, Y2, eta, b)
    q = (X2+Y2)/2
    z = zero(q)
    if q <= oftype(q,7) && 2eta <= b
        return _gaussian_panel(rule,X2,Y2,eta,b,z,one(q),false,false)
    end
    # w = 1 - (1-r)(1-s). Once either weight saturates the parent
    # integral and both derivatives of its weight disappear.
    overlap = q < 10 && eta < b
    hi = _gaussian_half(rule,X2,Y2,eta,b,q,false,overlap) .+
         _gaussian_half(rule,X2,Y2,eta,b,q,true,overlap)
    overlap || return hi
    lo = _gaussian_panel(rule,X2,Y2,eta,b,z,one(q),false,true)
    r, dr = _panel_weight((q-oftype(q,7))/oftype(q,3))
    s, ds = _panel_weight((2eta-b)/b)
    wq = (1-s)*dr/oftype(q,3)
    we = (1-r)*ds*2/b/b
    return _blend_gaussian_panels(lo,hi,r+s-r*s,wq,we)
end

@inline function _quadrature_response(kbb, s1, s2, x, y, rule=_GAUSSIAN_GL)
    v = (s1*s1+s2*s2)/2
    # Use the small variance directly. Forming 1-eta can round to zero.
    b = s2*s2/v
    eta = (s1*s1-s2*s2)/(2v)
    X2, Y2 = x*x/v, y*y/v
    # A nonfinite radius cannot terminate dyadic refinement. Propagate
    # the loss to the same liveness check as the enclosing drift.
    if !(b > 0 && isfinite(X2+Y2))
        n = oftype(v,NaN)
        return n,n,n,n,n
    end
    ix, iy, de, rot, _ = _gaussian_integral(rule,X2,Y2,eta,b)
    dv = (X2*ix+Y2*iy)/2 - 1
    return x/v*ix, y/v*iy, kbb/v*(dv+b*de), kbb/v*(dv-(1+eta)*de), -(x/v)*(y/v)*rot
end

@inline function _quadrature_axes(kbb, sx, sy, x, y)
    if sx >= sy
        kx, ky, hxx, hyy, _ = _quadrature_response(kbb, sx, sy, x, y)
    else
        ky, kx, hyy, hxx, _ = _quadrature_response(kbb, sy, sx, y, x)
    end
    return kx, ky, hxx, hyy
end

@inline function _gaussian_force(standard, evaluator, sx, sy, x, y)
    evaluator === Val(:standard) && return standard(sx, sy, x, y)
    kx, ky, _, _ = _quadrature_axes(one(x), sx, sy, x, y)
    return kx, ky
end

# Sections 12–13 of the near-round theory note derive the two rules.
# The Float64 core has bounded anisotropy and radius. With u = eta*t,
# 1/(1±u) = (1∓u)/(1-u²). Accumulate the common and odd moments only.
const _STANDARD_GL = _gaussian_legendre_rule(14)
@inline function _standard_panel(rule, q, d, eta, potential)
    m = l = de = u = zero(q)
    for (t,w) in rule
        a = eta*t
        h = inv(1-a*a)
        rho = exp(-t*(q-a*d)*h)*sqrt(h)
        p = w*rho*h
        m += p
        l += t*p
        de += p*t*(eta + ((1+a*a)*d - 2a*q)*h)
        if potential
            u += w*(rho-1)/t
        end
    end
    return m-eta*l, m+eta*l, de, l, u
end

# Write F = Kx-iKy. Evaluate both the field and the normalized remainder
# (z*F/2-1)/D without subtracting 1. Here |D/z²| < 0.0044, also for z2.
@inline function _gaussian_pole(x, y, D)
    iz = complex(x,-y)*inv(x*x+y*y)
    iz2 = iz*iz
    t = D*iz2
    s = one(t)
    for k in 15:-1:1
        s = 1 + (2k+1)*t*s
    end
    r = iz2*s
    return iz*(1+D*r), r
end
@inline function _standard_tail(kbb, s1, s2, x, y, eta)
    # In units of s1 the sum of squares stays finite even when the
    # dimensional pole would overflow before the reciprocal.
    D = 2eta/(1+eta)
    a = s2/s1
    X, Y = x/s1, y/s2
    B = exp(-(X*X+Y*Y)/2)
    f1, r1 = _gaussian_pole(X,a*Y,D)
    f2, r2 = _gaussian_pole(a*X,Y,D)
    f = (2/s1)*(f1-B*f2)
    # z = a*z2 + D*X. The real and imaginary parts give the principal
    # and rotation responses. Restore the two inverse powers of length.
    r = (2*(r1-B*(a*r2+X*f2))/s1)/s1
    return real(f), -imag(f), kbb*real(r), -kbb*((2B/s1)/s2+real(r)), imag(r)
end

@inline function _standard_core(kbb, s1, s2, x, y, v, eta, exterior,
                                rule=_STANDARD_GL)
    # One elliptic call site serves both the overlap and all flat beams.
    compact = eta < 0.3
    X2, Y2 = compact ? (x*x/v, y*y/v) : (zero(x), zero(y))
    q = (X2+Y2)/2
    inside = compact && q < 8
    if inside
        d = (X2-Y2)/2
        b = 1-eta
        overlap = eta > 0.2 || q > 6
        ix, iy, de, rot, u = _standard_panel(rule, q, d, eta, overlap)
        dv = (X2*ix+Y2*iy)/2 - 1
        core = (x/v*ix, y/v*iy, kbb/v*(dv+b*de), kbb/v*(dv-(1+eta)*de), -(x/v)*(y/v)*rot)
        overlap || return core
    end
    hi = eta <= 0.025 && isfinite(q) ? _standard_tail(kbb, s1, s2, x, y, eta) :
        _elliptic_response(exterior, kbb, s1, s2, x, y, v, eta)
    inside || return hi

    # The potential difference only enters in the overlap. Evaluate
    # the value of the elliptic potential with a higher-order rule.
    exact = _standard_panel(_GAUSSIAN_GL, q, d, eta, true)[5]
    r, dr = _panel_weight((q-6)/2)
    a, da = _panel_weight((eta-0.2)*10)
    w = r+a-r*a
    radial = (1-a)*dr/2*(exact-u)
    shape = (1-r)*da*10*(exact-u)
    kx, ky, h1, h2, l = core .+ w .* (hi .- core)
    return kx-x/v*radial, ky-y/v*radial,
           h1+kbb/v*(b*shape-q*radial), h2-kbb/v*((1+eta)*shape+q*radial), l
end
