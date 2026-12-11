# U2 probe: candidate 256-bit forms of w(z) against M's w_big (Taylor + asymptotic), cost and accuracy.
using Printf
setprecision(BigFloat, 256)
const LOG2E = 1.4426950408889634
asym_radius(p) = sqrt((p + 30) * log(2.0))
function w_taylor(z::Complex{BigFloat}, p::Int)
    r2 = Float64(abs2(z))
    wp = p + ceil(Int, LOG2E * r2 + 2 * log2(sqrt(r2) + 2)) + 40
    return setprecision(BigFloat, wp) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        iz = im * zz
        iz2 = iz * iz
        te = one(Complex{BigFloat})
        to = iz * 2 / sqrt(BigFloat(pi))
        s = te + to
        n = 0
        tol = BigFloat(2)^(-(p + 20))
        while true
            te *= iz2 / (BigFloat(n) / 2 + 1)
            to *= iz2 / (BigFloat(n + 1) / 2 + 1)
            s += te + to
            n += 2
            (n > 4 * r2 + 20 && abs(te) + abs(to) < tol * abs(s)) && break
        end
        s
    end
end
function w_asym(z::Complex{BigFloat}, p::Int)
    return setprecision(BigFloat, p + 32) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        q = 1 / (2 * zz * zz)
        a = one(Complex{BigFloat})
        s = a
        tol = BigFloat(2)^(-(p + 20))
        m = 0
        while true
            m += 1
            a *= (2m - 1) * q
            s += a
            abs(a) < tol * abs(s) && break
        end
        im * s / (sqrt(BigFloat(pi)) * zz)
    end
end
w_big(z, p=precision(BigFloat)) = abs(z) >= asym_radius(p) ? w_asym(z, p) : w_taylor(z, p)

# Dawson-integral form: w = e^{-z^2} (1 + (2i/sqrt(pi)) sum z^{2n+1}/(n! (2n+1)))
function w_daw(z::Complex{BigFloat}, p::Int)
    x, y = Float64(real(z)), Float64(imag(z))
    r2 = x * x + y * y
    extra = 2 * LOG2E * y * y + LOG2E * max(0.0, y * y - x * x) + 2 * log2(sqrt(r2) + 2) + 40
    wp = p + ceil(Int, extra)
    nterms = Ref(0)
    r = setprecision(BigFloat, wp) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        z2 = zz * zz
        t = zz            # z^{2n+1}/n!
        s = t
        tol = BigFloat(2)^(-wp)
        n = 0
        while true
            n += 1
            t *= z2 / n
            term = t / (2n + 1)
            s += term
            (n > r2 && abs(term) < tol * abs(s)) && break
        end
        nterms[] = n
        e = exp(-z2)
        e + e * (2im / sqrt(BigFloat(pi))) * s
    end
    return r, nterms[]
end
# Laplace continued fraction, w(z) = (i/sqrt(pi)) / (z - (1/2)/(z - 1/(z - (3/2)/(z - ...)))), modified Lentz
function w_cf(z::Complex{BigFloat}, p::Int; maxn=200000)
    nn = Ref(0)
    r = setprecision(BigFloat, p + 32) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        tiny = BigFloat(2)^(-4 * (p + 32))
        tol = BigFloat(2)^(-(p + 24))
        f = zz
        C = f
        D = zero(Complex{BigFloat})
        n = 0
        while true
            n += 1
            a = -BigFloat(n) / 2
            D = zz + a * D
            iszero(D) && (D = Complex{BigFloat}(tiny))
            C = zz + a / C
            iszero(C) && (C = Complex{BigFloat}(tiny))
            D = 1 / D
            del = C * D
            f *= del
            abs(del - 1) < tol && break
            n > maxn && (nn[] = -n; return Complex{BigFloat}(NaN))
        end
        nn[] = n
        im / (sqrt(BigFloat(pi)) * f)
    end
    return r, nn[]
end
ref1024(z) = setprecision(BigFloat, 1024) do
    zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
    w_big(zz, 1024)
end
rel(a, b) = Float64(abs(a - b) / abs(b))
med(f) = (f(); ts = [(@elapsed f()) for _ in 1:5]; sort(ts)[3] * 1e6)
println("point | |z| | M us | daw us (n) relerr | cf us (n) relerr")
for (x, y) in ((0.1, 0.05), (1.0, 0.5), (3.0, 1.0), (5.0, 0.0), (5.0, 2.0), (4.0, 4.0), (2.0, 5.0), (8.0, 0.1), (8.0, 3.0),
               (8.0, 8.0), (3.0, 8.0), (10.0, 0.5), (10.0, 5.0), (12.0, 0.1), (12.0, 3.0), (10.0, 8.0), (6.0, 12.0),
               (13.9, 0.5), (13.0, 5.0), (10.0, 9.9), (1.0, 13.9))
    z = Complex{BigFloat}(BigFloat(x), BigFloat(y))
    r = ref1024(z)
    tM = med(() -> w_big(z))
    dw, nd = w_daw(z, 256)
    td = med(() -> w_daw(z, 256))
    cw, nc = w_cf(z, 256; maxn=20000)
    tc = nc > 0 ? med(() -> w_cf(z, 256; maxn=20000)) : NaN
    @printf("(%5.2f, %5.2f) | %5.2f | %8.1f | %8.1f (%4d) %.1f | %8.1f (%6d) %s\n", x, y, hypot(x, y), tM, td, nd,
            log2(max(rel(dw, r), 1e-300)), tc, nc, nc > 0 ? @sprintf("%.1f", log2(max(rel(cw, r), 1e-300))) : "-")
end
