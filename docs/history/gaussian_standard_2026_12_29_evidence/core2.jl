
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
@inline function _standard_tail(kbb, s1, s2, x, y, v, eta)
    D = 2v*eta
    a = s2/s1
    B = exp(-(x*x/(s1*s1)+y*y/(s2*s2))/2)
    f1, r1 = _gaussian_pole(x,y,D)
    f2, r2 = _gaussian_pole(a*x,y/a,D)
    f = 2*(f1-B*f2)
    # z = a*z2 + D*x/s1². The real and imaginary parts of this
    # difference give the principal and rotation responses respectively.
    r = 2*(r1-B*(a*r2+(x/(s1*s1))*f2))
    return real(f), -imag(f), kbb*real(r), -kbb*(2B/(s1*s2)+real(r)), imag(r)
end

@inline function _standard_core(kbb, s1, s2, x, y, v, eta, exterior,
                                rule=_STANDARD_GL)
    X2, Y2 = x*x/v, y*y/v
    q, d = (X2+Y2)/2, (X2-Y2)/2
    b = 1-eta
    overlap = eta > 0.2 || q > 6
    if q < 8
        ix, iy, de, rot, u = _standard_panel(rule, q, d, eta, overlap)
        dv = (X2*ix+Y2*iy)/2 - 1
        core = (x/v*ix, y/v*iy, kbb/v*(dv+b*de), kbb/v*(dv-(1+eta)*de), -(x/v)*(y/v)*rot)
        overlap || return core
    end
    hi = eta <= 0.025 && isfinite(q) ? _standard_tail(kbb, s1, s2, x, y, v, eta) :
        exterior(kbb, s1, s2, x, y)
    q < 8 || return hi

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
