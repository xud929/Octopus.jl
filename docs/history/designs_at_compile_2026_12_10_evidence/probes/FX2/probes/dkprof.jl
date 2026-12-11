# FX2 probe: where a drift-kick dual design's partial formation (128-bit dual) spends its time.
using Octopus, ForwardDiff, Printf, Profile
const O = Octopus
const FD = ForwardDiff
D = FD.Dual{Nothing,Float64,2}
h = FD.Dual{Nothing}(0.18, 1.0, 0.0); kn = (FD.Dual{Nothing}(0.18, 0.0, 1.0), D(0.3), D(0.0)); ks = (D(0.0), D(0.0), D(0.0)); hs = D(1.1 / 4)
M = 3
f = O._DKDesignForm{M,4}()
tmin(g, n=30) = (g(); minimum(@elapsed(g()) for _ in 1:n))
@printf("partials 128-bit dual: %.1f us\n", tmin(() -> O._design_partials(D, f, (h, kn, ks, hs))) * 1e6)
W = O._design_wide(D)
setprecision(BigFloat, 128) do
    hw = W(h); knw = map(W, kn); ksw = map(W, ks)
    @printf("  curved potential coeffs: %.1f us\n", tmin(() -> O._curved_potential_coeffs(W, knw, ksw, hw, M)) * 1e6)
    psi = O._curved_potential_coeffs(W, knw, ksw, hw, M)
    @printf("  the design run: %.1f us\n", tmin(() -> O._dk_design(O._ExactForms(), hw, knw, ksw, psi, W(hs), Val(M), Val(4))) * 1e6)
    @printf("  one curved kick: %.1f us\n", tmin(() -> O._curved_kick(psi, Val(M), W(hs), hw * 0, hw * 0, zero(W), zero(W), zero(W), zero(W))) * 1e6)
    @printf("  sin+cos dual: %.1f us, sqrt %.1f us\n", tmin(() -> (sin(hw), cos(hw))) * 1e6, tmin(() -> sqrt(1 - hw * hw)) * 1e6)
    @printf("  _form_curv_sin dual: %.1f us\n", tmin(() -> O._form_curv_sin(O._ExactForms(), hw, W(hs))) * 1e6)
end
Pf = Float64
@printf("primal 256-bit formation: %.1f us\n", tmin(() -> O._formed_design_wide(Pf, f, (0.18, (0.18, 0.3, 0.0), (0.0, 0.0, 0.0), 1.1 / 4))) * 1e6)
