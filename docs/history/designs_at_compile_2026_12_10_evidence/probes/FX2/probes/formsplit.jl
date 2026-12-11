# FX2 probe: where a 256-bit formation spends its time (the tree's own functions), Float64, fresh values.
using Octopus, Printf
const O = Octopus
tmin(f, n=50) = (f(0); minimum(@elapsed(f(i)) for i in 1:n))
h0 = 2pi / 32 / 2.0
for (label, nst, order) in (("order 2", 4, 2), ("order 4", 4, 4))
    t = tmin(i -> O._bend_body_design(Float64, h0 * (1 + i * 1e-13), h0, 2.0, nst, order, false))
    a = @allocated O._bend_body_design(Float64, h0 * 1.1, h0, 2.0, nst, order, false)
    @printf("exact bend body %s: %8.1f us, %8d bytes\n", label, t * 1e6, a)
end
t = tmin(i -> O._bend_body_design(Float64, h0 * (1 + i * 1e-13), h0, 2.0, 1, 2, true))
@printf("exact bend pure single step: %8.1f us\n", t * 1e6)
setprecision(BigFloat, 256) do
    X = O._ExactForms(); h = big(h0); d = big(0.5)
    @printf("  one step design (BigFloat, exact forms): %8.1f us\n", tmin(i -> O._bend_step_design(X, h, h * (1 + i * big(1e-13)), d)) * 1e6)
    @printf("  _form_curv_sin: %8.2f us\n", tmin(i -> O._form_curv_sin(X, h, d)) * 1e6)
    @printf("  _form_asin_excess(0.05): %8.2f us\n", tmin(i -> O._form_asin_excess(X, big(0.05))) * 1e6)
    @printf("  sin+cos 256: %8.2f us\n", tmin(i -> (sin(h * d), cos(h * d))) * 1e6)
    @printf("  sqrt 256: %8.2f us\n", tmin(i -> sqrt(h * d)) * 1e6)
end
for (kn, ks) in (((h0,), ()), ((h0, -0.05, 0.3), ()))
    psi = length(kn) > 1 ? O._curved_potential_coeffs(Float64, kn, ks, h0, 3) : ()
    for order in (2, 4)
        try
            t = tmin(i -> O._dk_body_design(Float64, h0 * (1 + i * 1e-13), kn, ks, psi, 2.0, 4, order))
            @printf("dk body kn %s order %d: %8.1f us\n", kn, order, t * 1e6)
        catch e
            println("dk body kn ", kn, " order ", order, ": ", sprint(showerror, e)[1:min(end, 200)])
        end
    end
end
