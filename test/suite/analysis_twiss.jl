# ---------------------------------------------------------------------------
# The Twiss and dispersion analysis: the symplectic kernels, 4D eigenmodes,
# Mais-Ripken, Edwards-Teng, `LinearOptics`, mode clusters, ambiguity sets,
# the dispersion routes, canonical separation, `one_turn_matrix`, the
# analysis object, its receipts and its contracts' plumbing, with the
# test-local fixture families (`_st3_`, `_st4_`, `_st4b_`, `_st6_`,
# `_eig4d_`, `_pb_`, `_mc_`, `_amb_`, `_otm_`) that only these testsets use.
# Peeled from `legacy.jl` on 2026-12-05 by `test/move_testsets.jl` for stage
# 2 of the parallel gate (owner decision 2 of
# docs/history/owner_decisions_2026_12_05.md). Selectable alone through
# `only=analysis_twiss`.
# ---------------------------------------------------------------------------

# Twiss analysis stage 1, Part A: symplectic kernel and availability
# vocabularies (src/analysis/symplectic_linear_algebra.jl, Analysis.jl).
# Placed beside the architecture testsets because the last block is the
# stage guard (stage 5: the placeholder and TwissDispersionAnalysis are the
# analyses, `analyze` exists and the declared kind set is derived). Uses only
# the file-level `using Test, Octopus, LinearAlgebra, Random`; no lane gate,
# no test-only dependency. Every tolerance is stated as c * eps * kappa with c justified
# beside it; the measured ratios behind the constants are recorded in the
# campaign history file docs/history/twiss_dispersion_analysis_history.md
# (stage 1 record).
#
# Injected defects, each shown red on 2026-09-11 (script-mode harness on a
# patched copy of src/, the injection harness the history file's stage 1
# record describes; the unpatched control is green; per-injection fail counts
# in that record):
#   01 form:        S[c, c+1] = -1 (sign flip in _symplectic_form)
#   02 defect:      row_ratio returned as err.tolerance instead of err.ratio
#   03 zeta:        _unscale_crab_dispersion divided by a3 instead of multiplying
#   04 residual:    normalized (I1) divisor dropped the `1` floor
#   05 rho_M0:      roundoff arm used norm(M) (Frobenius) instead of opnorm(M, 2)
#   06 vocabulary:  :not_invariant removed from DETERMINATION_REASONS
#   07 accessor:    determined_value returned d.value (nothing) for :unavailable
#   08 set:         AmbiguitySet multiplicity guard relaxed to >= 1
#   09 stage guard: a `function analyze end` stub defined in Analysis.jl
#   10 embed:       _embed_4to6 wrote 0 instead of 1 at M6[6, 6]
#   11 twiss:       _unscale_twiss returned (beta a^2, alpha, gamma / a^2)
#   12 graph:       _unscale_graph used C_l^{-1} instead of C_l
#   13 eta:         _unscale_momentum_dispersion multiplied by a3 instead of dividing

@testset "Symplectic kernel: form, inverse, adjugate, rotation block" begin
    # The expected form is DERIVED from (C1)-(C2) block by block, never typed
    # as a 6x6 literal, so the test and the source cannot share a typo.
    S2 = [0.0 1.0; -1.0 0.0]
    for d in (2, 4, 6)
        S = Octopus._symplectic_form(d)
        expected = zeros(d, d)
        for b in 1:2:d
            expected[b:b + 1, b:b + 1] .= S2
        end
        @test S == expected                        # exact: entries are 0, 1, -1
        @test transpose(S) == -S
        @test S * S == -Matrix(1.0I, d, d)
    end
    # {x, px} = +1 is the convention of (C1): S[1, 2] = +1. The sign flip is
    # the injected defect this block was shown red on.
    @test Octopus._symplectic_form(6)[1, 2] == 1.0
    for bad in (0, 1, 3, 5, 8, -2)
        @test_throws ArgumentError Octopus._symplectic_form(bad)
    end

    # (C4)-(C5) on random 2x2 blocks: adj(K) = -S2 K' S2, K adj(K) = det K I,
    # adj(KL) = adj(L) adj(K), K + adj(K) = tr K I. Tolerance 16 eps kappa,
    # kappa = ||K|| ||L||: each identity is one or two products of 2 terms.
    rng = Xoshiro(20260911)
    for _ in 1:20
        K = randn(rng, 2, 2); L = randn(rng, 2, 2)
        aK = Octopus._adjugate2(K)
        @test aK == -S2 * transpose(K) * S2
        @test norm(K * aK - det(K) * I) <= 16 * eps() * max(1, norm(K)^2)
        @test norm(aK * K - det(K) * I) <= 16 * eps() * max(1, norm(K)^2)
        @test norm(Octopus._adjugate2(K * L) - Octopus._adjugate2(L) * aK) <=
              16 * eps() * max(1, norm(K) * norm(L))
        @test K + aK == tr(K) * I
    end
    @test_throws ArgumentError Octopus._adjugate2(zeros(3, 3))

    # Symplectic inverse -S M' S against the identity, on exp(S H) maps. The
    # manufactured map carries the roundoff of `exp`, so the residual of
    # M^{-1} M - I is bounded by c eps ||M||_F^2 with the Linear6D validator's
    # margin c = 64 over the d-term first-order product bound.
    for d in (4, 6), _ in 1:20
        M, H = Octopus._manufactured_symplectic_map(rng, d; scale=0.5)
        @test H == transpose(H)
        Minv = Octopus._symplectic_inverse(M)
        kappa = max(1.0, norm(M)^2)
        @test norm(Minv * M - I) <= 64 * eps() * kappa
        @test norm(M * Minv - I) <= 64 * eps() * kappa
    end
    @test_throws ArgumentError Octopus._symplectic_inverse(zeros(4, 6))
    @test_throws ArgumentError Octopus._symplectic_inverse(zeros(3, 3))

    # Rotation block: with the oriented eigenvector (E3)-(E4), M u = e^{-i mu} u,
    # and the real pair U = [Re u, -Im u] of (E6), M U = U R(mu) with
    # R(mu) = [cos sin; -sin cos]. Derived here from `eigen`, not assumed.
    @test Octopus._rotation2(0.0) == Matrix(1.0I, 2, 2)
    @test Octopus._rotation2(pi / 2) ≈ [0 1; -1 0] atol = 4 * eps()
    S6 = Octopus._symplectic_form(6)
    M, _ = Octopus._manufactured_symplectic_map(rng, 6; scale=0.5, stable=true)
    F = eigen(M)
    for (k, rho) in enumerate(F.values)
        imag(rho) > 0 || continue          # one member per conjugate pair; orientation below
        v = F.vectors[:, k]
        area = imag(dot(v, S6 * v))
        w = area < 0 ? v : conj(v)          # (E4): Im(v' S v) < 0 selects the member
        u = sqrt(-2 / imag(dot(w, S6 * w))) * w
        rho_u = area < 0 ? rho : conj(rho)
        mu = mod(-angle(rho_u), 2pi)        # M u = e^{-i mu} u
        @test abs(dot(u, S6 * u) + 2im) <= 64 * eps() * max(1, norm(u)^2)
        U = hcat(real.(u), -imag.(u))
        # Eigen backward error d eps ||M||, amplified by the eigenvector
        # conditioning (~1/gap, order 10 for a random stable map) and the
        # normalization: c = 1e3 on kappa = max(1, ||M||).
        @test norm(M * U - U * Octopus._rotation2(mu)) <= 1e3 * eps() * max(1, norm(M))
    end
end
@testset "Symplectic defect is at roundoff on 200 manufactured maps and catches a perturbation" begin
    rng = Xoshiro(20260911)
    # The Frobenius defect ||M'SM - S||_F / max(1, ||M||_F^2) of exp(S H) is
    # roundoff: the d-term products bound it by d eps, and the `exp` itself
    # adds a few eps of its own; c = 64 is the Linear6D validator's margin.
    # The row ratio <= 1 is that validator's acceptance verdict.
    for k in 1:200
        d = isodd(k) ? 6 : 4
        scale = k % 4 < 2 ? 0.3 : 1.0
        M, _ = Octopus._manufactured_symplectic_map(rng, d; scale=scale)
        def = Octopus._symplectic_defect(M)
        @test def.frobenius <= 64 * eps()
        @test def.row_ratio <= 1
        @test def.row_residual <= def.row_tolerance
    end

    # The design's cross-plane shear fixture, M = I + 0.3 e_1 e_3': M'SM - S is
    # 0.3 (e_3 e_2' - e_2 e_3') exactly (S e_1 = -e_2, e_1' S e_1 = 0), so the
    # Frobenius defect is 0.3 sqrt(2) / (6 + 0.09). Pin derived, not copied.
    M = Matrix(1.0I, 6, 6); M[1, 3] = 0.3
    def = Octopus._symplectic_defect(M)
    @test abs(def.frobenius - 0.3 * sqrt(2) / (6 + 0.3^2)) <= 8 * eps()
    @test def.row_ratio > 10                       # rejected by more than a decade
    @test def.frobenius > 0

    # A shear on a random symplectic map and a 1e-10 perturbation of one entry
    # are both caught: "smallest rejected above ten" (design, measurement rule).
    for d in (4, 6)
        M, _ = Octopus._manufactured_symplectic_map(rng, d; scale=0.3)
        Msh = copy(M); Msh[1, 3] += 0.3
        @test Octopus._symplectic_defect(Msh).frobenius > 1e-2
        @test Octopus._symplectic_defect(Msh).row_ratio > 10
        Mtiny = copy(M); Mtiny[2, 1] += 1e-10
        @test Octopus._symplectic_defect(Mtiny).frobenius > 1e-11 / max(1, norm(M)^2)
        @test Octopus._symplectic_defect(Mtiny).row_ratio > 10
    end

    # A 4x4 embeds as diag(M4, I2): structure exact; the defect numerator is
    # the same number (the extra products are with 0 and 1) and the row ratio
    # of the 4x4 IS the ratio of its embedding (one code path, no copy).
    M4, _ = Octopus._manufactured_symplectic_map(rng, 4; scale=0.5)
    M6 = Octopus._embed_4to6(M4)
    @test M6[1:4, 1:4] == M4
    @test M6[5:6, 5:6] == Matrix(1.0I, 2, 2)
    @test iszero(M6[1:4, 5:6]) && iszero(M6[5:6, 1:4])
    S4 = Octopus._symplectic_form(4); S6 = Octopus._symplectic_form(6)
    # (equal up to the summation order of the two BLAS products: 4 eps relative)
    n6 = norm(transpose(M6) * S6 * M6 - S6); n4 = norm(transpose(M4) * S4 * M4 - S4)
    @test abs(n6 - n4) <= 4 * eps() * max(n6, n4)
    @test Octopus._symplectic_defect(M4).row_ratio == Octopus._symplectic_defect(M6).row_ratio
    M4sh = copy(M4); M4sh[1, 3] += 0.3
    @test Octopus._symplectic_defect(M4sh).row_ratio > 10
    @test Octopus._symplectic_defect(Octopus._embed_4to6(M4sh)).row_ratio > 10
    @test_throws ArgumentError Octopus._embed_4to6(zeros(6, 6))

    # Loud on the wrong shape or a non-finite entry.
    @test_throws ArgumentError Octopus._symplectic_defect(zeros(5, 5))
    @test_throws ArgumentError Octopus._symplectic_defect(zeros(4, 6))
    @test_throws ArgumentError Octopus._symplectic_defect(zeros(2, 2))
    Mnan = Matrix(1.0I, 6, 6); Mnan[3, 3] = NaN
    @test_throws ArgumentError Octopus._symplectic_defect(Mnan)
end
@testset "Reciprocal canonical scaling: modes, wrong length, C'SC = S" begin
    rng = Xoshiro(20260911)
    M, _ = Octopus._manufactured_symplectic_map(rng, 6; scale=0.7)
    S6 = Octopus._symplectic_form(6)

    # :auto pins the documented rule a_i = sqrt(||row 2i|| / ||row 2i-1||).
    auto = Octopus._reciprocal_scaling(M, :auto)
    @test auto.mode === :auto && auto.dimension == 6 && length(auto.factors) == 3
    @test all(auto.factors .> 0)
    for i in 1:3
        @test auto.factors[i] == sqrt(norm(M[2i, :]) / norm(M[2i - 1, :]))
    end
    Mz = copy(M); Mz[1, :] .= 0                    # a vanishing row falls back to 1
    @test Octopus._reciprocal_scaling(Mz, :auto).factors[1] == 1.0

    # :none is the identity, bit for bit.
    none = Octopus._reciprocal_scaling(M, :none)
    @test none.mode === :none && none.factors == ones(3)
    @test Octopus._scale_map(none, M) == M

    # Explicit factors, tuple or vector.
    ex = Octopus._reciprocal_scaling(M, (0.5, 2.0, 4.0))
    @test ex.mode === :explicit && ex.factors == [0.5, 2.0, 4.0]
    @test Octopus._reciprocal_scaling(M, [0.5, 2.0, 4.0]).factors == ex.factors
    M4, _ = Octopus._manufactured_symplectic_map(rng, 4; scale=0.5)
    @test Octopus._reciprocal_scaling(M4, (0.5, 2.0)).factors == [0.5, 2.0]

    # Wrong length, unknown option, bad factors, bad shapes: all loud.
    @test_throws ArgumentError Octopus._reciprocal_scaling(M, (0.5, 2.0))
    @test_throws ArgumentError Octopus._reciprocal_scaling(M, (0.5, 2.0, 4.0, 8.0))
    @test_throws ArgumentError Octopus._reciprocal_scaling(M4, (0.5, 2.0, 4.0))
    @test_throws ArgumentError Octopus._reciprocal_scaling(M, :balanced)
    @test_throws ArgumentError Octopus._reciprocal_scaling(M, (0.0, 1.0, 1.0))
    @test_throws ArgumentError Octopus._reciprocal_scaling(M, (-1.0, 1.0, 1.0))
    @test_throws ArgumentError Octopus._reciprocal_scaling(M, (NaN, 1.0, 1.0))
    @test_throws ArgumentError Octopus._reciprocal_scaling(M, ("a", 1.0, 1.0))
    @test_throws ArgumentError Octopus._reciprocal_scaling(M, 2.0)
    @test_throws ArgumentError Octopus._reciprocal_scaling(zeros(5, 5), :auto)
    @test_throws ArgumentError Octopus.ReciprocalScaling(:auto, [1.0, 1.0], 6)
    @test_throws ArgumentError Octopus.ReciprocalScaling(:other, [1.0, 1.0, 1.0], 6)
    @test_throws ArgumentError Octopus._scale_map(ex, M4)

    # C' S C = S: exactly for power-of-two factors (a * (1/a) == 1 in binary
    # floating point), and to 4 eps otherwise (two roundings per product).
    C = Octopus._scaling_matrix(ex)
    @test C.diag == [0.5, 2.0, 2.0, 0.5, 4.0, 0.25]
    @test transpose(C) * S6 * C == S6
    gen = Octopus._reciprocal_scaling(M, (0.3, 1.7, 2.9))
    Cg = Octopus._scaling_matrix(gen)
    @test norm(transpose(Cg) * S6 * Cg - S6) <= 4 * eps()
    @test norm(Cg * Octopus._scaling_inverse(gen) - I) <= 4 * eps()
    @test Octopus._scaling_inverse(gen).diag[2] == 0.3       # the factor re-enters bit for bit

    # The scaled map is symplectic with respect to the UNCHANGED form. Its
    # roundoff defect grows with cond(C)^2 = (max(a, 1/a))^4 relative to M's:
    # c = 64 on kappa = cond(C)^2.
    for rec in (auto, ex, gen)
        Mt = Octopus._scale_map(rec, M)
        kappa = cond(Octopus._scaling_matrix(rec))^2
        @test Octopus._symplectic_defect(Mt).frobenius <= 64 * eps() * kappa
        # The projector rule C^{-1} (.) C undoes the similarity: the round trip
        # of M itself is M to 8 eps ||M|| kappa (two diagonal scalings each way).
        @test norm(Octopus._unscale_projector(rec, Mt) - M) <= 8 * eps() * max(1, norm(M)) * kappa
    end
end
@testset "Back-transformation rows are scaling-invariant on manufactured 6D maps" begin
    # Every row of the design's table (design note, "Input boundary" item 5)
    # is exercised: a quantity is computed from the SCALED map by a
    # construction that is test-local and covariant (eigen + (E3)-(E6),
    # (D8), (D10), (D12)), back-transformed, and compared with the same
    # quantity from the unscaled map under three scalings. A wrong h, zeta/a3
    # or a3 eta rule shows here as a mismatch between scalings.
    rng = Xoshiro(20260911)
    S6 = Octopus._symplectic_form(6)
    S4 = Octopus._symplectic_form(4)
    S2 = Octopus._symplectic_form(2)

    # (E4) orientation and normalization, test-local; the phase of an
    # eigenvector is arbitrary, so `align` fixes it by making component k real
    # and positive (k chosen once per mode from the unscaled run).
    orient(v) = begin
        w = imag(dot(v, S6 * v)) < 0 ? v : conj(v)
        sqrt(-2 / imag(dot(w, S6 * w))) * w
    end
    align(u, k) = u * (abs(u[k]) / u[k])

    # Eigen backward error is d eps ||M~||; the eigenvectors of the scaled
    # map amplify it by their conditioning cond(V), and the (E4)
    # normalization by the size of the normalized vector, which the norm of
    # the compared quantity carries. kappa = cond(V) max(1, ||M~||) max(1, ||x||)
    # is measured per run (the larger of the reference run and the current
    # run). Measured at c = 100 the worst row ratio is 0.51 (the quadratic
    # rows G, Sigma and Twiss double the eigenvector error); c = 1000 leaves
    # every row a decade of margin (the ratio table is in the stage 1 record
    # of docs/history/twiss_dispersion_analysis_history.md).
    amp(Mt, F) = cond(F.vectors) * max(1.0, norm(Mt))
    tol(x, a) = 1000 * eps() * a * max(1.0, norm(x))
    scalings = (:none, :auto, (0.5, 2.0, 3.0))

    for trial in 1:6
        M, _ = Octopus._manufactured_symplectic_map(rng, 6; scale=0.5, stable=true)
        reference = nothing
        for mode in scalings
            rec = Octopus._reciprocal_scaling(M, mode)
            Mt = Octopus._scale_map(rec, M)
            F = eigen(Mt)
            a_run = amp(Mt, F)
            a_cmp = reference === nothing ? a_run : max(a_run, reference.amp)
            tolc(x) = tol(x, a_cmp)
            # One member per conjugate pair, ordered by the (scaling-invariant)
            # eigenvalue angle so mode j means the same mode in every run.
            idx = sort([k for k in eachindex(F.values) if imag(F.values[k]) > 0];
                       by=k -> angle(F.values[k]))
            @test length(idx) == 3
            us = [orient(F.vectors[:, k]) for k in idx]
            ks = reference === nothing ? [argmax(abs.(u)) for u in us] : reference.ks
            us = [align(us[j], ks[j]) for j in 1:3]
            Us = [hcat(real.(u), -imag.(u)) for u in us]
            Ps = [-U * S2 * transpose(U) * S6 for U in Us]           # symplectic projector on span U
            Gs = [U * transpose(U) for U in Us]                       # mode covariance G_j
            Sigma = 1.0 * Gs[1] + 2.0 * Gs[2] + 3.0 * Gs[3]           # matched covariance, emittances (1, 2, 3)
            @test norm(Mt * Sigma * transpose(Mt) - Sigma) <= tolc(Sigma)   # (K10): closes under the map
            # Longitudinal mode by the largest signed longitudinal area (D12).
            areas = [-imag(conj(u[5]) * u[6]) for u in us]
            s = argmax(areas)
            Us_s = Us[s]
            D = Us_s[1:4, :] / Us_s[5:6, :]                           # (D10): D = U_rs U_ls^{-1}
            zeta = D[:, 1]                                            # (D8)
            h = 1 / (1 + dot(zeta, S4 * D[:, 2]))
            eta = h * D[:, 2]
            @test abs(h - det(Us_s[5:6, :])) <= tolc(1.0)              # (D8) h agrees with (D12) h = det U_ls
            @test abs(h - areas[s]) <= tolc(1.0)
            @test Octopus._graph_invariance_residual(Mt, D).normalized <= tolc(1.0)   # (D14) holds for the (D10) graph
            twiss = [(G[2p - 1, 2p - 1], -G[2p - 1, 2p], G[2p, 2p]) for G in Gs, p in 1:3]
            R = Mt[3:4, 1:2]   # transforms as the Edwards-Teng R (plane 1 -> plane 2); an honest witness of the rule

            phys = (
                U=[Octopus._unscale_normalizer(rec, U) for U in Us],
                P=[Octopus._unscale_projector(rec, P) for P in Ps],
                G=[Octopus._unscale_covariance(rec, G) for G in Gs],
                Sigma=Octopus._unscale_covariance(rec, Sigma),
                D=Octopus._unscale_graph(rec, D),
                zeta=Octopus._unscale_crab_dispersion(rec, zeta),
                eta=Octopus._unscale_momentum_dispersion(rec, eta),
                h=Octopus._unscale_longitudinal_factor(rec, h),
                R=Octopus._unscale_edwards_teng_R(rec, R),
                twiss=[Octopus._unscale_twiss(rec, p, twiss[j, p]...) for j in 1:3, p in 1:3],
                ks=ks, s=s, amp=a_run)
            if reference === nothing
                @test mode === :none
                reference = phys
                # The :none run must reproduce the raw unscaled construction
                # exactly (the identity scaling changes no bit).
                @test phys.R == M[3:4, 1:2]
                continue
            end
            @test phys.s == reference.s
            for j in 1:3
                @test norm(phys.U[j] - reference.U[j]) <= tolc(reference.U[j])
                @test norm(phys.P[j] - reference.P[j]) <= tolc(reference.P[j])
                @test norm(phys.G[j] - reference.G[j]) <= tolc(reference.G[j])
                for p in 1:3
                    b, a, g = phys.twiss[j, p]; b0, a0, g0 = reference.twiss[j, p]
                    @test abs(b - b0) <= tolc(b0) && abs(a - a0) <= tolc(a0) && abs(g - g0) <= tolc(g0)
                    # ...and the Twiss row is consistent with the covariance row.
                    Gp = phys.G[j]
                    @test abs(b - Gp[2p - 1, 2p - 1]) <= tolc(b0)
                end
            end
            @test norm(phys.Sigma - reference.Sigma) <= tolc(reference.Sigma)
            @test norm(phys.D - reference.D) <= tolc(reference.D)
            @test norm(phys.zeta - reference.zeta) <= tolc(reference.zeta)
            @test norm(phys.eta - reference.eta) <= tolc(reference.eta)
            @test abs(phys.h - reference.h) <= tolc(reference.h)
            @test norm(phys.R - reference.R) <= tolc(reference.R)
            # Physical D and the physical (D8) triple agree: the graph row and
            # the zeta/eta/h rows are one table, not three conventions.
            @test norm(phys.D[:, 1] - phys.zeta) <= tolc(phys.zeta)
            @test norm(phys.h * phys.D[:, 2] - phys.eta) <= tolc(phys.eta)
        end
    end

    # Shape guards on every row.
    M, _ = Octopus._manufactured_symplectic_map(rng, 6; scale=0.5)
    rec = Octopus._reciprocal_scaling(M, (0.5, 2.0, 3.0))
    rec4 = Octopus._reciprocal_scaling(M[1:4, 1:4], (0.5, 2.0))
    @test_throws ArgumentError Octopus._unscale_normalizer(rec, zeros(4, 2))
    @test_throws ArgumentError Octopus._unscale_covariance(rec, zeros(4, 4))
    @test_throws ArgumentError Octopus._unscale_projector(rec, zeros(4, 4))
    @test_throws ArgumentError Octopus._unscale_graph(rec, zeros(2, 4))
    @test_throws ArgumentError Octopus._unscale_graph(rec4, zeros(4, 2))
    @test_throws ArgumentError Octopus._unscale_crab_dispersion(rec, zeros(6))
    @test_throws ArgumentError Octopus._unscale_momentum_dispersion(rec, zeros(6))
    @test_throws ArgumentError Octopus._unscale_longitudinal_factor(rec4, 1.0)
    @test_throws ArgumentError Octopus._unscale_edwards_teng_R(rec, zeros(4, 4))
    @test_throws ArgumentError Octopus._unscale_twiss(rec, 4, 1.0, 0.0, 1.0)
    @test_throws ArgumentError Octopus._unscale_twiss(rec4, 3, 1.0, 0.0, 1.0)
    # The Twiss row: beta / a^2, alpha, gamma a^2, from the factor of the plane.
    @test Octopus._unscale_twiss(rec, 3, 9.0, 0.5, 4.0) == (1.0, 0.5, 36.0)
    @test Octopus._unscale_longitudinal_factor(rec, 0.7) === 0.7
end
@testset "Invariance residual (I1): eigenmode and graph forms, normalized and raw" begin
    rng = Xoshiro(20260911)
    S6 = Octopus._symplectic_form(6)
    M, _ = Octopus._manufactured_symplectic_map(rng, 6; scale=0.5, stable=true)
    F = eigen(M)
    k = findfirst(r -> imag(r) > 0, F.values)
    v = F.vectors[:, k]
    w = imag(dot(v, S6 * v)) < 0 ? v : conj(v)
    rho = imag(dot(v, S6 * v)) < 0 ? F.values[k] : conj(F.values[k])
    u = sqrt(-2 / imag(dot(w, S6 * w))) * w
    U = hcat(real.(u), -imag.(u))
    R = Octopus._rotation2(mod(-angle(rho), 2pi))

    # Matrix form: Frobenius norms; the normalized value divides the raw one
    # by max(1, ||MU||_F, ||U||_F), recomputed here from the definition.
    r = Octopus._invariance_residual(M, U, R)
    @test r.raw == norm(M * U - U * R)
    @test r.normalized == r.raw / max(1.0, norm(M * U), norm(U))
    @test r.normalized <= 1e3 * eps() * max(1, norm(M))      # same bound as the rotation identity
    # Vector form: infinity norms.
    rv = Octopus._invariance_residual(M, u, rho)
    @test rv.raw == norm(M * u - rho * u, Inf)
    @test rv.normalized == rv.raw / max(1.0, norm(M * u, Inf), norm(u, Inf))
    @test rv.normalized <= 1e3 * eps() * max(1, norm(M))
    # A perturbed basis is not invariant: the residual is a check that can fail.
    Up = copy(U); Up[1, 1] += 1e-6
    @test Octopus._invariance_residual(M, Up, R).normalized > 1e-8
    @test Octopus._invariance_residual(M, u .+ 1e-6, rho).normalized > 1e-8
    # The divisor floor: a tiny basis is judged on the ABSOLUTE residual, so
    # scaling U down cannot buy acceptance (dropping the `1` floor is the
    # injected defect this block was shown red on).
    tiny = 1e-8 * Up
    @test Octopus._invariance_residual(M, tiny, R).normalized ==
          Octopus._invariance_residual(M, tiny, R).raw
    @test_throws ArgumentError Octopus._invariance_residual(M, zeros(4, 2), R)
    @test_throws ArgumentError Octopus._invariance_residual(M, U, zeros(3, 3))
    @test_throws ArgumentError Octopus._invariance_residual(M, zeros(4), 1.0)

    # Graph form on the design's false-graph fixture: M = diag(R(0.73),
    # R(1.41), R(0.73)), D = [diag(1, -0.5); 0]. With M_rl = M_lr = 0 the
    # residual is R(0.73) A - A R(0.73), A = diag(1, -0.5), whose only entries
    # are -1.5 sin(0.73) off the diagonal: raw = 1.5 sqrt(2) sin(0.73). The
    # divisor is max(1, ||M_rr D||, ||M_rl||, ||D M_ll||) = sqrt(1.25),
    # recomputed from the blocks. Tolerance 16 eps: a handful of operations
    # on O(1) numbers.
    Mf = zeros(6, 6)
    Mf[1:2, 1:2] .= Octopus._rotation2(0.73); Mf[3:4, 3:4] .= Octopus._rotation2(1.41)
    Mf[5:6, 5:6] .= Octopus._rotation2(0.73)
    D = zeros(4, 2); D[1, 1] = 1.0; D[2, 2] = -0.5
    g = Octopus._graph_invariance_residual(Mf, D)
    @test abs(g.raw - 1.5 * sqrt(2) * sin(0.73)) <= 16 * eps()
    divisor = max(1.0, norm(Mf[1:4, 1:4] * D), norm(Mf[1:4, 5:6]), norm(D * (Mf[5:6, 1:4] * D + Mf[5:6, 5:6])))
    @test abs(divisor - sqrt(1.25)) <= 16 * eps()
    @test abs(g.normalized - g.raw / divisor) <= 16 * eps()
    @test g.normalized < g.raw                       # the two are distinct values (pitfall 20, I7)
    # The zero graph IS invariant for a block-diagonal map: exactly zero.
    @test Octopus._graph_invariance_residual(Mf, zeros(4, 2)) == (normalized=0.0, raw=0.0)
    # The ||M_rl|| arm of the divisor, which the fixture above cannot see
    # (its M_rl is zero): with D = 0 the residual is M_rl itself, so raw =
    # ||M_rl||_F and normalized = raw / max(1, ||M_rl||) = 1 exactly once
    # ||M_rl|| > 1. A divisor without the arm would report ||M_rl|| (the
    # injection `max(1, ||A||, ||B||)` left the block green before this pin,
    # review of 2026-09-11). Exact arithmetic on integer entries.
    Mrl = Matrix{Float64}(I, 6, 6); Mrl[1, 5] = 10.0; Mrl[2, 6] = -4.0
    g_rl = Octopus._graph_invariance_residual(Mrl, zeros(4, 2))
    @test g_rl.raw == norm(Mrl[1:4, 5:6]) && g_rl.raw > 1
    @test g_rl.normalized == 1.0
    @test g_rl.normalized == g_rl.raw / max(1.0, norm(Mrl[1:4, 5:6]))
    # A graph that must be invariant: the (D10) graph of the longitudinal
    # mode of a manufactured map (tested at the same 1e4 eps bound as the
    # scaling-invariance block, same amplification argument).
    idx = [k for k in eachindex(F.values) if imag(F.values[k]) > 0]
    areas = map(idx) do kk
        vv = F.vectors[:, kk]; ww = imag(dot(vv, S6 * vv)) < 0 ? vv : conj(vv)
        uu = sqrt(-2 / imag(dot(ww, S6 * ww))) * ww
        -imag(conj(uu[5]) * uu[6])
    end
    ks = idx[argmax(areas)]
    vs = F.vectors[:, ks]; Us = hcat(real.(vs), -imag.(vs))
    Dinv = Us[1:4, :] / Us[5:6, :]
    @test Octopus._graph_invariance_residual(M, Dinv).normalized <= 1e4 * eps()
    @test Octopus._graph_invariance_residual(M, Dinv .+ 1e-6).normalized > 1e-8
    @test_throws ArgumentError Octopus._graph_invariance_residual(M[1:4, 1:4], D)
    @test_throws ArgumentError Octopus._graph_invariance_residual(M, zeros(2, 4))
end
@testset "First perturbation scale rho_M0 takes the largest arm" begin
    # M = 2 I_6: ||M||_2 = 2 and ||M||_F = 2 sqrt(6), so the four arms are
    # separable by construction and each is compared with the same expression
    # the docstring states, computed here.
    M = Matrix(2.0I, 6, 6)
    r = Octopus._perturbation_scale(M, 0.0)
    @test r.arms.roundoff == 6 * eps() * 2.0                 # d eps ||M||_2, spectral norm
    @test r.arms.defect == 0.0 && r.arms.user == 0.0 && r.arms.provenance == 0.0
    @test r.scale == 6 * eps() * 2.0
    r = Octopus._perturbation_scale(M, 1e-10)
    @test r.arms.defect == 1e-10 * norm(M)                   # defect ||M||_F
    @test r.scale == r.arms.defect
    r = Octopus._perturbation_scale(M, 1e-10; user_uncertainty=1e-3)
    @test r.scale == 1e-3
    r = Octopus._perturbation_scale(M, 1e-10; user_uncertainty=1e-3, provenance_uncertainty=2e-3)
    @test r.scale == 2e-3
    @test r.scale == max(r.arms...)
    # A non-diagonal map distinguishes the spectral from the Frobenius norm
    # (using the Frobenius norm in the roundoff arm is the injected defect).
    N = [1.0 1.0; 0.0 1.0]; N6 = zeros(6, 6); N6[1:2, 1:2] .= N; N6[3:4, 3:4] .= N; N6[5:6, 5:6] .= N
    @test Octopus._perturbation_scale(N6, 0.0).arms.roundoff == 6 * eps() * opnorm(N6, 2)
    @test opnorm(N6, 2) != norm(N6)
    @test Octopus._perturbation_scale(M[1:4, 1:4], 0.0).arms.roundoff == 4 * eps() * 2.0
    # Loud on bad arms and shapes.
    @test_throws ArgumentError Octopus._perturbation_scale(M, -1e-10)
    @test_throws ArgumentError Octopus._perturbation_scale(M, NaN)
    @test_throws ArgumentError Octopus._perturbation_scale(M, 0.0; user_uncertainty=-1.0)
    @test_throws ArgumentError Octopus._perturbation_scale(M, 0.0; provenance_uncertainty=Inf)
    @test_throws ArgumentError Octopus._perturbation_scale(zeros(4, 6), 0.0)
    Mnan = copy(M); Mnan[1, 1] = NaN
    @test_throws ArgumentError Octopus._perturbation_scale(Mnan, 0.0)
end
@testset "Manufactured symplectic maps: seed, symmetry, stability" begin
    A, _ = Octopus._manufactured_symplectic_map(Xoshiro(20260911), 6)
    B, _ = Octopus._manufactured_symplectic_map(Xoshiro(20260911), 6)
    @test A == B                                            # the seed reproduces bit for bit
    C, _ = Octopus._manufactured_symplectic_map(Xoshiro(20260912), 6)
    @test A != C
    rng = Xoshiro(20260911)
    for d in (4, 6)
        M, H = Octopus._manufactured_symplectic_map(rng, d; scale=0.5, stable=true)
        @test H == transpose(H)
        @test minimum(eigvals(Symmetric(H))) > 0                 # positive definite generator
        # All eigenvalues on the unit circle: |rho| - 1 within the eigenvalue
        # roundoff d eps ||M|| times a margin of 64.
        @test maximum(abs.(abs.(eigvals(M)) .- 1)) <= 64 * eps() * max(1, norm(M))
        Mg, Hg = Octopus._manufactured_symplectic_map(rng, d; scale=0.5)
        @test Hg == transpose(Hg)
        @test Octopus._symplectic_defect(Mg).frobenius <= 64 * eps()
    end
    @test_throws ArgumentError Octopus._manufactured_symplectic_map(rng, 5)
end
@testset "Availability vocabularies are pinned against the source" begin
    # Statuses: the three the design names, in the documented order.
    @test Octopus.DETERMINATION_STATUSES === (:unique, :ambiguous_set, :unavailable)
    # Reasons: the sixteen the design lists ("Types and availability"), as a
    # set, plus :error_not_bounded (plan step 7, the owner's answer 11c of
    # 2026-12-07; the design note's addendum); :none first because it is the
    # reason of a unique value.
    designed = Set([:none, :cluster_unresolved, :indefinite_cluster, :unresolved_defective,
                    :singular_longitudinal_projection, :unstable_spectrum, :unit_eigenvalue,
                    :coasting_structure, :form_inadmissible, :zero_projection,
                    :singular_coefficient, :not_invariant, :not_derived_for_cluster,
                    :not_requested, :route_not_selected, :graph_isotropic, :error_not_bounded])
    @test length(designed) == 17
    @test Set(Octopus.DETERMINATION_REASONS) == designed
    @test length(Octopus.DETERMINATION_REASONS) == 17
    @test allunique(Octopus.DETERMINATION_REASONS)
    @test first(Octopus.DETERMINATION_REASONS) === :none
    @test :not_invariant in Octopus.DETERMINATION_REASONS       # pitfall 20: was missing from design A
    @test Octopus.AMBIGUITY_KINDS === (:exact_set, :orientation_envelope)

    # Every declared member is documented in its constant's docstring, and the
    # docstring documents no member the constant lacks: the two copies (code
    # and prose) are reconciled by a tripwire, not by convention.
    function documented(sym)
        text = string(Base.Docs.doc(Base.Docs.Binding(Octopus, sym)))
        return Set(Symbol(m.captures[1]) for m in eachmatch(r"\*\s*`:([a-z_]+)`", text))
    end
    @test documented(:DETERMINATION_REASONS) == Set(Octopus.DETERMINATION_REASONS)
    @test documented(:DETERMINATION_STATUSES) == Set(Octopus.DETERMINATION_STATUSES)
    kinds_doc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, :AMBIGUITY_KINDS)))
    for k in Octopus.AMBIGUITY_KINDS
        @test occursin("`:$(k)`", kinds_doc)
    end

    # The constructors refuse anything outside the vocabularies.
    @test_throws ArgumentError Determined{Float64}(:bogus_reason)
    @test_throws ArgumentError Determined{Float64}(:bogus_status, 1.0, nothing, :none, "")
    @test_throws ArgumentError Determined{Float64}(:unique, 1.0, nothing, :bogus_reason, "")
end
@testset "Determined accessors throw with the reason" begin
    d = Determined(1.5)
    @test d isa Determined{Float64}
    @test is_determined(d) && !is_ambiguous(d)
    @test d.status === :unique && d.reason === :none
    @test determined_value(d) === 1.5
    @test_throws UndeterminedQuantityError ambiguity_set(d)
    @test_throws UndeterminedQuantityError dispersion_interval(d, [1.0])
    @test occursin("Determined(1.5)", sprint(show, d))

    u = Determined{Vector{Float64}}(:unstable_spectrum, "the cluster's Schur block leaves the unit circle")
    @test !is_determined(u) && !is_ambiguous(u)
    @test u.status === :unavailable && u.value === nothing && u.set === nothing
    err = try
        determined_value(u); nothing
    catch e
        e
    end
    @test err isa UndeterminedQuantityError
    @test err.status === :unavailable
    @test err.reason === :unstable_spectrum
    @test occursin("unit circle", err.detail)
    msg = sprint(showerror, err)
    @test occursin("unstable_spectrum", msg) && occursin("unit circle", msg) && occursin("unavailable", msg)
    @test_throws UndeterminedQuantityError ambiguity_set(u)
    @test_throws UndeterminedQuantityError dispersion_interval(u, [1.0, 0.0, 0.0, 0.0])
    @test occursin(":unavailable, :unstable_spectrum", sprint(show, u))

    # Every reason but :none makes an unavailable quantity whose accessor
    # carries exactly that reason: derived from the vocabulary, not a list.
    for reason in Octopus.DETERMINATION_REASONS
        reason === :none && continue
        q = Determined{Float64}(reason)
        e = try
            determined_value(q); nothing
        catch ex
            ex
        end
        @test e isa UndeterminedQuantityError && e.reason === reason
    end

    # Inconsistent combinations are refused at construction.
    @test_throws ArgumentError Determined{Float64}(:none)                                   # unavailable needs a reason
    @test_throws ArgumentError Determined{Float64}(:unique, nothing, nothing, :none, "")     # unique needs a value
    @test_throws ArgumentError Determined{Float64}(:unique, 1.0, nothing, :not_invariant, "") # unique carries :none
    @test_throws ArgumentError Determined{Float64}(:ambiguous_set, nothing, nothing, :cluster_unresolved, "")
    @test_throws ArgumentError Determined{Float64}(:unavailable, 1.0, nothing, :not_invariant, "")
end
@testset "AmbiguitySet refuses multiplicity one and a bad kind; the interval reads a'center +- sqrt(a'shape a)" begin
    # The design's fixture: diag(R(0.73), R(1.41), R(0.73)) has center 0 and
    # shape diag(1/4, 1/4, 0, 0); the interval on e_x is (-0.5, 0.5).
    center = zeros(4)
    shape = Matrix(Diagonal([0.25, 0.25, 0.0, 0.0]))
    factor = Matrix(Diagonal([0.5, 0.5, 0.0, 0.0]))
    set = AmbiguitySet(center, shape, factor, 2, :exact_set)
    @test set.multiplicity == 2 && set.kind === :exact_set
    ex = [1.0, 0.0, 0.0, 0.0]; epx = [0.0, 1.0, 0.0, 0.0]; ey = [0.0, 0.0, 1.0, 0.0]
    @test dispersion_interval(set, ex) == (-0.5, 0.5)
    @test dispersion_interval(set, epx) == (-0.5, 0.5)       # the degenerate plane is (x, px)
    @test dispersion_interval(set, ey) == (0.0, 0.0)         # the isolated plane has no spread
    lo, hi = dispersion_interval(set, ex .+ epx)
    @test abs(hi - sqrt(0.5)) <= 4 * eps() && abs(lo + sqrt(0.5)) <= 4 * eps()
    # A shifted center shifts the interval, and the width follows the shape.
    set2 = AmbiguitySet([0.1, 0.0, 0.0, 0.0], shape, factor, 3, :orientation_envelope)
    @test dispersion_interval(set2, ex) == (0.1 - 0.5, 0.1 + 0.5)
    @test set2.kind === :orientation_envelope

    # Refusals: multiplicity one (a single mode has a unique dispersion), a
    # bad kind, mismatched shapes, an inconsistent factor, asymmetry, NaN.
    @test_throws ArgumentError AmbiguitySet(center, shape, factor, 1, :exact_set)
    @test_throws ArgumentError AmbiguitySet(center, shape, factor, 0, :exact_set)
    @test_throws ArgumentError AmbiguitySet(center, shape, factor, 2, :envelope)
    @test_throws ArgumentError AmbiguitySet(center, shape[1:3, 1:3], factor, 2, :exact_set)
    @test_throws ArgumentError AmbiguitySet(center, shape, factor[1:3, :], 2, :exact_set)
    @test_throws ArgumentError AmbiguitySet(center, shape, Matrix(1.0I, 4, 4), 2, :exact_set)   # F F' != shape
    asym = copy(shape); asym[1, 2] = 0.1
    @test_throws ArgumentError AmbiguitySet(center, asym, factor, 2, :exact_set)
    @test_throws ArgumentError AmbiguitySet([NaN, 0, 0, 0], shape, factor, 2, :exact_set)
    @test_throws ArgumentError dispersion_interval(set, [1.0, 0.0])
    @test_throws ArgumentError dispersion_interval(set, [NaN, 0.0, 0.0, 0.0])

    # Wrapped in a Determined: the set is reachable only through the loud
    # accessors, and the value accessor throws with the reason.
    d = Determined{Vector{Float64}}(set, :cluster_unresolved, "longitudinal candidate inside a definite cluster")
    @test is_ambiguous(d) && !is_determined(d)
    @test d.status === :ambiguous_set && d.reason === :cluster_unresolved
    @test ambiguity_set(d) === set
    @test dispersion_interval(d, ex) == (-0.5, 0.5)
    e = try
        determined_value(d); nothing
    catch ex_
        ex_
    end
    @test e isa UndeterminedQuantityError && e.status === :ambiguous_set && e.reason === :cluster_unresolved
    @test occursin("definite cluster", e.detail)
    @test Determined{Vector{Float64}}(set).reason === :cluster_unresolved     # the default reason
    @test_throws ArgumentError Determined{Vector{Float64}}(set, :none)
    @test occursin("multiplicity=2", sprint(show, d)) && occursin("exact_set", sprint(show, d))
end
@testset "Analysis discovery matches the linear map rule and reserves ring integration for lines" begin
    # Stage 4b landed `analyze` and the analysis type (design "Staging" item
    # 4); stage 5 declared it on the element kinds the design's rule selects
    # (item 5). The placeholder remains the declaration of the eight kinds
    # without an analysis; the set tripwires at the end of this testset
    # derive both sets from the registry.
    @test PlaceholderAnalysis <: AbstractAnalysis
    @test TwissDispersionAnalysis <: AbstractAnalysis
    @test Octopus.description(PlaceholderAnalysis) == "Placeholder for element analyses not yet implemented."
    @test Set(Octopus._subtypes_recursive(AbstractAnalysis)) == Set([PlaceholderAnalysis, TwissDispersionAnalysis, RingIntegrationAnalysis])
    @test isdefined(Octopus, :analyze) && isdefined(Octopus, :TwissDispersionAnalysis)
    @test TwissDispersionResult <: AbstractAnalysisResult
    @test Octopus.description(TwissDispersionAnalysis) isa String && !isempty(Octopus.description(TwissDispersionAnalysis))
    # Stage 5 declared the analysis on the element kinds the design's
    # discovery rule selects (design "Element declaration", 222-239): a kind
    # declares `TwissDispersionAnalysis` iff its tracking methods contain
    # `Symplectic6DMap` and not `NonSymplectic6DMap`, PLUS `:line`. The two
    # tripwires below DERIVE that set from the registry every run; no kind
    # list is carried here (AGENTS.md: derive, not copy). As history: on
    # 2026-09-12 the rule gave 22 kinds, 23 with :line, and 8 kept the
    # placeholder (five NonSymplectic6DMap-only kinds, lumped_radiation and
    # the two strong-beam kinds).
    #
    # Tripwire (a), both directions. `===` and not a name match: the string
    # "Symplectic6DMap" is a substring of "NonSymplectic6DMap", so
    # `occursin` would count the five non-symplectic kinds as well
    # (docs/experiences.md "A substring match over type names is not a set").
    # `:line` is a UNION, not a rule hit: src/elements/beam_line.jl declares
    # `tracking_methods = DataType[]` because a line tracks through its
    # placements, so the rule alone never selects it, and the design names it
    # explicitly (222-239).
    let rule = meta -> any(M -> M === Symplectic6DMap, meta.tracking_methods) &&
                       !any(M -> M === NonSymplectic6DMap, meta.tracking_methods),
        derived = Set{Symbol}(), declared = Set{Symbol}(), keepers = Set{Symbol}()
        for T in Octopus.registered_element_specs()
            meta = Octopus._element_meta_or_nothing(T)
            meta === nothing && continue
            rule(meta) && push!(derived, meta.kind)
            a = Octopus.supported_analyses(T)
            if TwissDispersionAnalysis in a
                push!(declared, meta.kind)
                expected = meta.kind === :line ? [TwissDispersionAnalysis, RingIntegrationAnalysis] : [TwissDispersionAnalysis]
                @test a == expected
            else
                push!(keepers, meta.kind)
                # A kind without an analysis declares the placeholder alone.
                @test a == [PlaceholderAnalysis]
            end
        end
        @test Octopus.element_meta(:line).tracking_methods == DataType[]   # why the union
        union!(derived, Set([:line]))
        @test isempty(setdiff(derived, declared))   # a rule kind still on the placeholder
        @test isempty(setdiff(declared, derived))   # a declaration outside the rule
        @test derived == declared
        @test !isempty(keepers)                     # the mixed state is real, not vacuous
        @test length(declared) + length(keepers) == length(Octopus.registered_element_specs())
    end
    # Tripwire (b): design 228-230, "the analysis is never declared beside
    # the non-symplectic method". Vacuous today by construction (no kind
    # carries both symplectic methods); it fires on the first kind that
    # declares the analysis while tracking with NonSymplectic6DMap.
    for T in Octopus.registered_element_specs()
        meta = Octopus._element_meta_or_nothing(T)
        meta === nothing && continue
        TwissDispersionAnalysis in Octopus.supported_analyses(T) || continue
        @test !any(M -> M === NonSymplectic6DMap, meta.tracking_methods)
    end
    # The vocabulary types are plain types, not registry roots; the snapshot
    # changed only by the registered analysis and contract of stage 4b and by
    # the 23 "Supported analyses" lines of stage 5.
    for T in (Determined, AmbiguitySet, Octopus.ReciprocalScaling, UndeterminedQuantityError,
              TwissDispersionResult, NormalMode, OpticsAnalysisError)
        @test !(T <: Octopus.AbstractOctopusObject)
    end
    @test AbstractAnalysisResult isa Type && !(AbstractAnalysisResult <: Octopus.AbstractOctopusObject)
    # `ANALYSIS_STATUSES` pinned against the source the way
    # `CONFIGURATION_STATUSES` is: the tuple, its docstring bullets and the
    # source literal are three copies reconciled here, not by convention.
    @test Octopus.ANALYSIS_STATUSES === (:passed, :degraded, :failed)
    @test allunique(Octopus.ANALYSIS_STATUSES)
    let src = read(joinpath(dirname(pathof(Octopus)), "analysis", "twiss_dispersion_analysis.jl"), String),
        m = match(r"^const ANALYSIS_STATUSES = \(([^)]*)\)"m, src)
        @test m !== nothing
        literal = Set(Symbol(strip(x)[2:end]) for x in split(m.captures[1], ",") if !isempty(strip(x)))
        @test literal == Set(Octopus.ANALYSIS_STATUSES)
        doc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, :ANALYSIS_STATUSES)))
        bullets = Set(Symbol(b.captures[1]) for b in eachmatch(r"\*\s*`:([a-z_]+)`", doc))
        @test bullets == Set(Octopus.ANALYSIS_STATUSES)
    end
    # Every export of this stage is documented (the suite's "Every export is
    # documented" covers the whole module; this names the stage's own).
    for n in (:AbstractAnalysisResult, :DETERMINATION_STATUSES, :DETERMINATION_REASONS,
              :AMBIGUITY_KINDS, :Determined, :AmbiguitySet, :UndeterminedQuantityError,
              :is_determined, :is_ambiguous, :determined_value, :ambiguity_set,
              :dispersion_interval,
              :TwissDispersionAnalysis, :TwissDispersionResult, :OpticsAnalysisError,
              :NormalMode, :ANALYSIS_STATUSES, :analyze, :analysis_option_schema,
              :matched_covariance, :normal_mode, :AnalysisOptionEffectivenessContract)
        @test n in names(Octopus)
        @test !occursin("No documentation found", string(Base.Docs.doc(Base.Docs.Binding(Octopus, n))))
    end
    # The option schema is public configuration: exported by the `*_option_schema`
    # name pattern the suite checks, with a runtime consumer per option.
    @test :analysis_option_schema in names(Octopus)
    @test analysis_option_schema(PlaceholderAnalysis) === NamedTuple()
    @test !isempty(analysis_option_schema(TwissDispersionAnalysis))
end
@testset "Stage 5: every kind that declares the analysis analyzes its own example, or refuses it for the documented reason" begin
    # The declaration is a claim that `analyze` has something to say about
    # the kind. This runs the analysis on every declaring kind's own metadata
    # `example` (default options, strict=false) and branches on the OUTCOME,
    # never on a kind list: a `TwissDispersionResult` with a documented
    # status, or the documented closed-orbit refusal (the example carries a
    # constant kick, so the origin is not a fixed point of the map) which
    # `closed_orbit = :warn` turns into a :degraded result with the warning
    # (design 236-238: a single element's result is "still honest").
    # Measured 2026-09-12 (history, not an assertion): 18 results (16
    # :passed; crab_dispersion and thin_rf_cavity :degraded by the stage 4b
    # longitudinal heuristic) and 5 refusals (thin_crab_cavity, thin_dipole,
    # hkicker, vkicker, kicker).
    n_results = 0; n_refusals = 0; n_declared = 0
    for T in Octopus.registered_element_specs()
        meta = Octopus._element_meta_or_nothing(T)
        meta === nothing && continue
        TwissDispersionAnalysis in Octopus.supported_analyses(T) || continue
        n_declared += 1
        @test meta.example !== nothing        # a declaring kind ships an example
        meta.example === nothing && continue
        r = try; analyze(TwissDispersionAnalysis(strict=false), meta.example); catch e; e; end
        if r isa TwissDispersionResult
            n_results += 1
            @test r.status in Octopus.ANALYSIS_STATUSES
        elseif r isa ArgumentError && occursin("not a fixed point", r.msg)
            n_refusals += 1
            # The documented refusal. The elseif filter only routes the
            # outcome (a foreign ArgumentError falls to the else branch and
            # its @info); the assertions below are the check: the message
            # names the option that continues, and that option yields a
            # :degraded result that says why. One @test_logs per kind: the
            # warning's `maxlog=1 _id` is tracked per TestLogger.
            @test occursin("closed_orbit = :warn", r.msg)
            rw = @test_logs (:warn, r"not a fixed point") match_mode=:any analyze(TwissDispersionAnalysis(strict=false, closed_orbit=:warn), meta.example)
            @test rw isa TwissDispersionResult && rw.status === :degraded
            @test any(d -> occursin("closed_orbit = :warn", d), rw.degradations)
        else
            @test false   # neither a result nor the documented refusal
            @info "stage 5 analyzable-kind test: unexpected outcome" kind = meta.kind outcome = sprint(showerror, r)
        end
    end
    @test n_declared > 0
    @test n_results + n_refusals == n_declared
    # A declaration on a kind set that mostly refuses would be a claim, not
    # an analysis.
    @test n_refusals < n_results
end
# Twiss analysis stage 6: the identity contract
# (src/contracts/twiss_dispersion_identity.jl, design "Staging" item 6). Placed
# after the stage 5 analyzable-kind testset so the analysis extract (stage 1
# Part A .. Lorentz) brackets it. T1 registration, T2 the real validate with
# its pinned metrics and the negatives n1-n7; the physics siblings' row is in
# "Physics contracts". Helpers `_st6_*`; every count is derived.
@testset "Stage 6 registers TwissDispersionIdentityContract: description, supertype, export, docstring, registry, snapshot, kwarg rejection" begin
    @test Octopus.description(TwissDispersionIdentityContract) isa String
    @test occursin("identities", Octopus.description(TwissDispersionIdentityContract))
    @test TwissDispersionIdentityContract <: Octopus.AbstractPhysicsContract
    @test isdefined(Octopus, :TwissDispersionIdentityContract) && Base.isexported(Octopus, :TwissDispersionIdentityContract)
    @test !occursin("No documentation found", string(Base.Docs.doc(Base.Docs.Binding(Octopus, :TwissDispersionIdentityContract))))
    reg = summarize_registry()
    @test :TwissDispersionIdentityContract in reg.contracts
    md = Octopus.registry_snapshot_markdown()
    @test occursin("TwissDispersionIdentityContract", md)
    # the snapshot on disk differs from the live one at most in lines naming
    # the contract (the integrator regenerates it on main; the 4b-B shape)
    # by the package root, not by counting directories above one method's file
    # (2026-10-18 audit F-148/U28-3, U30-10: three `dirname`s encoded where
    # `validate_configuration_metadata` happens to live, and a miss was silent)
    ondisk = joinpath(pkgdir(Octopus), "docs", "registry_snapshot.md")
    if isfile(ondisk)
        live = Set(split(md, '\n')); disk = Set(split(read(ondisk, String), '\n'))
        changed = union(setdiff(live, disk), setdiff(disk, live))
        @test all(l -> occursin("TwissDispersionIdentityContract", l), changed)
    else
        @test_skip "registry snapshot not on disk at $(ondisk): the on-disk comparison was not run"
    end
    # the contract rejects unknown keywords (the real validate is T2's)
    @test_throws ArgumentError validate(TwissDispersionIdentityContract(); bogus=1)
end
@testset "Stage 6: _identity_contract_record! fails a row by name when its kappa is not finite (F-141)" begin
    # kappa = Inf made the tolerance Inf and the ratio 0 (an unconditional pass recorded as max 0.0 for a value of
    # 1.0); kappa = NaN made every comparison false (a pass that recorded no maximum while count_ advanced). The
    # kappas are products of cond(U), cond(U_ls), cond(M_cal), ||T|| ||T^-1|| and 1 / |h|, and `cond` of an exactly
    # singular matrix returns Inf (2026-10-18 audit, F-141). Each case is a failed row naming the fixture and kappa.
    c = TwissDispersionIdentityContract()
    slug = :c_caller_symplecticity
    for kappa in (Inf, NaN, -Inf)
        m = Dict{Symbol,Any}()
        @test !Octopus._identity_contract_record!(m, slug, 1.0, kappa, "probe fixture", c)
        @test m[Symbol("max_", slug)] == Inf && m[Symbol("maxval_", slug)] == 1.0 && m[Symbol("argmax_", slug)] == "probe fixture"
        @test get(m, Symbol("count_", slug), 0) == 1
        @test length(m[:failure_texts]) == 1 && occursin("kappa", m[:failure_texts][1]) &&
              occursin("not finite", m[:failure_texts][1]) && occursin("probe fixture", m[:failure_texts][1])
    end
    # a finite kappa records the ratio value / (c eps max(1, kappa)) as before, and a value within it passes
    m = Dict{Symbol,Any}()
    @test Octopus._identity_contract_record!(m, slug, 1e-16, 0.5, "probe fixture", c)
    @test m[Symbol("max_", slug)] == 1e-16 / (c.multipliers[slug] * eps()) && isempty(m[:failure_texts])
    # a non-finite VALUE at a finite kappa is still the value's failure text, not the kappa's
    m = Dict{Symbol,Any}()
    @test !Octopus._identity_contract_record!(m, slug, NaN, 1.0, "probe fixture", c)
    @test length(m[:failure_texts]) == 1 && occursin("value NaN is not finite", m[:failure_texts][1])
end
# Stage 8 registration of the light suite contract on the committed external
# twiss tables (src/contracts/twiss_external_reference.jl, design "Staging"
# item 8). Mirrors the stage 6 form above; the real validate on the committed
# tables runs in "Physics contracts", the twins and ladders stay in the
# validation scripts. The skipped path uses an empty reference_dir.
@testset "Stage 8 registers TwissExternalReferenceContract: description, supertype, export, docstring, registry, snapshot, kwarg rejection, skipped path" begin
    @test Octopus.description(TwissExternalReferenceContract) isa String
    @test occursin("MAD-X", Octopus.description(TwissExternalReferenceContract))
    @test TwissExternalReferenceContract <: Octopus.AbstractPhysicsContract
    @test isdefined(Octopus, :TwissExternalReferenceContract) && Base.isexported(Octopus, :TwissExternalReferenceContract)
    @test !occursin("No documentation found", string(Base.Docs.doc(Base.Docs.Binding(Octopus, :TwissExternalReferenceContract))))
    reg = summarize_registry()
    @test :TwissExternalReferenceContract in reg.contracts
    md = Octopus.registry_snapshot_markdown()
    @test occursin("TwissExternalReferenceContract", md)
    # the snapshot on disk differs from the live one at most in lines naming
    # the contract (the integrator regenerates it on main; the 4b-B shape)
    # by the package root, not by counting directories above one method's file
    # (2026-10-18 audit F-148/U28-3, U30-10: three `dirname`s encoded where
    # `validate_configuration_metadata` happens to live, and a miss was silent)
    ondisk = joinpath(pkgdir(Octopus), "docs", "registry_snapshot.md")
    if isfile(ondisk)
        live = Set(split(md, '\n')); disk = Set(split(read(ondisk, String), '\n'))
        changed = union(setdiff(live, disk), setdiff(disk, live))
        @test all(l -> occursin("TwissExternalReferenceContract", l), changed)
    else
        @test_skip "registry snapshot not on disk at $(ondisk): the on-disk comparison was not run"
    end
    # the contract rejects unknown keywords (the real validate is in "Physics contracts")
    @test_throws ArgumentError validate(TwissExternalReferenceContract(); bogus=1)
    # a reference_dir without the tables is :skipped, naming the generator
    r = validate(TwissExternalReferenceContract(reference_dir=mktempdir()))
    @test r.status == :skipped
    @test occursin("generate_madx_twiss_reference.jl", r.message)
end
@testset "Stage 8: the MAD-X dispersion rows assert their coasting precondition (F-143)" begin
    # The TOL-B rows compare the canonical eta with MAD-X's slope beta0 DX without the (D8) factor h, which is right
    # only because every A1 fixture is coasting with h = 1 exactly, a precondition no row asserted (2026-10-18 audit,
    # F-143; the xtrack layer has its `coasting_structure_present` rows). Each full MAD-X fixture now carries the
    # assert row `coasting_structure_present_h_is_1`, which fails on a bunched map, where the slope is not eta.
    c = TwissExternalReferenceContract()
    tab = Octopus._extref_read_wide(Octopus._extref_table_path(Octopus._extref_reference_dir(c), "twiss_madx_"))
    rows = Octopus._ExtRefRow[]; Octopus._extref_madx_rows!(rows, c, tab)
    pre = [r for r in rows if r.quantity == "coasting_structure_present_h_is_1"]
    @test length(pre) == length(Octopus._EXTREF_MADX_A1_FIXTURES) && all(r.passed for r in pre)
    @test Set(r.fixture for r in pre) == Set(Octopus._EXTREF_MADX_A1_FIXTURES)
    @test all(r.passed for r in rows if startswith(r.quantity, "eta_"))     # the TOL-B rows pass on the committed table
    # the injected regression: U1's initial map made bunched by a thin RF kick in MAD-X's (T, PT) plane (K[6, 5] =
    # -1e-3, symplectic): the coasting structure is absent and h != 1, so the precondition row fails by name while
    # every other fixture's row still passes
    K = Matrix(1.0I, 6, 6); K[6, 5] = -1e-3
    rows_b = Dict{String,String}[]
    for row in tab.rows
        if row["fixture"] == "U1" && row["file"] == "initial"
            Mb = Octopus._extref_matrix(row, "re") * K
            newrow = copy(row)
            for i in 1:6, j in 1:6
                newrow["re$(i)$(j)"] = string(Mb[i, j])
            end
            push!(rows_b, newrow)
        else
            push!(rows_b, row)
        end
    end
    rows2 = Octopus._ExtRefRow[]
    Octopus._extref_madx_rows!(rows2, c, Octopus._ExtRefTable(tab.path, tab.header, tab.columns, rows_b))
    pre2 = [r for r in rows2 if r.quantity == "coasting_structure_present_h_is_1"]
    @test length(pre2) == length(pre) && count(r -> !r.passed, pre2) == 1 && !pre2[findfirst(r -> r.fixture == "U1", pre2)].passed
    # the PTC 5D rows read the same precondition on their coasting-completed maps
    ptab = Octopus._extref_read_wide(Octopus._extref_table_path(Octopus._extref_reference_dir(c), "ptc_twiss_madx_"))
    prow = Octopus._ExtRefRow[]; Octopus._extref_ptc_rows!(prow, c, ptab)
    ppre = [r for r in prow if r.quantity == "coasting_structure_present_h_is_1"]
    @test length(ppre) == length(Octopus._extref_select(ptab, "layer", "5d")) && all(r.passed for r in ppre)
end
@testset "Stage 8: the external-reference tables' versions are read from their headers, and the fixture lists are tripwired against the scripts and the tables (F-144)" begin
    # (a) the versions the contract certifies are READ from the table headers (recorded in metrics[:version_<code>])
    # and must equal the version in the newest table's file name; a `twiss_madx_9.99.99.tsv` dropped beside the
    # current table re-targeted the "exactly one version" claim with no failure before (2026-10-18 audit, F-144).
    c = TwissExternalReferenceContract(); dir = Octopus._extref_reference_dir(c)
    r = validate(c)
    @test r.passed
    for (code, spec) in pairs(Octopus._EXTREF_TABLES)
        code === :maps && continue
        path = Octopus._extref_table_path(dir, spec.prefix)
        fv = Octopus._extref_filename_version(path, spec.prefix)
        @test !isempty(fv) && r.metrics[Symbol("version_", code)] == fv
        @test Octopus._extref_header_version(Octopus._extref_read_wide(path).header, code) == fv
    end
    tmp = mktempdir()
    for f in readdir(dir)
        cp(joinpath(dir, f), joinpath(tmp, f))
    end
    old = basename(Octopus._extref_table_path(dir, "twiss_madx_"))
    newname = replace(old, Octopus._extref_filename_version(old, "twiss_madx_") => "9.99.99")
    mv(joinpath(tmp, old), joinpath(tmp, newname))
    rb = validate(TwissExternalReferenceContract(reference_dir=tmp))
    @test !rb.passed && occursin("9.99.99", rb.message) && occursin("header", rb.message)
    # (b) the hand-copied fixture lists are tripwired against the generators' constants, parsed from the scripts
    # by anchor (the lists are declarations the tables cannot supply: the C1 dimension, the PTC ids a 5D-only abort
    # table lacks, the A1 cells among the sentinels)
    script_const(file, name) = begin
        src = read(joinpath(pkgdir(Octopus), "validation", file), String)
        i = findfirst("const $(name) = ", src)
        i === nothing && error("$(file): no `const $(name) = `")
        ex, _ = Meta.parse(src, last(i) + 1)
        Core.eval(@__MODULE__, ex)
    end
    @test script_const("twiss_xsuite_benchmark.jl", "C1_FIXTURES") == Octopus._EXTREF_XT_C1_FIXTURES
    @test script_const("twiss_ptc_benchmark.jl", "EXPECTED_IDS") == Octopus._EXTREF_PTC_EXPECTED_IDS
    @test script_const("twiss_madx_benchmark.jl", "A1_FIXTURES") == Octopus._EXTREF_MADX_A1_FIXTURES
    # (c) coverage rows (the PTC `layer_rows_present` shape): every C1 (fixture, compile) pair of the xtrack table
    # is in the list and every list entry in the table; every MAD-X fixture with a periodic row is compared or
    # named recorded-only. Injected: an unknown C1 pair, an unknown periodic MAD-X fixture.
    xt = Octopus._extref_read_long(Octopus._extref_table_path(dir, "xsuite_twiss_xtrack_"))
    maps = Octopus._extref_read_wide(Octopus._extref_table_path(dir, "twiss_benchmark_maps"))
    rows = Octopus._ExtRefRow[]; Octopus._extref_xtrack_c1!(rows, c, xt, maps)
    cov = [x for x in rows if x.quantity in ("c1_table_fixtures_known", "c1_list_fixtures_present")]
    @test length(cov) == 2 && all(x.passed for x in cov) && all(x.octopus == x.external == length(Octopus._EXTREF_XT_C1_FIXTURES) for x in cov)
    vals2 = copy(xt.values); vals2[("C1", "ZZ_new", "bare", "only_4d_block")] = 1.0
    rows2 = Octopus._ExtRefRow[]; Octopus._extref_xtrack_c1!(rows2, c, Octopus._ExtRefLongTable(xt.path, xt.header, vals2), maps)
    known = rows2[findfirst(x -> x.quantity == "c1_table_fixtures_known", rows2)]
    @test !known.passed && known.octopus == length(Octopus._EXTREF_XT_C1_FIXTURES) && known.external == length(Octopus._EXTREF_XT_C1_FIXTURES) + 1
    @test rows2[findfirst(x -> x.quantity == "c1_list_fixtures_present", rows2)].passed
    mtab = Octopus._extref_read_wide(Octopus._extref_table_path(dir, "twiss_madx_"))
    mrows = Octopus._ExtRefRow[]; Octopus._extref_madx_rows!(mrows, c, mtab)
    mcov = mrows[findfirst(x -> x.quantity == "periodic_fixtures_known", mrows)]
    periodic = Set(row["fixture"] for row in mtab.rows if row["file"] == "periodic")
    @test mcov.passed && mcov.octopus == mcov.external == length(periodic)
    @test Set(Octopus._EXTREF_MADX_A1_FIXTURES) ⊆ periodic && Set(Octopus._EXTREF_MADX_RECORDED_ONLY) ⊆ periodic
    rows_zz = copy(mtab.rows)
    for row in mtab.rows
        row["fixture"] == "U1" || continue
        zz = copy(row); zz["fixture"] = "ZZ"; push!(rows_zz, zz)
    end
    mrows2 = Octopus._ExtRefRow[]; Octopus._extref_madx_rows!(mrows2, c, Octopus._ExtRefTable(mtab.path, mtab.header, mtab.columns, rows_zz))
    mcov2 = mrows2[findfirst(x -> x.quantity == "periodic_fixtures_known", mrows2)]
    @test !mcov2.passed && mcov2.octopus == length(periodic) && mcov2.external == length(periodic) + 1 && occursin("ZZ", mcov2.fixture)
end
# n5b: a symplectic perturbation x * exp(1e-8 S H) (H symmetric: the analysis's
# symplecticity gate passes it) applied to the scaling = :none runs only.
function _st6_perturb_symplectic_none(a::TwissDispersionAnalysis, x)
    (x isa AbstractMatrix && a.scaling === :none) || return analyze(a, x)
    n = size(x, 1); S = Octopus._symplectic_form(n)
    H = randn(MersenneTwister(1), n, n); H = (H + H') / 2
    return analyze(a, x * exp(1e-8 .* (S * H)))
end
# The analysis with its longitudinal mode pinned to `index` (the certification
# rebuild of `_identity_contract_certified`; used by the certify-everything run n4):
# the analysis's own helper, one source for the rebuild (carried item 11b); the
# local name stays so that n4 reads as before.
_st6_with_longitudinal(a::TwissDispersionAnalysis, index::Int) = Octopus._with_longitudinal_mode(a, index)
# n4: a verb that certifies every bunched run silently (re-runs with the selected
# index whenever the first run selected one and the analysis left the mode open).
function _st6_certify_everything(a::TwissDispersionAnalysis, x)
    r = analyze(a, x)
    (r isa TwissDispersionResult && r.dispersion !== nothing && r.dispersion.longitudinal != 0 &&
        a.longitudinal_mode isa Symbol) || return r
    return analyze(_st6_with_longitudinal(a, r.dispersion.longitudinal), x)
end
# n5: a verb that perturbs every Matrix input by 1e-8 (the identities drift).
_st6_perturb(a::TwissDispersionAnalysis, x) =
    analyze(a, x isa AbstractMatrix ? x .+ 1e-8 .* randn(MersenneTwister(1), size(x)...) : x)
# n8: a verb that fails every declaring kind's metadata example. The kind sweep runs each example through the verb
# with TwissDispersionAnalysis(strict=false), whose default nonsymplectic = :error refuses a non-symplectic example
# before any verdict, so a registered liar kind cannot reach the sweep's kinds_failed_example branch (n3 lands in
# kinds_declaring_without_result); the verb reaches it by REPLACING the example with the diagnostics table's D10 map,
# the perturbed non-symplectic dense map, analyzed under D10's own options (nonsymplectic = :flag, already :failed in
# both arms). Built the way the D10 row builds it (the contract's seed, the same two rng streams; emittances from the
# contract). Only an input that IS a registered kind's example is replaced: the identity fixtures are matrices,
# tuples and a BeamLine, the diagnostic rows matrices and tuples, and they run unchanged, so every finding is the sweep's.
_st6_meta_example(T) = (meta = Octopus._element_meta_or_nothing(T); meta === nothing ? nothing : meta.example)
_st6_is_kind_example(x) = any(T -> _st6_meta_example(T) === x, Octopus.registered_element_specs())
function _st6_fail_every_kind(a::TwissDispersionAnalysis, x)
    (x isa AbstractMatrix || !_st6_is_kind_example(x)) && return analyze(a, x)
    c = TwissDispersionIdentityContract()
    M6 = Matrix{Float64}(Octopus._manufactured_symplectic_map(MersenneTwister(c.seed), 6; stable=true).M)
    Mpert = M6 .+ 1e-6 .* randn(MersenneTwister(c.seed + UInt64(7)), 6, 6)
    return analyze(TwissDispersionAnalysis(strict=false, nonsymplectic=:flag, symplectic_rtol=1e-9, emittances=c.emittances), Mpert)
end
# The kinds that declare the analysis, derived from the registry (H9: no kind list, no literal).
_st6_declaring_kinds() = count(T -> TwissDispersionAnalysis in Octopus.supported_analyses(T), Octopus.registered_element_specs())
# The re-open threshold of the RE-OPEN rule beside `_ST6_PIN` (common.jl): rows above it are WARNED, by name, in the stage 6 testset (2026-10-18 audit
# F-151/U28-6: the rule had no instrument, a row drifting into (0.25, 0.5] was silently green).
const _ST6_REOPEN = 0.25
# The element registry is snapshotted and restored as ONE set (2026-10-18 audit F-147/U28-2: the stage 6 negatives
# register scratch kinds, and a restore that hand-listed three of the four containers `register_element_meta!`
# writes left a `friendly_constructor` entry behind, invisible to both validators): since 2026-12-06 through the
# suite's one save and restore, `_element_registry_state` and `_restore_element_registry!` in common.jl, whose
# containers are derived from the registering functions' source and held by a tripwire in core.jl.
"A scratch friendly type for the n3 liar: the fourth container is written, so the restore is exercised on it."
struct _St6LiarFriendly end
function _st6_pin_lines(src::Vector{String})
    # a block runs from its column-0 title line to the first bare `end` after it (a column-0 `end` inside either
    # testset would truncate the scan); a title found other than once, or no bare `end`, contributes no lines, and
    # the count assertion of the tripwire reports it with the lines it did find
    function blk(title)
        starts = findall(startswith("@testset \"" * title), src)
        length(starts) == 1 || return 1:0
        stop = findnext(==("end"), src, only(starts))
        return stop === nothing ? (1:0) : (only(starts):stop)
    end
    return [l for t in ("Stage 6: the identity contract passes", "Physics contracts")
              for l in src[blk(t)] if occursin(r"^\s*@test .*ratio\]?\s*<=\s*", l)]
end
@testset "Stage 6: the identity contract passes on the tree with pinned metrics, and every negative is red" begin
    c = TwissDispersionIdentityContract()
    r = validate(c)
    @test r.passed && r.status === :passed
    @test occursin("certified", r.message)
    m = r.metrics
    # every judged result's folded verdict is counted and the message names the :degraded count (stage 9, U9-2-1)
    @test m[:folded_passed] + m[:folded_degraded] >= 1 && occursin("($(m[:folded_degraded]) of the $(m[:folded_passed] + m[:folded_degraded]) judged results :degraded)", r.message)
    # the pin `_ST6_PIN` (one half; its comment above the testset) on the worst row, named on failure
    @testset let worst = m[:worst_identity]
        @test m[:worst_ratio] <= _ST6_PIN
    end
    @test r.residual == m[:worst_ratio]
    @test m[:worst_identity] in keys(c.multipliers)
    st6_slugs = sort!(collect(keys(c.multipliers)); by = s -> -get(m, Symbol("max_", s), Inf))
    st6_ct = Base.JLOptions().cpu_target
    st6_reopen = [string(slug) for slug in st6_slugs if get(m, Symbol("max_", slug), NaN) > _ST6_REOPEN]
    println("stage 6 identity pins: ratio at the frozen c | c | argmax fixture (host ", Sys.CPU_NAME, ", cpu_target ",
            st6_ct == C_NULL ? "native" : unsafe_string(st6_ct), ", OPENBLAS_CORETYPE ", get(ENV, "OPENBLAS_CORETYPE", "auto"),
            "; rows above the re-open threshold ", _ST6_REOPEN, ": ", length(st6_reopen), ")")
    # the rows' cells (slug, ratio, c, argmax) built once: the plain table below prints the same text as before (local
    # logs do not change) and the ::notice chunks under GITHUB_ACTIONS read the same strings
    st6_cells = [(string(slug), string(round(get(m, Symbol("max_", slug), NaN); sigdigits=4)), string(round(Int, c.multipliers[slug])),
                  string(get(m, Symbol("argmax_", slug), "missing"))) for slug in st6_slugs]
    for (s, ratio, cc, arg) in st6_cells
        println("  ", rpad(s, 44), " ", rpad(ratio, 9), " c=", rpad(cc, 5), " ", arg)
    end
    # On the CI runner the same table goes out as GitHub Actions annotations (carried item 3): CI's step logs are not
    # readable from the gate host (403 on the API without a token), annotations are, so the runner class's per-row
    # measurement needs no paste. GitHub takes one line per annotation with newlines as %0A; at most 6 chunks, each
    # under 1 KB (cld(rows, 6) rows per chunk, a row cut at 88 characters: 10 * 88 + 9 * 3 + the title is under 1024);
    # plain ASCII. The chunks add no ratio pin: the tripwire at the end of this testset counts three pin lines.
    if haskey(ENV, "GITHUB_ACTIONS") && !isempty(st6_cells)
        st6_compact = [first(string(s, " ", ratio, " c=", cc, ": ", arg), 88) for (s, ratio, cc, arg) in st6_cells]
        st6_chunks = collect(Iterators.partition(st6_compact, cld(length(st6_compact), 6)))
        for (k, rows) in enumerate(st6_chunks)
            println("::notice title=stage 6 identity pins ", k, "/", length(st6_chunks), " (", Sys.CPU_NAME, ")::", join(rows, "%0A"))
        end
    end
    for slug in st6_slugs
        @test haskey(m, Symbol("max_", slug)) && haskey(m, Symbol("maxval_", slug)) && haskey(m, Symbol("argmax_", slug))
        @testset let slug = slug, ratio = get(m, Symbol("max_", slug), NaN)
            @test ratio <= _ST6_PIN
        end
    end
    # The RE-OPEN rule's instrument (the rule's text above `_ST6_PIN`): a row above `_ST6_REOPEN` at its frozen c
    # re-opens that row's measurement before the pin trips. Not a failure (the pin is one half) but LOUD: a warning
    # naming the rows, a GitHub annotation on the runner, and the count in the header line above, so the rule no
    # longer depends on a human reading the full slug table (2026-10-18 audit F-151/U28-6). No ratio pin here: the
    # `_st6_pin_lines` tripwire at the end of this testset counts the pins, and this is not one.
    if !isempty(st6_reopen)
        @warn "stage 6 identity pins: $(length(st6_reopen)) row(s) above the re-open threshold $(_ST6_REOPEN) at the frozen c (the pin is $(_ST6_PIN)); re-open the row's measurement (an H15 third-arm entry or the row's kappa re-examined), never a hand move of c" rows = st6_reopen host = Sys.CPU_NAME
        haskey(ENV, "GITHUB_ACTIONS") && println("::warning title=stage 6 identity pins above the re-open threshold ", _ST6_REOPEN, " (", Sys.CPU_NAME, ")::", join(st6_reopen, ", "))
    end
    @test m[:identities] == length(c.multipliers)
    # the silent-diagnostic table: every expected diagnostic fired
    @test m[:diagnostics_silent] == 0 && isempty(m[:diagnostics_silent_names])
    @test m[:diagnostics_expected] == length(Octopus._identity_contract_diagnostics(c))
    # a non-tautological pin on the table itself: its rows are labelled by design row D<n>, and the labels
    # cover 1..max without a gap (a row deleted from the table opens a gap; the reachable set is contiguous)
    dnums = [parse(Int, match(r"^D(\d+)", row.name).captures[1]) for row in Octopus._identity_contract_diagnostics(c)]
    @test Set(dnums) == Set(1:maximum(dnums))
    # the highest design row of the table as a literal, on purpose: the contiguity pin alone cannot see the LAST row
    # deleted (D18 includes both paths and multiple gaps); a row added to or removed from the end moves this number
    @test maximum(dnums) == 18
    @test m[:diagnostics_expected] >= maximum(dnums)
    # the kind sweep (H9): the declaring count derived from the registry, every kind accounted for
    @test m[:kinds_declaring] == _st6_declaring_kinds()
    @test m[:kinds_analyzed] + m[:kinds_refused] + m[:kinds_without_example] == m[:kinds_declaring]
    @test m[:kinds_declaring_without_result] == 0 && m[:kinds_failed_example] == 0 && m[:kinds_without_example] == 0
    @test m[:kinds_analyzed] > m[:kinds_refused]
    # the dense maps all resolved, the reported verdicts re-derived consistently
    @test m[:dense_maps] == c.dense_maps && m[:dense_maps_4d] == c.dense_maps_4d
    @test m[:dense6_unresolved] == 0 && m[:dense4_skipped] == 0
    @test m[:verdicts_inconsistent] == 0 && m[:verdicts_consistent] > 0
    @test m[:fixtures] > length(Octopus._identity_contract_fixtures(c))
    # the design 465 pins: the Ohmi rows are absolute
    @test m[:absolute_pins_checked] == length(c.absolute_pins)
    for slug in (:k_ohmi_chart_change_off_diagonal, :k_ohmi_symplecticity, :k_ohmi_separated_off_diagonal)
        @test m[Symbol("maxval_", slug)] <= 1e-12
    end
    # carry item 4: the analysis's normalizer multiplier re-measured (reported, judged by the measurer)
    @test 0 < m[:normalizer_ratio_u6_reconstruction] < c.multipliers[:r_u6_reconstruction]
    @test 0 < m[:normalizer_ratio_u6_symplecticity] < c.multipliers[:r_u6_symplecticity]
    # NEGATIVES (design 443: every tripwire red once, the culprit named in the
    # message). Each runs on the SAME fixtures object.
    fx = Octopus._identity_contract_fixtures(c)
    # n1: every multiplier 1e-300 -> every row exceeds; the message names a slug and "exceeds"
    tiny = Dict{Symbol,Float64}(slug => 1e-300 for slug in keys(c.multipliers))
    r1 = Octopus._identity_contract_probe(TwissDispersionIdentityContract(multipliers=tiny), fx, analyze)
    @test !r1.passed && r1.status === :failed
    @test occursin("exceeds", r1.message) && any(slug -> occursin(string(slug), r1.message), keys(c.multipliers))
    # n2: one slug deleted from the multipliers -> "no multiplier" naming that slug
    slug2 = first(sort(collect(keys(c.multipliers))))
    fewer = copy(c.multipliers); delete!(fewer, slug2)
    r2 = Octopus._identity_contract_probe(TwissDispersionIdentityContract(multipliers=fewer), fx, analyze)
    @test !r2.passed && occursin(string(slug2), r2.message) && occursin("no multiplier", r2.message)
    # The registry is restored as the WHOLE set of containers the registering functions write, derived from
    # their source, and the state is compared after the restore (2026-10-18 audit F-147/U28-2: the hand-listed
    # restore deleted from three of the four containers; a liar with a friendly constructor left its entry in
    # `ELEMENT_META_BY_FRIENDLY_TYPE` for every later testset, and `validate(c).passed` could not see it).
    let ksrc = read(joinpath(pkgdir(Octopus), "src", "knowledge", "Knowledge.jl"), String),
        body(name) = match(Regex("^function " * name * "\\(.*?^end", "ms"), ksrc).match,
        written = Set(Symbol(w.match) for f in ("register_element_meta!", "register_element_spec!")
                      for w in eachmatch(r"\b(REGISTERED_ELEMENT_SPECS|ELEMENT_META_BY_[A-Z_]+)\b", body(f)))
        @test written == Set(_ELEMENT_REGISTRY_CONTAINERS)
        # and every registry container the module defines is in the set: a fifth table cannot join unrestored
        @test Set(n for n in names(Octopus; all=true) if startswith(string(n), "ELEMENT_META_BY_") || n === :REGISTERED_ELEMENT_SPECS) ==
              Set(_ELEMENT_REGISTRY_CONTAINERS)
    end
    st6_saved = _element_registry_state()
    # n3: the liar kind declares the analysis with an example `analyze` cannot take
    # (a 2x2 matrix); the sweep must fail the contract by name and count it. It
    # carries a friendly constructor so the fourth container is written too.
    try
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:idc_liar, spec_type=ElementSpec{:idc_liar}, friendly_constructor=_St6LiarFriendly,
            tracking_methods=[Symplectic6DMap], analyses=[TwissDispersionAnalysis], example=[1.0 0.0; 0.0 1.0]))
        @test haskey(Octopus.ELEMENT_META_BY_FRIENDLY_TYPE, _St6LiarFriendly)     # the fourth container IS written
        r3 = Octopus._identity_contract_probe(c, fx, analyze)
        @test !r3.passed && occursin("idc_liar", r3.message)
        @test r3.metrics[:kinds_declaring_without_result] == 1
        @test r3.metrics[:kinds_declaring] == m[:kinds_declaring] + 1
    finally
        _restore_element_registry!(st6_saved)
    end
    @test _element_registry_state() == st6_saved                                  # every container, not three of four
    # n3b: a declaring kind with NO metadata example is uncovered, never silently skipped: counted
    # in kinds_without_example and failed by name (the SymplecticityContract twin's rule).
    try
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:idc_noexample, spec_type=ElementSpec{:idc_noexample}, tracking_methods=[Symplectic6DMap],
            analyses=[TwissDispersionAnalysis], example=nothing))
        r3b = Octopus._identity_contract_probe(c, fx, analyze)
        @test !r3b.passed && occursin("idc_noexample", r3b.message) && occursin("no metadata example", r3b.message)
        @test r3b.metrics[:kinds_without_example] == 1
        @test r3b.metrics[:kinds_analyzed] + r3b.metrics[:kinds_refused] + r3b.metrics[:kinds_without_example] == r3b.metrics[:kinds_declaring]
    finally
        _restore_element_registry!(st6_saved)
    end
    @test _element_registry_state() == st6_saved
    @test validate(c).passed        # registry restored (the validate is implied by the state equality; kept as the contract's own word)
    # n4: a verb that certifies every bunched run silently -> D9's expected
    # :degraded (the uncertified heuristic) never fires -> the row is named in
    # the silent list and the message names a silent row (the first in table
    # order: the verb also certifies the (K12) mislabel of the h = 0 map's
    # default run, D6, into a :passed result, so that row is silent too).
    r4 = Octopus._identity_contract_probe(c, fx, _st6_certify_everything)
    @test !r4.passed && r4.metrics[:diagnostics_silent] >= 1
    @test any(startswith("D9"), r4.metrics[:diagnostics_silent_names])
    @test occursin("expected diagnostic silent", r4.message) && any(n -> occursin(n, r4.message), r4.metrics[:diagnostics_silent_names])
    # n5: a verb that perturbs every Matrix input by 1e-8 randn. Measured: the
    # analysis's own symplecticity gate rejects the perturbed map before any
    # identity can drift, so the red names the perturbed FIXTURE (the first
    # dense map), not a slug; the contract is red either way.
    r5 = Octopus._identity_contract_probe(c, fx, _st6_perturb)
    @test !r5.passed && occursin("F6a dense 6x6 map", r5.message)
    # n5b: the drift the design means: a SYMPLECTIC perturbation (passes the
    # gate) applied to the scaling = :none runs only -> the scaling pair row
    # c_scaling_invariance drifts and the message names that slug.
    r5b = Octopus._identity_contract_probe(c, fx, _st6_perturb_symplectic_none)
    @test !r5b.passed && occursin("c_scaling_invariance", r5b.message) && occursin("exceeds", r5b.message)
    @test r5b.metrics[:worst_identity] === :c_scaling_invariance && r5b.metrics[:worst_ratio] > 0.1
    # n6: a verb that throws -> every fixture "gave no result", the text carried
    r6 = Octopus._identity_contract_probe(c, fx, (a, x) -> error("scratch verb exploded"))
    @test !r6.passed && occursin("scratch verb exploded", r6.message)
    # n7: no dense maps at all is a smaller run, not a defect
    r7 = validate(TwissDispersionIdentityContract(dense_maps=0, dense_maps_4d=0))
    @test r7.passed && r7.metrics[:dense_maps] == 0 && r7.metrics[:dense_maps_4d] == 0
    @test r7.metrics[:fixtures] < m[:fixtures]
    # n8: the negative for the positive above (kinds_failed_example == 0): a verb that fails every declaring kind's
    # metadata example (D10's perturbed map under nonsymplectic = :flag in place of the example; the fixtures and the
    # diagnostic rows run unchanged, so every finding is the sweep's and the first failure text names a kind). The
    # sweep puts each declaring kind in exactly one of five buckets: analyzed, refused (the documented closed-orbit
    # reason), failed_example, declaring_without_result, without_example.
    r8 = Octopus._identity_contract_probe(c, fx, _st6_fail_every_kind)
    @test !r8.passed && r8.status === :failed
    # every declaring kind lands in the failed_example bucket (the review of 2026-09-14: `>= 1` would also pass a
    # replacement that reached one kind only, the other kinds analyzed honestly)
    @test r8.metrics[:kinds_failed_example] == r8.metrics[:kinds_declaring] && r8.metrics[:kinds_declaring] == m[:kinds_declaring]
    @test r8.metrics[:kinds_analyzed] == 0 && r8.metrics[:kinds_refused] == 0
    @test r8.metrics[:kinds_analyzed] + r8.metrics[:kinds_refused] + r8.metrics[:kinds_failed_example] +
          r8.metrics[:kinds_declaring_without_result] + r8.metrics[:kinds_without_example] == r8.metrics[:kinds_declaring]
    @test r8.metrics[:kinds_declaring_without_result] == 0 && r8.metrics[:kinds_without_example] == 0
    @test r8.metrics[:diagnostics_silent] == 0 && isempty(r8.metrics[:diagnostics_silent_names])
    @test occursin("analyzes to :failed", r8.message) && occursin("($(r8.metrics[:kinds_failed_example]) findings)", r8.message)
    @test any(T -> (m8 = Octopus._element_meta_or_nothing(T); m8 !== nothing && occursin("kind $(m8.kind):", r8.message)),
              Octopus.registered_element_specs())
    # n9 (2026-10-18 audit, F-139; fix batch 2): every F6a dense map diverted to a definite-degenerate map whose
    # frame is :cluster_unresolved. The probe used to count them in dense6_unresolved and SKIP them, answering
    # "certified ... 100 fixture runs" with 20 of the 31 judged results gone (measured: passed, dense6_unresolved
    # = 20); now each uncertified bunched fixture fails by name, F6a included, and the count says how many.
    let rot(mu) = [cos(mu) sin(mu); -sin(mu) cos(mu)],
        degenerate = Octopus._identity_contract_blockdiag(rot(0.73), rot(1.41), rot(0.73)),
        f6a_inputs = Set(objectid(f.input) for f in fx if startswith(f.name, "F6a"))
        divert(a, x) = (x isa Matrix{Float64} && objectid(x) in f6a_inputs) ? analyze(a, degenerate) : analyze(a, x)
        r9 = Octopus._identity_contract_probe(c, fx, divert)
        @test !r9.passed && r9.status === :failed
        @test r9.metrics[:dense6_unresolved] == c.dense_maps && c.dense_maps > 0
        @test occursin("F6a dense 6x6 map 1:", r9.message) && occursin("was not certified", r9.message)
        @test occursin("($(c.dense_maps) findings)", r9.message)        # one finding per diverted map, nothing else red
    end
    # the tripwire on the pin's single source, last so that nothing above it can be lost to it: the three ratio
    # pins of this testset and of "Physics contracts" all read `_ST6_PIN` (a literal is a second copy of the
    # number, and a second copy is what a fix moves in one place only: run 437). The suite is read through
    # `_suite_lines()`, every file by its package path, so an extract of this testset audits the suite; a red prints the lines found.
    @testset let st6_pinned = _st6_pin_lines(_suite_lines())
        @test length(st6_pinned) == 3 && all(occursin("_ST6_PIN", l) for l in st6_pinned)
    end
end
@testset "Stage 6: the Layer 3 rows judge the physical tunes, Twiss functions and the covariance accessor against independent references, and the V1 re-derivation sees a doctored verdict (F-142)" begin
    # Two Layer 3 rows were circular (2026-10-18 audit, F-142 = U24-4): c_normal_mode_tunes compared
    # normal_mode(result, j).tune with physical.tunes[j], the same numbers (0 exactly on every fixture), and
    # c_matched_covariance_accessor re-ran the kernel the result's covariance came from (0 exactly); physical
    # beta/alpha/gamma were tied to nothing; c_tune_consistency read the analysis's own eigensolve. The rows now
    # compare with eigvals(result.matrix), with the (K10) construction U diag(eps) U' from the physical normalizer
    # for a distinct-valued tuple, and the new c_m1_twiss_from_normalizer row re-derives (M1) in the caller's
    # coordinates. U24-5: the V1 verdict re-derivation had only ever compared empty with empty; it is fed doctored
    # verdicts here in both directions.
    c = TwissDispersionIdentityContract()
    fx = Octopus._identity_contract_fixtures(c)
    f6 = fx[findfirst(f -> f.name == "F6a dense 6x6 map 1", fx)]
    r, err, index = Octopus._identity_contract_certified(analyze, f6.analysis, f6.input)
    @test err === nothing && r isa TwissDispersionResult && index != 0 && r.status !== :failed
    copyres(res; kw...) = TwissDispersionResult((haskey(kw, f) ? kw[f] : getfield(res, f) for f in fieldnames(TwissDispersionResult))...)
    copyph(ph; kw...) = Octopus.PhysicalOptics((haskey(kw, f) ? kw[f] : getfield(ph, f) for f in fieldnames(Octopus.PhysicalOptics))...)
    rows!(res, label) = begin
        m = Dict{Symbol,Any}(); fails = String[]; m[:failure_texts] = fails
        Octopus._identity_contract_recomputed_rows!(res, label, m, c, fails)
        (m, fails)
    end
    # the tree: every Layer 3 row of the fixture inside its multiplier, the three re-derived rows measuring a
    # genuine comparison (a finite, positive ratio where the circular rows recorded 0.0 exactly)
    m0, f0 = rows!(r, "dense map 1")
    @test isempty(f0)
    for slug in (:c_normal_mode_tunes, :c_tune_consistency, :c_matched_covariance_accessor, :c_m1_twiss_from_normalizer)
        @test haskey(m0, Symbol("max_", slug)) && 0 < m0[Symbol("max_", slug)] <= 1
    end
    # (a) the tune rows against eigvals(result.matrix): a doctored caller matrix (the x plane rotated by 0.3 rad,
    # still symplectic) is caught by both; the unfixed rows saw only the result's own numbers
    rot(mu) = [cos(mu) sin(mu); -sin(mu) cos(mu)]
    Mdoc = r.matrix * Octopus._identity_contract_blockdiag(rot(0.3), Matrix(1.0I, 2, 2), Matrix(1.0I, 2, 2))
    md, fd = rows!(copyres(r; matrix=Mdoc), "doctored matrix")
    @test md[:max_c_normal_mode_tunes] > 1 && md[:max_c_tune_consistency] > 1
    @test any(t -> occursin("c_normal_mode_tunes", t), fd) && any(t -> occursin("c_tune_consistency", t), fd)
    # (b) the (M1) Twiss row: physical.beta doubled and physical.gamma halved keeps beta gamma - alpha^2, so the
    # invariant row c_normal_mode_kappa cannot see it (a wrong unscaling factor a^2 has this shape); the new row does
    ph = r.physical
    phd = copyph(ph; beta=Octopus.Determined(2 .* determined_value(ph.beta)), gamma=Octopus.Determined(determined_value(ph.gamma) ./ 2))
    mb, fb = rows!(copyres(r; physical=phd), "doctored twiss")
    @test mb[:max_c_normal_mode_kappa] <= 1
    @test mb[:max_c_m1_twiss_from_normalizer] > 1 && any(t -> occursin("c_m1_twiss_from_normalizer", t), fb)
    # (c) the accessor row against U diag(eps) U' of the physical normalizer: a doctored normalizer (2 U) is caught;
    # the unfixed row compared the accessor with physical.covariance, both untouched by this doctoring
    phn = copyph(ph; normalizer=Octopus.Determined(2 .* determined_value(ph.normalizer)))
    mn, fn = rows!(copyres(r; physical=phn), "doctored normalizer")
    @test mn[:max_c_matched_covariance_accessor] > 1 && any(t -> occursin("c_matched_covariance_accessor", t), fn)
    # (d) V1 fed known defects (U24-5): a status and failure list that disagree with the residual triples count as
    # inconsistent and name the fixture, in both directions; a consistent doctoring stays consistent
    v1!(res) = begin
        m = Dict{Symbol,Any}(:verdicts_consistent => 0, :verdicts_inconsistent => 0,
                             :normalizer_ratio_u6_reconstruction => 0.0, :normalizer_ratio_u6_symplecticity => 0.0)
        fails = String[]; m[:failure_texts] = fails
        Octopus._identity_contract_reported_rows!(res, "doctored verdict", m, c, fails)
        (m, fails)
    end
    mv, fv = v1!(r)
    @test mv[:verdicts_consistent] == 1 && mv[:verdicts_inconsistent] == 0 && isempty(fv)
    lie = "frame reconstruction (I1) residual 1.0 exceeds its acceptance 1e-12"
    mf, ff = v1!(copyres(r; status=:failed, failures=[lie]))                       # :failed with no failing triple
    @test mf[:verdicts_inconsistent] == 1 && mf[:verdicts_consistent] == 0
    @test any(t -> startswith(t, "verdict on doctored verdict") && occursin("frame reconstruction (I1)", t) && occursin("status failed", t), ff)
    diag = r.diagnostics
    residuals2 = [(n == "frame reconstruction (I1)" ? (n, 2 * t, t) : (n, v, t)) for (n, v, t) in diag.residuals]
    diag2 = Octopus.AnalysisDiagnostics((f === :residuals ? residuals2 : getfield(diag, f) for f in fieldnames(Octopus.AnalysisDiagnostics))...)
    mp, fp = v1!(copyres(r; diagnostics=diag2))                                      # a failing triple with :passed
    @test mp[:verdicts_inconsistent] == 1 && any(t -> occursin("recomputed failing residuals", t) && occursin("frame reconstruction (I1)", t), fp)
    mc, fc = v1!(copyres(r; diagnostics=diag2, status=:failed, failures=[lie]))      # the two agree: consistent
    @test mc[:verdicts_consistent] == 1 && mc[:verdicts_inconsistent] == 0 && !any(startswith("verdict on"), fc)
end
# Twiss analysis stage 2, Part A: the 4D eigenmode route
# (src/analysis/eigenmodes_4d.jl). Placed right after the stage 1 kernel
# testsets. Uses only the file-level `using Test, Octopus, LinearAlgebra,
# Random`; no lane gate, no test-only dependency. Every tolerance is stated
# as c * eps * kappa with c justified beside it; the measured ratios behind
# the constants (probe measure_eig4d.jl) are recorded in the campaign history
# file docs/history/twiss_dispersion_analysis_history.md (stage 2 record).
# Stage 3 (Part A2) rebuilt the frame on the mode clusters of
# src/analysis/mode_clusters.jl: `_eigenmodes_4d(M; rho_M0, resolution_chord)`
# reads the caller's first perturbation scale (`_eig4d_rho`, stage 1's
# `_perturbation_scale`) and the chord; the closed form's min_trace_gap and
# stability_atol below are its own division guards (dossier D10), TEST
# choices that decide nothing about resolution.
#
# Injected defects, each shown red on 2026-09-11 (script-mode harness on a
# patched copy of src/; the unpatched control is green; per-injection fail
# counts in the stage 2 record):
#   e01a orientation: the (E4) rule kept the member with Im(v'Sv) > 0
#   e01b selection:   the member chosen by Im(rho) < 0 instead of Im(v'Sv) < 0
#   e02 normalizer:  the minus of (E6) dropped, U = [Re u, +Im u, ...]
#   e03 kappa:       (M1) signed area with Re instead of Im
#   e04 guard:       the stability decision on raw moduli (stage 3: the per-cluster Schur-block test of mode_clusters.jl, injection a04 there)
#   e05 cf guard:    the coincident-trace guard reduced to radicand < 0
#   e06 cf sign:     sin(mu_j) forced positive in (E12) (tunes above 1/2 lost)
#   e07 actions:     the 1/2 of (E9) dropped in the eigenvector evaluation
#   e08 cf matching: the closed-form check matched mode j to mode j by label
#                    instead of by trace (the det R = 1 label-tie fixtures; 9 fails)
#   e09 cf normalizer: the minus of (E6) dropped in the closed form's U_cf (403 fails)
#   e10 actions alias: from_vectors copied from from_normal_coordinates (99 fails)
#   e11 cf differences: all five ClosedFormCheck4D differences set to 0.0 (1009 fails)

const _EIG4D_CF_STAB = 1e-8          # closed-form (T14)-style trace guard, an eigenvalue distance (test choice)
const _EIG4D_TRACE_GAP = 1e-8        # closed-form coincident-trace threshold (test choice)
# The first perturbation scale of a matrix, as stage 4 will compute it: data
# read by the clusters, not a threshold (dossier D1, D11).
_eig4d_rho(M) = Octopus._perturbation_scale(M, Octopus._symplectic_defect(M).frobenius).scale
_eig4d_R(mu) = Octopus._rotation2(mu)
_eig4d_blockdiag(A, B) = [A zeros(2, 2); zeros(2, 2) B]
_eig4d(M) = Octopus._eigenmodes_4d(M; rho_M0=_eig4d_rho(M))
_eig4d_cf(f) = Octopus._closed_form_check_4d(f; min_trace_gap=_EIG4D_TRACE_GAP, stability_atol=_EIG4D_CF_STAB)
# The 200 manufactured stable 4x4 maps of the design's verification plan
# (seed 20260911), built once and shared by the testsets below.
const _EIG4D_MAPS = let rng = Xoshiro(20260911)
    [Octopus._manufactured_symplectic_map(rng, 4; stable=true).M for _ in 1:200]
end
@testset "4D eigenmodes: R(2pi 0.7) (+) R(2pi 0.31) gives tunes 0.7 and 0.31 with the orientation Im(v'Sv) < 0" begin
    S4 = Octopus._symplectic_form(4)
    M = _eig4d_blockdiag(_eig4d_R(2pi * 0.7), _eig4d_R(2pi * 0.31))
    res = _eig4d(M)
    @test res isa Octopus.Eigenmodes4D
    @test is_determined(res.frame)
    f = determined_value(res.frame)
    # Tunes on the (E5) branch: 0.7, not 0.3 (the design's fixture row). A
    # handful of O(1) operations: 16 eps.
    @test abs(f.tunes[1] / (2pi) - 0.7) <= 16 * eps()
    @test abs(f.tunes[2] / (2pi) - 0.31) <= 16 * eps()
    @test all(0 <= mu < 2pi for mu in f.tunes)
    for j in 1:2
        u = f.vectors[j]
        s = dot(u, S4 * u)                       # u' S u, purely imaginary
        @test imag(s) < 0                        # the ORIENTED member (E4)
        @test abs(s + 2im) <= 16 * eps() * norm(u)^2                     # (E3)
        @test abs(f.eigenvalues[j] - exp(-im * f.tunes[j])) <= 16 * eps() # rho = e^{-i mu}
        @test norm(M * u - f.eigenvalues[j] * u) <= 16 * eps() * norm(u)
        # The rejected member: conj(u) has Im(v'Sv) > 0 and would give the
        # tune 1 - Q on the other branch (tune-branch loss).
        @test imag(dot(conj(u), S4 * conj(u))) > 0
        @test abs(mod(-angle(conj(f.eigenvalues[j])), 2pi) / (2pi) - (1 - f.tunes[j] / (2pi))) <= 16 * eps()
    end
    # U_4: each 2x2 diagonal block is a rotation (an overall phase of u_j is
    # a rotation of its real pair), the off-diagonal blocks vanish, and after
    # the Section 6.2 phase fix (u_jx real positive for the x mode, u_jy for
    # the y mode) U_4 = I. Phase-free P_j and G_j are the plane projectors.
    U = f.normalizer
    for (j, blk) in ((1, 1:2), (2, 3:4))
        Uj = U[blk, blk]
        @test norm(transpose(Uj) * Uj - I) <= 16 * eps()
        @test abs(det(Uj) - 1) <= 16 * eps()
    end
    @test norm(U[1:2, 3:4]) <= 16 * eps() && norm(U[3:4, 1:2]) <= 16 * eps()
    Ufix = zeros(4, 4)
    for j in 1:2
        b = 2j - 1
        u = f.vectors[j] * (conj(f.vectors[j][b]) / abs(f.vectors[j][b]))
        Ufix[:, b] = real(u); Ufix[:, b + 1] = -imag(u)
    end
    @test norm(Ufix - I) <= 64 * eps()
    Ex = Diagonal([1.0, 1.0, 0.0, 0.0]); Ey = Diagonal([0.0, 0.0, 1.0, 1.0])
    @test norm(f.projectors[1] - Ex) <= 16 * eps() && norm(f.projectors[2] - Ey) <= 16 * eps()
    @test norm(f.covariances[1] - Ex) <= 16 * eps() && norm(f.covariances[2] - Ey) <= 16 * eps()
    @test norm(f.signed_areas - I) <= 16 * eps()
    @test f.label_margin > 0.5
    # Spectrum diagnostics: both discriminants equal (tau_1 - tau_2)^2 with
    # tau_j = 2 cos mu_j, and (T14) holds on this stable fixture.
    s = res.spectrum
    dtau = 2 * (cos(2pi * 0.7) - cos(2pi * 0.31))
    @test abs(s.discriminant_t7 - dtau^2) <= 64 * eps()
    @test abs(s.discriminant_e10 - dtau^2) <= 64 * eps()
    @test s.t14_holds
    @test s.unit_circle_departure <= 4 * eps()
    @test abs(s.gap - min(abs(exp(-2pi * 0.7im) - exp(-2pi * 0.31im)), abs(exp(-2pi * 0.7im) - exp(2pi * 0.31im)))) <= 16 * eps()
    @test res.clusters.rho_M0 == _eig4d_rho(M) && res.clusters.resolution_chord == Octopus._DEFAULT_RESOLUTION_CHORD   # the data the code read
    @test res.clusters.degeneracy_status === :all_resolved && length(res.clusters.clusters) == 2
    # Both evaluations of u (M4) are zero here: uncoupled.
    @test f.u_evaluations == (f.signed_areas[1, 2], f.signed_areas[2, 1])
    @test abs(f.u_difference) <= 16 * eps()
    # The residuals on this exact fixture are at roundoff, and the closed
    # form agrees on the tunes: a selection by the sign of Im(rho) instead
    # of Im(v'Sv) (the design's rejected alternative) keeps u and takes the
    # conjugate eigenvalue, which these three lines catch (injection e01b).
    @test f.reconstruction_residual.normalized <= 16 * eps()
    @test all(r.normalized <= 16 * eps() for r in f.eigenvector_residuals)
    @test determined_value(_eig4d_cf(f)).tune_difference <= 64 * eps()
end
@testset "4D eigenmodes: (E7), (E8), projectors, signed areas and (M5) on 200 manufactured maps" begin
    S4 = Octopus._symplectic_form(4)
    # Tolerances, all c eps kappa. Per-mode identities carry the polynomial
    # degree of the check in the data (||u||^2, ||U||_F^2, the (M5) quartic
    # ||u||^4); the normalized (I1) residuals carry max(1, ||M||); the
    # CROSS-mode identities ((E7), P_1 + P_2 = I, P_1 P_2 = 0, the (M3)
    # column sums, the (M4) difference) rest on the eigenvector DIRECTIONS,
    # whose roundoff error is the design's chord, eps ||M||_2 ||U||_2^2 / g
    # with g the conjugate-class gap, so they carry kq = max(1, ||M||_2)
    # ||U||_2^2 / g times ||U||_F^2. c = 64 is at least ten times the largest
    # required c the measurement found (stage 2 record). Stage 3: the frame's
    # eigenvalues are the complex Schur eigenvalues of the clusters (dossier
    # D2), each conjugate computed separately, so their MODULUS is known to
    # eps kappa(lambda) = eps ||u||^2 / 2 (stage 2's real `eigen` paired the
    # conjugates and pinned the modulus to eps ||M||^2); the two pins that
    # compare against the exactly unimodular e^{-i mu} and R(mu) carry
    # ||u||^2 or ||U||_F^2 (measured on the 200 maps 2026-09-12: 3.76 and
    # 1.24 in units eps ||u||^2, eps ||U||_F^2; map 50, tune 9e-5).
    # The idempotency of P_j = U_j (-S_2 U_j' S_4) is a CROSS-mode identity too:
    # P_j^2 - P_j = U_j J (U_j' S U_j J - I) U_j' S is the mode's symplecticity
    # residual scaled by ||U_j||^2, so it carries kq ||U||_F^2 like (E7). Its
    # first form, c eps ||P||_F^2, passed on this AVX-512 host and failed under
    # an AVX2 target (OPENBLAS_CORETYPE=Haswell, -C haswell, 2026-09-12: map 50,
    # mode 1, ratio 96 against c = 64; native 52); with kq ||U||_F^2 the largest
    # ratio over the 400 modes is 0.20 on either target (campaign history, the
    # 2026-09-12 CI record).
    c = 64
    n_frames = 0
    for (i, M) in enumerate(_EIG4D_MAPS)
        res = _eig4d(M)
        @test is_determined(res.frame)
        is_determined(res.frame) || continue
        n_frames += 1
        f = determined_value(res.frame)
        U = f.normalizer; nU = norm(U)^2; nM = max(1, norm(M))
        kq = max(1, opnorm(M)) * opnorm(U)^2 / res.spectrum.gap
        @test f.symplecticity_residual <= c * eps() * kq * nU                     # (E7)
        @test norm(transpose(U) * S4 * U - S4) == f.symplecticity_residual       # the field IS that residual
        @test f.reconstruction_residual.normalized <= c * eps() * nU              # (E8) in the (I1) form; nU: the eigenvalue modulus (see above)
        Rb = _eig4d_blockdiag(_eig4d_R(f.tunes[1]), _eig4d_R(f.tunes[2]))
        @test f.reconstruction_residual == Octopus._invariance_residual(M, U, Rb)
        @test norm(U * Rb * Octopus._symplectic_inverse(U) - M) <= c * eps() * nU * nM   # (E8) as stated
        P1, P2 = f.projectors
        @test norm(P1 + P2 - I) <= c * eps() * kq * nU
        @test norm(P1 * P2) <= c * eps() * kq * nU
        for j in 1:2
            u = f.vectors[j]; nu = norm(u)^2
            @test imag(dot(u, S4 * u)) < 0
            @test f.normalization_residuals[j] <= c * eps() * nu                  # (E3)
            @test f.eigenvector_residuals[j].normalized <= c * eps() * nM
            @test 0 <= f.tunes[j] < 2pi
            @test abs(f.eigenvalues[j] - exp(-im * f.tunes[j])) <= c * eps() * nu   # the modulus is known to eps kappa(lambda) = eps nu / 2
            P = f.projectors[j]; G = f.covariances[j]
            @test norm(P * P - P) <= c * eps() * kq * nU                         # idempotent; the chord factor, see above
            Uj = U[:, 2j - 1:2j]
            @test norm(G - Uj * transpose(Uj)) <= 16 * eps() * nU                # G_j = U_j U_j'
            @test G == transpose(G)                                              # exact by construction
            @test eigmin(Symmetric(G)) >= -c * eps() * norm(G)                    # PSD
            @test norm(P - Uj * (-Octopus._symplectic_form(2) * transpose(Uj) * S4)) <= c * eps() * nU  # P_j = U_j(-S_2 U_j' S_4)
            @test abs(f.signed_area_row_sums[j] - 1) <= c * eps() * nu            # (M2)
            @test f.signed_area_row_sums[j] == f.signed_areas[j, 1] + f.signed_areas[j, 2]
            for a in 1:2
                q = u[2a - 1]; p = u[2a]
                @test f.beta[j, a] == abs2(q) && f.gamma[j, a] == abs2(p)          # (M1) verbatim
                @test f.alpha[j, a] == -real(conj(q) * p)
                @test f.signed_areas[j, a] == -imag(conj(q) * p)
                @test abs(f.beta[j, a] * f.gamma[j, a] - f.alpha[j, a]^2 - f.signed_areas[j, a]^2) <= c * eps() * nu^2   # (M5)
                @test abs(f.signed_areas[j, a] - (P * S4)[2a - 1, 2a]) <= 16 * eps() * nu   # kappa = (P_j S)_{a,pa}
                @test f.beta[j, a] >= 0 && f.gamma[j, a] >= 0
            end
        end
        for a in 1:2
            @test abs(f.signed_area_column_sums[a] - 1) <= c * eps() * kq * nU    # (M3)
        end
        @test f.u_evaluations == (f.signed_areas[1, 2], f.signed_areas[2, 1])      # (M4), both evaluations
        @test abs(f.u_difference) <= c * eps() * kq * nU
        @test f.signed_areas[1, 1] >= f.signed_areas[2, 1]                          # the label rule
        @test f.label_margin == abs(f.signed_areas[1, 1] - f.signed_areas[2, 1])
        @test f.matrix == M && !(f.matrix === M)
    end
    @test n_frames == 200
    # The (M5) right-hand side is generally NOT one on a coupled map, so
    # (1 + alpha^2) / beta would be wrong: at least one plane of one mode of
    # the first map has kappa^2 away from one by more than the tolerance.
    f1 = determined_value(_eig4d(_EIG4D_MAPS[1]).frame)
    @test any(abs(f1.signed_areas[j, a]^2 - 1) > 1e-3 for j in 1:2, a in 1:2)
end
@testset "4D eigenmodes: closed-form (E10)-(E14) agrees with the eigenvector route and its guards fire" begin
    S4 = Octopus._symplectic_form(4)
    # Agreement tolerance: the difference of two routes carries either
    # route's error. The closed-form arm kc = max(1, ||M||^2) max(1, ||U||^2)
    # / |tau_1 - tau_2| is the roundoff of M + M^-1 - tau_k I over the (E11)
    # denominator; the eigenvector arm is the chord kq ||U||_F^2 of the
    # previous testset; kcf = kq ||U||^2 + kc. (E12) divides by sin mu_j, so
    # the tune carries kcf / min |sin mu_j|, and G_j and everything derived
    # from it (the (E14) vector, its (E3) residual, the PSD margin) carry
    # kcf / min sin^2 because sin mu = sqrt(1 - tau^2/4) has
    # d sin ~ d tau / (2 sin) (theory 4.4: ill conditioned near sin mu = 0).
    # c = 64 is at least ten times the largest required c of the
    # measurement.
    c = 64
    n_checked = 0
    n_labels_clear = 0
    # The agreement checks for one frame `f` of the map `M` and its determined
    # check `k`; run on the 200 maps and on the two label-tie fixtures below.
    # Returns whether both label margins were clear of the kappa tolerance.
    function check_agreement(M, f, k)
        cf = k.closed_form
        root = abs(cf.traces[1] - cf.traces[2])
        nU = norm(f.normalizer)^2
        kq = max(1, opnorm(M)) * opnorm(f.normalizer)^2 / _eig4d(M).spectrum.gap
        # kc: the roundoff of M + M^-1 (eps ||M||^2) plus that of tau_k itself,
        # eps ||M||^2 / (2 root) from the square root of the radicand, over
        # the (E11) denominator root.
        kc = max(1, norm(M)^2) * max(1, nU) * (1 + 1 / (2 * root)) / root
        kcf = kq * nU + kc
        smin = minimum(abs.(cf.sines))
        # Modes are matched by the eigenvalue trace (a class invariant), never
        # by the label rule: at a label tie each route keeps its own given
        # order. The permutation and both margins are reported; recomputed here.
        t = (2cos(f.tunes[1]), 2cos(f.tunes[2]))
        p = abs(cf.traces[1] - t[1]) + abs(cf.traces[2] - t[2]) <= abs(cf.traces[2] - t[1]) + abs(cf.traces[1] - t[2]) ? (1, 2) : (2, 1)
        @test k.mode_permutation == p
        @test k.label_margins == (f.label_margin, cf.label_margin)
        # Each reported difference IS its recomputation over the matched modes
        # (a check that reports zero without computing it would show here).
        @test k.tune_difference == maximum(abs(cf.tunes[p[j]] - f.tunes[j]) for j in 1:2)
        @test k.projector_difference == maximum(norm(cf.projectors[p[j]] - f.projectors[j]) for j in 1:2)
        @test k.covariance_difference == maximum(norm(cf.covariances[p[j]] - f.covariances[j]) for j in 1:2)
        @test k.outer_product_difference == maximum(norm(cf.vectors[p[j]] * cf.vectors[p[j]]' - f.vectors[j] * f.vectors[j]') for j in 1:2)
        @test k.signed_area_difference == maximum(abs.(cf.signed_areas[[p[1], p[2]], :] - f.signed_areas))
        @test k.projector_difference <= c * eps() * kcf
        @test k.covariance_difference <= c * eps() * kcf / smin^2
        @test k.outer_product_difference <= c * eps() * kcf / smin^2
        @test k.signed_area_difference <= c * eps() * kcf
        @test k.tune_difference <= c * eps() * kcf / smin
        # The closed form's reconstruction residual is the (I1) form on the
        # (E6) normalizer of its (E14) vectors (the field IS that residual; the
        # (E14) sum itself is an identity of (E11)/(E12) and is not reported).
        # U_cf carries the (E14) vectors' kcf / sin^2, as their (E3) residual.
        @test cf.normalizer == hcat(real(cf.vectors[1]), -imag(cf.vectors[1]), real(cf.vectors[2]), -imag(cf.vectors[2]))
        @test cf.reconstruction_residual == Octopus._invariance_residual(M, cf.normalizer, _eig4d_blockdiag(_eig4d_R(cf.tunes[1]), _eig4d_R(cf.tunes[2])))
        @test cf.reconstruction_residual.normalized <= c * eps() * kcf / smin^2
        @test cf.reconstruction_residual.raw >= cf.reconstruction_residual.normalized
        @test cf.projector_residuals.idempotent <= c * eps() * kcf
        @test cf.projector_residuals.complete <= c * eps() * kcf
        @test cf.projector_residuals.disjoint <= c * eps() * kcf
        for j in 1:2
            @test abs(cf.traces[j] - 2 * cos(cf.tunes[j])) <= c * eps() * kc
            @test abs(cf.sines[j] - sin(cf.tunes[j])) <= 64 * eps()
            @test cf.covariance_min_eigenvalues[j] >= -c * eps() * kcf / smin^2  # the sign choice gave a PSD G_j
            @test cf.normalization_residuals[j] <= c * eps() * kcf / smin^2       # (E3) on the (E14) vector
            b = cf.pivots[j]
            @test imag(cf.vectors[j][b]) == 0 && real(cf.vectors[j][b]) > 0     # pivot real positive
            @test b == argmax(diag(cf.covariances[j]))
        end
        # (E10) is the eigenvalue-trace pair: {tau_1, tau_2} = {2 cos mu_j} of the frame
        @test maximum(abs.(sort(collect(cf.traces)) .- sort([2cos(f.tunes[1]), 2cos(f.tunes[2])]))) <= c * eps() * kc
        # When both label margins are clear of the kappa tolerance, the label
        # rule (mode 1 = larger kappa_jx, on both routes) and the trace
        # matching agree; at a tie the matching alone decides.
        clear = min(k.label_margins...) > 2 * c * eps() * kcf
        clear && @test k.mode_permutation == (1, 2)
        return clear
    end
    for M in _EIG4D_MAPS
        f = determined_value(_eig4d(M).frame)
        chk = _eig4d_cf(f)
        @test is_determined(chk)
        is_determined(chk) || continue
        n_checked += 1
        n_labels_clear += check_agreement(M, f, determined_value(chk))
    end
    @test n_checked == 200
    @test n_labels_clear == 200          # every manufactured map has clear labels; the tie branch is exercised below
    # Label ties (u = 1/2, det R = 1): kappa_1x = kappa_2x exactly, so both
    # routes' label margins are at roundoff and each keeps its own given order
    # (eigensolver order in the frame, (tau_+, tau_-) in the closed form). A
    # comparison of mode j with mode j by label is O(1) whenever those orders
    # differ (the stage 2 review saw tune_difference 2.07 on the first fixture);
    # the trace-matched check stays at c eps kappa. Fixtures: the det R = 1
    # (r1..r4) of the design's benchmark 12.2-2 row through V_1(R) (T2), and a
    # 45-degree roll of an uncoupled cell (det R = tan^2 45 = 1).
    Rtie = [0.8 0.3; -0.6 1.025]
    @test det(Rtie) == 1.0
    Vtie = Octopus._edwards_teng_V(1, Rtie)
    Mtie = Vtie * _eig4d_blockdiag(Octopus._twiss_block(2.3, 0.4, 2pi * 0.28), Octopus._twiss_block(1.7, -0.6, 2pi * 0.61)) * Octopus._symplectic_inverse(Vtie)
    th = pi / 4
    Wroll = [cos(th) * Matrix(1.0I, 2, 2) sin(th) * Matrix(1.0I, 2, 2); -sin(th) * Matrix(1.0I, 2, 2) cos(th) * Matrix(1.0I, 2, 2)]
    Mroll = Wroll * _eig4d_blockdiag(Octopus._twiss_block(2.0, 0.3, 2pi * 0.7), Octopus._twiss_block(1.5, -0.4, 2pi * 0.31)) * transpose(Wroll)
    n_tie_clear = 0
    for Mt in (Mtie, Mroll)
        ft = determined_value(_eig4d(Mt).frame)
        kt = determined_value(_eig4d_cf(ft))
        nUt = norm(ft.normalizer)^2
        @test abs(ft.signed_areas[1, 1] - 0.5) <= 64 * eps() * nUt            # u = 1/2: the tie is exact in the data
        @test maximum(kt.label_margins) <= 64 * eps() * nUt                    # both routes' margins at roundoff
        n_tie_clear += check_agreement(Mt, ft, kt)
    end
    @test n_tie_clear == 0                # neither tie fixture had clear labels: the matching, not the label, carried the check
    # Tunes above one half survive: the rotation fixture's mode 1 has Q = 0.7,
    # so sin mu_1 < 0 and the (E12) sign choice must NOT impose sin > 0.
    Mrot = _eig4d_blockdiag(_eig4d_R(2pi * 0.7), _eig4d_R(2pi * 0.31))
    frot = determined_value(_eig4d(Mrot).frame)
    krot = determined_value(_eig4d_cf(frot)).closed_form
    @test krot.sines[1] < 0 && abs(krot.tunes[1] / (2pi) - 0.7) <= 64 * eps()
    @test abs(krot.tunes[2] / (2pi) - 0.31) <= 64 * eps()
    # Guards. Equal pairs R(a) (+) R(a) and the conjugate coincidence
    # R(a) (+) R(-a) both have coincident traces: :singular_coefficient
    # (the (E11) denominator), the reason this stage chose for the
    # coincident-trace exclusion of theory 3.4.
    for Meq in (_eig4d_blockdiag(_eig4d_R(0.9), _eig4d_R(0.9)), _eig4d_blockdiag(_eig4d_R(0.9), _eig4d_R(-0.9)))
        cfe = Octopus._closed_form_eigenmodes_4d(Meq; min_trace_gap=_EIG4D_TRACE_GAP, stability_atol=_EIG4D_CF_STAB)
        @test !is_determined(cfe) && cfe.reason === :singular_coefficient
        @test_throws UndeterminedQuantityError determined_value(cfe)
    end
    # A split of 1e-7 in the angle gives |tau_+ - tau_-| ~ 1.6e-7 > 1e-8: the
    # closed form is available; with min_trace_gap = 1e-6 it is not. The
    # threshold is read.
    Mnear = _eig4d_blockdiag(_eig4d_R(0.9), _eig4d_R(0.9 + 1e-7))
    @test is_determined(Octopus._closed_form_eigenmodes_4d(Mnear; min_trace_gap=_EIG4D_TRACE_GAP, stability_atol=_EIG4D_CF_STAB))
    @test Octopus._closed_form_eigenmodes_4d(Mnear; min_trace_gap=1e-6, stability_atol=_EIG4D_CF_STAB).reason === :singular_coefficient
    # Hyperbolic mode: diag(2, 1/2, R(1.2)) has tau_+ = 2.5.
    Mhyp = _eig4d_blockdiag([2.0 0.0; 0.0 0.5], _eig4d_R(1.2))
    @test Octopus._closed_form_eigenmodes_4d(Mhyp; min_trace_gap=_EIG4D_TRACE_GAP, stability_atol=_EIG4D_CF_STAB).reason === :unstable_spectrum
    # Unit eigenvalue: I_2 (+) S_2 has tau = 2 EXACTLY (tr M = 2, tr M^2 = 0,
    # radicand 4). The fixture is exact on purpose: a trace excess delta from
    # roundoff maps to a unit-circle departure sqrt(delta) (~2e-8 for
    # I_2 (+) R(1.2)), the square-root sensitivity of a raw modulus test that
    # stage 3's Schur-block test replaces (design pipeline step 6).
    Mone = _eig4d_blockdiag(Matrix(1.0I, 2, 2), [0.0 1.0; -1.0 0.0])
    @test 2 * tr(Mone * Mone) - tr(Mone)^2 + 8 == 4.0
    @test Octopus._closed_form_eigenmodes_4d(Mone; min_trace_gap=_EIG4D_TRACE_GAP, stability_atol=_EIG4D_CF_STAB).reason === :unit_eigenvalue
    # Complex quartet: positions mapped by A = r R(theta), momenta by A^-T,
    # a symplectic map with eigenvalues r e^{+-i theta}, e^{+-i theta} / r,
    # whose (E10) radicand is negative.
    A = 1.5 * _eig4d_R(1.0); B = transpose(inv(A))
    Mq = zeros(4, 4)
    Mq[1, 1] = A[1, 1]; Mq[1, 3] = A[1, 2]; Mq[3, 1] = A[2, 1]; Mq[3, 3] = A[2, 2]
    Mq[2, 2] = B[1, 1]; Mq[2, 4] = B[1, 2]; Mq[4, 2] = B[2, 1]; Mq[4, 4] = B[2, 2]
    @test norm(transpose(Mq) * S4 * Mq - S4) <= 64 * eps() * norm(Mq)^2
    @test 2 * tr(Mq * Mq) - tr(Mq)^2 + 8 < -1
    @test Octopus._closed_form_eigenmodes_4d(Mq; min_trace_gap=_EIG4D_TRACE_GAP, stability_atol=_EIG4D_CF_STAB).reason === :unstable_spectrum
    @test _eig4d(Mq).frame.reason === :unstable_spectrum
    # Arguments are checked loudly.
    @test_throws ArgumentError Octopus._closed_form_eigenmodes_4d(zeros(3, 3); min_trace_gap=1e-8, stability_atol=1e-8)
    @test_throws ArgumentError Octopus._closed_form_eigenmodes_4d(Mrot; min_trace_gap=0.0, stability_atol=1e-8)
    @test_throws ArgumentError Octopus._closed_form_eigenmodes_4d(Mrot; min_trace_gap=1e-8, stability_atol=-1.0)
    @test_throws ArgumentError Octopus._closed_form_eigenmodes_4d([NaN 0 0 0; 0 1 0 0; 0 0 1 0; 0 0 0 1]; min_trace_gap=1e-8, stability_atol=1e-8)
end
@testset "4D eigenmodes: normal coordinates and actions (E9) agree and are invariant under the map" begin
    # kappa: J is quadratic in U^-1 r, and ||U^-1||_F = ||U||_F for a
    # symplectic U, so ||U||^2 ||r||^2; the invariance check adds
    # max(1, ||M||)^2 for the point M r. c = 64 covers the measured need
    # tenfold.
    c = 64
    S4 = Octopus._symplectic_form(4)
    rng = Xoshiro(20260911 + 1)
    for (i, M) in enumerate(_EIG4D_MAPS[1:50])
        f = determined_value(_eig4d(M).frame)
        nU = norm(f.normalizer)^2
        for _ in 1:3
            r = randn(rng, 4)
            xi = Octopus._normal_coordinates(f.normalizer, r)
            @test norm(f.normalizer * xi - r) <= c * eps() * nU * norm(r)       # xi = U^-1 r
            J = Octopus._mode_actions(f, r)
            @test J.from_normal_coordinates == ((xi[1]^2 + xi[2]^2) / 2, (xi[3]^2 + xi[4]^2) / 2)
            @test J.from_vectors == (abs2(dot(f.vectors[1], S4 * r)) / 2, abs2(dot(f.vectors[2], S4 * r)) / 2)   # the second (E9) evaluation IS its formula, not a copy of the first
            @test maximum(abs.(J.from_normal_coordinates .- J.from_vectors)) <= c * eps() * nU * norm(r)^2
            JM = Octopus._mode_actions(f, M * r)
            @test maximum(abs.(JM.from_normal_coordinates .- J.from_normal_coordinates)) <= c * eps() * nU * max(1, norm(M))^2 * norm(r)^2
            @test all(J.from_vectors .>= 0)
        end
    end
    # On the rotation fixture the normal coordinates are the coordinates up
    # to the eigenvector phase, so J_1 = (x^2 + px^2) / 2 exactly in form.
    Mrot = _eig4d_blockdiag(_eig4d_R(2pi * 0.7), _eig4d_R(2pi * 0.31))
    frot = determined_value(_eig4d(Mrot).frame)
    r = [0.3, -0.2, 0.1, 0.4]
    J = Octopus._mode_actions(frot, r)
    @test abs(J.from_vectors[1] - (0.3^2 + 0.2^2) / 2) <= 16 * eps()
    @test abs(J.from_vectors[2] - (0.1^2 + 0.4^2) / 2) <= 16 * eps()
    @test_throws ArgumentError Octopus._normal_coordinates(zeros(3, 3), r)
    @test_throws ArgumentError Octopus._normal_coordinates(frot.normalizer, [1.0, 2.0])
end
@testset "4D eigenmodes: the FODO cell of validation/lattice_cells.jl against its Courant-Snyder rule (benchmark 12.2-1)" begin
    # The cell rebuilt inline with the script's constants (kq = 1.6, nst 4,
    # integrator order 4), through `one_turn_matrix` on the tuple; the
    # transverse 4x4 block is taken. The SYMMETRIC cell (kd = -kf) has
    # exactly equal x and y traces, tr(F D Dq D) = tr(Dq D F D) by cyclicity,
    # so it is a degenerate cluster (theory Section 13.10 rolls exactly this
    # cell) and the generic route must refuse it; the accepted fixture is the
    # design's own detuning K_1D = -(1 + eps) at eps = 1e-3, its "resolved"
    # control. `twiss()` of the script (T15) is the reference rule.
    function eig4d_fodo4(kf, kd)
        qf = compile_runtime(QuadrupoleSpec(L=0.3, kn=(0.0, kf), nst=4, integrator_order=4))
        qd = compile_runtime(QuadrupoleSpec(L=0.3, kn=(0.0, kd), nst=4, integrator_order=4))
        dr = compile_runtime(DriftSpec(L=1.2))
        M6, prov = one_turn_matrix((qf, dr, qd, dr))
        @test prov.map_uncertainty == 0.0                       # complex step
        @test norm(M6[1:4, 5:6]) == 0 && norm(M6[5:6, 1:4]) == 0   # no bends: the block is symplectic on its own
        return M6[1:4, 1:4]
    end
    function eig4d_cs_rule(blk)   # validation/lattice_cells.jl `twiss(M)`, (T15), plus the (E5) branch of mu
        t = blk[1, 1] + blk[2, 2]
        smu = sign(blk[1, 2]) * sqrt(1 - (t / 2)^2)
        return (beta=blk[1, 2] / smu, alpha=(blk[1, 1] - blk[2, 2]) / (2smu),
                mu=mod(atan(smu, t / 2), 2pi))
    end
    kq = 1.6
    Mexact = eig4d_fodo4(kq, -kq)
    rex = _eig4d(Mexact)
    @test abs((Mexact[1, 1] + Mexact[2, 2]) - (Mexact[3, 3] + Mexact[4, 4])) <= 16 * eps() * norm(Mexact)
    @test rex.spectrum.gap <= 64 * eps()                            # measured 4.4e-16
    @test rex.frame.reason === :cluster_unresolved
    @test Octopus._closed_form_eigenmodes_4d(Mexact; min_trace_gap=_EIG4D_TRACE_GAP, stability_atol=_EIG4D_CF_STAB).reason === :singular_coefficient
    M4 = eig4d_fodo4(kq, -kq * (1 + 1e-3))
    @test norm(M4[1:2, 3:4]) == 0 && norm(M4[3:4, 1:2]) == 0        # uncoupled
    res = _eig4d(M4)
    @test is_determined(res.frame)
    f = determined_value(res.frame)
    # kappa: the eigenvector route carries the chord kq ||U||^2 (the
    # detuned cell's gap is 2.3e-3, so the amplifier is genuinely large) and
    # (T15) divides by sin mu; c = 64 covers the measured need tenfold.
    nU = norm(f.normalizer)^2
    kq = max(1, opnorm(M4)) * opnorm(f.normalizer)^2 / res.spectrum.gap
    for (a, blk) in ((1, M4[1:2, 1:2]), (2, M4[3:4, 3:4]))
        ref = eig4d_cs_rule(blk)
        tol = 64 * eps() * kq * nU / abs(sin(ref.mu))
        @test abs(f.beta[a, a] - ref.beta) <= tol
        @test abs(f.alpha[a, a] - ref.alpha) <= tol
        @test abs(f.gamma[a, a] - (1 + ref.alpha^2) / ref.beta) <= tol      # kappa = 1 here, so (M5) gives the CS gamma
        @test abs(f.tunes[a] - ref.mu) <= tol                              # mu = acos(tr/2) on the (E5) branch
        half_trace = (blk[1, 1] + blk[2, 2]) / 2
        @test abs(f.tunes[a] - (blk[1, 2] > 0 ? acos(half_trace) : 2pi - acos(half_trace))) <= tol
        # The other mode has no projection on this plane.
        b = 3 - a
        @test abs(f.beta[b, a]) <= 64 * eps() * nU
    end
    @test abs(f.signed_areas[1, 2]) <= 64 * eps() * nU      # kappa_1y = 0
    @test abs(f.signed_areas[2, 1]) <= 64 * eps() * nU      # kappa_2x = 0
    @test abs(f.u_difference) <= 64 * eps() * nU
    @test abs(f.signed_areas[1, 1] - 1) <= 64 * eps() * nU
    @test f.label_margin > 0.5
    @test res.spectrum.t14_holds
end
@testset "4D eigenmodes: clusters land diag(2, 1/2, R(1.2)) in :unstable_spectrum, equal pairs in :cluster_unresolved, R(a) (+) R(-a) in :indefinite_cluster" begin
    # The design's counterexample: symplectic, positive discriminant, one
    # hyperbolic mode. The decision is the clusters' Schur-block stability
    # test (dossier D5); (T14) itself fails only on |tau_+| = 2.5 > 2, which
    # is reported, not decided on.
    Mu = _eig4d_blockdiag([2.0 0.0; 0.0 0.5], _eig4d_R(1.2))
    ru = _eig4d(Mu)
    @test !is_determined(ru.frame) && ru.frame.reason === :unstable_spectrum
    @test ru.frame.reason in DETERMINATION_REASONS
    @test ru.clusters isa Octopus.ModeClusters && ru.clusters.degeneracy_status === :unstable
    @test any(c.classification === :unstable for c in ru.clusters.clusters)
    @test_throws UndeterminedQuantityError determined_value(ru.frame)
    err = nothing
    try
        determined_value(ru.frame)
    catch e
        err = e
    end
    @test err isa UndeterminedQuantityError && err.reason === :unstable_spectrum && err.status === :unavailable
    @test ru.spectrum.unit_circle_departure == 1.0
    @test ru.spectrum.discriminant_e10 > 0 && !ru.spectrum.t14_holds
    @test abs(real(ru.spectrum.traces[1]) - 2.5) <= 16 * eps()
    # Equal pairs R(a) (+) R(a): one DEFINITE cluster of two modes that the
    # chord cannot resolve (internal chord 2 at gap 0), :cluster_unresolved.
    # The conjugate coincidence R(a) (+) R(-a) has the same traces and gap 0
    # but OPPOSITE Krein signs: an INDEFINITE cluster, :indefinite_cluster
    # (theory 13.8; the frame never orients it into two definite modes).
    Me = _eig4d_blockdiag(_eig4d_R(0.9), _eig4d_R(0.9))
    re = _eig4d(Me)
    @test re.frame.reason === :cluster_unresolved
    @test length(re.clusters.clusters) == 1 && re.clusters.clusters[1].classification === :definite
    @test !re.clusters.clusters[1].resolved && re.clusters.degeneracy_status === :degenerate
    Mi = _eig4d_blockdiag(_eig4d_R(0.9), _eig4d_R(-0.9))
    ri = _eig4d(Mi)
    @test ri.frame.reason === :indefinite_cluster
    @test length(ri.clusters.clusters) == 1 && ri.clusters.clusters[1].classification === :indefinite
    @test sort(ri.clusters.clusters[1].krein_signs) == [-1, 1]
    for r in (re, ri)
        @test r.spectrum.gap <= 16 * eps()
        @test r.spectrum.unit_circle_departure <= 16 * eps()     # stable, only unresolved / indefinite
    end
    # rho_M0 and resolution_chord are READ (dossier D10-D11): a split of
    # 1e-7 is RESOLVED at the roundoff scale (chord q = 2 kappa rho / g of
    # order 5e-8 << 1e-4), unresolved with a declared uncertainty rho_M0 =
    # 1e-6 (q of order 20), and unresolved at resolution_chord = 1e-9.
    Mn = _eig4d_blockdiag(_eig4d_R(0.9), _eig4d_R(0.9 + 1e-7))
    rn = _eig4d(Mn)
    @test is_determined(rn.frame) && abs(rn.spectrum.gap - 1e-7) <= 1e-9
    @test rn.clusters.rho_M0 == _eig4d_rho(Mn) && rn.clusters.resolution_chord == Octopus._DEFAULT_RESOLUTION_CHORD
    @test all(c.classification === :definite && c.resolved for c in rn.clusters.clusters)
    @test Octopus._eigenmodes_4d(Mn; rho_M0=1e-6).frame.reason === :cluster_unresolved
    @test Octopus._eigenmodes_4d(Mn; rho_M0=1e-6).clusters.rho_M0 == 1e-6
    rc = Octopus._eigenmodes_4d(Mn; rho_M0=_eig4d_rho(Mn), resolution_chord=1e-9)
    @test rc.frame.reason === :cluster_unresolved && rc.clusters.resolution_chord == 1e-9
    # rho_M0 is READ by the stability test (D5): a real pair at 1 +- 1e-6
    # is unstable at the roundoff scale and a unit-eigenvalue class with a
    # declared rho_M0 = 1e-5 (the departure is inside the scale).
    Md = _eig4d_blockdiag([1 + 1e-6 0.0; 0.0 1 / (1 + 1e-6)], _eig4d_R(1.2))
    @test _eig4d(Md).frame.reason === :unstable_spectrum
    @test Octopus._eigenmodes_4d(Md; rho_M0=1e-5).frame.reason === :unit_eigenvalue
    # The R(1.2) cluster stays a resolved definite singleton beside the
    # off-circle pair either way.
    for r in (_eig4d(Md), Octopus._eigenmodes_4d(Md; rho_M0=1e-5))
        @test any(c.classification === :definite && c.resolved && length(c.half_members) == 1 for c in r.clusters.clusters)
    end
    # The identity and +-I_2 (+) R(1.2) are unit-eigenvalue classes, never unstable.
    for M in (Matrix(1.0I, 4, 4), _eig4d_blockdiag(Matrix(1.0I, 2, 2), _eig4d_R(1.2)), _eig4d_blockdiag(-Matrix(1.0I, 2, 2), _eig4d_R(1.2)))
        r = _eig4d(M)
        @test r.frame.reason === :unit_eigenvalue
        @test !any(c.classification === :unstable for c in r.clusters.clusters)
    end
    # Every reason this file can return is in the pinned vocabulary, the
    # spectrum report and the clusters are present in each case, and the
    # frame's reason is the D11 image of the deciding classification.
    reason_of = Dict(:unstable => :unstable_spectrum, :unit_eigenvalue => :unit_eigenvalue,
                     :indefinite => :indefinite_cluster, :unresolved => :unresolved_defective)
    for M in (Mu, Me, Mi, Mn, Md, Matrix(1.0I, 4, 4))
        r = _eig4d(M)
        @test r.frame.reason in DETERMINATION_REASONS
        @test r.spectrum isa Octopus.SpectrumReport4D && length(r.spectrum.eigenvalues) == 4
        @test r.spectrum.eigenvalues == r.clusters.eigenvalues
        @test all(c.classification in Octopus.CLUSTER_CLASSIFICATIONS for c in r.clusters.clusters)
        worst = r.clusters.degeneracy_status
        expected = worst === :all_resolved ? :none : worst === :degenerate ? :cluster_unresolved : reason_of[worst]
        @test r.frame.reason === expected
        @test !occursin("defective", r.frame.detail)
    end
    # Arguments: size and finiteness here; rho_M0 and the chord are
    # validated by _mode_clusters; rho_M0 has no default.
    Mok = _eig4d_blockdiag(_eig4d_R(0.7), _eig4d_R(0.31))
    @test_throws ArgumentError Octopus._eigenmodes_4d(zeros(3, 3); rho_M0=1e-12)
    @test_throws ArgumentError Octopus._eigenmodes_4d(zeros(6, 6); rho_M0=1e-12)
    @test_throws ArgumentError Octopus._eigenmodes_4d([Inf 0 0 0; 0 1 0 0; 0 0 1 0; 0 0 0 1]; rho_M0=1e-12)
    @test_throws ArgumentError Octopus._eigenmodes_4d(Mok; rho_M0=-1e-12)
    @test_throws ArgumentError Octopus._eigenmodes_4d(Mok; rho_M0=NaN)
    @test_throws ArgumentError Octopus._eigenmodes_4d(Mok; rho_M0=1e-12, resolution_chord=0.0)
    @test_throws ArgumentError Octopus._eigenmodes_4d(Mok; rho_M0=1e-12, resolution_chord=3.0)
    @test_throws UndefKeywordError Octopus._eigenmodes_4d(Mok)
    @test is_determined(Octopus._eigenmodes_4d(Mok; rho_M0=0.0).frame)          # zero is a legal declared uncertainty
    @test_throws ArgumentError Octopus._orient_eigenvector(ComplexF64[1, 0, 0, 0], Octopus._symplectic_form(4))  # neutral vector
    # Stage 2 exports nothing new and documents its types; `analyze` is stage 4b's
    # (the stage guard at the top of the analysis testsets pins it), not stage 2's.
    for n in (:NormalModeFrame4D, :Eigenmodes4D, :SpectrumReport4D, :ClosedFormEigenmodes4D, :ClosedFormCheck4D)
        @test isdefined(Octopus, n) && !(n in names(Octopus))
        @test !occursin("No documentation found", string(Base.Docs.doc(Base.Docs.Binding(Octopus, n))))
    end
    @test !hasfield(Octopus.SpectrumReport4D, :min_gap) && !hasfield(Octopus.SpectrumReport4D, :stability_atol)
    @test isdefined(Octopus, :analyze)   # was `!isdefined` while stage 2 claimed no analysis (integrator 4b, stale claim)
end
@testset "4D eigenmodes: scaling invariance through _reciprocal_scaling and _unscale_twiss on three scalings" begin
    # The frame of the scaled map C M C^-1 transformed back by the stage 1
    # table equals the frame of M: beta / a^2, alpha, gamma a^2 (the Twiss
    # row), kappa and tunes unchanged, P by C^-1 P~ C, G by C^-1 G~ C^-T.
    # kappa: the similarity amplifies roundoff by cond(C)^2, each frame's
    # eigenvector directions carry their chord kq (the larger of the two),
    # and the quantities are quadratic in U (the larger ||U||_F^2). c = 1000
    # as for stage 1's back-transformation rows: the measured need was 16.4
    # (the G row under :auto), so 64 would leave a ratio of 0.26 and 1000
    # buys the decade the design rule asks for.
    c = 1000
    n_rows = 0
    for M in _EIG4D_MAPS[1:20], sc in ((2.0, 0.5), (0.3, 4.0), :auto)
        f = determined_value(_eig4d(M).frame)
        rec = Octopus._reciprocal_scaling(M, sc)
        @test rec.mode === (sc === :auto ? :auto : :explicit)
        C = Matrix(Octopus._scaling_matrix(rec))
        Ms = Octopus._scale_map(rec, M)
        rs = _eig4d(Ms)
        fs = determined_value(rs.frame)
        kqM = max(1, opnorm(M)) * opnorm(f.normalizer)^2 / _eig4d(M).spectrum.gap
        kqS = max(1, opnorm(Ms)) * opnorm(fs.normalizer)^2 / rs.spectrum.gap
        ksc = cond(C)^2 * max(kqM, kqS) * max(norm(f.normalizer)^2, norm(fs.normalizer)^2)
        tol = c * eps() * ksc
        for j in 1:2, a in 1:2
            b, al, g = Octopus._unscale_twiss(rec, a, fs.beta[j, a], fs.alpha[j, a], fs.gamma[j, a])
            @test abs(b - f.beta[j, a]) <= tol
            @test abs(al - f.alpha[j, a]) <= tol
            @test abs(g - f.gamma[j, a]) <= tol
            @test abs(fs.signed_areas[j, a] - f.signed_areas[j, a]) <= tol      # kappa unchanged
        end
        @test maximum(abs.(fs.tunes .- f.tunes)) <= tol                            # tunes unchanged
        for j in 1:2
            @test norm(Octopus._unscale_projector(rec, fs.projectors[j]) - f.projectors[j]) <= tol
            @test norm(Octopus._unscale_covariance(rec, fs.covariances[j]) - f.covariances[j]) <= tol
        end
        # The scaled Twiss values themselves DO move (unless C = I), so the
        # rows above are not trivially satisfied.
        if sc !== :auto
            @test abs(fs.beta[1, 1] - f.beta[1, 1]) > 1e-6 * f.beta[1, 1]
        end
        n_rows += 1
    end
    @test n_rows == 60
end
# Twiss analysis stage 2, Part B: Mais-Ripken and Edwards-Teng
# (src/analysis/coupled_parameterizations.jl). Placed right after the stage 2
# Part A testsets. Uses only the file-level `using Test, Octopus,
# LinearAlgebra, Random`; no lane gate, no test-only dependency. Every
# tolerance is stated as c * eps * kappa with c justified beside it; the
# measured ratios behind the constants (probe measure_param.jl) are recorded
# in the campaign history file docs/history/twiss_dispersion_analysis_history.md
# (stage 2 record). The guard values below are TEST choices.
#
# Injected defects, each shown red on 2026-09-11 (script-mode harness on a
# patched copy of src/; the unpatched control is green; per-injection fail
# counts in the stage 2 record):
#   b01 kappa:        (M1) signed area with Re instead of Im
#   b02 phase floor:  the (M6) zero-projection guard inverted
#   b03 B10 sign:     R = +U_y U_x^{-1} (the minus of (B10) dropped)
#   b04 admissible:   admissibility from sign(det R) > -1 alone (weight ignored)
#   b05 T9 branch:    the form-2 denominator D + s sqrt(Delta) (same as form 1)
#   b06 B11 weight:   form 2 of (B11) divided by 1 - u instead of u
#   b07 M8 sign:      the -sin nu_1 entry of (M8) with a plus
#   b08 M16:          the u(1 - u) term of (M16) dropped
#   b09 T15 branch:   sin mu forced positive in _twiss_from_block
#   b10 trace guard:  the map-route coincident-trace guard reduced to sqrt(Delta) < 0
#   b11 guard weight: area_weight = NaN restored on the map route's guard path (2 fails)
#   b12 tunes check:  the Real test of _check_tunes dropped (a String pair gives a MethodError; 2 fails)
#   b13 thin kwargs:  kwargs... restored on _edwards_teng_from_map(frame), a caller mode_traces wins silently (1 fail)
#   b14 T5 provenance: the normalizer route ignored M4 and measured its own (E8) rebuild (373 fails)
#   b15 T5 provenance: the direct route ignored M4 and measured its own (E14) rebuild (373 fails)

const _PB_TRACE_GAP = 1e-8           # map-route coincident-trace guard (test choice)
_pb_R(mu) = Octopus._rotation2(mu)
_pb_blockdiag(A, B) = [A zeros(2, 2); zeros(2, 2) B]
const _PB_S4 = Octopus._symplectic_form(4)
_pb_val(d) = determined_value(d)
# The eigen frame these testsets need comes from Part A's constructor
# (`_eigenmodes_4d`, eigenmodes_4d.jl): the oriented (E3)/(E4) vectors, the
# tunes (E5), U_4 (E6), and the conjugate-class eigenvalue gap g of the
# spectrum report (the design's chord divisor for the tolerances). The frame's
# labels are mode 1 = the larger x-area kappa_jx; when `expected` tunes are
# given the two modes are returned in the order closest to them (the coupled
# construction and the scaling rows label by the constructing tunes), which
# only reorders the returned tuples: the frame itself is returned unchanged
# as `frame` for the thin methods on it. Loud when the frame is unavailable.
_pb_rho(M) = _eig4d_rho(M)   # Part A's helper: one derivation of rho_M0 for the whole Twiss test region
function _pb_frame(M; expected=nothing)
    res = Octopus._eigenmodes_4d(M; rho_M0=_pb_rho(M))
    fr = determined_value(res.frame)
    us = collect(fr.vectors); mus = collect(fr.tunes); rhos = collect(fr.eigenvalues)
    if expected !== nothing
        d = [abs(mod(mus[i] - expected[j] + pi, 2pi) - pi) for i in 1:2, j in 1:2]
        if d[1, 1] + d[2, 2] > d[1, 2] + d[2, 1]
            us = reverse(us); mus = reverse(mus); rhos = reverse(rhos)
        end
    end
    return (u1=us[1], u2=us[2], U=Octopus._vectors_to_normalizer(us...), tunes=(mus[1], mus[2]),
            eigenvalues=(rhos[1], rhos[2]), gap=res.spectrum.gap, frame=fr)
end
# The 200 manufactured stable 4x4 maps of the design's verification plan
# (seed 20260911), shared by the testsets below; the same seed and count as
# Part A, so the two files see the same fixtures.
const _PB_MAPS = let rng = Xoshiro(20260911)
    [Octopus._manufactured_symplectic_map(rng, 4; stable=true).M for _ in 1:200]
end
# 200 manufactured NORMALIZERS: any real symplectic 4x4 matrix is a valid (E6)
# normalizer of the map U diag(R(mu_1), R(mu_2)) U^{-1}; tunes drawn in (0, 2 pi).
const _PB_NORMALIZERS = let rng = Xoshiro(20260912)
    [(U=Octopus._manufactured_symplectic_map(rng, 4).M, tunes=(2pi * rand(rng), 2pi * rand(rng))) for _ in 1:200]
end
@testset "Mais-Ripken: (M1)-(M8) on 200 manufactured normalizers, zero projections, loud input" begin
    # Tolerances c eps kappa: every (M1)-(M5) identity is quadratic in the
    # entries of U (kappa = ||U||_F^2); the (M8) rebuild is linear in U with
    # divisions by sqrt(beta_ja) (kappa = ||U||_F^2 / min beta); the (M7)
    # rephasing multiplies by a unit complex number (kappa = ||u||). c = 64:
    # ten times the largest measured requirement (stage 2 record).
    c = 64
    for (U, mu) in _PB_NORMALIZERS
        nU = norm(U)^2
        mr = Octopus._mais_ripken(U)
        @test mr isa Octopus.MaisRipkenSet
        for j in 1:2
            @test abs(mr.kappa_row_sums[j] - 1) <= c * eps() * nU                  # (M2)
            @test abs(mr.kappa_column_sums[j] - 1) <= c * eps() * nU               # (M3)
            @test mr.kappa_row_sums[j] == mr.kappa[j, 1] + mr.kappa[j, 2]
            @test mr.kappa_column_sums[j] == mr.kappa[1, j] + mr.kappa[2, j]
            for a in 1:2
                @test abs(mr.m5_residuals[j, a]) <= c * eps() * nU^2               # (M5), quartic
                @test mr.beta[j, a] >= 0 && mr.gamma[j, a] >= 0
                @test abs(mr.kappa[j, a]) <= sqrt(mr.beta[j, a] * mr.gamma[j, a]) * (1 + c * eps())   # |Im(q* p)| <= |q||p|
            end
        end
        @test mr.u == mr.u_from_mode1 == mr.kappa[1, 2]                              # (M4) first evaluation
        @test mr.u_from_mode2 == mr.kappa[2, 1]                                      # (M4) second evaluation
        @test abs(mr.u_difference) <= c * eps() * nU
        @test mr.u_difference == mr.u_from_mode1 - mr.u_from_mode2
        # (M6): both position projections are nonzero almost surely here.
        @test mr.phase_valid == (true, true)
        for j in 1:2
            p = _pb_val(mr.phases[j])
            @test abs(p.cos^2 + p.sin^2 - 1) <= c * eps() * nU                         # normalized pair
        end
        # (M7) convention: u_1x > 0 and u_2y > 0 real after the rephasing, (M1) unchanged.
        v1, v2 = mr.vectors
        @test real(v1[1]) > 0 && abs(imag(v1[1])) <= c * eps() * norm(v1)
        @test real(v2[3]) > 0 && abs(imag(v2[3])) <= c * eps() * norm(v2)
        mr2 = Octopus._mais_ripken(v1, v2)
        @test mr2.beta == mr.beta || norm(mr2.beta - mr.beta) <= c * eps() * nU
        @test norm(mr2.kappa - mr.kappa) <= c * eps() * nU
        # The two entry forms agree exactly: U -> vectors -> set is the U method.
        u1, u2 = Octopus._normalizer_to_vectors(U)
        @test Octopus._mais_ripken(u1, u2).kappa == mr.kappa
        @test Octopus._vectors_to_normalizer(u1, u2) == U
        # (M8): the complete set rebuilds the normalizer of the REPHASED vectors,
        # which is symplectic and reconstructs the same map.
        W = Octopus._mais_ripken_normalizer(mr)
        @test is_determined(W)
        U8 = _pb_val(W)
        @test norm(U8 - Octopus._vectors_to_normalizer(v1, v2)) <= c * eps() * nU / minimum(mr.beta)
        @test norm(transpose(U8) * _PB_S4 * U8 - _PB_S4) <= c * eps() * nU^2 / minimum(mr.beta)
        Rb = _pb_blockdiag(_pb_R(mu[1]), _pb_R(mu[2]))
        M = U * Rb * Octopus._symplectic_inverse(U)
        @test Octopus._invariance_residual(M, U8, Rb).normalized <= c * eps() * max(1, norm(M)) * nU / minimum(mr.beta)
        # Plain-argument (M8) equals the set method.
        @test Octopus._mais_ripken_normalizer(mr.beta, mr.alpha, mr.u, _pb_val(mr.phases[1]), _pb_val(mr.phases[2])) == U8
        @test mr.projection_rtol == 64 * eps()
    end
    # Zero projections: the identity normalizer (exactly uncoupled) has both
    # secondary projections zero; every phase-independent quantity is unique.
    mr0 = Octopus._mais_ripken(Matrix(1.0I, 4, 4))
    @test mr0.phase_valid == (false, false)
    @test mr0.phases[1].reason === :zero_projection && mr0.phases[2].reason === :zero_projection
    @test_throws UndeterminedQuantityError determined_value(mr0.phases[1])
    @test mr0.kappa == [1.0 0.0; 0.0 1.0] && mr0.beta == [1.0 0.0; 0.0 1.0] && mr0.u == 0.0
    @test Octopus._mais_ripken_normalizer(mr0).reason === :zero_projection
    @test mr0.vectors == Octopus._normalizer_to_vectors(Matrix(1.0I, 4, 4))     # no rephasing of an already real primary
    # One mode with a zero PRIMARY projection (u_1x = 0): labels swapped on the identity.
    u1s, u2s = Octopus._normalizer_to_vectors(Matrix(1.0I, 4, 4))
    mrs = Octopus._mais_ripken(u2s, u1s)
    @test mrs.phase_valid == (false, false) && mrs.u == 1.0 && mrs.kappa == [0.0 1.0; 1.0 0.0]
    @test mrs.vectors == (u2s, u1s)                                            # kept unchanged, not rephased
    # Rank-one coupling: mode 1 loses its y projection while mode 2 keeps its x projection.
    Ur = Octopus._edwards_teng_normalizer(1, [0.0 0.0; 0.0 0.4], 2.0, 0.3, 1.5, -0.2)
    mrr = Octopus._mais_ripken(Ur)
    @test mrr.phase_valid == (false, true) && mrr.phases[1].reason === :zero_projection
    @test abs(mrr.u) <= 64 * eps() && mrr.beta[1, 2] == 0.0 && mrr.beta[2, 1] > 0
    @test Octopus._mais_ripken_normalizer(mrr).reason === :zero_projection
    # The floor is scale-aware: a tiny but genuine projection passes at rtol 0.
    @test Octopus._mais_ripken(Ur; projection_rtol=0.0).phase_valid == (false, true)
    # Loud input.
    @test_throws ArgumentError Octopus._mais_ripken(zeros(3), zeros(4))
    @test_throws ArgumentError Octopus._mais_ripken([NaN, 0, 0, 0] .+ 0im, zeros(4))
    @test_throws ArgumentError Octopus._mais_ripken(zeros(3, 3))
    @test_throws ArgumentError Octopus._mais_ripken(Matrix(1.0I, 4, 4); projection_rtol=-1.0)
    @test_throws ArgumentError Octopus._mais_ripken_normalizer(zeros(2, 2), zeros(2, 2), 0.0, (cos=1.0, sin=0.0), (cos=1.0, sin=0.0))
    @test_throws ArgumentError Octopus._normalizer_to_vectors(zeros(4, 3))
end
@testset "Mais-Ripken: the (M7) rephasing is the frame's one phase convention, floor included (F-193)" begin
    # Theory 6.2's position convention (u_1x > 0, u_2y > 0 real) was implemented twice: `_rephase_mode` for the
    # frame (floor `_PHASE_REFERENCE_FLOOR = sqrt(eps)` relative; below it the (E14) pivot, the largest component,
    # fixes the phase) and `_mais_ripken`'s own (M7) multiplier on the primary component down to `64 eps ||u||`, so
    # between the two floors `MaisRipkenSet.vectors` and `NormalModeFrame4D.vectors` were two conventions for one
    # quantity, differing by an O(1) phase (2026-10-18 audit, F-193 = U23-3). One function now: `_mais_ripken`
    # rephases through `_rephase_mode`, and `projection_rtol` decides the (M6) phase flags alone.
    # (i) a primary component between the two floors: 1e-10 ||u|| relative
    u1 = ComplexF64[1e-10 * exp(0.7im), -im, 1.0 + 0.2im, -0.3im]
    u2 = ComplexF64[0.4, 0.1im, 1.0 + 0.5im, -im]
    @test 64 * eps() * norm(u1) < abs(u1[1]) < Octopus._PHASE_REFERENCE_FLOOR * norm(u1)
    mr = Octopus._mais_ripken(u1, u2)
    @test mr.vectors[1] == Octopus._rephase_mode(u1, 1)          # bitwise: the same function on the same input
    @test mr.vectors[2] == Octopus._rephase_mode(u2, 3)
    v1 = mr.vectors[1]; piv = argmax(abs.(v1))
    # the pivot, not the tiny primary, is made real and positive (to the roundoff of the unit multiplier: the
    # multiplier conj(ref) / |ref| is formed first, so the pivot's imaginary part is a rounding residue, not 0)
    @test piv != 1 && real(v1[piv]) > 0 && abs(imag(v1[piv])) <= 8 * eps() * norm(v1)
    @test abs(abs(v1[1]) - abs(u1[1])) <= 4 * eps() * abs(u1[1])  # a unit multiplier: moduli unchanged
    # (M1) is phase-independent: the set of the rephased vectors is the set of the inputs to roundoff
    mr2 = Octopus._mais_ripken(mr.vectors...)
    nU = norm(u1)^2 + norm(u2)^2
    @test norm(mr2.beta - mr.beta) <= 64 * eps() * nU && norm(mr2.alpha - mr.alpha) <= 64 * eps() * nU && norm(mr2.kappa - mr.kappa) <= 64 * eps() * nU
    # (ii) above both floors: the set of a frame carries the frame's own vectors (one convention, applied twice,
    # moves a component by the roundoff of a unit multiplier at most; measured 2 eps ||u|| on these maps)
    for M in _PB_MAPS[1:20]
        fr = _pb_frame(M).frame
        mrf = Octopus._mais_ripken(fr)
        for j in 1:2
            @test norm(mrf.vectors[j] - fr.vectors[j]) <= 8 * eps() * norm(fr.vectors[j])
            @test mrf.vectors[j] == Octopus._rephase_mode(fr.vectors[j], j == 1 ? 1 : 3)
        end
    end
    # (iii) the zero-projection limit of the existing pins is unchanged: an exactly real primary is kept
    mr0 = Octopus._mais_ripken(Matrix(1.0I, 4, 4))
    @test mr0.vectors == Octopus._normalizer_to_vectors(Matrix(1.0I, 4, 4))
end
@testset "Mais-Ripken covariance: (M9)-(M16) agree, close under the map, and refuse a zero projection" begin
    # kappa: Sigma is quadratic in U and linear in the emittances (||U||_F^2
    # max eps); (M12)-(M16) divide by sqrt(beta beta), so their kappa carries
    # 1 / min beta_ja; closure M Sigma M' - Sigma is quadratic in M on top.
    c = 64
    for (U, mu) in _PB_NORMALIZERS[1:100]
        e = (1.3, 0.4)
        nU = norm(U)^2; ne = maximum(e)
        S9 = Octopus._matched_covariance_4d(U, e)
        u1, u2 = Octopus._normalizer_to_vectors(U)
        S9v = Octopus._matched_covariance_4d(u1, u2, e)
        @test norm(S9 - S9v) <= c * eps() * nU * ne                              # both (M9) expressions
        @test norm(S9 - transpose(S9)) <= c * eps() * nU * ne
        @test S9 == U * Diagonal([e[1], e[1], e[2], e[2]]) * transpose(U)        # the field IS (M9)
        P1, G1 = Octopus._mode_projector_covariance(u1)
        P2, G2 = Octopus._mode_projector_covariance(u2)
        @test norm(S9v - (e[1] * G1 + e[2] * G2)) <= c * eps() * nU * ne          # sum eps_j G_j
        mr = Octopus._mais_ripken(U)
        S12 = Octopus._mais_ripken_covariance(mr, e)
        @test is_determined(S12)
        @test norm(_pb_val(S12) - S9) <= c * eps() * nU * ne / minimum(mr.beta)  # (M10)-(M16) entrywise
        @test maximum(abs, Octopus._mais_ripken_gamma_identities(mr)) <= c * eps() * nU / minimum(mr.beta)   # (M13)
        # Closure under the map (a matched ensemble stays matched).
        Rb = _pb_blockdiag(_pb_R(mu[1]), _pb_R(mu[2]))
        M = U * Rb * Octopus._symplectic_inverse(U)
        @test norm(M * S9 * transpose(M) - S9) <= c * eps() * nU * ne * max(1, norm(M))^2
        # (M10): the diagonal entries are emittance-weighted projected betas.
        @test abs(S9[1, 1] - (e[1] * mr.beta[1, 1] + e[2] * mr.beta[2, 1])) <= c * eps() * nU * ne
        @test abs(S9[3, 3] - (e[1] * mr.beta[1, 2] + e[2] * mr.beta[2, 2])) <= c * eps() * nU * ne
        # (M11) through the phases.
        p1, p2 = _pb_val(mr.phases[1]), _pb_val(mr.phases[2])
        Sxy = e[1] * sqrt(mr.beta[1, 1] * mr.beta[1, 2]) * p1.cos + e[2] * sqrt(mr.beta[2, 1] * mr.beta[2, 2]) * p2.cos
        @test abs(S9[1, 3] - Sxy) <= c * eps() * nU * ne
        # Emittance linearity: zero emittance in mode 2 leaves eps_1 G_1.
        @test norm(Octopus._matched_covariance_4d(U, (e[1], 0.0)) - e[1] * G1) <= c * eps() * nU * ne
    end
    # Zero projection: (M9) is finite, (M12) has no chart.
    mr0 = Octopus._mais_ripken(Matrix(1.0I, 4, 4))
    @test Octopus._matched_covariance_4d(Matrix(1.0I, 4, 4), (1.0, 2.0)) == Diagonal([1.0, 1.0, 2.0, 2.0])
    @test Octopus._mais_ripken_covariance(mr0, (1.0, 2.0)).reason === :zero_projection
    @test Octopus._mais_ripken_gamma_identities(mr0) == [0.0 Inf; Inf 0.0]
    # Loud input.
    @test_throws ArgumentError Octopus._matched_covariance_4d(Matrix(1.0I, 4, 4), (1.0,))
    @test_throws ArgumentError Octopus._matched_covariance_4d(Matrix(1.0I, 4, 4), (1.0, -1.0))
    @test_throws ArgumentError Octopus._matched_covariance_4d(Matrix(1.0I, 4, 4), (1.0, NaN))
    @test_throws ArgumentError Octopus._matched_covariance_4d(zeros(3, 3), (1.0, 1.0))
    @test_throws ArgumentError Octopus._mais_ripken_covariance(mr0, (1.0, 2.0, 3.0))
end
@testset "Edwards-Teng: normalizer (B10), map (T9) and direct (B11) routes agree on 200 maps; every reconstruction returns M; the 7.5 round trips" begin
    # Tolerances c eps kappa. Quantities computed from the SAME frame
    # (normalizer vs direct) differ by route arithmetic only: kappa_R =
    # ||U||_F^2 / |w| (the (B10) solve divides the block by its determinant w).
    # The map route never sees the frame, so its comparison carries the
    # eigenvector chord kq = max(1, ||M||_2) ||U||_2^2 / g of Part A on top,
    # and (T15) divides by sin mu_j (kappa_T = 1 / min |sin mu_j|). c = 64:
    # ten times the largest measured requirement (stage 2 record).
    c = 64
    n_both = 0
    for M in _PB_MAPS
        f = _pb_frame(M)
        U = f.U; mu = f.tunes
        nU = norm(U)^2; nM = max(1, norm(M))
        kq = max(1, opnorm(M)) * opnorm(U)^2 / f.gap
        kT = 1 / minimum(abs.(sin.(mu)))
        etn = Octopus._edwards_teng_from_normalizer(U, mu; M4=M)
        etd = Octopus._edwards_teng_direct(f.u1, f.u2; tunes=mu, M4=M)
        etm = Octopus._edwards_teng_from_map(M; min_trace_gap=_PB_TRACE_GAP, mode_traces=(2cos(mu[1]), 2cos(mu[2])))
        @test (etn.route, etd.route, etm.route) == (:normalizer, :direct, :map)
        @test _pb_val(etn.u) == _pb_val(etd.u)                                  # both read kappa_1y of mode 1
        # The thin methods on Part A's frame unpack it into exactly these plain
        # calls (same vectors, normalizer, tunes, projectors and matrix), so
        # every result is bit-identical; the frame's labels are the ones above.
        @test f.U == f.frame.normalizer && f.tunes == f.frame.tunes
        @test Octopus._mais_ripken(f.frame).kappa == Octopus._mais_ripken(f.u1, f.u2).kappa
        etnf = Octopus._edwards_teng_from_normalizer(f.frame)
        etdf = Octopus._edwards_teng_direct(f.frame)
        etmf = Octopus._edwards_teng_from_map(f.frame; min_trace_gap=_PB_TRACE_GAP)
        for (g, h) in ((etnf, etn), (etdf, etd), (etmf, etm))
            @test g.route == h.route && _pb_val(g.u) == _pb_val(h.u)
            for form in 1:2
                gf = getfield(g, form == 1 ? :form1 : :form2); hf = getfield(h, form == 1 ? :form1 : :form2)
                @test _pb_val(gf.R) == _pb_val(hf.R) && gf.area_weight == hf.area_weight && gf.admissible == hf.admissible
                if gf.admissible
                    @test _pb_val(gf.reconstruction_residual) == _pb_val(hf.reconstruction_residual)   # the (T5) residual is against frame.matrix = M
                else
                    @test gf.reconstruction_residual.reason === hf.reconstruction_residual.reason === :form_inadmissible
                end
            end
        end
        @test Octopus._matched_covariance_4d(f.frame, (1.3, 0.4)) == Octopus._matched_covariance_4d(f.u1, f.u2, (1.3, 0.4))
        @test abs(_pb_val(etn.u) - _pb_val(etm.u)) <= c * eps() * kq * nU
        mr = Octopus._mais_ripken(U)
        @test _pb_val(etn.u) == mr.u
        f1, f2 = etn.form1, etn.form2
        @test f1.area_weight == mr.kappa[1, 1] && f2.area_weight == mr.kappa[2, 1]   # 1 - u and u by (M3)
        @test is_determined(f1.R) && is_determined(f2.R)                        # generic: both weights nonzero
        @test abs(_pb_val(f1.det_R) * _pb_val(f2.det_R) - 1) <= c * eps() * nU^2 / min(abs(f1.area_weight), abs(f2.area_weight))^2
        @test norm(_pb_val(f2.R) + _pb_val(f1.R) / _pb_val(f1.det_R)) <= c * eps() * nU^2 / min(abs(f1.area_weight), abs(f2.area_weight))^2   # R_2 = -R_1 / det R_1
        @test f1.admissible == (1 + _pb_val(f1.det_R) > 0 && f1.area_weight > 0)
        @test f2.admissible == (1 + _pb_val(f2.det_R) > 0 && f2.area_weight > 0)
        @test f1.admissible || f2.admissible                                      # at least one form for every real u (7.3)
        n_both += f1.admissible && f2.admissible
        for (fn, fd, fm) in ((etn.form1, etd.form1, etm.form1), (etn.form2, etd.form2, etm.form2))
            w = fn.area_weight; kR = nU / abs(w)
            @test fn.form == fd.form == fm.form
            @test fd.admissible == fn.admissible && fm.admissible == fn.admissible
            Rn = _pb_val(fn.R)
            @test norm(Rn - _pb_val(fd.R)) <= c * eps() * kR * max(1, norm(Rn))
            @test norm(Rn - _pb_val(fm.R)) <= c * eps() * kq * kR * max(1, norm(Rn))
            @test abs(w - fd.area_weight) <= c * eps() * nU
            @test abs(w - fm.area_weight) <= c * eps() * kq * nU * max(1, abs(w))^2   # 1/(1 + det R) of a perturbed R
            @test fn.consistency_residual <= 4c * eps() * kR * max(1, norm(Rn))       # the second (B10) expression: two solves each dividing by w; measured requirement 12.4 (stage 2 record), so 4c = 256
            @test fd.consistency_residual == 0.0 && fm.consistency_residual == 0.0
            if !fn.admissible
                for g in (fn, fd, fm)
                    @test g.lambda.reason === :form_inadmissible && g.twiss.reason === :form_inadmissible
                    @test g.blocks.reason === :form_inadmissible && g.reconstruction_residual.reason === :form_inadmissible
                    @test_throws UndeterminedQuantityError determined_value(g.twiss)
                end
                continue
            end
            lam = _pb_val(fn.lambda)
            @test lam == 1 / sqrt(1 + _pb_val(fn.det_R))                            # (T3)
            @test abs(lam^2 - w) <= c * eps() * kR                                 # lambda^2 = area weight (B3)/(B7)
            tn, td, tm = _pb_val(fn.twiss), _pb_val(fd.twiss), _pb_val(fm.twiss)
            for j in 1:2
                @test tn[j].mu == mu[j] && td[j].mu == mu[j]
                @test abs(mod(tm[j].mu - mu[j] + pi, 2pi) - pi) <= c * eps() * kq * kT * nU
                @test tn[j].beta > 0 && abs(tn[j].beta * tn[j].gamma - tn[j].alpha^2 - 1) <= c * eps() * kR^2   # unit area
                for k in (:beta, :alpha, :gamma)
                    scale = max(1, abs(tn[j][k]))
                    @test abs(tn[j][k] - td[j][k]) <= c * eps() * kR * scale
                    @test abs(tn[j][k] - tm[j][k]) <= c * eps() * kq * kR * kT * scale
                end
            end
            bn, bd, bm = _pb_val(fn.blocks), _pb_val(fd.blocks), _pb_val(fm.blocks)
            for j in 1:2
                @test bn[j] == Octopus._twiss_block(tn[j].beta, tn[j].alpha, mu[j])   # (T16)
                @test norm(bn[j] - bd[j]) <= c * eps() * kR * max(1, norm(bn[j]))
                @test norm(bn[j] - bm[j]) <= c * eps() * kq * kR * max(1, norm(bn[j]))
                @test abs(tr(bm[j]) - 2cos(mu[j])) <= c * eps() * kq * nU              # (T11) blocks carry the mode traces
            end
            # (T5): M V = V diag(Mbar_1, Mbar_2) in the (I1) form, on every route.
            for g in (fn, fd, fm)
                r = _pb_val(g.reconstruction_residual)
                @test r.normalized <= c * eps() * kq * kR * nM
                @test r.raw >= r.normalized
                # The field IS the (I1) residual against the caller's M on this route's own V and blocks
                # (a route that ignored M4 and measured its own rebuild would show here).
                @test r == Octopus._invariance_residual(M, Octopus._edwards_teng_V(g.form, _pb_val(g.R)), _pb_blockdiag(_pb_val(g.blocks)...))
            end
            V = Octopus._edwards_teng_V(fn.form, Rn)
            @test norm(transpose(V) * _PB_S4 * V - _PB_S4) <= c * eps() * max(1, norm(V))^2   # V is symplectic
            @test norm(V * _pb_blockdiag(bn...) * Octopus._symplectic_inverse(V) - M) <= c * eps() * kR * nM * max(1, norm(V))^2   # (T1) as stated
            # (B4)/(B8) phases equal the (M6) phases of the rebuilt normalizer, on every route.
            Uet = Octopus._edwards_teng_normalizer(fn.form, Rn, tn[1].beta, tn[1].alpha, tn[2].beta, tn[2].alpha)
            mret = Octopus._mais_ripken(Uet)
            @test mret.phase_valid == (true, true)
            for g in (fn, fd, fm), j in 1:2
                pg = _pb_val(g.phases)[j]; pm = _pb_val(mret.phases[j])
                @test hypot(pg.cos - pm.cos, pg.sin - pm.sin) <= c * eps() * (g.route === :map ? kq : 1) * kR * nU / minimum(mret.beta)
            end
            # 7.5 row "Edwards-Teng": V B -> U_4 -> (E6) vectors -> (M1), (M6); it reconstructs M and
            # its (M1) functions are the projected tables of 7.2/7.3.
            Rb = _pb_blockdiag(_pb_R(mu[1]), _pb_R(mu[2]))
            @test Octopus._invariance_residual(M, Uet, Rb).normalized <= c * eps() * kq * kR * nM
            Q1 = [tn[1].beta -tn[1].alpha; -tn[1].alpha tn[1].gamma]; Q2 = [tn[2].beta -tn[2].alpha; -tn[2].alpha tn[2].gamma]
            A = Octopus._adjugate2(Rn)
            proj(K, Q) = lam^2 * K * Q * transpose(K)
            tab = fn.form == 1 ? ((lam^2 * Q1, proj(Rn, Q1)), (proj(A, Q2), lam^2 * Q2)) :   # 7.2 table: (mode 1: x, y), (mode 2: x, y)
                                 ((proj(A, Q1), lam^2 * Q1), (lam^2 * Q2, proj(Rn, Q2)))      # 7.3 table
            for j in 1:2, a in 1:2
                T = tab[j][a]
                @test abs(mret.beta[j, a] - T[1, 1]) <= c * eps() * kR * nU * max(1, norm(T))
                @test abs(mret.alpha[j, a] + T[1, 2]) <= c * eps() * kR * nU * max(1, norm(T))
                @test abs(mret.gamma[j, a] - T[2, 2]) <= c * eps() * kR * nU * max(1, norm(T))
            end
            # 7.5 row "Complete Mais-Ripken": (M8) -> U_4 -> (B10), (B5)/(B9) recover R and the Twiss.
            U8 = _pb_val(Octopus._mais_ripken_normalizer(mret))
            et8 = Octopus._edwards_teng_from_normalizer(U8, mu; M4=M)
            g8 = fn.form == 1 ? et8.form1 : et8.form2
            @test norm(_pb_val(g8.R) - Rn) <= c * eps() * kR * nU * max(1, norm(Rn)) / minimum(mret.beta)
            t8 = _pb_val(g8.twiss)
            for j in 1:2, k in (:beta, :alpha, :gamma)
                @test abs(t8[j][k] - tn[j][k]) <= c * eps() * kR * nU * max(1, abs(tn[j][k])) / minimum(mret.beta)
            end
        end
    end
    @test n_both > 0              # the fixtures exercise the two-form case (the one-form case has its own fixtures below)
end
@testset "LinearOptics: the shared optics object feeds every consumer by one flattening rule" begin
    # Design docs/design/linear_optics.md (2026-11-21). The quintuple
    # (beta, alpha, zeta, eta, R) is spelled on six constructors with two
    # conventions under one name `R`: Linear6DSpec stores the Edwards-Teng
    # BLOCK C = adj(R)/sqrt(1 + det R) (its R1/R2), XYCoupling, Beam,
    # ChromaticityKickSpec and LumpedRadSpec the matrix R itself. The value
    # object carries R in the theory note's convention and every consumer
    # flattens it into its own stored parameters (D3), so the object form and
    # the flat form must build the same spec or beam exactly, and the flat
    # path itself must not move (the campaign's baseline fingerprints,
    # docs/history/linear_optics_2026_11_21_baseline.jl).
    β = (0.8, 0.072, 90.9); α = (0.3, -0.2, 0.05)
    R = (0.05, 0.01, -0.02, 0.03); ζ = (1e-3, 2e-4, -3e-4, 5e-5); η = (0.2, 0.01, -0.03, 2e-3)
    t1 = EdwardsTengTwiss(beta=β, alpha=α, R=R)
    t2 = EdwardsTengTwiss(beta=β, alpha=α, R=R, form=2)
    d = CanonicalDispersion(zeta=ζ, eta=η)
    o1 = LinearOptics(t1, d; mu=(0.0, 0.0, 0.0), frame=:ring)
    o2 = LinearOptics(; beta=(1.1, 0.05, 80.0), alpha=(-0.1, 0.4, 0.0), R=(-0.05, -0.01, 0.02, -0.03),
                      zeta=ζ .* 0.5, eta=η .* 2, mu=(0.7, 1.3, -0.06), frame=:ring)
    # --- D1: construction, promotion, refusals -----------------------------------------------------------
    @test t1.form == 1 && t2.form == 2 && o1.twiss === t1 && o1.dispersion === d
    @test LinearOptics(; beta=(1, 1, 1)) isa LinearOptics{Float64}            # Float64 floor
    @test LinearOptics{Float32}(; beta=(1, 1, 1)) isa LinearOptics{Float32}
    @test LinearOptics(; beta=(1f0, 1f0, 1f0)) isa LinearOptics{Float64}
    @test_throws ArgumentError EdwardsTengTwiss(beta=(1.0, -1.0, 1.0))
    @test_throws ArgumentError EdwardsTengTwiss(beta=(1.0, 1.0, 1.0), form=3)
    @test_throws ArgumentError EdwardsTengTwiss(beta=(1.0, 1.0, 1.0), R=(2.0, 0.0, 0.0, -1.0))   # 1 + det R = -1
    @test_throws ArgumentError EdwardsTengTwiss(beta=(1.0, 1.0))                              # length
    @test_throws ArgumentError CanonicalDispersion(eta=(1, 0, 0, 0), slope=(1, 0, 0, 0))
    @test_throws ArgumentError LinearOptics(; beta=(1, 1, 1), mu=(0, 0, 0))                    # D5: mu needs a frame
    @test_throws ArgumentError LinearOptics(; beta=(1, 1, 1), mu=(0, 0, 0), frame="ring")
    # --- D2: the canonical/slope dispersion conversion and h ---------------------------------------------
    @test dispersion_h(d) ≈ 1 - (ζ[1] * η[2] - ζ[2] * η[1] + ζ[3] * η[4] - ζ[4] * η[3])
    @test dispersion_h(CanonicalDispersion(eta=η)) == 1.0
    @test all(slope_dispersion(CanonicalDispersion(eta=η)) .== η)                             # h = 1 without zeta
    d_back = CanonicalDispersion(zeta=ζ, slope=slope_dispersion(d))
    @test all(isapprox.(d_back.eta, η; rtol=1e-14))
    # --- D5: phases are positions ------------------------------------------------------------------------
    oa = advance_phase(o1, (0.7, 1.3, -0.06))
    @test oa.mu == (0.7, 1.3, -0.06) && oa.frame === :ring && oa.twiss === o1.twiss
    @test_throws ArgumentError advance_phase(LinearOptics(t1), (1, 1, 1))
    @test Octopus._phase_advance(o1, oa, nothing) == (0.7, 1.3, -0.06)
    @test Octopus._phase_advance(LinearOptics(t1), LinearOptics(t2), (0.1, 0.2, 0.3)) == (0.1, 0.2, 0.3)
    @test_throws ArgumentError Octopus._phase_advance(LinearOptics(t1), LinearOptics(t2), nothing)
    @test_throws ArgumentError Octopus._phase_advance(o1, LinearOptics(t1; mu=(1, 1, 1), frame=:other), nothing)
    @test_throws ArgumentError Octopus._phase_advance(o1, oa, (0.1, 0.1, 0.1))
    @test_throws ArgumentError Octopus._phase_advance(o1, LinearOptics(t1), (0.1, 0.1, 0.1))  # one point with phases
    # --- D3/D7: Linear6DSpec from two points == the flat optics form with the converted block ------------
    C1 = Octopus._edwards_teng_block(o1.twiss); C2 = Octopus._edwards_teng_block(o2.twiss)
    λ = 1 / sqrt(1 + R[1] * R[4] - R[2] * R[3])
    @test all(C1 .≈ (λ * R[4], -λ * R[2], -λ * R[3], λ * R[1]))                              # C = lambda adj(R)
    @test all(Octopus._edwards_teng_R_from_block(C1) .≈ R)
    flat = Linear6DSpec(; beta1=β, alpha1=α, zeta1=ζ, eta1=η, R1=C1, beta2=o2.twiss.beta, alpha2=o2.twiss.alpha,
                        zeta2=o2.dispersion.zeta, eta2=o2.dispersion.eta, R2=C2, dmu=(0.7, 1.3, -0.06))
    @test Octopus.params(Linear6DSpec(o1, o2)) == Octopus.params(flat)
    @test Octopus.params(Linear6DSpec(o1, o2; dmu=(0.7, 1.3, -0.06))) == Octopus.params(flat)
    @test Octopus.params(Linear6DSpec{Float64}(o1, o2)) == Octopus.params(Linear6DSpec{Float64}(; Octopus.params(flat)...))
    @test Octopus.params(flat)[:form1] == 1 && Octopus.params(flat)[:form2] == 1
    @test_throws ArgumentError Linear6DSpec(o1, o2; beta1=β)
    @test_throws ArgumentError Linear6DSpec(o1, o2; matrix=Matrix(1.0I, 6, 6))
    @test_throws ArgumentError Linear6DSpec(; beta1=β, dmu=(0.1, 0.2, 0.3), form1=3)
    @test_throws ArgumentError Linear6DSpec(; beta1=β, dmu=(0.1, 0.2, 0.3), R1=(1.5, 0.0, 0.0, 1.0))  # det C = 1.5
    @test_throws ArgumentError Linear6D(ElementSpec{:linear6d}(; beta1=β, dmu=(0.1, 0.2, 0.3), R1=(1.5, 0.0, 0.0, 1.0)))
    @test Octopus.params(Linear6DSpec(; beta1=β, dmu=(0.1, 0.2, 0.3), form1=2))[:form2] == 2          # exit defaults to entrance
    # the coupling factor of each form equals the XYCouplingSpec of the same twiss (V1 = XY_MODEA, V2 = XY_MODEB)
    m0 = Matrix(Linear6D(Linear6DSpec(; beta1=β, alpha1=α, dmu=(0.7, 1.3, -0.06))))
    J6 = [0 1 0 0 0 0; -1 0 0 0 0 0; 0 0 0 1 0 0; 0 0 -1 0 0 0; 0 0 0 0 0 1; 0 0 0 0 -1 0]
    for t in (t1, t2)
        p0 = LinearOptics(t; mu=(0.0, 0.0, 0.0), frame=:f)
        M = Matrix(Linear6D(Linear6DSpec(p0, advance_phase(p0, (0.7, 1.3, -0.06)))))
        W = one_turn_matrix((compile_runtime(XYCouplingSpec(t)),)).matrix
        @test norm(M - W * m0 * inv(W)) <= 1e-13 * norm(M)
        @test norm(M' * J6 * M - J6) <= 1e-14
        @test Octopus.params(XYCouplingSpec(t))[:mode] === (t.form == 1 ? XY_MODEA : XY_MODEB)
    end
    @test Octopus.params(MomentumDispersionSpec(d)) == Octopus.params(MomentumDispersionSpec(eta1=η[1], eta2=η[2], eta3=η[3], eta4=η[4]))
    @test Octopus.params(CrabDispersionSpec(d)) == Octopus.params(CrabDispersionSpec(zeta1=ζ[1], zeta2=ζ[2], zeta3=ζ[3], zeta4=ζ[4]))
    # --- D3/D4: the other consumers --------------------------------------------------------------------
    od = LinearOptics(t1, d)
    @test Octopus.params(ChromaticityKickSpec(; xi=(2.0, 1.5), optics=od)) ==
          Octopus.params(ChromaticityKickSpec(; xi=(2.0, 1.5), beta=β, alpha=α, zeta=ζ, eta=η, R=R))
    @test Octopus.params(ChromaticityKickSpec{Float64}(; xi=(2.0, 1.5), optics=od)) ==
          Octopus.params(ChromaticityKickSpec{Float64}(; xi=(2.0, 1.5), beta=β, alpha=α, zeta=ζ, eta=η, R=R))
    @test_throws ArgumentError ChromaticityKickSpec(; xi=(1, 1), beta=β, optics=od)
    @test Octopus.params(ChromaticityKickSpec(; xi=(1, 1), optics=LinearOptics(t2)))[:form] == 2        # D11: form 2 through the point
    @test_throws ArgumentError ChromaticityKickSpec(; xi=(1, 1))                                     # beta still required
    @test_throws ArgumentError ChromaticityKickSpec(; xi=(1, 1), optics=(β, α))
    set_global_rng!(seed=20261121, method=:philox)
    @test Octopus.params(LumpedRadSpec(; damping_turns=(4000.0, 4000.0, 2000.0), optics=od, emit=(1e-4, 1e-5, 0.01) .^ 2 ./ od.twiss.beta, rng_id=1021)) ==
          Octopus.params(LumpedRadSpec(; damping_turns=(4000.0, 4000.0, 2000.0), beta=β, alpha=α, zeta=ζ, eta=η, R=R, emit=(1e-4, 1e-5, 0.01) .^ 2 ./ β, rng_id=1021))
    @test Octopus.params(LumpedRadSpec(; damping_turns=(1.0, 1.0, 1.0), optics=LinearOptics(t2), rng_id=1023))[:form] == 2   # D11
    @test_throws ArgumentError LumpedRadSpec(; damping_turns=(1.0, 1.0, 1.0), optics=od, alpha=α, rng_id=1022)
    # --- the strong beam: the self-contained GaussianStrongBeamSpec (stage 2 of docs/design/strong_beam_element.md);
    #     the point flattens into its per-slice kernel, whose parameters are compared ---------------------------------
    gsb(; kw...) = GaussianStrongBeamSpec(; kw..., ns=1)
    kern(g) = Octopus.params(Octopus.params(g)[:thin])
    tsf = gsb(; kbb=-1e-6, beta=(0.8, 0.072), alpha=(0.3, -0.2), sigma=(1e-4, 1e-5),
              coupling=XYCouplingSpec(r1=R[1], r2=R[2], r3=R[3], r4=R[4]))
    @test kern(gsb(; kbb=-1e-6, optics=LinearOptics(t1), sigma=(1e-4, 1e-5))) == kern(tsf)
    @test kern(gsb(; kbb=-1e-6, optics=LinearOptics(beta=β, alpha=α), sigma=(1e-4, 1e-5))) ==
          kern(gsb(; kbb=-1e-6, beta=(0.8, 0.072), alpha=(0.3, -0.2), sigma=(1e-4, 1e-5)))
    @test kern(gsb(; kbb=-1e-6, optics=LinearOptics(t2), sigma=(1e-4, 1e-5)))[:covariance] ==
          kern(gsb(; kbb=-1e-6, beta=(0.8, 0.072), alpha=(0.3, -0.2), sigma=(1e-4, 1e-5),
                   coupling=XYCouplingSpec(r1=R[1], r2=R[2], r3=R[3], r4=R[4], mode=XY_MODEB)))[:covariance]
    @test_throws ArgumentError gsb(; kbb=1e-4, optics=od, sigma=(1e-3, 1e-3))             # a dispersive point needs sigma_delta and sigz (S2)
    @test_throws ArgumentError gsb(; kbb=1e-4, optics=LinearOptics(t1), beta=(1.0, 1.0), sigma=(1e-3, 1e-3))
    @test_throws ArgumentError gsb(; kbb=1e-4, optics=LinearOptics(t1), coupling=XYCouplingSpec(r1=0.1), sigma=(1e-3, 1e-3))
    # --- Beam: optics form == flat form bit for bit under one seed; refusals before any draw --------------
    for (opt, flatkw) in ((od, (; beta=β, alpha=α, coupling=R, eta=η, zeta=ζ)), (LinearOptics(t2), (; beta=β, alpha=α, coupling=R, mode=XY_MODEB)))
        bo = Beam(300, CPUThreadsBackend, Float64; optics=opt, emit=(1e-4, 1e-5, 0.01) .^ 2 ./ opt.twiss.beta, rng_id=1023)
        bf = Beam(300, CPUThreadsBackend, Float64; emit=(1e-4, 1e-5, 0.01) .^ 2 ./ flatkw.beta, rng_id=1023, flatkw...)
        @test all(getproperty(bo.rep, f) == getproperty(bf.rep, f) for f in (:x, :px, :y, :py, :z, :pz))
    end
    next_before = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    for kw in ((; beta=(2.0, 2.0, 2.0)), (; alpha=(0.1, 0.0, 0.0)), (; coupling=(0.1, 0.0, 0.0, 0.0)), (; R=(0.0, 0.0, 0.0, 0.0)),
               (; C=(0.0, 0.0, 0.0, 0.0)), (; mode=XY_MODEB), (; eta=(0.1, 0.0, 0.0, 0.0)), (; zeta=(0.1, 0.0, 0.0, 0.0)))
        @test_throws ArgumentError Beam(10, CPUThreadsBackend; optics=LinearOptics(t1), emit=(1e-8, 1e-10, 1e-4), kw...)
    end
    @test_throws ArgumentError Beam(10, CPUThreadsBackend; optics=(β, α), emit=(1e-8, 1e-10, 1e-4))
    @test_throws ArgumentError Beam(10, CPUThreadsBackend; distribution=:uniform, lower=ntuple(_ -> -1.0, 6), upper=ntuple(_ -> 1.0, 6), optics=LinearOptics(t1))
    @test Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1) == next_before + 1                            # one id taken by the probe itself, none by the refusals
    # --- D8 -> D14: XY_UNDEF retired 2026-11-21; zero coefficients in form 1 are the identity (form 2: the plane exchange)
    u6 = (1.1e-3, -2.0e-4, 0.7e-3, 1.3e-4, -1.5e-3, 4.0e-4)
    @test !isdefined(Octopus, :XY_UNDEF) && Set(instances(XYCouplingMode)) == Set((XY_MODEA, XY_MODEB))
    @test collect(compile_runtime(XYCouplingSpec())(u6...)) == collect(u6)
    @test collect(compile_runtime(XYCouplingSpec(mode=XY_MODEB))(u6...)) == collect((u6[3], u6[4], u6[1], u6[2], u6[5], u6[6]))   # V2 at R = 0: the block swap
    # --- D6: the analysis closes the loop ---------------------------------------------------------------
    tunes = (2pi * 0.228, 2pi * 0.210, 2pi * 0.01)
    for o in (LinearOptics(; beta=β, alpha=α, zeta=ζ, eta=η, mu=(0.0, 0.0, 0.0), frame=:ring),            # uncoupled
              o1,                                                                                          # form 1, weak
              LinearOptics(; beta=β, alpha=α, R=(0.4, 0.1, -0.2, 0.3), zeta=ζ, eta=η, mu=(0.0, 0.0, 0.0), frame=:ring))  # form 1, strong
        spec = Linear6DSpec(o, advance_phase(o, tunes))
        res = analyze(TwissDispersionAnalysis(), spec)
        back = linear_optics(res; frame=:ring)
        @test isapprox(back, o; rtol=1e-8, atol=1e-10)                              # the canonical labelling: mode 1 x-dominant, form 1
        @test all(isapprox.(res.physical.tunes, tunes; atol=1e-10))
        M = Matrix(Linear6D(spec)); M2 = Matrix(Linear6D(Linear6DSpec(back, advance_phase(back, res.physical.tunes))))
        @test norm(M2 - M) <= 1e-10 * norm(M)
        @test linear_optics(res).mu === nothing && linear_optics(res; frame=:a, s=12.5).s == 12.5
    end
    # a form-2 point is the form-1 point with the two transverse modes exchanged ((T4)): the analysis
    # relabels (mode 1 = x-dominant) and returns form 1 with beta/alpha swapped and the same R, the same map
    spec2 = Linear6DSpec(LinearOptics(t2, d; mu=(0.0, 0.0, 0.0), frame=:ring), LinearOptics(t2, d; mu=tunes, frame=:ring))
    res2 = analyze(TwissDispersionAnalysis(), spec2); back2 = linear_optics(res2; frame=:ring)
    @test back2.twiss.form == 1 && all(isapprox.(back2.twiss.beta, (β[2], β[1], β[3]); rtol=1e-8)) && all(isapprox.(back2.twiss.R, R; rtol=1e-8))
    @test norm(Matrix(Linear6D(Linear6DSpec(back2, advance_phase(back2, res2.physical.tunes)))) - Matrix(Linear6D(spec2))) <= 1e-10 * norm(Matrix(Linear6D(spec2)))
    # the user may ask for form 2: the presentation flips, the map is the same, and a form-2 point round-trips under the same request
    resf2 = analyze(TwissDispersionAnalysis(preferred_form=2), Linear6DSpec(o1, advance_phase(o1, tunes)))
    bf2 = linear_optics(resf2; frame=:ring)
    @test bf2.twiss.form == 2
    specf2 = Linear6DSpec(bf2, advance_phase(bf2, resf2.physical.tunes))
    @test norm(Matrix(Linear6D(specf2)) - Matrix(Linear6D(Linear6DSpec(o1, advance_phase(o1, tunes))))) <= 1e-9 * norm(Matrix(Linear6D(specf2)))
    @test isapprox(linear_optics(analyze(TwissDispersionAnalysis(preferred_form=2), specf2); frame=:ring), bf2; rtol=1e-7, atol=1e-9)
    # refusals of the accessor: an inadmissible requested form, a 4x4 input
    oneg = LinearOptics(; beta=β, alpha=α, R=(0.3, 0.5, 0.5, -0.2), mu=(0.0, 0.0, 0.0), frame=:ring)
    @test_throws UndeterminedQuantityError linear_optics(analyze(TwissDispersionAnalysis(preferred_form=2), Linear6DSpec(oneg, advance_phase(oneg, tunes))))
    @test_throws ArgumentError linear_optics(analyze(TwissDispersionAnalysis(), Matrix(1.0I, 4, 4)))
    # --- a Beam matched to the point reproduces matched_covariance (second moments, 2e5 particles) --------
    res = analyze(TwissDispersionAnalysis(), Linear6DSpec(o1, advance_phase(o1, tunes)))
    em = (1.0e-8, 1.0e-9, 1.0e-5)
    Σ = matched_covariance(res, em)
    b = Beam(200_000, CPUThreadsBackend, Float64; optics=o1, emit=em, rng_id=1024, cutoff=Inf)
    X = hcat(collect(b.rep.x), collect(b.rep.px), collect(b.rep.y), collect(b.rep.py), collect(b.rep.z), collect(b.rep.pz))
    Xc = X .- sum(X, dims=1) ./ size(X, 1); S = Xc' * Xc ./ size(X, 1)
    @test maximum(abs.(diag(S) ./ diag(Σ) .- 1)) < 0.02                                # 1/sqrt(2e5) ~ 2e-3 per variance
    @test maximum(abs.(S .- Σ) ./ sqrt.(diag(Σ) * diag(Σ)')) < 0.02
    # --- audit U1-1 (2026-11-21): the particle-tune variant reads form1/form2 as the plain map does -------
    # Unfixed, ParticleLinear6D built its normalizer with the form-1 block for any form (repro
    # docs/history/audit_linear_optics_2026_11_21_U1_1_repro.jl: |A - form1| = 0, |A - form2| = 5.8).
    for form in (1, 2)
        C = Octopus._edwards_teng_block(EdwardsTengTwiss(beta=β, alpha=α, R=R, form=form))
        plain = Linear6DSpec(; beta1=β, alpha1=α, R1=C, form1=form, dmu=(0.7, 1.3, -0.06))
        pt = Linear6DSpec(; beta1=β, alpha1=α, R1=C, form1=form, dmu=(0.7, 1.3, -0.06),
                          particle_tunes=(nux=0.7 / 2pi, nuy=1.3 / 2pi, nuz=-0.06 / 2pi))
        A = Octopus._mmul66(compile_runtime(pt).A, Octopus._minv66(compile_runtime(pt).A))   # A A^-1: sanity
        @test all(isapprox.(A, Octopus._identity66(Float64); atol=1e-13))
        Aform = compile_runtime(pt).A
        N = Octopus._particle_tune_normalizer(β, α, (0, 0, 0, 0), (0, 0, 0, 0), (0, 0, 0, 0), Float64)
        @test all(isapprox.(Aform, Octopus._mmul66(Octopus._mR66(C, form), N); atol=1e-14))
        @test !all(isapprox.(Aform, Octopus._mmul66(Octopus._mR66(C, 3 - form), N); atol=1e-6))
    end
    @test_throws ArgumentError compile_runtime(Linear6DSpec(; beta1=β, dmu=(0.1, 0.2, 0.3), particle_tunes=(nux=0.1,),
                                                            R1=(1.5, 0.0, 0.0, 1.0)))                      # det C >= 1, by name
    # --- audit U1-2 (2026-11-21): an explicit default-valued flat keyword beside optics is still two forms -
    @test_throws ArgumentError Beam(10, CPUThreadsBackend; optics=LinearOptics(t1), emit=(1e-8, 1e-10, 1e-4), beta=(1.0, 1.0, 1.0))
    @test_throws ArgumentError Beam(10, CPUThreadsBackend; optics=LinearOptics(t1), emit=(1e-8, 1e-10, 1e-4), mode=XY_MODEA)
    @test_throws ArgumentError Beam(10, CPUThreadsBackend; optics=LinearOptics(t1), emit=(1e-8, 1e-10, 1e-4), coupling=(0.0, 0.0, 0.0, 0.0))
    # --- metadata: the help of every consumer names the object form ------------------------------------
    for kind in (:linear6d, :chromaticity_kick, :lumped_radiation, :thin_strong_beam)
        io = IOBuffer(); element_help(io, kind)
        @test occursin("optics", String(take!(io)))
    end
    io = IOBuffer(); element_help(io, :xy_coupling); @test occursin("EdwardsTengTwiss", String(take!(io)))
    @test Octopus.parameter_schema(ElementSpec{:linear6d})[:form1].alternatives == (1, 2)
    @test occursin("adj(R)", Octopus.parameter_schema(ElementSpec{:linear6d})[:R1].meaning)
    @test occursin("Edwards-Teng matrix R", Octopus.parameter_schema(ElementSpec{:chromaticity_kick})[:R].meaning)
    @test occursin("Edwards-Teng matrix R", Octopus.parameter_schema(ElementSpec{:lumped_radiation})[:R].meaning)
end
@testset "Owner items 1, 4, 5 (2026-11-21, design D11-D13): form 2 through the point, the untyped LumpedRadSpec promotes, :auto is form 1" begin
    # docs/design/linear_optics.md section 4 items closed by the second batch: form 2 reaches ChromaticityKickSpec
    # and LumpedRadSpec only through a LinearOptics point (stored as `form`, D11), the untyped LumpedRadSpec
    # promotes like every other element (D12), and the analysis's `preferred_form=:auto` is form 1 (D13).
    β = (0.8, 0.072, 90.9); α = (0.3, -0.2, 0.05); R = (0.05, 0.01, -0.02, 0.03)
    ζ = (1e-3, 2e-4, -3e-4, 5e-5); η = (0.2, 0.01, -0.03, 2e-3)
    t1 = EdwardsTengTwiss(beta=β, alpha=α, R=R); t2 = EdwardsTengTwiss(beta=β, alpha=α, R=R, form=2)
    d = CanonicalDispersion(zeta=ζ, eta=η)
    o1 = LinearOptics(t1, d); o2 = LinearOptics(t2, d)
    sym = Symplectic6DMap()
    u = (3e-4, -2e-5, 1e-4, 4e-5, 2e-3, 1.5e-3)
    # --- D11: the point's form is stored and compiled; the flat spec stores form 1 -----------------------------
    k1 = ChromaticityKickSpec(; xi=(2.0, 1.5), optics=o1); k2 = ChromaticityKickSpec(; xi=(2.0, 1.5), optics=o2)
    @test Octopus.params(k1)[:form] == 1 && Octopus.params(k2)[:form] == 2
    @test Octopus.params(k1) == Octopus.params(ChromaticityKickSpec(; xi=(2.0, 1.5), beta=β, alpha=α, zeta=ζ, eta=η, R=R))
    @test Octopus.params(k1) == Octopus.params(ChromaticityKickSpec(; xi=(2.0, 1.5), beta=β, alpha=α, zeta=ζ, eta=η, R=R, form=1))
    @test Octopus.params(ChromaticityKickSpec{Float64}(; xi=(2.0, 1.5), optics=o2))[:form] == 2
    @test compile_runtime(k1).coupling.mode == XY_MODEA && compile_runtime(k2).coupling.mode == XY_MODEB
    # the kick in a form is that form's coupling conjugating the uncoupled kick: C^-1, the kick in the decoupled frame, C
    k0 = compile_runtime(ChromaticityKickSpec(; xi=(2.0, 1.5), beta=β, alpha=α))
    kf(form) = compile_runtime(ChromaticityKickSpec(; xi=(2.0, 1.5), optics=LinearOptics(EdwardsTengTwiss(beta=β, alpha=α, R=R, form=form))))
    Cf(form) = compile_runtime(XYCouplingSpec(EdwardsTengTwiss(beta=β, alpha=α, R=R, form=form)))
    conj(C, op, method, w) = Octopus.track_particle(sym, C, Octopus.track_particle(method, op, Octopus._inverse(C, w...)...)...)
    for form in (1, 2)
        got = Octopus.track_particle(sym, kf(form), u...)
        @test all(isapprox.(got, conj(Cf(form), k0, sym, u); rtol=1e-12, atol=1e-20))
    end
    g1 = Octopus.track_particle(sym, kf(1), u...); g2 = Octopus.track_particle(sym, kf(2), u...)
    @test maximum(abs.(g1 .- g2)) > 1e-6 * maximum(abs.(u))                           # the form reaches the map
    # the same for the lumped radiation element, damping only (deterministic)
    set_global_rng!(seed=20261122, method=:philox)
    dmp = Damping6DMap()
    turns = (50.0, 40.0, 30.0)
    r0 = compile_runtime(LumpedRadSpec(; damping_turns=turns, beta=β, alpha=α, tracking_method=dmp, rng_id=2041))
    rf(form, id) = compile_runtime(LumpedRadSpec(; damping_turns=turns, tracking_method=dmp, rng_id=id,
                                                 optics=LinearOptics(EdwardsTengTwiss(beta=β, alpha=α, R=R, form=form))))
    r1 = rf(1, 2042); r2 = rf(2, 2043)
    @test r1.coupling.mode == XY_MODEA && r2.coupling.mode == XY_MODEB
    for (form, op) in ((1, r1), (2, r2))
        got = Octopus.track_particle(dmp, op, u...)
        @test all(isapprox.(got, conj(Cf(form), r0, dmp, u); rtol=1e-12, atol=1e-20))
    end
    @test maximum(abs.(Octopus.track_particle(dmp, r1, u...) .- Octopus.track_particle(dmp, r2, u...))) > 1e-6 * maximum(abs.(u))
    norng(spec) = Dict(k => v for (k, v) in Octopus.params(spec) if k !== :rng_id)
    @test Octopus.params(LumpedRadSpec(; damping_turns=turns, optics=o2, rng_id=2044))[:form] == 2
    @test norng(LumpedRadSpec(; damping_turns=turns, optics=o1, rng_id=2045)) ==
          norng(LumpedRadSpec(; damping_turns=turns, beta=β, alpha=α, zeta=ζ, eta=η, R=R, form=1, rng_id=2046))
    # --- D11: form 2 is refused beside the flat keywords and beside the point, 3 everywhere; the raw spec spells it
    @test_throws ArgumentError ChromaticityKickSpec(; xi=(1, 1), beta=β, form=2)
    @test_throws ArgumentError ChromaticityKickSpec{Float64}(; xi=(1, 1), beta=β, form=2)
    @test_throws ArgumentError ChromaticityKickSpec(; xi=(1, 1), beta=β, form=3)
    @test_throws ArgumentError ChromaticityKickSpec(; xi=(1, 1), beta=β, form=true)
    @test_throws ArgumentError ChromaticityKickSpec(; xi=(1, 1), optics=o2, form=2)
    @test_throws ArgumentError LumpedRadSpec(; damping_turns=turns, beta=β, form=2, rng_id=2047)
    @test_throws ArgumentError LumpedRadSpec(; damping_turns=turns, optics=o2, form=2, rng_id=2047)
    raw(form) = ElementSpec{:chromaticity_kick}(; xi=(1.0, 1.0), beta=(1.0, 1.0), R=(0.01, 0.0, 0.0, 0.0), form=form)
    @test compile_runtime(raw(2)).coupling.mode == XY_MODEB
    @test_throws ArgumentError compile_runtime(raw(3))
    @test_throws ArgumentError compile_runtime(raw(2.0))
    @test compile_runtime(ElementSpec{:chromaticity_kick}(; xi=(1.0, 1.0), beta=(1.0, 1.0))).coupling.mode == XY_MODEA   # no form stored: form 1
    rawr = ElementSpec{:lumped_radiation}(; damping_turns=turns, R=(0.01, 0.0, 0.0, 0.0), form=2, rng_id=2048)
    @test compile_runtime(rawr).coupling.mode == XY_MODEB
    for kind in (:chromaticity_kick, :lumped_radiation)
        io = IOBuffer(); element_help(io, kind); h = String(take!(io))
        @test occursin("form", h) && occursin("LinearOptics", h)
    end
    # --- D12: the untyped LumpedRadSpec promotes over the Float64 floor like every other element --------------
    @test Octopus.numeric_type(LumpedRadSpec(; damping_turns=(1f3, 1f3, 1f3), rng_id=2051)) === Float64
    @test Octopus.numeric_type(LumpedRadSpec(; damping_turns=(1000, 1000, 500), rng_id=2052)) === Float64
    @test Octopus.numeric_type(LumpedRadSpec(; damping_turns=(big"1000.0", big"1000.0", big"500.0"), rng_id=2053)) === BigFloat
    @test Octopus.numeric_type(LumpedRadSpec(; damping_turns=(1000.0, 1000.0, 500.0), numeric_type=Float32, rng_id=2054)) === Float32
    @test Octopus.numeric_type(LumpedRadSpec(; damping_turns=(1000.0, 1000.0, 500.0), optics=LinearOptics{Float32}(; beta=(1, 1, 1)), rng_id=2055)) === Float64
    cplx = LumpedRadSpec(; damping_turns=(1000.0 + 0im, 1000.0, 500.0), rng_id=2056)                            # constructs in ComplexF64 ...
    @test Octopus.numeric_type(cplx) === ComplexF64
    @test_throws ArgumentError compile_runtime(cplx)                                                               # ... and compile refuses it by name (real floats only)
    @test Octopus.params(LumpedRadSpec(; damping_turns=turns, emit=(1e-4, 1e-5, 0.01) .^ 2, rng_id=2057))[:emit] == (1e-4, 1e-5, 0.01) .^ 2   # the size given is stored as given (emit since API migration stage 7's move)
    @test !haskey(Octopus.params(LumpedRadSpec(; damping_turns=turns, rng_id=2058)), :sigma)                      # no size given, none stored (API migration stage 3, D3-2; the typed form's default sigma = (-1, -1, -1) until then)
    # --- D13: :auto never presents form 2 under the x-dominant labelling of mode 1 --------------------------------
    tunes = (2pi * 0.228, 2pi * 0.21, 2pi * 0.01)
    for t in (t1, t2, EdwardsTengTwiss(beta=β, alpha=α, R=(0.4, 0.1, -0.2, 0.3)),
              EdwardsTengTwiss(beta=(0.1, 5.0, 90.0), alpha=(0.0, 0.0, 0.0), R=(0.6, 0.2, 0.1, 0.5), form=2))
        o = LinearOptics(t, d; mu=(0.0, 0.0, 0.0), frame=:ring)
        spec = Linear6DSpec(o, advance_phase(o, tunes))
        res = analyze(TwissDispersionAnalysis(), spec)
        tr = determined_value(res.transverse)
        @test determined_value(tr.preferred_form) == 1
        pair = determined_value(tr.edwards_teng_normalizer)
        @test pair.form1.admissible && pair.form1.area_weight >= pair.form2.area_weight          # 1 - u >= u
        @test determined_value(determined_value(analyze(TwissDispersionAnalysis(preferred_form=2), spec).transverse).preferred_form) == 2
    end
end
@testset "Edwards-Teng: the coupled construction of benchmark 12.2-2 (Linear6DSpec optics form conjugated by XYCouplingSpec)" begin
    # The XYCoupling kernel (src/elements/linear_maps.jl 360-370) is, on
    # (x, px, y, py), g [I adj(Rm); -Rm I] in XY_MODEA and g [adj(Rm) I; I -Rm]
    # in XY_MODEB with Rm = [r1 r2; r3 r4], g = 1 / sqrt(1 + r1 r4 - r2 r3) =
    # 1 / sqrt(1 + det Rm): exactly V_1(Rm) and V_2(Rm) of (T2)/(T3). Their
    # inverses are V_1(-Rm) and V_2(adj(Rm)) (the (T2) forms are involutive up
    # to those substitutions), so the tuple (W^{-1}, M_0, W) folded in order by
    # `one_turn_matrix` is W M_0 W^{-1} = V diag(Mbar_1, Mbar_2) V^{-1} (T1)
    # with M_0 the block-diagonal Courant-Snyder map of the Linear6DSpec optics
    # form (beta1, alpha1, dmu; beta2 = beta1 so the map is periodic). The
    # (r1..r4) below give det R = r1 r4 - r2 r3 in (-0.5, 0, 0.3, 1): the design
    # row; derivation in the stage 2 record.
    # kappa: the recovered R is a linear solve on a frame with chord kq;
    # betas and alphas divide by the weight; c = 64 as measured.
    c = 64
    bx, ax, mux = 2.0, 0.3, 2pi * 0.7
    by, ay, muy = 1.5, -0.4, 2pi * 0.31
    bz, muz = 10.0, 2pi * 0.05
    Rs = ((0.5, 0.5, 1.5, 0.5), (0.4, 0.2, 0.6, 0.3), (0.5, 0.2, -0.1, 0.56), (0.8, 0.3, -0.6, 1.025))
    dets_design = (-0.5, 0.0, 0.3, 1.0)
    @test maximum(abs.([r[1] * r[4] - r[2] * r[3] for r in Rs] .- collect(dets_design))) <= 2 * eps()
    # The zero-weight row's admissibility branch below is keyed on the DESIGN determinant, not on the computed
    # one (2026-10-18 audit F-151/U28-7: `d == 0` on `det(Rm)` was exact only because 0.4 * 0.3 and 0.2 * 0.6
    # round to the same double, and the `else` arm's tolerances scale as 1 / (w d)^2, vacuous at a one-ulp d).
    # The exactness that branch rests on is a stated PRECONDITION: the design-zero row's literals multiply to an
    # exactly zero determinant; a row admitted only to 2 eps would fail here, loudly, instead of taking the
    # wrong arm.
    @test det([Rs[2][1] Rs[2][2]; Rs[2][3] Rs[2][4]]) == 0
    m0 = compile_runtime(Linear6DSpec(beta1=(bx, by, bz), alpha1=(ax, ay, 0.0), dmu=(mux, muy, muz)))
    M0 = one_turn_matrix((m0,)).matrix[1:4, 1:4]
    @test norm(M0 - _pb_blockdiag(Octopus._twiss_block(bx, ax, mux), Octopus._twiss_block(by, ay, muy))) <= 64 * eps() * norm(M0)
    for (mode, form) in ((XY_MODEA, 1), (XY_MODEB, 2)), (r, d_design) in zip(Rs, dets_design)
        Rm = [r[1] r[2]; r[3] r[4]]; d = det(Rm)
        W = compile_runtime(XYCouplingSpec(r1=r[1], r2=r[2], r3=r[3], r4=r[4], mode=mode))
        Winv = form == 1 ? compile_runtime(XYCouplingSpec(r1=-r[1], r2=-r[2], r3=-r[3], r4=-r[4], mode=mode)) :
                           compile_runtime(XYCouplingSpec(r1=r[4], r2=-r[2], r3=-r[3], r4=r[1], mode=mode))
        M6, prov = one_turn_matrix((Winv, m0, W))
        M = M6[1:4, 1:4]
        @test norm(M6[5:6, 1:4]) == 0 && norm(M6[1:4, 5:6]) == 0                # the coupling stays transverse
        V = Octopus._edwards_teng_V(form, Rm)
        @test norm(one_turn_matrix((W,)).matrix[1:4, 1:4] - V) <= 16 * eps() * norm(V)        # the kernel IS V_form(Rm)
        @test norm(one_turn_matrix((Winv,)).matrix[1:4, 1:4] * V - I) <= 16 * eps() * norm(V)^2
        @test norm(M - V * M0 * Octopus._symplectic_inverse(V)) <= 64 * eps() * norm(M) * norm(V)^2
        # Labels: in form 1 mode 1 is the x block of M_0 (tune mux); in form 2 it is
        # ALSO the block in the first diagonal position (T1), i.e. the x block of
        # M_0, now carried by (y, py) (B6). Both give expected tunes (mux, muy).
        f = _pb_frame(M; expected=(mux, muy))
        nU = norm(f.U)^2; kq = max(1, opnorm(M)) * opnorm(f.U)^2 / f.gap
        @test abs(f.tunes[1] - mux) <= c * eps() * kq && abs(f.tunes[2] - muy) <= c * eps() * kq
        for et in (Octopus._edwards_teng_from_normalizer(f.U, f.tunes; M4=M),
                   Octopus._edwards_teng_direct(f.u1, f.u2; tunes=f.tunes, M4=M),
                   Octopus._edwards_teng_from_map(M; min_trace_gap=_PB_TRACE_GAP, mode_traces=(2cos(mux), 2cos(muy))))
            g = form == 1 ? et.form1 : et.form2
            other = form == 1 ? et.form2 : et.form1
            w = 1 / (1 + d)
            @test g.admissible
            @test is_determined(g.R)
            @test norm(_pb_val(g.R) - Rm) <= c * eps() * kq * nU * max(1, norm(Rm)) / w   # R recovered
            @test abs(_pb_val(g.det_R) - d) <= c * eps() * kq * nU * max(1, norm(Rm))^2 / w
            @test abs(_pb_val(g.lambda) - 1 / sqrt(1 + d)) <= c * eps() * kq * nU / w^2      # lambda recovered
            @test abs(g.area_weight - w) <= c * eps() * kq * nU / w
            t = _pb_val(g.twiss)
            for (j, (b, a, mu)) in enumerate(((bx, ax, mux), (by, ay, muy)))
                @test abs(t[j].beta - b) <= c * eps() * kq * nU * b / w                      # beta_j recovered
                @test abs(t[j].alpha - a) <= c * eps() * kq * nU * max(1, abs(a)) / w         # alpha_j recovered
                @test abs(mod(t[j].mu - mu + pi, 2pi) - pi) <= c * eps() * kq * nU            # mu_j recovered
            end
            @test _pb_val(g.reconstruction_residual).normalized <= c * eps() * kq * nU * max(1, norm(M)) / w
            # Admissibility keyed on the constructing form: u = det R / (1 + det R)
            # (form 1) or 1 / (1 + det R) (form 2); the OTHER form has det = 1 / det R
            # and weight 1 - w, admissible iff det R > 0.
            uexp = form == 1 ? d / (1 + d) : 1 / (1 + d)
            @test abs(_pb_val(et.u) - uexp) <= c * eps() * kq * nU
            @test other.admissible == (d_design > 0)      # the kernel's own floor refuses a form whose det is at rounding level
            if d_design == 0
                @test !is_determined(other.R) && other.R.reason === :form_inadmissible   # zero weight: no finite R
                @test other.det_R.reason === :form_inadmissible
            elseif d_design < 0
                @test is_determined(other.R) && 1 + _pb_val(other.det_R) < 0                # det = 1/d < -1
                @test other.lambda.reason === :form_inadmissible && other.twiss.reason === :form_inadmissible
            else
                @test abs(_pb_val(other.det_R) - 1 / d) <= c * eps() * kq * nU * max(1, norm(Rm))^2 / (w * d)^2
                @test abs(_pb_val(other.lambda)^2 - (1 - w)) <= c * eps() * kq * nU / min(w, 1 - w)^2
            end
        end
    end
end
@testset "Edwards-Teng: the uncoupled FODO has R = 0 and lambda = 1, zero projections and inadmissible forms carry their reasons, the map-route guards fire" begin
    # The FODO of validation/lattice_cells.jl rebuilt inline (kq = 1.6, nst 4,
    # integrator order 4) through `one_turn_matrix` on the tuple, 4x4 block.
    # The symmetric cell has tr M_xx = tr M_yy to roundoff (equal tunes), so the
    # map route's coincident-trace guard fires on it (asserted below) and the
    # quantitative checks use the cell detuned by kd -> kd (1 + 1e-3), still
    # exactly uncoupled, as Part A does for its closed-form route.
    kq_fodo = 1.6
    function pb_fodo4(kf, kd)
        qf = compile_runtime(QuadrupoleSpec(L=0.3, kn=(0.0, kf), nst=4, integrator_order=4))
        qd = compile_runtime(QuadrupoleSpec(L=0.3, kn=(0.0, kd), nst=4, integrator_order=4))
        dr = compile_runtime(DriftSpec(L=1.2))
        return one_turn_matrix((qf, dr, qd, dr)).matrix[1:4, 1:4]
    end
    Mexact = pb_fodo4(kq_fodo, -kq_fodo)
    @test abs(tr(Mexact[1:2, 1:2]) - tr(Mexact[3:4, 3:4])) <= 16 * eps() * norm(Mexact)
    @test Octopus._edwards_teng_from_map(Mexact; min_trace_gap=_PB_TRACE_GAP).form1.R.reason === :singular_coefficient
    M = pb_fodo4(kq_fodo, -kq_fodo * (1 + 1e-3))
    @test norm(M[1:2, 3:4]) == 0 && norm(M[3:4, 1:2]) == 0                    # exactly uncoupled
    c = 64
    f = _pb_frame(M)                                                            # mode 1 = the x mode (larger x-area)
    nU = norm(f.U)^2; kq = max(1, opnorm(M)) * opnorm(f.U)^2 / f.gap
    mr = Octopus._mais_ripken(f.U)
    @test abs(mr.kappa[1, 2]) <= c * eps() * kq * nU && abs(mr.kappa[2, 1]) <= c * eps() * kq * nU   # kappa_1y = kappa_2x = 0
    @test mr.phase_valid == (false, false)                                      # secondary projections vanish
    @test mr.phases[1].reason === :zero_projection && mr.phases[2].reason === :zero_projection
    @test abs(mr.beta[1, 1] * mr.gamma[1, 1] - mr.alpha[1, 1]^2 - 1) <= c * eps() * nU^2     # kappa_1x = 1: unit area (M5)
    for et in (Octopus._edwards_teng_from_normalizer(f.U, f.tunes; M4=M),
               Octopus._edwards_teng_direct(f.u1, f.u2; tunes=f.tunes, M4=M),
               Octopus._edwards_teng_from_map(M; min_trace_gap=_PB_TRACE_GAP))
        g = et.form1
        @test g.admissible && norm(_pb_val(g.R)) <= c * eps() * kq * nU          # R = 0 to roundoff
        @test abs(_pb_val(g.lambda) - 1) <= c * eps() * kq * nU                  # lambda = 1
        @test abs(_pb_val(et.u)) <= c * eps() * kq * nU
        @test abs(g.area_weight - 1) <= c * eps() * kq * nU
        t = _pb_val(g.twiss)
        # Against the cell's Courant-Snyder rule (validation/lattice_cells.jl `twiss(M)`, (T15)).
        for (j, blk) in enumerate((M[1:2, 1:2], M[3:4, 3:4]))
            cs = _pb_val(Octopus._twiss_from_block(blk))
            @test abs(t[j].beta - cs.beta) <= c * eps() * kq * nU * cs.beta
            @test abs(t[j].alpha - cs.alpha) <= c * eps() * kq * nU * max(1, abs(cs.alpha))
            @test abs(mod(t[j].mu - cs.mu + pi, 2pi) - pi) <= c * eps() * kq * nU
            @test abs(cs.mu - acos(tr(blk) / 2)) <= 16 * eps() || abs(cs.mu - (2pi - acos(tr(blk) / 2))) <= 16 * eps()   # the (E5) branch
        end
        @test _pb_val(g.reconstruction_residual).normalized <= c * eps() * kq * nU * max(1, norm(M))
        @test g.phases.reason === :zero_projection                              # (B4) with R = 0: denominators vanish
        # Form 2 under the x-first labelling has zero area weight: no finite R.
        @test !et.form2.admissible && et.form2.R.reason === :form_inadmissible
        @test abs(et.form2.area_weight) <= c * eps() * kq * nU
    end
    # With the labels swapped (mode 1 = the y mode, u_1x = 0), form 2 is the
    # admissible one with R = 0 and lambda = 1, and form 1 has no finite R:
    # "both forms admissible" for the uncoupled cell holds across the two
    # labellings, never within one.
    fs = _pb_frame(M; expected=reverse(f.tunes))
    @test fs.tunes == reverse(f.tunes)
    mrs = Octopus._mais_ripken(fs.U)
    @test mrs.phase_valid == (false, false) && abs(mrs.u - 1) <= c * eps() * kq * nU
    @test abs(mrs.beta[1, 1]) <= c * eps() * kq * nU                            # u_1x = 0: the design's zero-projection fixture
    @test mrs.vectors[1] == fs.u1                                               # no rephasing without a primary projection
    for k in (:beta, :alpha, :gamma, :kappa)
        @test getfield(mrs, k) == getfield(mr, k)[[2, 1], :]                      # phase-independent quantities: relabelled, unique
    end
    ets = Octopus._edwards_teng_from_normalizer(fs.U, fs.tunes; M4=M)
    @test ets.form2.admissible && norm(_pb_val(ets.form2.R)) <= c * eps() * kq * nU && abs(_pb_val(ets.form2.lambda) - 1) <= c * eps() * kq * nU
    @test !ets.form1.admissible && ets.form1.R.reason === :form_inadmissible
    etsm = Octopus._edwards_teng_from_map(M; min_trace_gap=_PB_TRACE_GAP, mode_traces=(2cos(fs.tunes[1]), 2cos(fs.tunes[2])))
    @test etsm.form2.admissible && norm(_pb_val(etsm.form2.R)) <= c * eps() * norm(M)^2
    @test etsm.form1.R.reason === :form_inadmissible
    # An inadmissible-form fixture: form 1 with det R = -0.5 leaves form 2 with
    # det R_2 = -2 (1 + det R_2 < 0), a finite R but no lambda, Twiss, blocks or phases.
    Ui = Octopus._edwards_teng_normalizer(1, [0.5 0.5; 1.5 0.5], 2.0, 0.3, 1.5, -0.4)
    eti = Octopus._edwards_teng_from_normalizer(Ui, (2pi * 0.7, 2pi * 0.31))
    @test eti.form1.admissible && !eti.form2.admissible
    @test is_determined(eti.form2.R) && abs(_pb_val(eti.form2.det_R) + 2) <= 64 * eps() * norm(Ui)^4
    @test eti.form2.area_weight < 0 && abs(eti.form2.area_weight + 1) <= 64 * eps() * norm(Ui)^2
    for fld in (:lambda, :twiss, :blocks, :phases, :reconstruction_residual)
        @test getfield(eti.form2, fld).reason === :form_inadmissible
    end
    @test_throws UndeterminedQuantityError determined_value(eti.form2.lambda)
    @test_throws ArgumentError Octopus._edwards_teng_V(2, [0.5 0.5; 1.5 0.5] .* 2)     # 1 + det R = -1: loud, not |.|
    # Map-route guards.
    Mhyp = _pb_blockdiag([2.0 0.0; 0.0 0.5], _pb_R(1.2))
    eth = Octopus._edwards_teng_from_map(Mhyp; min_trace_gap=_PB_TRACE_GAP)
    @test eth.form1.R.reason === :unstable_spectrum && eth.form2.R.reason === :unstable_spectrum
    @test eth.u.reason === :unstable_spectrum && !eth.form1.admissible
    @test eth.form1.twiss.reason === :unstable_spectrum
    @test eth.form1.area_weight == 0.0 && eth.form2.area_weight == 0.0        # never NaN: the reason is on R, det_R, lambda
    Meq = _pb_blockdiag(_pb_R(0.9), _pb_R(0.9))
    eteq = Octopus._edwards_teng_from_map(Meq; min_trace_gap=_PB_TRACE_GAP)
    @test eteq.form1.R.reason === :singular_coefficient
    @test eteq.form1.area_weight == 0.0 && eteq.form2.area_weight == 0.0 && !eteq.form1.admissible
    Mneg = _pb_blockdiag(_pb_R(0.9), _pb_R(-0.9))                              # equal traces too (cos is even)
    @test Octopus._edwards_teng_from_map(Mneg; min_trace_gap=_PB_TRACE_GAP).form1.R.reason === :singular_coefficient
    # A Krein quartet (complex mode traces, Delta < 0): positions mapped by
    # A = r R(theta), momenta by A^-T (Part A's fixture), a symplectic map with
    # eigenvalues r e^{+-i theta}, e^{+-i theta} / r.
    Mq = let A = 1.5 * _pb_R(1.0), B = transpose(inv(1.5 * _pb_R(1.0)))
        Mq = zeros(4, 4)
        Mq[1, 1] = A[1, 1]; Mq[1, 3] = A[1, 2]; Mq[3, 1] = A[2, 1]; Mq[3, 3] = A[2, 2]
        Mq[2, 2] = B[1, 1]; Mq[2, 4] = B[1, 2]; Mq[4, 2] = B[2, 1]; Mq[4, 4] = B[2, 2]
        Mq
    end
    @test norm(transpose(Mq) * _PB_S4 * Mq - _PB_S4) <= 64 * eps() * norm(Mq)^2
    @test (tr(Mq[1:2, 1:2]) - tr(Mq[3:4, 3:4]))^2 + 4 * det(Octopus._adjugate2(Mq[1:2, 3:4]) + Mq[3:4, 1:2]) < 0   # Delta < 0
    @test Octopus._edwards_teng_from_map(Mq; min_trace_gap=_PB_TRACE_GAP).form1.R.reason === :unstable_spectrum
    # Guards are ordered: coincident traces are reported before the trace bound.
    @test_throws ArgumentError Octopus._edwards_teng_from_map(M; min_trace_gap=0.0)
    @test_throws ArgumentError Octopus._edwards_teng_from_map(M; min_trace_gap=1e-8, mode_traces=(1.0, 1.0))
    @test_throws ArgumentError Octopus._edwards_teng_from_map(M; min_trace_gap=1e-8, mode_traces=(1.0,))
    @test_throws ArgumentError Octopus._edwards_teng_from_map(zeros(3, 3); min_trace_gap=1e-8)
    @test_throws ArgumentError Octopus._edwards_teng_from_normalizer(f.U, (1.0,))
    @test_throws ArgumentError Octopus._edwards_teng_from_normalizer(f.U, f.tunes; weight_rtol=-1.0)
    @test_throws ArgumentError Octopus._edwards_teng_direct(f.u1, f.u2; tunes=(NaN, 1.0))
    @test_throws ArgumentError Octopus._edwards_teng_from_normalizer(f.U, "ab")           # a non-numeric pair: ArgumentError, not isfinite(::Char)
    @test_throws ArgumentError Octopus._edwards_teng_direct(f.u1, f.u2; tunes=("a", "b"))
    # The frame methods take no keyword splat: a caller mode_traces / tunes cannot
    # silently override the frame's labels (unsupported keyword, loud).
    @test_throws MethodError Octopus._edwards_teng_from_map(f.frame; min_trace_gap=_PB_TRACE_GAP, mode_traces=(1.0, 2.0))
    @test_throws MethodError Octopus._edwards_teng_direct(f.frame; tunes=(1.0, 2.0))
    @test_throws MethodError Octopus._edwards_teng_from_normalizer(f.frame; tunes=(1.0, 2.0))
    # Direct route without tunes: R, lambda and admissibility, the rest :not_requested.
    etd0 = Octopus._edwards_teng_direct(f.u1, f.u2)
    @test etd0.form1.admissible && etd0.form1.twiss.reason === :not_requested && etd0.form1.reconstruction_residual.reason === :not_requested
    @test is_determined(etd0.form1.lambda)
end
@testset "Edwards-Teng: the Sagan-Rubin identities (T12) on the (T9) branch, and scaling invariance of R, lambda, det R, u, beta/alpha/gamma" begin
    c = 64
    n_sr = 0
    for M in _PB_MAPS[1:100]
        Mxx, Mxy, Myx, Myy = M[1:2, 1:2], M[1:2, 3:4], M[3:4, 1:2], M[3:4, 3:4]
        D = tr(Mxx) - tr(Myy)
        A = Octopus._adjugate2(Mxy) + Myx
        Delta = D^2 + 4 * det(A)
        Delta > 0 || continue
        n_sr += 1
        et = Octopus._edwards_teng_from_map(M; min_trace_gap=_PB_TRACE_GAP)   # (T9) labelling: mode 1 = larger x-area
        g = et.form1
        @test g.admissible                                                       # the (T9) branch has -1 < det R <= 1 (T10)
        R = _pb_val(g.R); d = _pb_val(g.det_R); lam = _pb_val(g.lambda)
        nM = max(1, norm(M))^2
        @test -1 < d <= 1 + c * eps() * nM
        # (T10): det R and lambda^2 in closed form.
        @test abs(d - (sqrt(Delta) - abs(D)) / (sqrt(Delta) + abs(D))) <= c * eps() * nM^2 / Delta
        @test abs(lam^2 - (1 + abs(D) / sqrt(Delta)) / 2) <= c * eps() * nM / Delta
        # (T12): lambda^2 + det(lambda adj R) = 1 and the coupling block in Sagan-Rubin form.
        @test abs(lam^2 + det(lam * Octopus._adjugate2(R)) - 1) <= c * eps() * nM^2 / Delta
        s = D == 0 ? 1.0 : sign(D)
        @test norm(lam * Octopus._adjugate2(R) + s * (Mxy + Octopus._adjugate2(Myx)) / (lam * sqrt(Delta))) <= c * eps() * nM^2 / Delta
        # (T7): Delta equals the squared separation of the (T11) block traces.
        b = _pb_val(g.blocks)
        @test abs((tr(b[1]) - tr(b[2]))^2 - Delta) <= c * eps() * nM^2
        @test s * (tr(b[1]) - tr(b[2])) >= 0                                     # s = sign(tr Mbar_1 - tr Mbar_2): the (T9) branch orders by x-area, not by trace
        # The (T9) labelling agrees with the eigen frame labelled by larger x-area.
        f = _pb_frame(M)
        kq = max(1, opnorm(M)) * opnorm(f.U)^2 / f.gap
        @test abs(mod(_pb_val(g.twiss)[1].mu - f.tunes[1] + pi, 2pi) - pi) <= c * eps() * kq * norm(f.U)^2 / minimum(abs.(sin.(f.tunes)))
    end
    @test n_sr == 100                     # every fixture map reached the (T9) branch; a silent skip would show here
    # Scaling invariance (design table rows: tunes, det R, lambda, kappa, u
    # unchanged; R = diag(a_2, 1/a_2)^{-1} R~ diag(a_1, 1/a_1); beta_ja/a_a^2,
    # alpha_ja, gamma_ja a_a^2), three scalings on ten maps. The frame is
    # rebuilt on the scaled map, so the eigenvector chord enters: kappa =
    # kq cond(C)^2 ||U||^2.
    for M in _PB_MAPS[1:10], factors in ((0.5, 2.0), (3.0, 0.25), (1.7, 1.7))
        rec = Octopus._reciprocal_scaling(M, factors)
        Ms = Octopus._scale_map(rec, M)
        f = _pb_frame(M); fs = _pb_frame(Ms; expected=f.tunes)
        condC = maximum(factors)^2 * maximum(1 ./ factors)^2
        kq = max(1, opnorm(M)) * max(opnorm(f.U), opnorm(fs.U))^2 / min(f.gap, fs.gap) * condC
        nU = max(norm(f.U), norm(fs.U))^2
        @test maximum(abs.(fs.tunes .- f.tunes)) <= c * eps() * kq
        mr = Octopus._mais_ripken(f.U); mrs = Octopus._mais_ripken(fs.U)
        @test norm(mrs.kappa - mr.kappa) <= c * eps() * kq * nU
        @test abs(mrs.u - mr.u) <= c * eps() * kq * nU
        for j in 1:2, a in 1:2
            b, al, ga = Octopus._unscale_twiss(rec, a, mrs.beta[j, a], mrs.alpha[j, a], mrs.gamma[j, a])
            @test abs(b - mr.beta[j, a]) <= c * eps() * kq * nU * max(1, mr.beta[j, a])
            @test abs(al - mr.alpha[j, a]) <= c * eps() * kq * nU * max(1, abs(mr.alpha[j, a]))
            @test abs(ga - mr.gamma[j, a]) <= c * eps() * kq * nU * max(1, mr.gamma[j, a])
        end
        et = Octopus._edwards_teng_from_normalizer(f.U, f.tunes; M4=M)
        ets = Octopus._edwards_teng_from_normalizer(fs.U, fs.tunes; M4=Ms)
        for (g, gs) in ((et.form1, ets.form1), (et.form2, ets.form2))
            @test g.admissible == gs.admissible
            R = _pb_val(g.R); kR = nU / abs(g.area_weight)
            @test norm(Octopus._unscale_edwards_teng_R(rec, _pb_val(gs.R)) - R) <= c * eps() * kq * kR * max(1, norm(R))
            @test abs(_pb_val(gs.det_R) - _pb_val(g.det_R)) <= c * eps() * kq * kR * max(1, norm(R))^2
            @test abs(gs.area_weight - g.area_weight) <= c * eps() * kq * nU
            g.admissible || continue
            @test abs(_pb_val(gs.lambda) - _pb_val(g.lambda)) <= c * eps() * kq * kR^2
            t = _pb_val(g.twiss); ts = _pb_val(gs.twiss)
            for j in 1:2
                # Mode j's unit-area Twiss is the projection onto the plane carrying it (form 1: mode 1 -> x, mode 2 -> y).
                plane = g.form == 1 ? j : 3 - j
                b, al, ga = Octopus._unscale_twiss(rec, plane, ts[j].beta, ts[j].alpha, ts[j].gamma)
                @test abs(b - t[j].beta) <= c * eps() * kq * kR * t[j].beta
                @test abs(al - t[j].alpha) <= c * eps() * kq * kR * max(1, abs(t[j].alpha))
                @test abs(ga - t[j].gamma) <= c * eps() * kq * kR * t[j].gamma
            end
        end
    end
end
# Twiss analysis stage 3: mode clusters, Krein classification, the dispersion
# ambiguity set and the resolution chord (src/analysis/mode_clusters.jl and
# src/analysis/degenerate_dispersion.jl; dossier D1-D9). The measurements
# behind every tolerance are in docs/history/twiss_dispersion_analysis_history.md,
# "2026-09-12: stage 3 landed", sections "Parts A1 and A2", "Part B" and
# "Derived windows" (the standalone runners it names are git-ignored and
# substitute for neither lane). Every tolerance below is c eps kappa with c
# measured there. The `_st3_` block first: the test-local fixture library
# (analytic builders and a seeded RNG, no git-ignored file) and the cluster
# helper on `_mode_clusters`.
# Stage 3 test-local fixture library (Part B). ASCII only. No dependency on
# any git-ignored file: every fixture is rebuilt analytically or from a seeded
# RNG. `_st3_cluster_frame` is the design probe's `cluster_basis` +
# `normalize_cluster`, kept ONLY for the one agreement witness against Part
# A's `_mode_clusters` (the pins testset); every other test goes through
# `_st3_cluster` below.
#
# Conventions: coordinates (x, px, y, py[, z, pz]); S_2 = [0 1; -1 0];
# R(mu) = [cos mu, sin mu; -sin mu, cos mu]; oriented eigenvalue e^{-i mu},
# frame normalization u' S u = -2i. The isospectral family is ported from the
# paper's trial_015_verify.py (`split_map`, `readouts`, `spinor`), which uses
# the e^{+i mu} convention for its complex frame `v`; only REAL outputs of
# that port (the endpoint maps, the expected eta, the diameter) are consumed,
# so the convention difference (v = conj(u)) cannot leak (pitfall 10).

const _ST3_J2 = [0.0 1.0; -1.0 0.0]
"The symplectic form S_d = diag(S_2, ...) for even d."
_st3_symplectic_form(d::Integer) = kron(Matrix{Float64}(I, div(d, 2), div(d, 2)), _ST3_J2)
"R(mu) = [cos mu, sin mu; -sin mu, cos mu] (the shared rotation convention)."
_st3_rot(mu::Real) = [cos(mu) sin(mu); -sin(mu) cos(mu)]
"Block-diagonal concatenation of square matrices."
function _st3_block_diag(ms::AbstractMatrix...)
    n = sum(size(m, 1) for m in ms)
    out = zeros(promote_type(map(eltype, ms)...), n, n)
    i = 1
    for m in ms
        r = i:i + size(m, 1) - 1
        out[r, r] = m
        i += size(m, 1)
    end
    return out
end
"""
    _st3_random_symplectic(rng, d, scale) -> Matrix{Float64}

W = exp(scale * S_d (K + K^T)) for a Gaussian K (the design probe's `randsymp`):
an exactly symplectic random conjugation for manufactured fixtures.
"""
function _st3_random_symplectic(rng::AbstractRNG, d::Integer, scale::Real)
    K = randn(rng, d, d)
    return exp(scale * _st3_symplectic_form(d) * (K + transpose(K)))
end
"""
    _st3_rolled_fodo(theta; eps=0.0) -> Matrix{Float64} (4 x 4)

The rolled equal-tune FODO cell of theory 13.10 (probe lines 284-330,
verbatim): L_q = 0.2, K_1 = +-1, drifts 1.0, every quadrupole rolled by
`theta`; M4 = C(theta) diag(A_x, A_y) C(theta)^T with A_x = D Q_D D Q_F and
A_y = D Q_F D Q_D. With `eps != 0` the defocusing quadrupole is detuned to
K_1D = -(1 + eps): the x plane sees quad(-1 - eps), the y plane quad(+1 + eps)
(a quadrupole focuses in one plane and defocuses in the other), which splits
the pair (the four controls eps in (1e-3, 1e-6, 1e-9, 1e-12) of the table).
"""
function _st3_rolled_fodo(theta::Real; eps::Real=0.0)
    L = 0.2; k = 1.0; w = sqrt(abs(k)); a = w * L
    QF = [cos(a) sin(a)/w; -w*sin(a) cos(a)]
    QD = [cosh(a) sinh(a)/w; w*sinh(a) cosh(a)]
    Dr = [1.0 1.0; 0.0 1.0]
    Rt = kron([cos(theta) -sin(theta); sin(theta) cos(theta)], Matrix{Float64}(I, 2, 2))
    if eps == 0
        Ax = Dr * QD * Dr * QF
        Ay = Dr * QF * Dr * QD
        return Rt * _st3_block_diag(Ax, Ay) * transpose(Rt)
    end
    wd = sqrt(1 + eps); ad = wd * L
    QDe = [cosh(ad) sinh(ad)/wd; wd*sinh(ad) cosh(ad)]          # quad(-1-eps), x plane
    QFe = [cos(ad) sin(ad)/wd; -wd*sin(ad) cos(ad)]             # quad(+1+eps), y plane
    Axe = Dr * QDe * Dr * QF
    Aye = Dr * QFe * Dr * QD
    return Rt * _st3_block_diag(Axe, Aye) * transpose(Rt)
end
"""
    _st3_fodo_pins() -> NamedTuple

The four pinned numbers of the exact rolled FODO (theory 13.10 and the stage 3
fixture table): cos mu, the tune (both members), the Gram minimum in the
orthonormal Schur basis, and the roll used by the pins (pi/4). The detuned
controls' complex gaps and ||M||_2 are derived by the tests from the maps
themselves, never typed.
"""
_st3_fodo_pins() = (cos_mu=0.9744003972058644, tune=0.0360896443733161,
                   gram_minimum=0.0838222432933016, theta=pi / 4)
# ---- isospectral family (port of trial_015_verify.py, seed there 150926) ----

const _ST3_PAULI = (ComplexF64[0 1; 1 0], ComplexF64[0 -im; im 0], ComplexF64[1 0; 0 -1])
const _ST3_MU, _ST3_GAMMA = 0.73, 1.41
"""
    _st3_readouts(V) -> (hs, center, F)

Port of trial 015 `readouts` for a 6 x 2 complex frame `V`: the Hermitian
forms `h_a` (a = 1:4) with `eta_a(c) = c' h_a c` for the member `V c`, the
center `tr(h_a) / 2` and the factor `F[a, k] = tr(h_a sigma_k) / 2`, so that
`eta(c) = center + F n(c)` with `n_k = c' sigma_k c` the Bloch vector (N12).
Written for the paper's frame convention (`V` with V^T S V ... = +2i,
V = conj(U)); for OUR frame `U` (u' S u = -2i) pass `conj(U)`, or use
`_st3_readouts_frame(U)` which does that. Real outputs only are consumed.
"""
function _st3_readouts(V::AbstractMatrix{<:Complex})
    Vh = V'                      # 2 x 6, rows are conj of the frame's rows
    a = Vh[:, 5]                 # z row, conjugated
    hs = Matrix{ComplexF64}[]
    for i in 1:4
        b = Vh[:, i]
        push!(hs, (a * b' - b * a') / (2im))
    end
    center = [real(tr(h)) / 2 for h in hs]
    F = [real(tr(h * s)) / 2 for h in hs, s in _ST3_PAULI]
    return (hs=hs, center=center, F=F)
end
"""
    _st3_readouts_frame(U) -> (hs, center, F)

The readouts in the NOTE's convention for a 6 x m frame `U` (u' S u = -2i):
`eta_a(c) = c' H_a c` with `H_a = (conj(r_a) r_z^T - conj(r_z) r_a^T) / (2i)`,
`r_a = U[a, :]` the a-th row, so that `-Im(conj(u_z) u_a)` of (D12) is the
Hermitian form of the coefficients. For m = 2, `center_a = tr(H_a) / 2`,
`F[a, k] = tr(H_a sigma_k) / 2` and `eta(c) = center + F n(c)`, `n_k = c'
sigma_k c`. Relation to the paper port `_st3_readouts(conj(U))`: the same
center and the same `F` except the sign of the sigma_2 column, because the
Bloch vector of conj(c) flips n_2 (pitfall 10: complex quantities differ by
conjugation, real outputs agree up to that relabelling).
"""
function _st3_readouts_frame(U::AbstractMatrix{<:Complex})
    m = size(U, 2)
    rz = U[5, :]
    hs = Matrix{ComplexF64}[]
    for a in 1:4
        ra = U[a, :]
        push!(hs, (conj(ra) * transpose(rz) - conj(rz) * transpose(ra)) / (2im))
    end
    center = [real(tr(h)) / 2 for h in hs]
    F = m == 2 ? [real(tr(h * s)) / 2 for h in hs, s in _ST3_PAULI] : zeros(4, 0)
    return (hs=hs, center=center, F=F)
end
"""
    _st3_spinor(n) -> Vector{ComplexF64}

Port of trial 015 `spinor`: the unit eigenvector with the LARGEST eigenvalue
of `sum_k n_k sigma_k`, so its Bloch vector `c' sigma_k c` equals `n / ||n||`.
"""
function _st3_spinor(n::AbstractVector{<:Real})
    h = sum(n[k] * _ST3_PAULI[k] for k in 1:3)
    return eigen(Hermitian(h)).vectors[:, end]
end
"""
    _st3_split_map(W, u, eps) -> Matrix{Float64}

Port of trial 015 `split_map` (lines 36-41): with `v = W[:, [1, 5]] + i W[:,
[2, 6]]` the paper-convention frame of the degenerate x and z pairs, the
member `v u` and its Krein-orthogonal partner `v u_perp`, `u_perp =
(-conj(u_2), conj(u_1))`, form the real basis `B = [Re(v u), Im(v u), W[:, 3],
W[:, 4], Re(v u_perp), Im(v u_perp)]` and return `B diag(R(mu + eps),
R(gamma), R(mu - eps)) B^{-S}` (the symplectic inverse). The map has spectrum
{mu +- eps, gamma} for every `u`; the SELECTED member `v u` carries mu + eps.
"""
function _st3_split_map(W::AbstractMatrix{<:Real}, u::AbstractVector{<:Complex}, eps::Real)
    v = W[:, [1, 5]] + im * W[:, [2, 6]]
    up = [-conj(u[2]), conj(u[1])]
    first, second = v * u, v * up
    B = hcat(real(first), imag(first), W[:, 3], W[:, 4], real(second), imag(second))
    S6 = _st3_symplectic_form(6)
    Binv = -S6 * transpose(B) * S6
    return B * _st3_block_diag(_st3_rot(_ST3_MU + eps), _st3_rot(_ST3_GAMMA), _st3_rot(_ST3_MU - eps)) * Binv
end
"""
    _st3_isospectral_family(rng, eps; spinors=nothing) -> NamedTuple

The trial-015 isospectral family with Julia's RNG: `H` symmetric Gaussian
scaled by 0.07, `W = exp(S_6 H)`, the degenerate limit map `M = W
diag(R(0.73), R(1.41), R(0.73)) W^{-S}`, the paper frame `v` of the x and z
pairs, the factor `F` of `_st3_readouts(v)`, the axis = first right singular
vector of `F`, the spinors `u_+ = spinor(+axis)`, `u_- = spinor(-axis)`, the
endpoint maps `M_plus = split_map(W, u_+, eps)`, `M_minus = split_map(W, u_-,
eps)`, the expected dispersions `eta_plus`, `eta_minus` (the pz column of the
real projector `Im(w w') S_6` of the selected member `w = v u`, rows 1:4)
and the diameter `2 sigma_1(F)`. `spinors=(u_+, u_-)` overrides the two
spinors (the injection "same spinor at both endpoints" uses it).
"""
function _st3_isospectral_family(rng::AbstractRNG, eps::Real; spinors=nothing)
    H = randn(rng, 6, 6); H = (H + transpose(H)) * 0.07
    S6 = _st3_symplectic_form(6)
    W = exp(S6 * H)
    Winv = -S6 * transpose(W) * S6
    M = W * _st3_block_diag(_st3_rot(_ST3_MU), _st3_rot(_ST3_GAMMA), _st3_rot(_ST3_MU)) * Winv
    v = W[:, [1, 5]] + im * W[:, [2, 6]]
    rd = _st3_readouts(v)
    sv = svd(rd.F)
    axis = sv.V[:, 1]
    up, um = spinors === nothing ? (_st3_spinor(axis), _st3_spinor(-axis)) : spinors
    eta_of_member(w) = (imag(w * w') * S6)[1:4, 6]
    return (M_plus=_st3_split_map(W, up, eps), M_minus=_st3_split_map(W, um, eps), W=W, M=M,
            eta_plus=eta_of_member(v * up), eta_minus=eta_of_member(v * um),
            diameter=2 * sv.S[1], F=rd.F, center=rd.center, axis=axis, spinors=(up, um))
end
# ---- crab map (trial 011), defective spectator, 6D block fixtures ----------

"""
    _st3_crab_map(k; ax=0.85, ay=2.1, az=-0.75) -> Matrix{Float64}

Trial 011 `crab_map`: `diag(R(ax), R(ay), R(az)) C_k` with the thin crab kick
`C_k`: `p_x -= k z`, `p_z -= k x` (`C_k[2, 5] = -k`, `C_k[6, 1] = -k`).
"""
function _st3_crab_map(k::Real; ax::Real=0.85, ay::Real=2.1, az::Real=-0.75)
    Ck = Matrix{Float64}(I, 6, 6); Ck[2, 5] = -k; Ck[6, 1] = -k
    return _st3_block_diag(_st3_rot(ax), _st3_rot(ay), _st3_rot(az)) * Ck
end
"""
    _st3_crab_kc(; ax=0.85, az=-0.75) -> Float64

Trial 011 critical kick `k_c = |cos ax - cos az| / sqrt(-sin ax sin az)` at
which the x and z pairs (opposite Krein signs) collide; 0.1002018291014 at the
defaults (the paper's value, asserted by the tests).
"""
_st3_crab_kc(; ax::Real=0.85, az::Real=-0.75) = abs(cos(ax) - cos(az)) / sqrt(-sin(ax) * sin(az))
"""
    _st3_defective_spectator(mu) -> Matrix{Float64} (4 x 4)

The design probe's defective block (lines 73-75): `Jd = [R(mu) 0.2 R(mu); 0
R(mu)]` interleaved by the permutation [1, 3, 2, 4] into (x, px, y, py)
order. Symplectic, eigenvalues e^{+-i mu} each of multiplicity two in one
2 x 2 Jordan block per sign; its powers grow linearly.
"""
function _st3_defective_spectator(mu::Real)
    R = _st3_rot(mu)
    Jd = [R 0.2*R; zeros(2, 2) R]
    perm = [1, 3, 2, 4]
    return Jd[perm, perm]
end
"diag(R(0.73), R(1.41), R(0.73)): the definite x-z pair of the fixture table."
_st3_definite_pair_6d() = _st3_block_diag(_st3_rot(0.73), _st3_rot(1.41), _st3_rot(0.73))
"diag(R(mu), R(mu), R(mu)): three coincident definite modes (N13)."
_st3_definite_triple_6d(mu::Real) = _st3_block_diag(_st3_rot(mu), _st3_rot(mu), _st3_rot(mu))
"diag(R(0.73), R(1.41), R(-0.73)): the indefinite N15 fixture."
_st3_indefinite_6d() = _st3_block_diag(_st3_rot(0.73), _st3_rot(1.41), _st3_rot(-0.73))
"diag(R(0.73), R(1.41), R(-0.73 - delta)): the near-collision of opposite Krein signs."
_st3_near_collision_6d(delta::Real) = _st3_block_diag(_st3_rot(0.73), _st3_rot(1.41), _st3_rot(-0.73 - delta))
"""
    _st3_n15_vector(t) -> Vector{ComplexF64}

The N15 family `u(t) = i sinh t (e_x + i e_px) + cosh t (e_z - i e_pz)` on
`_st3_indefinite_6d()`: eigenvalue e^{+i 0.73}, u' S u = -2i, eta_x(t) =
-sinh t cosh t, h(t) = cosh^2 t (theory 13.6, "Definiteness is essential").
"""
function _st3_n15_vector(t::Real)
    e = Matrix{ComplexF64}(I, 6, 6)
    return im * sinh(t) * (e[:, 1] + im * e[:, 2]) + cosh(t) * (e[:, 5] - im * e[:, 6])
end
"""
    _st3_cluster_frame(M, center, radius) -> NamedTuple

TEST-LOCAL cluster-frame builder: the design probe's `cluster_basis` +
`normalize_cluster`, kept for ONE agreement witness against `_st3_cluster`
(Part A's `_mode_clusters`) on P_c and G_c. Ordered
complex Schur on the eigenvalues within `radius` of `center` (the circle must
isolate one half-cluster, excluding its conjugate group); Gram `H = (i/2) Q' S
Q` symmetrized; requires H positive definite (an error otherwise: the caller
picks the oriented half by `center = e^{-i mu}`); frame `U = Q H^{-1/2}`
(N20); `P = -Im(U U') S`, `G = Re(U U')` (N5); `kappa_frame = ||U||_2^2`;
`internal_gap` = the smallest distance between the selected eigenvalues (0 for
m = 1); `T = (i/2) U' S M U` (N21).
"""
function _st3_cluster_frame(M::AbstractMatrix{<:Real}, center::Number, radius::Real)
    d = size(M, 1)
    S = _st3_symplectic_form(d)
    F = schur(complex(Matrix{Float64}(M)))
    sel = [abs(z - center) < radius for z in F.values]
    m = count(sel)
    1 <= m <= div(d, 2) || error("_st3_cluster_frame: the circle must isolate an admissible cluster, got m = $(m)")
    Fo = ordschur(F, sel)
    Q = Fo.Z[:, 1:m]
    H = (im / 2) * (Q' * S * Q); H = (H + H') / 2
    lam, V = eigen(Hermitian(H))
    minimum(lam) > 0 || error("_st3_cluster_frame: the cluster Gram is not positive definite (eigenvalues $(lam))")
    U = Q * (V * Diagonal(1 ./ sqrt.(lam)) * V')
    UU = U * U'
    vals = Fo.values[1:m]
    gap = m == 1 ? 0.0 : minimum(abs(vals[i] - vals[j]) for i in 1:m for j in 1:m if i != j)
    return (U=U, P=-imag(UU) * S, G=real(UU), Q=Q, H=H, gram_eigenvalues=lam, eigenvalues=vals,
            multiplicity=m, kappa_frame=opnorm(U, 2)^2, internal_gap=gap, T=(im / 2) * (U' * S * M * U),
            schur_backward_error=norm(M * Fo.Z - Fo.Z * Fo.T))
end
# The cluster of `M` selected by a circle |rho - center| < radius in the
# eigenvalue plane, through Part A's `_mode_clusters` (the design probe's
# builder `_st3_cluster_frame` above stays for ONE agreement witness). With
# `explicit=false` the automatic clustering must contain a cluster whose
# members are exactly the selection and its conjugates (an error otherwise,
# loud: the test then says what it expected); with `explicit=true` the
# selection and its conjugates form one component of an explicit partition,
# every other conjugate pair its own component (the design's "treated as one
# cluster" reading of a split map). Returns the probe builder's fields read
# from the cluster (`U` = the cluster frame, `P` = -Im(U U') S and `G` = the
# cluster covariance of (N5), `nothing` when the cluster has no frame) plus
# the cluster and the whole report.
# The stage 3 block's ONE derivation of rho_M0 (A1's `_mc_rho0` is an alias of it). It repeats stage 2's
# `_eig4d_rho` (defined in the stage 2 block above) on purpose: the block is extracted standalone by OUT/run_stage3_block.jl.
_st3_rho(M) = Octopus._perturbation_scale(M, Octopus._symplectic_defect(M).frobenius).scale
function _st3_cluster(M::AbstractMatrix{<:Real}, center::Number, radius::Real;
                      explicit::Bool=false, rho_M0::Real=_st3_rho(M), kw...)
    d = size(M, 1)
    r0 = Octopus._mode_clusters(M; rho_M0=rho_M0, kw...)
    rho = r0.eigenvalues
    sel = findall(z -> abs(z - center) < radius, rho)
    isempty(sel) && error("_st3_cluster: no eigenvalue of $(rho) within $(radius) of $(center)")
    partner(j) = r0.conjugate_partner[j]
    block = sort(unique(vcat(sel, [partner(j) for j in sel if partner(j) != 0])))
    if explicit
        part = Vector{Int}[block]
        for j in 1:d
            j in block && continue
            p = partner(j)
            p != 0 && p < j && continue          # its pair was pushed when p came up
            push!(part, p == 0 ? [j] : sort([j, p]))
        end
        r = Octopus._mode_clusters(M; rho_M0=rho_M0, partition=part, kw...)
    else
        r = r0
    end
    idx = findfirst(c -> sort(c.members) == block, r.clusters)
    idx === nothing && error("_st3_cluster: no cluster of $(M) has members $(block); the clusters are " *
                             "$([(c.members, c.classification) for c in r.clusters]) (explicit = $(explicit))")
    c = r.clusters[idx]
    S = _st3_symplectic_form(d)
    has_frame = Octopus.is_determined(c.frame)
    U = has_frame ? determined_value(c.frame) : nothing
    return (U=U, P=has_frame ? -imag(U * U') * S : nothing,
            G=has_frame ? determined_value(c.covariance) : nothing,
            Q=c.schur_basis, H=c.gram_matrix, gram_eigenvalues=c.gram_eigenvalues, eigenvalues=c.eigenvalues,
            multiplicity=length(c.half_members), kappa_frame=has_frame ? determined_value(c.kappa_frame) : Inf,
            internal_gap=c.internal_gap, T=has_frame ? determined_value(c.restricted_map) : nothing,
            schur_backward_error=r.schur_backward_error, cluster=c, report=r, index=idx)
end
# Stage 3 Part A1: mode clusters (dossier D1-D8). Every tolerance is
# c * eps * kappa with c measured (report_A1.md).
const _MC_EPS = eps(Float64)
const _MC_SEED = 20260911
_mc_R(mu) = Octopus._rotation2(mu)
_mc_bd(ms...) = cat(ms...; dims=(1, 2))
_mc_eye(n) = Matrix{Float64}(I, n, n)
_mc_rho0(M) = _st3_rho(M)
_mc_run(M; kw...) = Octopus._mode_clusters(M; rho_M0=_mc_rho0(M), kw...)
# A1's fixture names point at Part B's builders (one coding of each fixture; review 2026-09-12):
# the rolled equal-tune FODO of theory 13.10 at roll pi/4 with the y-plane quad detuned to (1 + ep),
# the defective spectator Jd = [R(mu) 0.2 R(mu); 0 R(mu)] interleaved, and W = exp(scale S (K + K')).
_mc_rolled_fodo(ep=0.0) = _st3_rolled_fodo(pi / 4; eps=ep)
_mc_defective(mu=0.73) = _st3_defective_spectator(mu)
_mc_randsymp(rng, d, scale) = _st3_random_symplectic(rng, d, scale)
_mc_by_first(r) = r.clusters   # clusters are already sorted by first member
_mc_cluster_of(r, j) = r.clusters[findfirst(c -> j in c.members, r.clusters)]
@testset "Mode clusters: pinned vocabulary and documented structs" begin
    @test Octopus.CLUSTER_CLASSIFICATIONS === (:definite, :indefinite, :unresolved, :unstable, :unit_eigenvalue)
    doc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, :CLUSTER_CLASSIFICATIONS)))
    listed = Symbol[]
    for m in eachmatch(r"^\s*\* `:(\w+)`"m, doc)
        push!(listed, Symbol(m.captures[1]))
    end
    for m in eachmatch(r"\* `:(\w+)` --", doc)
        s = Symbol(m.captures[1]); s in listed || push!(listed, s)
    end
    @test Set(listed) == Set(Octopus.CLUSTER_CLASSIFICATIONS)
    @test length(listed) == length(Octopus.CLUSTER_CLASSIFICATIONS)
    for T in (Octopus.ClusterMode, Octopus.ModeCluster, Octopus.ModeClusters)
        doc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, nameof(T))))
        @test !occursin("No documentation found", doc)
        for f in fieldnames(T)
            @test occursin("`$(f)`", doc)
        end
    end
    # Every function the two stage 3 files define is documented. The list is DERIVED from the method
    # tables (AGENTS.md "derive, don't hand-copy"; review 2026-09-12 found two undocumented functions
    # behind the earlier hand list of ten names), so a new undocumented function fails here.
    stage3_files = ("mode_clusters.jl", "degenerate_dispersion.jl")
    undocumented = String[]; ndefined = 0
    for n in names(Octopus; all=true)
        s = String(n)
        (startswith(s, "#") || !isdefined(Octopus, n)) && continue
        obj = getfield(Octopus, n)
        obj isa Function || continue
        any(m -> any(f -> endswith(String(m.file), f), stage3_files), methods(obj)) || continue
        ndefined += 1
        occursin("No documentation found", string(Base.Docs.doc(Base.Docs.Binding(Octopus, n)))) && push!(undocumented, s)
    end
    @test undocumented == String[]
    @test ndefined >= 30                                   # 35 functions on 2026-09-12: the derivation saw them
    # The default chord is PROVISIONAL (Part D freezes the measured value; dossier D1): pin the admissible
    # range, never the literal (review 2026-09-12: "a test that pins the literal 1e-4 is a finding to fix").
    @test 0 < Octopus._DEFAULT_RESOLUTION_CHORD <= 2
    # Every PROVISIONAL constant of both files, derived from the source text (`^const _NAME = `), must say
    # PROVISIONAL in its docstring; the count pins the nine the dossier lists (six of A1, three of B).
    stage3_paths = unique(String(first(methods(f)).file) for f in (Octopus._mode_clusters, Octopus._dispersion_ambiguity_set))
    @test length(stage3_paths) == 2
    provisional = Symbol[]
    for path in stage3_paths, m in eachmatch(r"^const (_[A-Z][A-Z0-9_]*(?:MULTIPLIER|CHORD)) = "m, read(path, String))
        push!(provisional, Symbol(m.captures[1]))
    end
    @test length(provisional) == 9 && :_DEFAULT_RESOLUTION_CHORD in provisional
    @test :_CLUSTER_FRAME_N4_MULTIPLIER in provisional && :_AMBIGUITY_PSD_MULTIPLIER in provisional
    for c in provisional
        @test occursin("PROVISIONAL", string(Base.Docs.doc(Base.Docs.Binding(Octopus, c))))
        @test getfield(Octopus, c) isa Float64 && getfield(Octopus, c) > 0
    end
    # DETERMINATION_REASONS is untouched: every reason this file uses is already a member.
    for r in (:cluster_unresolved, :indefinite_cluster, :unresolved_defective, :unstable_spectrum, :unit_eigenvalue, :none)
        @test r in Octopus.DETERMINATION_REASONS
    end
end
@testset "Mode clusters: rolled equal-tune FODO (13.10) and its detuned controls" begin
    S4 = Octopus._symplectic_form(4)
    M = _mc_rolled_fodo()
    r = _mc_run(M)
    @test r.partition_source === :auto
    @test length(r.clusters) == 1
    c = r.clusters[1]
    @test c.classification === :definite && c.reason === :cluster_unresolved && !c.resolved && !c.forced
    @test length(c.half_members) == 2 && sort(c.members) == [1, 2, 3, 4]
    @test r.degeneracy_status === :degenerate
    cosmu = 0.9744003972058644; mu0 = acos(cosmu)
    @test abs(tr(M) / 4 - cosmu) <= 8 * _MC_EPS                      # measured 1.1 eps
    @test all(abs.(c.tunes ./ (2pi) .- 0.0360896443733161) .<= 1e-13)  # pin (13.10); split 2e-15
    @test abs(minimum(c.gram_eigenvalues) - 0.0838222432933016) <= 1e-12   # paper pin; measured 7e-15
    kap = determined_value(c.kappa_frame)                                                 # 11.93
    @test norm(determined_value(c.projector) - I) <= 128 * _MC_EPS * kap                  # measured 17.6 eps kappa
    Sig = -(M - cosmu * I) * S4 / sin(mu0)
    @test norm(determined_value(c.covariance) - Sig) <= 256 * _MC_EPS * kap                # N7; measured 32.4 eps kappa
    @test minimum(eigvals(Symmetric(determined_value(c.covariance)))) > 0.08
    @test norm(M * determined_value(c.covariance) * M' - determined_value(c.covariance)) <= 64 * _MC_EPS * kap   # measured 8.4 eps kappa
    T = determined_value(c.restricted_map)
    @test norm(T - exp(-im * mu0) * I) <= 64 * _MC_EPS * kap           # N21 at exact degeneracy; measured 0.33 eps kappa
    @test determined_value(c.frame_residuals).unitarity <= 64 * _MC_EPS * determined_value(c.kappa_frame)
    @test determined_value(c.residuals).minimal_polynomial <= 64 * _MC_EPS
    @test maximum(c.chord_matrix) == 2.0
    @test c.modes.status === :unavailable && c.modes.reason === :cluster_unresolved
    @test abs(determined_value(c.kappa_frame) - 1 / minimum(c.gram_eigenvalues)) <= 64 * _MC_EPS * determined_value(c.kappa_frame)
    # (T7) discriminant zero: the Edwards-Teng branch does not exist here.
    J2 = [0.0 1.0; -1.0 0.0]; adj(K) = -J2 * K' * J2
    Delta = (tr(M[1:2, 1:2]) - tr(M[3:4, 3:4]))^2 + 4det(adj(M[1:2, 3:4]) + M[3:4, 1:2])
    @test abs(Delta) <= 64 * _MC_EPS * opnorm(M)^2                     # measured 6e-33 (exact cancellation)
    # Receipt: the single candidate merged with chord 2 (gap at roundoff); its kappa is the frame estimate
    # 1 / lambda_min of the union's Gram, the pinned 13.10 minimum.
    @test length(r.resolution_receipt) == 1 && r.resolution_receipt[1].merged && r.resolution_receipt[1].chord == 2.0
    @test r.resolution_receipt[1].kappa_source === :frame
    @test abs(r.resolution_receipt[1].kappa - 1 / 0.0838222432933016) <= 1e-9 * (1 / 0.0838222432933016)
    # Detuned controls: gaps pinned, resolved at 1e-3, 1e-6, 1e-9, unresolved at 1e-12.
    pinned_gap = Dict(1e-3 => 2.133e-3, 1e-6 => 2.134e-6, 1e-9 => 2.134e-9, 1e-12 => 2.134e-12)
    chords = Dict{Float64,Float64}()
    for ep in (1e-3, 1e-6, 1e-9, 1e-12)
        Me = _mc_rolled_fodo(ep)
        @test abs(opnorm(Me) - 2.980) <= 1e-3
        re = _mc_run(Me)
        up = sort(filter(z -> imag(z) > 0, re.eigenvalues); by=angle)
        g = abs(up[1] - up[2])
        @test abs(g - pinned_gap[ep]) <= 2e-3 * pinned_gap[ep] + 4 * _MC_EPS
        if ep == 1e-12
            @test length(re.clusters) == 1 && re.clusters[1].classification === :definite && !re.clusters[1].resolved
            @test re.degeneracy_status === :degenerate
            chords[ep] = maximum(re.clusters[1].chord_matrix)
        else
            @test length(re.clusters) == 2 && all(c -> c.classification === :definite && c.resolved, re.clusters)
            @test re.degeneracy_status === :all_resolved
            chords[ep] = re.inter_cluster_chords[1, 2]
            @test length(re.resolution_receipt) == 1 && !re.resolution_receipt[1].merged
            e = re.resolution_receipt[1]
            @test e.kappa_source === :frame && abs(e.kappa - 1 / 0.0838222432933016) <= 1e-2 * e.kappa   # measured 1.2e-6 at 1e-3
            @test e.chord == Octopus._chord(e.kappa, e.rho_M1, e.gap) && e.chord == chords[ep]
        end
    end
    @test chords[1e-3] < chords[1e-6] < chords[1e-9] < Octopus._DEFAULT_RESOLUTION_CHORD < chords[1e-12]
    # The must-resolve / must-not-resolve statements of the design's bracket (Part D1 may move the default
    # inside [2.96e-5, 2.96e-2] without touching these; the one-tenth / ten rule on the rejected side).
    @test chords[1e-9] < Octopus._DEFAULT_RESOLUTION_CHORD                  # measured 2.96e-5 (must resolve)
    @test chords[1e-12] > 10 * Octopus._DEFAULT_RESOLUTION_CHORD            # measured 2.96e-2 (must not resolve)
    # kappa in the chord DECIDES here (review 2026-09-12): the eps = 2.8e-11 control has g = 6.0e-11, rho_M1 =
    # 2.6e-15 and kappa_frame = 11.93, so q = 1.06e-3 (merged, unresolved) while the chord WITHOUT kappa,
    # 8.9e-5, would resolve it under any default in [8.9e-5, 1.06e-3] (1e-4 and 1e-3 both).
    r3 = _mc_run(_mc_rolled_fodo(2.8e-11))
    @test length(r3.clusters) == 1 && r3.clusters[1].classification === :definite && !r3.clusters[1].resolved
    e3 = r3.resolution_receipt[1]
    @test e3.merged && e3.kappa_source === :frame && e3.kappa > 10
    @test e3.chord > Octopus._DEFAULT_RESOLUTION_CHORD > Octopus._chord(1.0, e3.rho_M1, e3.gap)
    # D7b's Gram floor, reached: an explicit partition [[1, 3], [2, 4]] hands each "cluster" one member of the
    # repeated pair (partners are [3, 4, 1, 2]); its single Schur vector is an arbitrary mixture, g_ext is the
    # roundoff split, the floor c_gram rho_M1 / g_ext is huge (79 here) and both clusters are :unresolved with
    # the pinned sub-reason, never definite (the Gram value 0.09 is real but has no sign at this floor).
    rg = Octopus._mode_clusters(M; rho_M0=_mc_rho0(M), partition=[[1, 3], [2, 4]])
    @test rg.conjugate_partner == [3, 4, 1, 2] && length(rg.clusters) == 2 && rg.partition_source === :explicit
    @test all(c -> c.classification === :unresolved && c.reason === :unresolved_defective, rg.clusters)
    @test all(c -> occursin("at or below the floor", c.detail) && c.gram_floor > 1 && c.krein_signs == [0], rg.clusters)
    @test rg.degeneracy_status === :unresolved
    # A definite cluster asserts no other classification through its Determined fields (review 2026-09-12):
    # the unformed signed basis is :not_derived_for_cluster, the unformed kappa_eig and modes :cluster_unresolved.
    for f in fieldnames(Octopus.ModeCluster)
        x = getfield(c, f)
        x isa Octopus.Determined || continue
        @test x.status === :unique || x.reason in (:cluster_unresolved, :not_derived_for_cluster)
    end
    @test c.signed_basis.status === :unavailable && c.signed_basis.reason === :not_derived_for_cluster
    @test c.kappa_eig.status === :unavailable && c.kappa_eig.reason === :cluster_unresolved
    # The 13.8 reconstruction check of the N20 frame at EXACT degeneracy: its columns are eigenvectors.
    @test determined_value(c.frame_residuals).eigenvector <= 64 * _MC_EPS * kap                  # measured 0.57 eps kappa
end
@testset "Mode clusters: resolution_chord = Inf forces the exact FODO, explicit partition" begin
    M = _mc_rolled_fodo()
    r = _mc_run(M; resolution_chord=Inf)
    @test r.resolution_chord == Inf && length(r.clusters) == 1
    c = r.clusters[1]
    @test c.classification === :definite && c.resolved && c.forced && c.reason === :none
    @test c.modes.status === :unique && length(determined_value(c.modes)) == 2
    S4 = Octopus._symplectic_form(4)
    for m in determined_value(c.modes)
        @test m.normalization_residual <= 64 * _MC_EPS * determined_value(c.kappa_frame)     # measured 1.3e-15
        @test m.eigenvector_residual.normalized <= 64 * _MC_EPS * determined_value(c.kappa_frame)  # measured 2.2e-15: exact degeneracy, any vector is an eigenvector
        @test abs(abs(m.eigenvalue) - 1) <= 16 * _MC_EPS
        @test abs(m.tune / (2pi) - 0.0360896443733161) <= 1e-13
    end
    @test norm(determined_value(c.frame)' * S4 * determined_value(c.frame) + 2im * I) <= 64 * _MC_EPS * determined_value(c.kappa_frame)
    # Fix batch 2026-10-19 unit W (F-192): the modes' canonical indices are a permutation of the half members; at exact
    # degeneracy the two eigenvalues coincide, so WHICH member each mode carries is a convention (the `cs` and `cn` pins
    # below are the certified cases).
    @test sort([m.index for m in determined_value(c.modes)]) == c.half_members
    @test r.degeneracy_status === :all_resolved
    # An explicit partition of the same map: the chord does not drive the merging, the receipt is empty.
    rp = _mc_run(M; partition=[[1, 2, 3, 4]])
    @test rp.partition_source === :explicit && isempty(rp.resolution_receipt)
    @test length(rp.clusters) == 1 && rp.clusters[1].classification === :definite && !rp.clusters[1].resolved
    # A well-separated map with {1,2,3,4} recovers both modes through D7e (resolved, two modes).
    W = _mc_randsymp(MersenneTwister(_MC_SEED), 4, 0.2)
    Ms = W * _mc_bd(_mc_R(0.7), _mc_R(0.31)) * inv(W)
    rs = _mc_run(Ms; partition=[[1, 2, 3, 4]])
    @test rs.partition_source === :explicit && length(rs.clusters) == 1
    cs = rs.clusters[1]
    @test cs.classification === :definite && cs.resolved && !cs.forced && length(determined_value(cs.modes)) == 2
    @test isapprox(sort([m.tune for m in determined_value(cs.modes)]), [0.31, 0.7]; atol=64 * _MC_EPS * determined_value(cs.kappa_frame))
    for m in determined_value(cs.modes)
        @test m.eigenvector_residual.normalized <= 64 * _MC_EPS * determined_value(cs.kappa_frame)
    end
    @test length(_mc_run(Ms).clusters) == 2
    # Fix batch 2026-10-19 unit W (F-192): each recovered mode carries the canonical index of its OWN eigenvalue, the half
    # member nearest its oriented eigenvalue under `_pair_gap`, one-to-one (`_recover_modes`); the tag is certified when
    # that distance is below half the cluster's internal gap. The position rule `half[j]` it replaces tagged each mode with
    # the OTHER member here (distance 0.3875, the whole gap; the audit measured the swap on 16 of 16 partitioned clusters).
    @test sort([m.index for m in determined_value(cs.modes)]) == cs.half_members
    for m in determined_value(cs.modes)
        @test Octopus._pair_gap(rs.eigenvalues[m.index], m.eigenvalue) < cs.internal_gap / 2
        @test Octopus._pair_gap(rs.eigenvalues[m.index], m.eigenvalue) <= 64 * _MC_EPS * norm(Ms)   # measured 0 (the snapped Schur value IS the canonical eigenvalue or its conjugate)
    end
    # A nearly degenerate coupled pair under a partition and chord Inf: the restricted map's eigenvectors from
    # `eigen` are orthogonal only to eps / split ~ 1e-9; the qr re-orthonormalization (D7e) keeps the rotated
    # frame (N4)-normalized to eps kappa, and the modes' (I1) residuals stay at roundoff.
    Wn = _mc_randsymp(MersenneTwister(_MC_SEED + 7), 4, 0.3)
    Mnear = Wn * _mc_bd(_mc_R(0.9), _mc_R(0.9 + 1e-7)) * inv(Wn)
    rn = _mc_run(Mnear; partition=[[1, 2, 3, 4]], resolution_chord=Inf)
    cn = rn.clusters[1]
    @test cn.classification === :definite && cn.resolved && length(determined_value(cn.modes)) == 2
    @test !cn.forced && maximum(cn.chord_matrix) < Octopus._DEFAULT_RESOLUTION_CHORD   # D1: Inf marks only the clusters it affected (q here 5e-7)
    Un = determined_value(cn.frame)
    @test norm(Un' * S4 * Un + 2im * I) <= 64 * _MC_EPS * determined_value(cn.kappa_frame)        # measured 0.84 eps kappa (kappa 9.18)
    @test norm(transpose(Un) * S4 * Un) <= 64 * _MC_EPS * determined_value(cn.kappa_frame)        # measured 1.22 eps kappa
    for m in determined_value(cn.modes)
        @test m.normalization_residual <= 64 * _MC_EPS * determined_value(cn.kappa_frame)          # measured 0.87 eps kappa
        @test m.eigenvector_residual.normalized <= 64 * _MC_EPS * determined_value(cn.kappa_frame) # measured 0.73 eps kappa
    end
    @test isapprox(sort([m.tune for m in determined_value(cn.modes)]), [0.9, 0.9 + 1e-7]; atol=1e-9)
    # Fix batch 2026-10-19 unit W (F-192) under chord Inf: the split 1e-7 is far above the map error, so the tag is certified
    # (distance below half the internal gap, 5e-8); the position rule put both modes at the whole gap (1e-7).
    @test sort([m.index for m in determined_value(cn.modes)]) == cn.half_members
    for m in determined_value(cn.modes)
        @test Octopus._pair_gap(rn.eigenvalues[m.index], m.eigenvalue) < cn.internal_gap / 2
        @test Octopus._pair_gap(rn.eigenvalues[m.index], m.eigenvalue) <= 64 * _MC_EPS * norm(Mnear)   # measured 0
    end
    # Invalid partitions.
    @test_throws ArgumentError _mc_run(Ms; partition=[[1, 2], [3, 4]])          # 1's partner is 4: not closed
    @test_throws ArgumentError _mc_run(Ms; partition=[[1, 2, 3]])                # misses 4
    @test_throws ArgumentError _mc_run(Ms; partition=[[1, 2, 3, 4], [1]])        # repeats 1
    @test_throws ArgumentError _mc_run(Ms; partition=[[1, 2, 3, 5]])             # out of range
    @test_throws ArgumentError _mc_run(Ms; partition=[[1, 4], Int[]])            # empty block
    @test_throws ArgumentError _mc_run(Ms; partition=[[1.5, 2, 3, 4]])           # not integers
    @test_throws ArgumentError _mc_run(Ms; partition=[1, 2, 3, 4])               # not a vector of vectors
end
@testset "Mode clusters: 200 + 200 manufactured stable maps are resolved singletons" begin
    rng = MersenneTwister(_MC_SEED)
    worst = Dict(:psum => 0.0, :pn5 => 0.0, :closes => 0.0, :kappa => 0.0, :norm => 0.0, :iso => 0.0, :unit => 0.0,
                 :n5sum => 0.0)
    for d in (4, 6), trial in 1:200
        M = Octopus._manufactured_symplectic_map(rng, d; stable=true).M
        S = Octopus._symplectic_form(d)
        r = _mc_run(M)
        @test length(r.clusters) == div(d, 2)
        @test all(c -> c.classification === :definite && c.resolved && !c.forced && length(c.half_members) == 1, r.clusters)
        @test r.degeneracy_status === :all_resolved
        @test !any(r.real_class) && all(j -> r.conjugate_partner[r.conjugate_partner[j]] == j, 1:d)
        @test length(r.resolution_receipt) == div(div(d, 2) * (div(d, 2) - 1), 2) && !any(e -> e.merged, r.resolution_receipt)
        @test all(iszero, diag(r.inter_cluster_chords)) && all(r.inter_cluster_chords .< Octopus._DEFAULT_RESOLUTION_CHORD)
        kap = maximum(determined_value(c.kappa_frame) for c in r.clusters)
        # The Schur spectral projector (D7d) loses accuracy as (||M|| / g_ext)^2 when a member sits near a
        # unit eigenvalue (its half is 2 sin mu from its own conjugate); the N5 projector -Im(U U') S is
        # accurate to eps kappa because a mixture with the conjugate vector cancels in the imaginary part.
        # Both are tested at their own conditioning; report_A1.md carries the measurement.
        # Two of the worst-ratio pins below carried the wrong conditioning until 2026-09-12,
        # when CI run 434 (Julia 1.12.7, an AVX2 runner) failed this testset while the
        # AVX-512 host passed it (campaign history, the 2026-09-12 CI record):
        # |kappa_frame - kappa_eig|: for a resolved singleton both estimates are 1 / |h|
        # of the same ordered-Schur vector (kappa_frame through eigvals of the 1x1 Gram,
        # kappa_eig through the (E3) normalization and an SVD-based opnorm), so their
        # difference is the relative roundoff of two arithmetic chains, eps kappa times a
        # chain constant that the hardware sets: 23.9 ulps on this host, 55.7 under the AVX2
        # target, against a pin of 64. The sum of the N5 projectors is -Im(U U') S over the
        # whole frame, whose departure from I is the N4 normalization residual (eps kappa)
        # scaled by ||U||_F^2, which the pin lacked (88 / 178 at eps kappa, 10.7 / 7.0 at
        # eps kappa ||U||_F^2). psum 0.46 / 0.60 and pn5 0.48 / 0.61 miss the one-tenth rule
        # at 4. Every pin below is at least ten times the larger of the two measured values
        # (native / AVX2 emulation).
        cond_schur = maximum((norm(M) / c.external_gap)^2 for c in r.clusters)
        Psum = sum(determined_value(c.projector) for c in r.clusters)
        worst[:psum] = max(worst[:psum], norm(Psum - I) / (_MC_EPS * kap * cond_schur))
        Pn5 = sum(-imag(determined_value(c.frame) * determined_value(c.frame)') * S for c in r.clusters)
        nU = sum(norm(determined_value(c.frame))^2 for c in r.clusters)
        worst[:n5sum] = max(worst[:n5sum], norm(Pn5 - I) / (_MC_EPS * kap * nU))
        for c in r.clusters
            G = determined_value(c.covariance)
            @test issymmetric(G)
            @test minimum(eigvals(Symmetric(G))) >= -64 * _MC_EPS * kap
            worst[:closes] = max(worst[:closes], norm(M * G * M' - G) / (_MC_EPS * kap * norm(G)))
            worst[:pn5] = max(worst[:pn5], determined_value(c.projector_n5_difference) / (_MC_EPS * kap * cond_schur))
            @test determined_value(c.residuals).projector_commutes <= 64 * _MC_EPS * kap * norm(M) / c.external_gap
            worst[:kappa] = max(worst[:kappa], abs(determined_value(c.kappa_frame) - determined_value(c.kappa_eig)) / (_MC_EPS * kap))
            worst[:norm] = max(worst[:norm], determined_value(c.frame_residuals).normalization / (_MC_EPS * kap))
            worst[:iso] = max(worst[:iso], determined_value(c.frame_residuals).isotropy / (_MC_EPS * kap))
            worst[:unit] = max(worst[:unit], determined_value(c.frame_residuals).unitarity / (_MC_EPS * kap))
            # the 13.8 reconstruction check of a resolved singleton IS its mode's (I1) residual
            @test determined_value(c.frame_residuals).eigenvector == maximum(m.eigenvector_residual.normalized for m in determined_value(c.modes))
            m = determined_value(c.modes)[1]
            @test m.index == c.half_members[1]
            @test abs(m.eigenvalue - c.eigenvalues[1]) == 0 && m.tune == c.tunes[1]
            @test m.eigenvector_residual.normalized <= 64 * _MC_EPS * kap
            @test imag(dot(m.vector, S * m.vector)) < 0                       # (E4) orientation
            @test abs(dot(m.vector, S * m.vector) + 2im) <= 64 * _MC_EPS * kap
        end
    end
    # Measured worst ratios over the 400 maps on the AVX-512 host / under the AVX2 target
    # (report_A1.md for the 2026-09-12 stage 3 numbers; the CI record of 2026-09-12 for
    # both targets); every pin is at least ten times the larger measured value.
    @test worst[:psum] <= 8     # measured 0.46 / 0.60 (Schur projector, conditioning (||M||/g_ext)^2 included)
    @test worst[:pn5] <= 8      # measured 0.48 / 0.61
    @test worst[:n5sum] <= 128  # measured 10.7 / 7.0 at eps kappa ||U||_F^2 (88 / 178 at eps kappa)
    @test worst[:closes] <= 64  # measured 6.32 / 6.36
    @test worst[:kappa] <= 1024 # measured 23.9 / 55.7 ulps of relative roundoff between the two chains (see above); was 64
    @test worst[:norm] <= 64 && worst[:iso] <= 64 && worst[:unit] <= 64
    @info "Mode clusters: manufactured-map worst ratios residual/(eps kappa)" worst
end
@testset "Mode clusters: definite m = 2 and m = 3 6D fixtures (N4, N5, N6/N7, N21, N19)" begin
    rng = MersenneTwister(_MC_SEED)
    S6 = Octopus._symplectic_form(6)
    base2 = _mc_bd(_mc_R(0.73), _mc_R(1.41), _mc_R(0.73))
    base3 = _mc_bd(_mc_R(0.5), _mc_R(0.5), _mc_R(0.5))
    for (base, m, ntrial) in ((base2, 2, 30), (base3, 3, 10))
        for trial in 0:ntrial
            W = trial == 0 ? _mc_eye(6) : _mc_randsymp(rng, 6, 0.15)
            M = W * base * inv(W)
            r = _mc_run(M)
            big = r.clusters[findfirst(c -> length(c.half_members) == m, r.clusters)]
            @test big.classification === :definite && !big.resolved && big.reason === :cluster_unresolved
            @test r.degeneracy_status === :degenerate
            @test length(r.clusters) == (m == 2 ? 2 : 1)
            kap = determined_value(big.kappa_frame)
            U = determined_value(big.frame)
            @test norm(U' * S6 * U + 2im * I) <= 64 * _MC_EPS * kap                 # N4 first relation
            @test norm(transpose(U) * S6 * U) <= 64 * _MC_EPS * kap                  # N4 second relation
            P = determined_value(big.projector); G = determined_value(big.covariance)
            @test norm(P - (-imag(U * U') * S6)) <= 64 * _MC_EPS * kap * norm(P)      # Schur projector = N5 projector
            @test norm(P * P - P) <= 64 * _MC_EPS * kap * norm(P)
            @test norm(M * P - P * M) <= 64 * _MC_EPS * kap * norm(M) * norm(P)
            @test norm(transpose(P) * S6 - S6 * P) <= 64 * _MC_EPS * kap * norm(P)
            m == 3 && @test norm(P - I) <= 64 * _MC_EPS * kap
            @test norm(M * G * M' - G) <= 64 * _MC_EPS * kap * norm(G) * norm(M)^2    # N6: G closes under M
            # N7: P_c G_c = G_c P_c^T = G_c.
            @test norm(P * G - G) <= 64 * _MC_EPS * kap * norm(G) && norm(G * transpose(P) - G) <= 64 * _MC_EPS * kap * norm(G)
            # P_c is invariant under a unitary mixing of the frame (the group quantity does not depend on the basis).
            Vq = Matrix(qr(randn(rng, m, m) + im * randn(rng, m, m)).Q)
            U2 = U * Vq
            @test norm(-imag(U2 * U2') * S6 - P) <= 64 * _MC_EPS * kap * norm(P)
            @test norm(real(U2 * U2') - G) <= 64 * _MC_EPS * kap * norm(G)
            T = determined_value(big.restricted_map)
            @test norm(T' * T - I) <= 64 * _MC_EPS * kap
            mu = m == 2 ? 0.73 : 0.5
            @test norm(T - exp(-im * mu) * I) <= 64 * _MC_EPS * kap * norm(M)          # exact degeneracy: N21 is e^{-i mu} I
            @test determined_value(big.residuals).minimal_polynomial <= 64 * _MC_EPS * kap
            @test all(abs.(big.tunes .- mu) .<= 64 * _MC_EPS * kap * norm(M))
        end
    end
end
@testset "Mode clusters: indefinite fixture, near collision, R(a) (+) R(-a)" begin
    S6 = Octopus._symplectic_form(6)
    M = _mc_bd(_mc_R(0.73), _mc_R(1.41), _mc_R(-0.73))
    r = _mc_run(M)
    @test r.degeneracy_status === :indefinite
    @test length(r.clusters) == 2
    big = r.clusters[findfirst(c -> length(c.half_members) == 2, r.clusters)]
    one = r.clusters[findfirst(c -> length(c.half_members) == 1, r.clusters)]
    @test big.classification === :indefinite && big.reason === :indefinite_cluster && !big.resolved
    @test sort(big.krein_signs) == [-1, 1]
    @test all(abs.(abs.(big.gram_eigenvalues) .- 0.5) .<= 16 * _MC_EPS)     # +-1/2 in the orthonormal basis; measured 3e-16
    @test big.covariance.status === :unavailable && big.covariance.reason === :indefinite_cluster
    @test big.frame.status === :unavailable && big.frame.reason === :indefinite_cluster
    @test big.modes.status === :unavailable && big.kappa_frame.status === :unavailable
    W = determined_value(big.signed_basis)
    @test size(W) == (6, 2)
    @test norm(W' * S6 * W + 2im * I) <= 64 * _MC_EPS                          # both columns normalized to -2i after conjugation
    @test all(imag(dot(W[:, i], S6 * W[:, i])) < 0 for i in 1:2)
    @test norm(transpose(W) * S6 * W) <= 64 * _MC_EPS
    @test determined_value(big.frame_residuals).normalization <= 64 * _MC_EPS
    @test big.projector.status === :unique && norm(determined_value(big.projector) - _mc_bd(_mc_eye(2), zeros(2, 2), _mc_eye(2))) <= 64 * _MC_EPS
    @test determined_value(big.residuals).minimal_polynomial <= 64 * _MC_EPS
    @test one.classification === :definite && one.resolved && abs(one.tunes[1] - 1.41) <= 16 * _MC_EPS
    # Never two definite modes for the +-0.73 pairs.
    @test count(c -> c.classification === :definite, r.clusters) == 1
    # The near collision: at roundoff rho_M0 the exact block-diagonal map has q = 2 kappa rho_M1 / g ~ 5e-6
    # and the two pairs stay resolved singletons (objection recorded in report_A1.md); with a declared
    # uncertainty rho_M0 = 1e-12 the chord exceeds the default and the pair is ONE indefinite cluster.
    Mn = _mc_bd(_mc_R(0.73), _mc_R(1.41), _mc_R(-0.73 - 1e-9))
    rn = _mc_run(Mn)
    qn = maximum(rn.inter_cluster_chords)
    @test 1e-7 < qn < Octopus._DEFAULT_RESOLUTION_CHORD                              # measured 5.3e-6
    rn2 = Octopus._mode_clusters(Mn; rho_M0=1e-12)
    @test length(rn2.clusters) == 2
    bign = rn2.clusters[findfirst(c -> length(c.half_members) == 2, rn2.clusters)]
    # D7b decides INDEFINITE here through the g_int arm of mp_tol (r_mp 2.2e-10 <= 64 max(rho_M1, g_int) ||P|| / ||M||
    # = 2.6e-8; without g_int the tolerance would be 3.5e-14 and the verdict :unresolved). Review 2026-09-12.
    @test bign.classification === :indefinite && bign.reason === :indefinite_cluster
    @test count(c -> c.classification === :definite && c.resolved, rn2.clusters) == 1
    # The eigenvector estimate behind kappa_eig: every column oriented by the sign of its Gram value, so
    # Im(u' S u) = -2 (E4; review 2026-09-12 found the sign inverted), and kappa_eig equals ||[u_j]||_2^2 of
    # independently oriented, (E3)-normalized eigenvectors from `eigen`.
    specn = Octopus._canonical_spectrum(Mn)
    evn = Octopus._evaluate_component(specn, specn.eigenvalues, S6, bign.half_members, 1e-12)
    Ue = evn.eigenvector_estimate
    @test size(Ue) == (6, 2) && all(abs(imag(dot(Ue[:, i], S6 * Ue[:, i])) + 2) <= 64 * _MC_EPS for i in 1:2)
    En = eigen(Mn)
    Ui = zeros(ComplexF64, 6, 2)
    for (k, h) in enumerate(bign.half_members)
        v = En.vectors[:, argmin(abs.(En.values .- specn.eigenvalues[h]))]
        v = imag(dot(v, S6 * v)) > 0 ? conj(v) : v
        Ui[:, k] = v * sqrt(2 / abs(imag(dot(v, S6 * v))))
    end
    @test abs(determined_value(bign.kappa_eig) - opnorm(Ui, 2)^2) <= 64 * _MC_EPS * opnorm(Ui, 2)^2     # both 2.0
    @test abs(evn.kappa_eig - opnorm(Ue, 2)^2) <= 64 * _MC_EPS * evn.kappa_eig
    # The indefinite signed basis at exact degeneracy: its columns ARE eigenvectors of their by-index
    # eigenvalues (13.8 reconstruction check, reported as frame_residuals.eigenvector).
    @test determined_value(big.frame_residuals).eigenvector <= 64 * _MC_EPS                          # measured 3.6e-16
    @test big.kappa_eig.status === :unavailable && big.kappa_eig.reason === :cluster_unresolved      # repeated pair: no member orientable alone
    @test any(e -> e.merged && e.chord > Octopus._DEFAULT_RESOLUTION_CHORD, rn2.resolution_receipt)
    # R(a) (+) R(-a): one indefinite cluster, never two definite modes (the conjugate distance in the gap).
    ra = _mc_run(_mc_bd(_mc_R(0.9), _mc_R(-0.9)))
    @test length(ra.clusters) == 1 && ra.clusters[1].classification === :indefinite
    @test ra.resolution_receipt[1].gap <= 16 * _MC_EPS && ra.resolution_receipt[1].chord == 2.0
    @test ra.degeneracy_status === :indefinite
end
@testset "Mode clusters: defective spectator is unresolved with the minimal-polynomial sub-reason" begin
    Md = _mc_defective()
    S4 = Octopus._symplectic_form(4)
    @test norm(Md' * S4 * Md - S4) <= 16 * _MC_EPS
    r = _mc_run(Md)
    @test length(r.clusters) == 1
    c = r.clusters[1]
    @test c.classification === :unresolved && c.reason === :unresolved_defective
    @test occursin("minimal-polynomial residual", c.detail) && !occursin("defective", c.detail)
    @test !any(cl -> cl.classification === :unstable, r.clusters)
    @test all(c.unit_circle_departures .<= sqrt(_MC_EPS))
    @test c.stability_scale > maximum(c.unit_circle_departures)
    @test abs(c.departure_from_normality - 0.2) <= 64 * _MC_EPS                    # the Jordan coupling 0.2 R(mu); measured 2.1 eps
    @test determined_value(c.residuals).minimal_polynomial > 1e-2                              # measured 0.092
    @test c.frame.status === :unavailable && c.covariance.status === :unavailable && c.modes.status === :unavailable
    @test c.projector.status === :unique && norm(determined_value(c.projector) - I) <= 64 * _MC_EPS   # the whole space
    @test r.degeneracy_status === :unresolved
    # 6D embedding: the isolated longitudinal mode stays a resolved singleton.
    M6 = _mc_bd(Md, _mc_R(1.1))
    r6 = _mc_run(M6)
    @test length(r6.clusters) == 2
    long = r6.clusters[findfirst(c -> length(c.half_members) == 1, r6.clusters)]
    @test long.classification === :definite && long.resolved && abs(long.tunes[1] - 1.1) <= 16 * _MC_EPS
    @test r6.clusters[findfirst(c -> length(c.half_members) == 2, r6.clusters)].classification === :unresolved
    @test r6.degeneracy_status === :unresolved
end
@testset "Mode clusters: unstable and unit-eigenvalue fixtures (D4, D5)" begin
    R12 = _mc_R(1.2)
    # A symplectic complex quartet lambda e^{+-i theta}, lambda^-1 e^{+-i theta} with |lambda| - 1 = 1e-4:
    # bd(A, inv(A)') is symplectic for S = [0 I; -I 0]; permute to (x, px, y, py).
    A = (1 + 1e-4) * _mc_R(0.6)
    Mq = _mc_bd(A, inv(A)')[[1, 3, 2, 4], [1, 3, 2, 4]]
    S4 = Octopus._symplectic_form(4)
    @test norm(Mq' * S4 * Mq - S4) <= 16 * _MC_EPS
    rq = _mc_run(Mq)
    # the off-circle pairs are Krein-neutral (kappa = Inf) and MERGE: one cluster, asserted rather than hedged
    # between one and two (2026-10-18 audit F-152/U29-2: `1 <= length <= 2` accepted both outcomes of the very
    # decision this comment claims)
    @test !any(rq.real_class) && length(rq.clusters) == 1
    @test all(c -> c.classification === :unstable && c.reason === :unstable_spectrum, rq.clusters)
    # the departures |rho| - 1 of the quartet are 1e-4 (the (1 + 1e-4) members) and 1e-4 / (1 + 1e-4) (their
    # inverses), each within the eigenvalue roundoff of a normal 4x4 at |rho| ~ 1: c eps, c = 16 (measured 0.05 eps
    # and 1.07 eps on both gate arms). The former `|min - 1e-4| <= 1e-8` was the fixture's own second-order term
    # 1e-8 / (1 + 1e-4), passing with a margin of 1e-12 (F-152/U29-3), not a roundoff budget.
    @test all(c -> abs(maximum(c.unit_circle_departures) - 1e-4) <= 16 * _MC_EPS, rq.clusters)
    @test all(c -> abs(minimum(c.unit_circle_departures) - 1e-4 / (1 + 1e-4)) <= 16 * _MC_EPS, rq.clusters)
    @test all(c -> minimum(c.unit_circle_departures) / c.stability_scale > 1e4, rq.clusters)   # measured 1e-4 / 9e-13
    @test rq.degeneracy_status === :unstable
    for (name, M, nreal, expect) in (("diag(2, 1/2, R(1.2))", _mc_bd([2.0 0; 0 0.5], R12), 2, :unstable),
                                     ("diag(1 + 1e-6, 1/(1 + 1e-6), R(1.2))", _mc_bd([1 + 1e-6 0; 0 1 / (1 + 1e-6)], R12), 2, :unstable),
                                     ("I_2 (+) R(1.2)", _mc_bd(_mc_eye(2), R12), 1, :unit_eigenvalue),
                                     ("-I_2 (+) R(1.2)", _mc_bd(-_mc_eye(2), R12), 1, :unit_eigenvalue),
                                     ("[1 L; 0 1] (+) R(1.2)", _mc_bd([1.0 3.0; 0 1], R12), 1, :unit_eigenvalue))
        r = _mc_run(M)
        @test count(r.real_class) == 2
        real_clusters = filter(c -> isempty(c.half_members), r.clusters)
        @test length(real_clusters) == nreal
        @test all(c -> c.classification === expect, real_clusters)
        @test all(c -> c.reason === (expect === :unstable ? :unstable_spectrum : :unit_eigenvalue), real_clusters)
        @test all(c -> c.frame.status === :unavailable && c.projector.status === :unavailable && c.modes.status === :unavailable, real_clusters)
        cplx = filter(c -> !isempty(c.half_members), r.clusters)
        @test length(cplx) == 1 && cplx[1].classification === :definite && cplx[1].resolved && abs(cplx[1].tunes[1] - 1.2) <= 16 * _MC_EPS
        @test r.degeneracy_status === expect
        @test isempty(r.resolution_receipt)                                     # one complex pair: nothing to evaluate
    end
    # D5's Jordan term acts only when the Schur diagonal is not exact (review 2026-09-12: the unrotated
    # spectator and drift are triangular, so nothing reached the term): a random symplectic conjugation of
    # the defective spectator (4D, 6D) and of the drift-like [1 3; 0 1] (+) R(1.2) moves their Jordan pairs by
    # sqrt(eps)-type roundoff (departures 4e-9 .. 1e-8 against the term's scale ~2e-6), ABOVE what the scale
    # without the term (c_stab rho_M1 ~ 1e-13) would allow: the verdicts would flip to :unstable.
    W4 = _mc_randsymp(MersenneTwister(_MC_SEED + 11), 4, 0.2); W6 = _mc_randsymp(MersenneTwister(_MC_SEED + 12), 6, 0.2)
    rr = _mc_run(W4 * _mc_defective() * inv(W4))
    @test length(rr.clusters) == 1 && rr.clusters[1].classification === :unresolved && rr.clusters[1].reason === :unresolved_defective
    @test occursin("minimal-polynomial residual", rr.clusters[1].detail) && rr.degeneracy_status === :unresolved
    @test maximum(rr.clusters[1].unit_circle_departures) > Octopus._STABILITY_MULTIPLIER * rr.clusters[1].rho_M1   # measured 1.7e4 times
    @test maximum(rr.clusters[1].unit_circle_departures) < rr.clusters[1].stability_scale / 10                     # measured 2e-3 of the scale
    rr6 = _mc_run(W6 * _mc_bd(_mc_defective(), _mc_R(1.1)) * inv(W6))
    @test !any(c -> c.classification === :unstable, rr6.clusters) && rr6.degeneracy_status === :unresolved
    @test count(c -> c.classification === :definite && c.resolved && length(c.half_members) == 1, rr6.clusters) == 1
    rd = _mc_run(W4 * _mc_bd([1.0 3.0; 0 1], _mc_R(1.2)) * inv(W4))
    @test count(rd.real_class) == 2 && rd.degeneracy_status === :unit_eigenvalue
    ru = rd.clusters[findfirst(c -> isempty(c.half_members), rd.clusters)]
    @test ru.classification === :unit_eigenvalue && maximum(ru.unit_circle_departures) > Octopus._STABILITY_MULTIPLIER * ru.rho_M1   # measured 108 times
    # Stage 9 (S2a-1 = U4a-1-2, 2026-09-16): the floor is sqrt(rho_M1 ||M||_2), ONE root over the product (the Jordan-split
    # bound sqrt(g e), g <= ||M||_2, e <= rho_M1 absolute). The landed sqrt(rho_M1) ||M||_2 masked a genuine complex pair on a
    # map with ||M||_2 = 93: |Im rho| = 1e-5 sat at 0.37 of that floor (real-class, the cluster :unresolved); under the
    # corrected floor it sits at 3.6 (complex, :definite, :all_resolved). Both at multiplier 1; at the multiplier 3 of owner
    # decision 14 (2026-12-05) the pair sits at 0.124 of the landed floor and 1.20 of the corrected one (measured
    # 2026-12-06), so the fixture still tells them apart. Both floors are recomputed here.
    Bm = Diagonal([10.0, 0.1])
    Mm = _mc_bd(_mc_R(1e-5), Bm * _mc_R(1.2) / Bm)
    @test opnorm(Mm) > 90
    rmk = _mc_run(Mm)
    @test rmk.tau_real == Octopus._REAL_CLASS_MULTIPLIER * sqrt(max(rmk.rho_M0, rmk.schur_backward_error) * max(1, opnorm(rmk.matrix)))
    @test rmk.tau_real < 1e-5 < Octopus._REAL_CLASS_MULTIPLIER * sqrt(rmk.rho_M1) * max(1, opnorm(rmk.matrix))
    @test !any(rmk.real_class) && all(c.classification === :definite for c in rmk.clusters) && rmk.degeneracy_status === :all_resolved
    # negative control: rotated +1 Jordan pairs stay real-class under the corrected floor at the conjugation strengths where it
    # is sharper (|Im rho| / tau_real at multiplier 3, measured 2026-12-06: 0.018 at strength 0.2 above, 0.076 and 0.094 at
    # strengths 1.0 and 1.5 below, where ||M||_2 = 97 and 673: a norm-free fraction of the floor; 0.054, 0.23, 0.28 at 1)
    for sc in (1.0, 1.5)
        Ws = _mc_randsymp(MersenneTwister(_MC_SEED + 500), 4, sc)
        rds = _mc_run(Ws * _mc_bd([1.0 3.0; 0 1], _mc_R(1.2)) * inv(Ws))
        @test count(rds.real_class) == 2 && rds.degeneracy_status === :unit_eigenvalue
    end
    # D4's third branch, reached: one pair at +1 exactly and a hyperbolic pair off by tau_real / 2 (derived from
    # the identity's own tau_real so the fixture follows _REAL_CLASS_MULTIPLIER: 1.5e-8 at c_real = 1, far above
    # the stability scale 64 rho_M1) form ONE real-class component whose members straddle the circle: :unresolved
    # with the pinned detail (an "any member leaves the circle" rule would call it :unstable).
    ds = _mc_run(_mc_eye(4)).tau_real / 2
    @test ds > Octopus._STABILITY_MULTIPLIER * _mc_rho0(_mc_eye(4))
    rs = _mc_run(_mc_bd(_mc_eye(2), [1 + ds 0; 0 1 / (1 + ds)]))
    @test count(rs.real_class) == 4 && length(rs.clusters) == 1 && rs.clusters[1].members == [1, 2, 3, 4]
    @test rs.clusters[1].classification === :unresolved && rs.clusters[1].reason === :unresolved_defective
    @test rs.clusters[1].detail == "real-class members straddle the unit circle" && rs.degeneracy_status === :unresolved
    # degeneracy_status precedence and D11's frame order with BOTH flag kinds present (either block order):
    # :unstable outranks :unit_eigenvalue, and the 4D frame reports :unstable_spectrum.
    for Mb in (_mc_bd([2.0 0; 0 0.5], _mc_eye(2)), _mc_bd(_mc_eye(2), [2.0 0; 0 0.5]))
        rb = _mc_run(Mb)
        @test Set(c.classification for c in rb.clusters) == Set([:unstable, :unit_eigenvalue])
        @test rb.degeneracy_status === :unstable
        fb = Octopus._eigenmodes_4d(Mb; rho_M0=_mc_rho0(Mb))
        @test fb.frame.status === :unavailable && fb.frame.reason === :unstable_spectrum
    end
    # I_4: two unit-eigenvalue clusters or one; every cluster :unit_eigenvalue, no NaN anywhere.
    r4 = _mc_run(_mc_eye(4))
    @test all(r4.real_class) && all(c -> c.classification === :unit_eigenvalue, r4.clusters)
    @test r4.degeneracy_status === :unit_eigenvalue
    @test length(r4.clusters) == 1 && r4.clusters[1].members == [1, 2, 3, 4]
    # Raw moduli never decide: the defective spectator has departures ~eps and a Jordan chain; stays stable (tested above).
    # rho_M0 is READ by the stability test (D11).
    Mr = _mc_bd([1 + 1e-6 0; 0 1 / (1 + 1e-6)], R12)
    r0 = _mc_run(Mr)
    @test r0.degeneracy_status === :unstable
    r5 = Octopus._mode_clusters(Mr; rho_M0=1e-5)
    @test r5.degeneracy_status === :unit_eigenvalue
    @test all(c -> c.classification === :unit_eigenvalue, filter(c -> isempty(c.half_members), r5.clusters))
end
@testset "Mode clusters: the chord and rho_M0 are READ (D11) on R(0.9) (+) R(0.9 + 1e-7)" begin
    M = _mc_bd(_mc_R(0.9), _mc_R(0.9 + 1e-7))
    r = _mc_run(M)
    @test length(r.clusters) == 2 && all(c -> c.classification === :definite && c.resolved, r.clusters)
    q = r.inter_cluster_chords[1, 2]
    @test 1e-9 < q < 1e-6                                                       # measured 3.6e-8 (design: 5e-8)
    @test r.degeneracy_status === :all_resolved
    r6 = Octopus._mode_clusters(M; rho_M0=1e-6)
    @test length(r6.clusters) == 1 && r6.clusters[1].classification === :definite && !r6.clusters[1].resolved
    @test r6.clusters[1].reason === :cluster_unresolved && r6.degeneracy_status === :degenerate
    @test r6.resolution_receipt[1].merged && r6.resolution_receipt[1].rho_M1 == 1e-6
    r9 = Octopus._mode_clusters(M; rho_M0=_mc_rho0(M), resolution_chord=1e-9)
    @test length(r9.clusters) == 1 && !r9.clusters[1].resolved && r9.resolution_chord == 1e-9
    # R(0.9) (+) R(0.9): definite unresolved (:cluster_unresolved).
    rd = _mc_run(_mc_bd(_mc_R(0.9), _mc_R(0.9)))
    @test length(rd.clusters) == 1 && rd.clusters[1].classification === :definite && rd.clusters[1].reason === :cluster_unresolved
    @test rd.clusters[1].kappa_eig.status === :unavailable                     # a member of an exactly repeated pair is not orientable alone
    @test rd.clusters[1].kappa_eig.reason === :cluster_unresolved              # never :unresolved_defective on a definite cluster
    @test isapprox(determined_value(rd.clusters[1].kappa_frame), 2; atol=64 * _MC_EPS)
end
@testset "Mode clusters: the crab ladder k = k_c (1 - eps) is stable for eps > 0 (D5 with kappa_c)" begin
    # Fixture-table row (trial 011): M = diag(R(0.85), R(2.1), R(-0.75)) C_k, opposite Krein signs of the x
    # and z pairs colliding at k_c. Exact 256-bit arithmetic (review_theory/probe4.log) puts BOTH colliding
    # pairs ON the unit circle for every eps > 0; their Float64 eigenvalues leave it by eps_mach ||M|| kappa / 2
    # (kappa = ||u||^2 from 1.4e3 at eps = 1e-6 to 1.4e5 at 1e-10), which D5's scale absorbs only through the
    # cluster's kappa_c (review 2026-09-12: the earlier 256 rho_M1 declared eps <= 1e-7 :unstable on a stable map).
    kc = _st3_crab_kc()
    S6 = Octopus._symplectic_form(6)
    colliding(r) = filter(c -> !(length(c.half_members) == 1 && abs(c.tunes[1] - 2.1) < 0.1), r.clusters)   # the y pair is the spectator
    ncoll = Dict{Float64,Int}(); qcoll = Dict{Float64,Float64}()
    for e in (1e-1, 1e-2, 1e-3, 1e-4, 1e-5, 1e-6, 1e-7, 1e-8, 1e-9, 1e-10, 1e-11)
        M = _st3_crab_map(kc * (1 - e))
        @test norm(M' * S6 * M - S6) <= 64 * _MC_EPS * opnorm(M)^2
        r = _mc_run(M)
        @test !any(c -> c.classification === :unstable, r.clusters) && r.degeneracy_status !== :unstable
        cc = colliding(r)
        ncoll[e] = length(cc)
        # the colliding pair's own chord: between the two singletons, or the receipt chord that merged them
        qcoll[e] = length(cc) == 2 ? maximum(r.inter_cluster_chords) : maximum(x.chord for x in r.resolution_receipt if x.merged)
        @test all(c -> c.classification in (:definite, :indefinite, :unresolved), cc)
        if length(cc) == 2
            # two definite singletons of opposite Krein sign, resolved by the chord (q below the default),
            # each with the one-tenth margin of an accepted c_stab fixture
            @test all(c -> c.classification === :definite && c.resolved && length(c.half_members) == 1, cc)
            @test maximum(r.inter_cluster_chords) < Octopus._DEFAULT_RESOLUTION_CHORD
            @test all(c -> maximum(c.unit_circle_departures) < c.stability_scale / 10, cc)      # measured <= 3.6e-3 of the scale
            @test all(c -> determined_value(c.kappa_frame) >= 2, cc)
        else
            # near k_c: ONE cluster of the x and z pairs, never definite (fixture table row)
            @test length(cc) == 1 && length(cc[1].half_members) == 2 && cc[1].classification in (:indefinite, :unresolved)
            @test cc[1].frame.status === :unavailable && cc[1].modes.status === :unavailable
        end
    end
    # The chord (kappa_eig grows tenfold per decade: 1.4e5 at eps = 1e-10, gap 1.4e-6, q = 2.8e-4) merges the colliding
    # pair exactly where its own chord exceeds the default and keeps two singletons below it; the ladder must
    # exercise BOTH branches (at the frozen default 1e-3: two singletons down to eps = 1e-10, one cluster at 1e-11;
    # the earlier hard-coded split at 1e-9 / 1e-10 pinned the provisional 1e-4).
    # The flip is pinned WHERE the comment puts it (two singletons down to eps = 1e-10, one cluster at 1e-11 at the
    # frozen default), by the branch counts alone: the former `ncoll == (qcoll > default ? 1 : 2)` read both the
    # decision and the deciding chord from the same report and restated the solver's merge rule (2026-10-18 audit
    # F-153/U29-4). The chord q grows tenfold per decade (2.8e-5, 2.8e-4, 2.8e-3 at eps = 1e-9, 1e-10, 1e-11), so a
    # solver merging a decade early or late moves the flip.
    @test ncoll[1e-10] == 2 && ncoll[1e-11] == 1
    @test any(e -> ncoll[e] == 2, keys(ncoll)) && any(e -> ncoll[e] == 1, keys(ncoll))
    ks = sort(collect(keys(qcoll)); rev=true)                                     # eps descending: q grows down the ladder
    @test all(i -> qcoll[ks[i + 1]] > qcoll[ks[i]], 1:length(ks) - 1)
    # The unstable side k > k_c (the rejected c_stab fixtures): the colliding block leaves the circle by far
    # more than ten times its scale (measured 29 at eps = -1e-7 .. 9.3e3 at -1e-2), every modal output unavailable.
    for e in (-1e-2, -1e-3, -1e-4, -1e-5, -1e-6)
        r = _mc_run(_st3_crab_map(kc * (1 - e)))
        cc = colliding(r)
        @test length(cc) == 1 && cc[1].classification === :unstable && cc[1].reason === :unstable_spectrum
        @test minimum(cc[1].unit_circle_departures) > 10 * cc[1].stability_scale
        @test r.degeneracy_status === :unstable
        @test cc[1].frame.status === :unavailable && cc[1].frame.reason === :unstable_spectrum && cc[1].projector.status === :unavailable
    end
end
@testset "Mode clusters: scaling invariance of classification, tunes, P_c, G_c; q reported per scaling" begin
    rng = MersenneTwister(_MC_SEED + 1)
    W = _mc_randsymp(rng, 6, 0.2)
    base = W * _mc_bd(_mc_R(0.73), _mc_R(1.41), _mc_R(0.73)) * inv(W)      # a definite m = 2 cluster plus a singleton
    single = Octopus._manufactured_symplectic_map(rng, 6; stable=true).M   # three resolved singletons
    for M in (base, single)
        ref = nothing
        qs = Float64[]
        for factors in ((1.0, 1.0, 1.0), (3.0, 0.2, 7.0), (0.05, 11.0, 0.5))
            rec = Octopus._reciprocal_scaling(M, factors)
            C = Octopus._scaling_matrix(rec)
            Ms = C * M * inv(C)
            r = _mc_run(Ms)
            out = [(c.classification, c.resolved, c.reason, round.(c.tunes; digits=9),
                    Octopus._unscale_projector(rec, determined_value(c.projector)), Octopus._unscale_covariance(rec, determined_value(c.covariance)),
                    determined_value(c.kappa_frame)) for c in r.clusters]
            push!(qs, maximum(r.inter_cluster_chords))
            if ref === nothing
                ref = out
            else
                @test length(out) == length(ref)
                for (a, b) in zip(out, ref)
                    @test a[1] === b[1] && a[2] == b[2] && a[3] === b[3]
                    @test a[4] == b[4]
                    kap = max(a[7], b[7]) * opnorm(C) * opnorm(inv(C))
                    @test norm(a[5] - b[5]) <= 64 * _MC_EPS * kap * norm(b[5])   # measured 0.15 eps kappa ||P|| (fixer probe_tol.jl)
                    @test norm(a[6] - b[6]) <= 64 * _MC_EPS * kap * norm(b[6])   # measured 0.25 eps kappa ||G||
                end
            end
        end
        @test length(unique(qs)) == 3                 # the chord is a scaled-coordinate quantity: reported per scaling
    end
end
@testset "Mode clusters: argument errors and the receipt lists every candidate" begin
    M = _mc_bd(_mc_R(0.7), _mc_R(0.31))
    @test_throws ArgumentError Octopus._mode_clusters(_mc_eye(3); rho_M0=0.0)
    @test_throws ArgumentError Octopus._mode_clusters(_mc_eye(5); rho_M0=0.0)
    @test_throws ArgumentError Octopus._mode_clusters(rand(4, 6); rho_M0=0.0)
    Mn = copy(M); Mn[1, 1] = NaN
    @test_throws ArgumentError Octopus._mode_clusters(Mn; rho_M0=0.0)
    Mi = copy(M); Mi[2, 3] = Inf
    @test_throws ArgumentError Octopus._mode_clusters(Mi; rho_M0=0.0)
    @test_throws ArgumentError Octopus._mode_clusters(M; rho_M0=-1e-12)
    @test_throws ArgumentError Octopus._mode_clusters(M; rho_M0=NaN)
    @test_throws ArgumentError Octopus._mode_clusters(M; rho_M0=Inf)
    @test_throws ArgumentError Octopus._mode_clusters(M; rho_M0=0.0, resolution_chord=0.0)
    @test_throws ArgumentError Octopus._mode_clusters(M; rho_M0=0.0, resolution_chord=-1e-3)
    @test_throws ArgumentError Octopus._mode_clusters(M; rho_M0=0.0, resolution_chord=2.5)
    @test_throws ArgumentError Octopus._mode_clusters(M; rho_M0=0.0, resolution_chord=NaN)
    @test_throws UndefKeywordError Octopus._mode_clusters(M)
    @test Octopus._mode_clusters(M; rho_M0=0.0, resolution_chord=2.0) isa Octopus.ModeClusters
    r00 = Octopus._mode_clusters(M; rho_M0=0.0)                          # rho_M0 = 0 is allowed: the Schur error floors rho_M1
    @test r00 isa Octopus.ModeClusters && r00.rho_M0 == 0.0
    @test r00.rho_M1 > 0 && all(c -> c.rho_M1 > 0, r00.clusters) && r00.schur_backward_error > 0   # the floor is READ (measured 4.4e-16)
    # The per-cluster Schur backward error is measured against the matrix PASSED IN (dossier D5, design step
    # 5), not against the reconstruction Z T Z' (which satisfies Z T Z' Q = Q T11 identically; review
    # 2026-09-12): the factorization's own matrix gives roundoff, a perturbed matrix shows its perturbation.
    spec = Octopus._canonical_spectrum(M)
    sel = Octopus._select(spec.order, [1], 4)
    @test Octopus._ordered_schur_basis(spec.schur, sel, spec.matrix).backward_error <= 64 * _MC_EPS * opnorm(M)
    be = Octopus._ordered_schur_basis(spec.schur, sel, M + 1e-6 * ones(4, 4)).backward_error
    @test 1e-7 < be < 1e-5                                                          # measured ~1e-6
    @test_throws ArgumentError Octopus._ordered_schur_basis(spec.schur, sel, _mc_eye(6))
    @test_throws ArgumentError Octopus._cluster_stability(ComplexF64[1.0], ones(ComplexF64, 1, 1), 1e-15; kappa=Inf)
    # Kernel pins: the gap carries the conjugate distance (D3), the chord saturates at 2.
    @test Octopus._pair_gap(exp(im * 0.9), exp(-im * 0.9)) == 0.0
    @test Octopus._pair_gap(exp(im * 0.9), exp(im * 0.7)) == abs(exp(im * 0.9) - exp(im * 0.7))
    @test Octopus._chord(2.0, 1e-15, 0.0) == 2.0 && Octopus._chord(Inf, 1e-15, 1.0) == 2.0 && abs(Octopus._chord(2.0, 1e-15, 1e-9) - 4e-6) <= 4 * _MC_EPS * 4e-6
    # Receipt on a 6D map with three well separated pairs: three candidates in round one, none merged.
    r = _mc_run(_mc_bd(_mc_R(0.73), _mc_R(1.41), _mc_R(2.2)))
    @test length(r.resolution_receipt) == 3 && !any(e -> e.merged, r.resolution_receipt)
    @test Set(Set.([vcat(e.first, e.second) for e in r.resolution_receipt])) == Set(Set.([[1, 6, 2, 5], [1, 6, 3, 4], [2, 5, 3, 4]]))
    @test all(e -> e.kappa_source === :frame && e.chord == r.inter_cluster_chords[findfirst(c -> c.members == e.first, r.clusters), findfirst(c -> c.members == e.second, r.clusters)], r.resolution_receipt)
    # Receipt on a merging 6D map: round one has three candidates (one merged), round two has one.
    Mrm = _mc_bd(_mc_R(0.73), _mc_R(1.41), _mc_R(0.73)); rm = _mc_run(Mrm)
    @test length(rm.resolution_receipt) == 4 && count(e -> e.merged, rm.resolution_receipt) == 1
    @test rm.resolution_receipt[end].first == [1, 2, 5, 6] && rm.resolution_receipt[end].second == [3, 4]
    @test !rm.resolution_receipt[end].merged
    @test size(rm.inter_cluster_chords) == (2, 2) && rm.inter_cluster_chords[1, 2] == rm.resolution_receipt[end].chord
    # The report fields: eigenvalues in canonical order, partners a perfect matching, a copy of the matrix.
    @test issorted(mod.(angle.(rm.eigenvalues), 2pi))
    @test rm.matrix == Mrm && rm.matrix !== Mrm   # a copy of the matrix actually passed, not of an unrelated one (stage 9, R2-2-1)
    @test rm.rho_M1 >= rm.rho_M0 && rm.schur_backward_error <= 64 * _MC_EPS * norm(rm.matrix)
    @test rm.tau_real == Octopus._REAL_CLASS_MULTIPLIER * sqrt(max(rm.rho_M0, rm.schur_backward_error) * max(1, opnorm(rm.matrix)))   # one root over the product (stage 9)
end
@testset "Mode clusters: the real-class floor's window is measured from the tree: rotated Jordan pairs stay real-class, the smallest complex pair stays complex (F-193)" begin
    # The `_REAL_CLASS_MULTIPLIER` docstring cited a re-measurement driver that is not in the tree
    # (stage9/verify/orch_major_v3.jl; 2026-10-18 audit, F-193 = U23-2). This testset IS the committed driver: the
    # accepted side, every rotated +1 Jordan pair of the drift families L in (1, 3, 10, 100) under symplectic
    # conjugations of strength 0.2 .. 3.0 (four seeds each; the audit's probe 5 ran 384 of them), and the rejected
    # side, the smallest genuine complex pair of the fixture table, R(1e-6) (+) R(1.2); both measured as
    # |Im rho| / tau_real and printed, so the window the docstring quotes is re-derived by every suite run. The
    # VERDICTS are pinned (a Jordan pair is never a complex pair, the small complex pair is never real-class), and
    # so is the constant's place in the window: owner decision 14 (2026-12-05, docs/history/owner_decisions_2026_12_05.md)
    # moved it from 1 to 3, inside the window this testset measured at [2.95, 3.36] (native) and [2.67, 3.36] (the
    # Haswell arm) on 2026-12-06, so the last assertion is the one-tenth / ten rule at the constant: the accepted
    # extreme at most one tenth of the floor, the rejected extreme at least ten times it. Its margins are thin (3 / 2.95
    # = 1.017 on the accepted side natively, 3.36 / 3 = 1.12 on the rejected side): a red there is the window moving
    # off the constant on that machine's rounding, a finding for the owner, not a pin to widen.
    worst = 0.0; worst_at = ""; n = 0
    for L in (1.0, 3.0, 10.0, 100.0), strength in (0.2, 0.5, 1.0, 1.5, 2.0, 3.0), seed in 1:4
        W = Octopus._manufactured_symplectic_map(MersenneTwister(_MC_SEED + 1000 * seed + round(Int, 10 * strength)), 4; scale=strength).M
        M = W * _mc_bd([1.0 L; 0.0 1.0], _mc_R(1.2)) * inv(W)
        r = _mc_run(M)
        idx = sortperm(abs.(r.eigenvalues .- 1))[1:2]          # the Jordan pair: the two eigenvalues nearest +1
        @test all(r.real_class[idx]) && r.degeneracy_status === :unit_eigenvalue
        @test count(c -> c.classification === :definite && c.resolved, r.clusters) == 1   # the R(1.2) pair survives
        ratio = maximum(abs.(imag.(r.eigenvalues[idx]))) / r.tau_real
        n += 1
        ratio > worst && (worst = ratio; worst_at = "L = $(L), strength = $(strength), seed = $(seed), ||M||_2 = $(round(opnorm(M); sigdigits=3))")
    end
    @test n == 96 && 0 < worst < 1
    # the rejected side: the table's smallest complex pair stays complex-class with the ten rule's margin
    rc = _mc_run(_mc_bd(_mc_R(1e-6), _mc_R(1.2)))
    @test !any(rc.real_class) && all(c -> c.classification === :definite, rc.clusters)
    ratio_c = minimum(abs(imag(rho)) for rho in rc.eigenvalues) / rc.tau_real
    @test ratio_c >= 10
    c_real = Octopus._REAL_CLASS_MULTIPLIER
    lo = 10 * worst * c_real; hi = ratio_c * c_real / 10      # the window in multiplier units (independent of c_real)
    println("real-class floor (F-193): accepted extreme |Im rho| / tau_real = $(round(worst; sigdigits=3)) at $(worst_at) over $(n) rotated Jordan pairs; ",
            "rejected extreme $(round(ratio_c; sigdigits=3)) on R(1e-6) (+) R(1.2); at multiplier 1 the one-tenth / ten window is ",
            "[$(round(lo; sigdigits=3)), $(round(hi; sigdigits=3))] (c_real = $(c_real); margins c_real / lo = $(round(c_real / lo; sigdigits=4)), ",
            "hi / c_real = $(round(hi / c_real; sigdigits=4)))")
    @test c_real == 3.0 && lo <= c_real <= hi                 # owner decision 14: the constant 3 lies in the measured window
end
@testset "Mode clusters: a capped-chord tie merges the smallest gap first, so an isolated pair is not absorbed by a repeated one (fix batch 3 N, F-195)" begin
    # Exactly repeated betatron tunes beside an isolated synchrotron pair whose eigenvalue sorts FIRST in canonical
    # order (tune 0.05 < 0.7). Every candidate union that touches ONE copy of the repeated pair has an infinite kappa
    # (a lone copy is not orientable alone, dossier D6 "else Inf") and therefore the capped chord 2.0 whatever its gap,
    # so the order among the tied candidates decided the clusters: the unfixed agglomeration merged the first tie in
    # loop order, the synchrotron pair with one copy, then the lone copy, and reported one six-member cluster with eta
    # an ambiguity set of multiplicity 3 (2026-10-18 audit, F-195). Equal chords are now ordered by the smaller gap,
    # the limit of the chord ordering 2 kappa rho_M1 / g as kappa grows, so the two copies (gap at roundoff) merge
    # first, the merged pair has a finite frame kappa, and the synchrotron pair stays its own resolved cluster
    # (theory 13.5 row 1; design return-table row 3: the dispersion is unique).
    M = _mc_bd(_mc_R(0.7), _mc_R(0.7), _mc_R(0.05))
    r = _mc_run(M)
    long = findall(z -> abs(abs(angle(z)) - 0.05) <= 64 * _MC_EPS, r.eigenvalues)
    @test sort(long) == [1, 6]                                       # the synchrotron pair sorts first in canonical order
    bet = sort(setdiff(1:6, long))
    @test length(r.clusters) == 2
    il = findfirst(c -> sort(c.members) == sort(long), r.clusters)
    ib = findfirst(c -> sort(c.members) == bet, r.clusters)
    @test il !== nothing && ib !== nothing
    if il !== nothing && ib !== nothing
        cl = r.clusters[il]; cb = r.clusters[ib]
        @test cl.classification === :definite && cl.resolved && length(cl.half_members) == 1
        @test cb.classification === :definite && !cb.resolved && cb.reason === :cluster_unresolved && length(cb.half_members) == 2
    end
    @test r.degeneracy_status === :degenerate
    # the receipt: round one holds three candidates at the cap; the merged one is the pair with the smallest gap
    rec = r.resolution_receipt
    @test length(rec) == 4
    if length(rec) == 4
        round1 = rec[1:3]
        @test all(e.chord == 2.0 for e in round1) && count(e -> e.merged, round1) == 1
        w = round1[findfirst(e -> e.merged, round1)]
        @test sort(vcat(w.first, w.second)) == bet && w.gap == minimum(e.gap for e in round1)
        @test w.gap <= 64 * _MC_EPS && all(e.gap > 0.5 for e in round1 if !e.merged)   # measured: the copies at roundoff, copy + synchrotron 0.643
        # round two: the merged betatron pair against the synchrotron pair has a finite frame kappa and a chord far below the default
        @test !rec[4].merged && rec[4].kappa_source === :frame && isfinite(rec[4].kappa)
        @test rec[4].chord == Octopus._chord(rec[4].kappa, rec[4].rho_M1, rec[4].gap) && rec[4].chord < Octopus._DEFAULT_RESOLUTION_CHORD
        @test r.inter_cluster_chords[1, 2] == rec[4].chord
    end
    # the same spectrum under a symplectic similarity (coupled, nothing block-diagonal): the same partition
    H = [0.0 0.3 0.1 0.0 0.0 0.0; 0.3 0.0 0.0 0.2 0.0 0.0; 0.1 0.0 0.0 0.1 0.0 0.0; 0.0 0.2 0.1 0.0 0.0 0.0; 0.0 0.0 0.0 0.0 0.0 0.1; 0.0 0.0 0.0 0.0 0.1 0.0]
    W = exp(Octopus._symplectic_form(6) * H)
    rw = _mc_run(W * M * Octopus._symplectic_inverse(W))
    @test length(rw.clusters) == 2 && Set(sort(c.members) for c in rw.clusters) == Set([sort(long), bet])
    @test count(c -> c.resolved, rw.clusters) == 1 && all(c -> c.classification === :definite, rw.clusters)
    # a map whose copies sort first (the stage 4 repeated-betatron spectrum) is unchanged: the copies merged first before too
    rr = _mc_run(_mc_bd(_mc_R(0.73), _mc_R(1.41), _mc_R(0.73)))
    @test length(rr.resolution_receipt) == 4 && rr.resolution_receipt[end].first == [1, 2, 5, 6] && rr.resolution_receipt[end].second == [3, 4]
    # through analyze: eta is unique (and zero: an uncoupled map has no dispersion), zeta, h and the separation exist,
    # the transverse frame is the unresolved betatron pair's, the heuristic selection degrades the result
    ra = analyze(TwissDispersionAnalysis(strict=false), M)
    @test Octopus.is_determined(ra.physical.eta) && Octopus.is_determined(ra.physical.zeta) && Octopus.is_determined(ra.physical.h)
    @test norm(Octopus.determined_value(ra.physical.eta)) <= 64 * _MC_EPS && abs(Octopus.determined_value(ra.physical.h) - 1.0) <= 64 * _MC_EPS
    @test ra.status === :degraded && any(s -> occursin("uncertified", s), ra.degradations)
    # the separation exists, so the transverse BUNDLE is determined; its frame (two equal betatron tunes) is not
    @test Octopus.is_determined(ra.transverse) && !Octopus.is_determined(Octopus.determined_value(ra.transverse).frame)
    @test Octopus.determined_value(ra.transverse).frame.reason === :cluster_unresolved
    @test !Octopus.is_determined(ra.physical.beta) && ra.physical.beta.reason === :cluster_unresolved
end
# Stage 3 Part B: the dispersion ambiguity set of theory 13.6
# (src/analysis/degenerate_dispersion.jl). Every tolerance is `c eps kappa`
# with `c` measured (report_B.md, Part B tables); the injected defects shown
# red once are listed there too:
#   i01 center from the z column (P[1:4, 5]) instead of pz; i02 shape without
#   the 1/4; i03 factor by Cholesky of the rank-deficient shape; i04 (D12)
#   with Re instead of -Im; i05 the isospectral family with the SAME spinor at
#   both endpoints (the diameter check goes red); i06 the N4 check with +2i.
# The cluster frame comes from Part A's `_mode_clusters` through `_st3_cluster`
# (the design probe's builder `_st3_cluster_frame` is kept for one P_c/G_c
# agreement witness in the pins testset); the thin methods on `ModeCluster`
# and `ModeClusters` are exercised there too.

const _AMB_EPS = eps(Float64)
const _AMB_SEED = 20260911
_amb_e(i) = (v = zeros(6); v[i] = 1.0; v)
_amb_rho(M) = Octopus._perturbation_scale(M, Octopus._symplectic_defect(M).frobenius).scale
# The (D12) readout of one (E3)-normalized vector, spelled out independently of
# the source (the test's own oracle for the convention).
_amb_eta_d12(u) = [-imag(conj(u[5]) * u[a]) for a in 1:4]
_amb_h_d12(u) = -imag(conj(u[5]) * u[6])
# Orient (Im(v' S v) < 0) and normalize (v' S v = -2i) one eigenvector.
function _amb_orient(v, S)
    w = imag(dot(v, S * v)) < 0 ? copy(v) : conj(v)
    return w / sqrt(abs(imag(dot(w, S * w))) / 2)
end
@testset "Ambiguity set: pins on diag(R(0.73), R(1.41), R(0.73))" begin
    M = _st3_definite_pair_6d()
    S6 = _st3_symplectic_form(6)
    cf = _st3_cluster(M, exp(-im * 0.73), 0.2)
    @test cf.multiplicity == 2
    @test cf.cluster.classification === :definite && cf.report.partition_source === :auto
    # The one agreement witness: the design probe's builder and _mode_clusters
    # give the same P_c and G_c (N5) at c eps kappa (the frames may differ by a
    # unitary mixing, which N5 removes).
    cf_probe = _st3_cluster_frame(M, exp(-im * 0.73), 0.2)
    @test cf_probe.multiplicity == 2
    @test norm(cf_probe.P - cf.P) <= 64 * _AMB_EPS * cf.kappa_frame
    @test norm(cf_probe.G - cf.G) <= 64 * _AMB_EPS * cf.kappa_frame
    @test abs(cf_probe.kappa_frame - cf.kappa_frame) <= 64 * _AMB_EPS * cf.kappa_frame
    # The N5 projector of the frame against the cluster's Schur spectral projector.
    @test norm(cf.P - determined_value(cf.cluster.projector)) <= 64 * _AMB_EPS * cf.kappa_frame
    # Two identities of the (E3)-normalized frame that the covariance must satisfy, in place of a line comparing
    # `cf.G` with the value `_st3_cluster` copies it from (2026-10-18 audit F-153/U29-5, a tautology): with
    # u_j = a_j + i b_j, a_j^T S b_j = -1 (Im u^* S u = -2, the `_amb_orient` sign) and the modes S-orthogonal,
    # G = sum (a a^T + b b^T) and P = -Im(U U^*) S give G S G = Im(U U^*) = P S, so (G S)^2 = -P; and P is the
    # identity on the range of G, so P G = G. Measured 1.4 eps and 2 eps on both gate arms; c = 64 at kappa_frame
    # (2 on this fixture).
    @test norm((cf.G * S6)^2 + cf.P) <= 64 * _AMB_EPS * cf.kappa_frame
    @test norm(cf.P * cf.G - cf.G) <= 64 * _AMB_EPS * cf.kappa_frame
    chk = Octopus._check_cluster_frame(cf.U)
    @test chk.kappa >= 2 - 64 * _AMB_EPS      # an (E3) column has ||u||^2 >= 2, equality on this fixture
    @test chk.normalization <= 64 * _AMB_EPS * 2 * chk.kappa / 10
    @test chk.isotropy <= 64 * _AMB_EPS * 2 * chk.kappa / 10
    set = Octopus._dispersion_ambiguity_set(cf.U; kind=:exact_set)
    @test set isa AmbiguitySet
    @test set.multiplicity == 2
    @test set.kind === :exact_set
    @test norm(set.center) <= 16 * _AMB_EPS
    @test norm(set.shape - Diagonal([0.25, 0.25, 0.0, 0.0])) <= 16 * _AMB_EPS
    @test size(set.factor) == (4, 3)
    @test norm(set.factor * transpose(set.factor) - set.shape) <= 16 * _AMB_EPS
    @test rank(set.shape; atol=1e-12) == 2
    @test count(>(1e-12), svdvals(set.factor)) == 2
    lo, hi = dispersion_interval(set, [1.0, 0.0, 0.0, 0.0])
    @test abs(lo + 0.5) <= 16 * _AMB_EPS && abs(hi - 0.5) <= 16 * _AMB_EPS
    lo_y, hi_y = dispersion_interval(set, [0.0, 0.0, 1.0, 0.0])
    @test abs(lo_y) <= 16 * _AMB_EPS && abs(hi_y) <= 16 * _AMB_EPS
    # The thin methods on the cluster and on the report: kind defaults to
    # _ambiguity_kind(internal_gap, rho_M1), :exact_set for the exact fixture.
    set_c = Octopus._dispersion_ambiguity_set(cf.cluster)
    @test set_c.kind === :exact_set
    @test set_c.center == set.center && set_c.shape == set.shape && set_c.factor == set.factor
    set_r = Octopus._dispersion_ambiguity_set(cf.report, cf.index; kind=:orientation_envelope)
    @test set_r.kind === :orientation_envelope && set_r.shape == set.shape
    @test_throws ArgumentError Octopus._dispersion_ambiguity_set(cf.report, length(cf.report.clusters) + 1)
    # The second method on the group quantities gives the same set.
    set2 = Octopus._dispersion_ambiguity_set(cf.P, cf.G, 2; kind=:orientation_envelope)
    @test set2.kind === :orientation_envelope
    @test set2.center == set.center
    @test norm(set2.shape - set.shape) <= 16 * _AMB_EPS
    @test norm(set2.factor * transpose(set2.factor) - set.shape) <= 16 * _AMB_EPS
    # Graph qualification (13.6): a member with zero longitudinal position
    # exists for m >= 2: c perpendicular to a_z = U' e_z has u_z = 0 and h = 0.
    az = cf.U' * _amb_e(5)
    c_perp = [-conj(az[2]), conj(az[1])]; c_perp /= norm(c_perp)
    u0 = cf.U * c_perp
    @test abs(u0[5]) <= 16 * _AMB_EPS
    @test abs(_amb_h_d12(u0)) <= 16 * _AMB_EPS
    @test norm(Octopus._sampled_mode_dispersion(cf.U, c_perp)) <= 16 * _AMB_EPS   # eta = 0 there
    # A member with regular graph: c = a_z / ||a_z|| has h = 1 here (a_z has norm sqrt 2).
    c_z = az / norm(az)
    uz = cf.U * c_z
    @test abs(_amb_h_d12(uz) - 1) <= 16 * _AMB_EPS
    # (D12) readout equals the projector column of the member: eta = (-Im(u u') S)[1:4, 6].
    for c in (c_z, c_perp, [1.0, im] / sqrt(2))
        u = cf.U * c
        @test norm(Octopus._sampled_mode_dispersion(cf.U, c) - (-imag(u * u') * S6)[1:4, 6]) <= 16 * _AMB_EPS
        @test norm(Octopus._sampled_mode_dispersion(cf.U, c) - _amb_eta_d12(u)) <= 16 * _AMB_EPS
    end
    # Rank 2: the sphere of coefficients maps onto a FILLED disc (theory 13.6,
    # "lower rank gives a filled ellipse"), eta_x^2 + eta_px^2 <= 1/4 with
    # eta_y = eta_py = 0 (the true graphs a I + b S_2 of 13.7 give the same disc).
    rng = MersenneTwister(_AMB_SEED)
    best = 0.0
    for k in 1:50
        c = randn(rng, ComplexF64, 2); c /= norm(c)
        eta = Octopus._sampled_mode_dispersion(cf.U, c)
        @test eta[1]^2 + eta[2]^2 <= 0.25 + 16 * _AMB_EPS
        @test abs(eta[3]) <= 16 * _AMB_EPS && abs(eta[4]) <= 16 * _AMB_EPS
        best = max(best, eta[1]^2 + eta[2]^2)
    end
    @test best > 0.1                                              # the samples do reach out into the disc
    # The rim is attained: the spinor of n = +-e_1 in the frame readout gives eta = +-e_x / 2.
    rd = _st3_readouts_frame(cf.U)
    @test norm(rd.F * transpose(rd.F) - set.shape) <= 16 * _AMB_EPS
    for sgn in (1.0, -1.0)
        n = transpose(rd.F) * [sgn, 0.0, 0.0, 0.0]; n /= norm(n)
        eta = Octopus._sampled_mode_dispersion(cf.U, _st3_spinor(n))
        @test norm(eta - [sgn / 2, 0.0, 0.0, 0.0]) <= 64 * _AMB_EPS
    end
end
@testset "Ambiguity set: 30 conjugated copies (N12 surface, N14 endpoints, affine readout)" begin
    rng = MersenneTwister(_AMB_SEED)
    M0 = _st3_definite_pair_6d()
    S6 = _st3_symplectic_form(6)
    n_trials = 0
    for trial in 1:30
        W = _st3_random_symplectic(rng, 6, 0.15)
        M = W * M0 / W
        cf = _st3_cluster(M, exp(-im * 0.73), 0.2)
        @test cf.multiplicity == 2
        kappa = cf.kappa_frame
        chk = Octopus._check_cluster_frame(cf.U)
        @test abs(chk.kappa - kappa) <= 64 * _AMB_EPS * kappa    # ||U||_2^2 by two routes (N20 vs the rotated frame)
        @test max(chk.normalization, chk.isotropy) <= 64 * _AMB_EPS * 2 * kappa / 10   # one tenth of the refusal
        set = Octopus._dispersion_ambiguity_set(cf.U; kind=:exact_set)
        A = set.shape
        # N11 spelled out from the group quantities, independently of the source.
        A_ref = (cf.G[5, 5] * cf.G[1:4, 1:4] - cf.G[1:4, 5] * transpose(cf.G[5, 1:4])) / 4
        @test norm(set.center - cf.P[1:4, 6] / 2) <= 16 * _AMB_EPS * kappa
        @test norm(A - (A_ref + transpose(A_ref)) / 2) <= 16 * _AMB_EPS * kappa^2
        @test size(set.factor) == (4, 3)
        @test norm(set.factor * transpose(set.factor) - A) <= 16 * _AMB_EPS * max(1.0, kappa^2)
        @test rank(A; atol=1e-10 * kappa^2) <= 3
        @test minimum(eigvals(Symmetric(A))) >= -16 * _AMB_EPS * kappa^2
        # Both methods agree.
        set2 = Octopus._dispersion_ambiguity_set(cf.P, cf.G, 2; kind=:exact_set)
        @test set2.center == set.center && set2.shape == set.shape && set2.factor == set.factor
        # Unitary mixing of the frame leaves the set invariant (N5).
        V = Matrix(qr(randn(rng, ComplexF64, 2, 2)).Q)
        set_mix = Octopus._dispersion_ambiguity_set(cf.U * V; kind=:exact_set)
        @test norm(set_mix.center - set.center) <= 64 * _AMB_EPS * kappa
        @test norm(set_mix.shape - A) <= 64 * _AMB_EPS * kappa^2
        # (N12): every sampled member lies on the ellipsoid surface,
        # (eta - c)' A^+ (eta - c) = 1, and eta - c is in the range of A.
        Ap = pinv(A; rtol=1e-10)
        for k in 1:40
            c = randn(rng, ComplexF64, 2); c /= norm(c)
            u = cf.U * c
            @test norm(M * u - exp(-im * 0.73) * u) <= 64 * _AMB_EPS * kappa * opnorm(M)
            eta = Octopus._sampled_mode_dispersion(cf.U, c)
            dev = eta - set.center
            @test abs(dot(dev, Ap * dev) - 1) <= 2048 * _AMB_EPS * kappa
            @test norm(A * (Ap * dev) - dev) <= 256 * _AMB_EPS * kappa^2
        end
        # (N14): the scalar readout a' eta(c) = c' K c with K Hermitian; its
        # extrema are the eigenvalues of K and equal a' c0 +- sqrt(a' A a).
        for k in 1:6
            a = randn(rng, 4)
            hs = _st3_readouts_frame(cf.U).hs
            K = sum(a[i] * hs[i] for i in 1:4)
            K = (K + K') / 2
            lam = eigvals(Hermitian(K))
            lo, hi = dispersion_interval(set, a)
            @test abs(minimum(lam) - lo) <= 64 * _AMB_EPS * kappa * norm(a)
            @test abs(maximum(lam) - hi) <= 64 * _AMB_EPS * kappa * norm(a)
            # The endpoints are attained by the eigenvectors of K (an :exact_set is sharp).
            vecs = eigen(Hermitian(K)).vectors
            @test abs(dot(a, Octopus._sampled_mode_dispersion(cf.U, vecs[:, 1])) - lo) <= 64 * _AMB_EPS * kappa * norm(a)
            @test abs(dot(a, Octopus._sampled_mode_dispersion(cf.U, vecs[:, end])) - hi) <= 64 * _AMB_EPS * kappa * norm(a)
        end
        # (N12) affine readout: eta(c) = center + F_p n(c) with n the Bloch vector
        # of the spinor c and F_p the trial-015 readout factor (a factor of A too).
        rd = _st3_readouts_frame(cf.U)
        @test norm(rd.center - set.center) <= 64 * _AMB_EPS * kappa
        @test norm(rd.F * transpose(rd.F) - A) <= 64 * _AMB_EPS * kappa^2
        # The paper port on conj(U) agrees up to the sign of the sigma_2 column (pitfall 10).
        rp = _st3_readouts(conj(cf.U))
        @test norm(rp.center - rd.center) <= 64 * _AMB_EPS * kappa
        @test norm(rp.F - rd.F * Diagonal([1.0, -1.0, 1.0])) <= 64 * _AMB_EPS * kappa
        for k in 1:10
            c = randn(rng, ComplexF64, 2); c /= norm(c)
            n = [real(dot(c, s * c)) for s in _ST3_PAULI]
            @test abs(norm(n) - 1) <= 16 * _AMB_EPS
            eta = Octopus._sampled_mode_dispersion(cf.U, c)
            @test norm(eta - (rd.center + rd.F * n)) <= 64 * _AMB_EPS * kappa
        end
        # The spinor of a unit n reproduces n and lands on the support point (N14).
        n0 = randn(rng, 3); n0 /= norm(n0)
        c0 = _st3_spinor(n0)
        @test norm([real(dot(c0, s * c0)) for s in _ST3_PAULI] - n0) <= 64 * _AMB_EPS
        n_trials += 1
    end
    @test n_trials == 30
end
@testset "Ambiguity set: three coincident modes (N13) and the (D12) convention on resolved maps" begin
    rng = MersenneTwister(_AMB_SEED + 1)
    S6 = _st3_symplectic_form(6)
    mu = 0.73
    for trial in 1:10
        W = _st3_random_symplectic(rng, 6, 0.15)
        M = W * _st3_definite_triple_6d(mu) / W
        cf = _st3_cluster(M, exp(-im * mu), 0.2)
        @test cf.multiplicity == 3
        kappa = cf.kappa_frame
        @test norm(cf.P - I) <= 64 * _AMB_EPS * kappa          # N13: P_c = I_6
        set = Octopus._dispersion_ambiguity_set(cf.U; kind=:exact_set)
        @test set.multiplicity == 3
        @test norm(set.center) <= 64 * _AMB_EPS * kappa        # N13: center 0
        @test size(set.factor) == (4, 5)
        @test rank(set.shape; atol=1e-10 * kappa^2) == 4
        @test count(>(1e-10 * kappa), svdvals(set.factor)) == 4
        Ai = inv(Symmetric(set.shape))
        best = 0.0
        for k in 1:100
            c = randn(rng, ComplexF64, 3); c /= norm(c)
            eta = Octopus._sampled_mode_dispersion(cf.U, c)
            q = dot(eta, Ai * eta)
            @test q <= 1 + 512 * _AMB_EPS * kappa * cond(set.shape)
            best = max(best, q)
        end
        @test best > 0.5                                      # the samples do reach out into the ellipsoid
        # The support point along a random direction is attained (N14) and lies inside.
        a = randn(rng, 4)
        lo, hi = dispersion_interval(set, a)
        @test hi - lo > 0 && abs(hi + lo) <= 64 * _AMB_EPS * kappa * norm(a)
    end
    # (D12) convention on a RESOLVED 6D map: for every oriented eigenvector u,
    # -Im(conj(u_z) u_a) equals the graph route U_rs U_ls^{-1} converted by (D8).
    n_modes = 0
    for trial in 1:50
        M = Octopus._manufactured_symplectic_map(rng, 6; stable=true).M
        vals, vecs = eigen(M)
        for j in 1:6
            imag(vals[j]) > 0 || continue                     # one member per pair; orientation below
            u = _amb_orient(vecs[:, j], S6)
            @test abs(dot(u, S6 * u) + 2im) <= 64 * _AMB_EPS * norm(u)^2
            Us = hcat(real(u), -imag(u))                      # (D9)
            Urs, Uls = Us[1:4, :], Us[5:6, :]
            abs(det(Uls)) > 1e-3 || continue                  # a regular graph; the singular case is stage 4
            D = Urs / Uls                                     # (D10) by a linear solve
            h = 1 / (1 + dot(D[:, 1], _st3_symplectic_form(4) * D[:, 2]))   # (D8)
            eta_graph = h * D[:, 2]
            eta_d12 = Octopus._sampled_mode_dispersion(reshape(u, 6, 1), [1.0])
            kap = norm(u)^2
            @test norm(eta_d12 - eta_graph) <= 64 * _AMB_EPS * kap * max(1.0, opnorm(D)^2) * max(1.0, abs(h))
            @test abs(_amb_h_d12(u) - h) <= 64 * _AMB_EPS * kap * max(1.0, opnorm(D)^2)
            @test abs(det(Uls) - h) <= 64 * _AMB_EPS * kap          # h = det U_ls (D11)
            n_modes += 1
        end
    end
    @test n_modes >= 100
end
@testset "Ambiguity set: refusals name their reason before any set is built" begin
    cf = _st3_cluster(_st3_definite_pair_6d(), exp(-im * 0.73), 0.2)
    U = cf.U
    msg(f) = try; f(); ""; catch e; e isa ArgumentError ? e.msg : "WRONG_TYPE " * string(typeof(e)); end
    # Thin method: the resolved gamma singleton has a unique dispersion, not a set.
    c1 = _st3_cluster(_st3_definite_pair_6d(), exp(-im * 1.41), 0.2)
    @test c1.multiplicity == 1 && c1.cluster.resolved
    m1 = msg(() -> Octopus._dispersion_ambiguity_set(c1.cluster))
    @test occursin("multiplicity 1", m1) && occursin("reason :none", m1) && occursin("$(c1.cluster.members)", m1)
    # Thin method on a 4D cluster (the exact rolled FODO): no longitudinal plane.
    c4 = _st3_cluster(_st3_rolled_fodo(_st3_fodo_pins().theta), exp(-im * acos(_st3_fodo_pins().cos_mu)), 0.1)
    @test c4.multiplicity == 2 && c4.cluster.classification === :definite
    m4c = msg(() -> Octopus._dispersion_ambiguity_set(c4.cluster))
    @test occursin("6 rows", m4c) && occursin("no longitudinal plane", m4c)
    # 4-row frame: no longitudinal plane.
    m4 = msg(() -> Octopus._dispersion_ambiguity_set(U[1:4, :]; kind=:exact_set))
    @test occursin("_dispersion_ambiguity_set", m4) && occursin("6 rows", m4) && occursin("no longitudinal plane", m4)
    m4b = msg(() -> Octopus._dispersion_ambiguity_set(cf.P[1:4, 1:4], cf.G[1:4, 1:4], 2; kind=:exact_set))
    @test occursin("6x6", m4b) && occursin("no longitudinal plane", m4b)
    # m = 1: the wrapper refuses BEFORE the AmbiguitySet constructor and names the reason.
    m1 = msg(() -> Octopus._dispersion_ambiguity_set(U[:, 1:1]; kind=:exact_set))
    @test occursin("_dispersion_ambiguity_set", m1) && occursin("multiplicity 1", m1) && occursin("unique dispersion", m1)
    @test !occursin("AmbiguitySet needs multiplicity", m1)
    m1b = msg(() -> Octopus._dispersion_ambiguity_set(cf.P, cf.G, 1; kind=:exact_set))
    @test occursin("multiplicity 1", m1b) && !occursin("AmbiguitySet needs", m1b)
    @test occursin("at most 3 modes", msg(() -> Octopus._dispersion_ambiguity_set(cf.P, cf.G, 4; kind=:exact_set)))
    # A frame violating (N4): the N15 indefinite family (no one-sign Krein basis).
    Un15 = hcat(_st3_n15_vector(0.0), _st3_n15_vector(1.0))
    mn = msg(() -> Octopus._dispersion_ambiguity_set(Un15; kind=:exact_set))
    @test occursin("(N4)", mn) && occursin("_check_cluster_frame", mn)
    # A frame with one column rescaled fails normalization; a frame whose second
    # column is the conjugate of the first fails isotropy (both loud).
    Us = copy(U); Us[:, 2] *= 1 + 1e-6
    @test occursin("normalization residual", msg(() -> Octopus._check_cluster_frame(Us)))
    Uc = hcat(U[:, 1], conj(U[:, 1]))
    @test occursin("isotropy residual", msg(() -> Octopus._check_cluster_frame(Uc))) ||
          occursin("normalization residual", msg(() -> Octopus._check_cluster_frame(Uc)))
    # _CLUSTER_FRAME_N4_MULTIPLIER (64) is READ (review 2026-09-12), with eps-literal perturbations so a moved
    # multiplier shows: rescaling a column by 1 + 4 eps leaves a normalization residual ~16 eps, accepted
    # against the tolerance 64 eps m max(1, kappa) = 256 eps here (a multiplier below 4 would refuse it);
    # rescaling by 1 + 1e-13 leaves ~4e-13 = 1.8e3 eps, refused (a multiplier above 450 would accept it).
    chk0 = Octopus._check_cluster_frame(U)
    @test chk0.tolerance == Octopus._CLUSTER_FRAME_N4_MULTIPLIER * eps() * size(U, 2) * max(1.0, chk0.kappa)
    @test abs(chk0.kappa - 2) <= 64 * _AMB_EPS                                                  # block-diagonal pair: ||U||^2 = 2
    Ulo = copy(U); Ulo[:, 2] *= 1 + 4 * eps()
    @test 0 < Octopus._check_cluster_frame(Ulo).normalization <= chk0.tolerance / 8            # measured 16 eps / 256 eps
    Uhi = copy(U); Uhi[:, 2] *= 1 + 1e-13
    @test occursin("normalization residual", msg(() -> Octopus._check_cluster_frame(Uhi)))
    # _AMBIGUITY_PSD_MULTIPLIER (8) is READ: on a unit-norm bare shape tol_psd = c eps; an eigenvalue at
    # -4 eps is a zero (rank 1, factor padded; a multiplier below 4 would refuse), one at -32 eps an error
    # (a multiplier above 32 would accept).
    flo = Octopus._ambiguity_factor([1.0 0.0; 0.0 -4 * eps()], 3)
    @test flo.rank == 1 && size(flo.factor) == (2, 3) && flo.tol_psd == Octopus._AMBIGUITY_PSD_MULTIPLIER * eps()
    @test occursin("below -tol_psd", msg(() -> Octopus._ambiguity_factor([1.0 0.0; 0.0 -32 * eps()], 3)))
    # Non-PSD shape.
    mp = msg(() -> Octopus._ambiguity_factor([1.0 0.0; 0.0 -1e-3], 3))
    @test occursin("below -tol_psd", mp) && occursin("positive semidefinite", mp)
    # Rank above the requested columns.
    @test occursin("rank 4", msg(() -> Octopus._ambiguity_factor(Matrix(1.0I, 4, 4), 3)))
    # Unknown kind; both methods.
    @test occursin("kind must be one of", msg(() -> Octopus._dispersion_ambiguity_set(U; kind=:midpoint)))
    @test occursin("kind must be one of", msg(() -> Octopus._dispersion_ambiguity_set(cf.P, cf.G, 2; kind=:midpoint)))
    @test_throws UndefKeywordError Octopus._dispersion_ambiguity_set(U)
    # Non-symmetric G_c and non-idempotent P_c.
    Gb = copy(cf.G); Gb[1, 2] += 1e-6
    @test occursin("symmetric", msg(() -> Octopus._dispersion_ambiguity_set(cf.P, Gb, 2; kind=:exact_set)))
    Pb = copy(cf.P); Pb[1, 1] += 1e-6
    @test occursin("projector", msg(() -> Octopus._dispersion_ambiguity_set(Pb, cf.G, 2; kind=:exact_set)))
    # Non-finite input.
    Pn = copy(cf.P); Pn[1, 6] = NaN
    @test occursin("finite", msg(() -> Octopus._dispersion_ambiguity_set(Pn, cf.G, 2; kind=:exact_set)))
    Unan = copy(U); Unan[1, 1] = NaN
    @test occursin("finite", msg(() -> Octopus._check_cluster_frame(Unan)))
    # Frame checker shape refusals.
    @test occursin("even row count", msg(() -> Octopus._check_cluster_frame(U[1:5, :])))
    @test occursin("1 to 3", msg(() -> Octopus._check_cluster_frame(hcat(U, U))))
    @test occursin("positive finite", msg(() -> Octopus._check_cluster_frame(U; multiplier=0.0)))
    # Sampled-mode readout refusals.
    @test occursin("unit vector", msg(() -> Octopus._sampled_mode_dispersion(U, [1.0, 1.0])))
    @test occursin("6 rows", msg(() -> Octopus._sampled_mode_dispersion(U[1:4, :], [1.0, 0.0])))
    @test occursin("2 entries", msg(() -> Octopus._sampled_mode_dispersion(U, [1.0])))
    # Kind refusals.
    for bad in ((NaN, 1.0), (1.0, -1.0), (Inf, 1.0), (-1.0, 1.0))
        @test occursin("non-negative finite", msg(() -> Octopus._ambiguity_kind(bad...)))
    end
    @test occursin("positive", msg(() -> Octopus._ambiguity_kind(1.0, 1.0; exact_set_multiplier=0.0)))
    # The vocabulary consumed here is the stage 1 pin.
    @test AMBIGUITY_KINDS == (:exact_set, :orientation_envelope)
    @test Octopus._ambiguity_kind(0.0, 0.0) === :exact_set
    @test Octopus._ambiguity_kind(1.0, 0.0) === :orientation_envelope
end
@testset "Ambiguity set: exact-set versus envelope kind on the FODO gaps" begin
    pins = _st3_fodo_pins()
    M4 = _st3_rolled_fodo(pins.theta)
    S4 = _st3_symplectic_form(4)
    @test norm(transpose(M4) * S4 * M4 - S4) <= 64 * _AMB_EPS * opnorm(M4)^2
    @test abs(tr(M4) / 4 - pins.cos_mu) <= 1e-13
    mu = acos(pins.cos_mu)
    @test abs(mu / (2pi) - pins.tune) <= 1e-13
    cf = _st3_cluster(M4, exp(-im * mu), 0.1)
    @test cf.multiplicity == 2
    @test abs(minimum(cf.gram_eigenvalues) - pins.gram_minimum) <= 1e-12
    @test norm(cf.P - I) <= 128 * _AMB_EPS * cf.kappa_frame           # measured 17.6 eps kappa (kappa 11.93)
    rho1(M, c) = max(_amb_rho(M), c.schur_backward_error)
    # Exact cell, 4 x 4: the gap is roundoff, the kind is :exact_set with margin.
    r_exact = cf.internal_gap / rho1(M4, cf)
    @test r_exact <= Octopus._EXACT_SET_MULTIPLIER / 10
    @test Octopus._ambiguity_kind(cf.internal_gap, rho1(M4, cf)) === :exact_set
    # Its 6D embedding diag(M4, I_2) (the identity longitudinal block of stage 1's _embed_4to6).
    M6 = Octopus._embed_4to6(M4)
    cf6 = _st3_cluster(M6, exp(-im * mu), 0.1)
    @test cf6.multiplicity == 2
    @test cf6.internal_gap / rho1(M6, cf6) <= Octopus._EXACT_SET_MULTIPLIER / 10
    @test Octopus._ambiguity_kind(cf6.internal_gap, rho1(M6, cf6)) === :exact_set
    set6 = Octopus._dispersion_ambiguity_set(cf6.U; kind=Octopus._ambiguity_kind(cf6.internal_gap, rho1(M6, cf6)))
    @test set6.kind === :exact_set
    @test norm(set6.center) <= 64 * _AMB_EPS * cf6.kappa_frame       # the betatron cluster has no pz column
    @test norm(set6.shape) <= 64 * _AMB_EPS * cf6.kappa_frame^2
    # Detuned controls: the gaps are real and the kind is :orientation_envelope,
    # the 1e-12 control by a factor above ten. Gaps and ||M||_2 derived, not typed.
    gaps = Float64[]
    for ep in (1e-3, 1e-6, 1e-9, 1e-12)
        Me = _st3_rolled_fodo(pins.theta; eps=ep)
        ce = _st3_cluster(Me, exp(-im * mu), 0.1; explicit=true)   # the pair as one group
        @test ce.multiplicity == 2
        push!(gaps, ce.internal_gap)
        r = ce.internal_gap / rho1(Me, ce)
        @test r >= 10 * Octopus._EXACT_SET_MULTIPLIER
        @test Octopus._ambiguity_kind(ce.internal_gap, rho1(Me, ce)) === :orientation_envelope
        @test abs(opnorm(Me) - 2.980) <= 1e-3
        # The thin methods' DEFAULT kind (review 2026-09-12: only an :exact_set fixture read it before): the
        # 6D embedding of the detuned control as one explicit group is an :orientation_envelope by default.
        ce6 = _st3_cluster(Octopus._embed_4to6(Me), exp(-im * mu), 0.1; explicit=true)
        @test ce6.multiplicity == 2 && ce6.cluster.classification === :definite
        @test Octopus._dispersion_ambiguity_set(ce6.cluster).kind === :orientation_envelope
        @test Octopus._dispersion_ambiguity_set(ce6.report, ce6.index).kind === :orientation_envelope
    end
    @test all(diff(log10.(gaps)) .< -2.9)                       # gaps scale with eps
    @test abs(gaps[4] / 2.134e-12 - 1) <= 1e-2                    # the theory 13.10 table row
    @test abs(gaps[1] / 2.133e-3 - 1) <= 1e-2
    # The multiplier is read: a smaller one flips the exact cell to an envelope.
    @test Octopus._ambiguity_kind(cf.internal_gap, rho1(M4, cf); exact_set_multiplier=r_exact / 2) === :orientation_envelope
end
@testset "Ambiguity set: the trial-015 isospectral family" begin
    rng = MersenneTwister(_AMB_SEED + 15)
    S6 = _st3_symplectic_form(6)
    mu, gam = 0.73, 1.41
    # Eigenvector route of a RESOLVED map: the member at oriented phase `phase`.
    function eta_eig(M, phase)
        vals, vecs = eigen(M)
        j = argmin(abs.(vals .- exp(-im * phase)))
        u = _amb_orient(vecs[:, j], S6)
        return (eta=_amb_eta_d12(u), u=u, err=abs(vals[j] - exp(-im * phase)))
    end
    n_eps = 0
    for ep in (1e-3, 1e-5, 1e-7, 1e-9)
        fam = _st3_isospectral_family(rng, ep)
        kappaW = opnorm(fam.W)^2
        for Mx in (fam.M_plus, fam.M_minus, fam.M)
            @test norm(transpose(Mx) * S6 * Mx - S6) <= 64 * _AMB_EPS * kappaW * opnorm(Mx)^2
        end
        # Both endpoint maps share the spectrum {mu +- eps, gamma} to c eps.
        ph(M) = sort(mod.(-angle.(filter(z -> imag(z) < 0, eigvals(M))), 2pi))
        @test norm(ph(fam.M_plus) - ph(fam.M_minus)) <= 256 * _AMB_EPS * kappaW
        @test norm(ph(fam.M_plus) - sort([mu - ep, gam, mu + ep])) <= 256 * _AMB_EPS * kappaW
        # The fixture's expected etas differ by the diameter 2 sigma_1(F).
        @test abs(norm(fam.eta_plus - fam.eta_minus) - fam.diameter) <= 64 * _AMB_EPS * kappaW
        @test fam.diameter > 0.1
        # Eigenvector route on each endpoint: the selected member (phase mu + eps)
        # reproduces the expected eta to c eps kappa ||M|| / g (the orientation
        # moves by the chord q = 2 kappa rho / g; the design's "resolved" claim).
        g = 2 * sin(ep)
        for (M, eta_exp) in ((fam.M_plus, fam.eta_plus), (fam.M_minus, fam.eta_minus))
            r = eta_eig(M, mu + ep)
            @test r.err <= 64 * _AMB_EPS * kappaW * opnorm(M)
            @test abs(dot(r.u, S6 * r.u) + 2im) <= 64 * _AMB_EPS * norm(r.u)^2
            @test norm(r.eta - eta_exp) <= 256 * _AMB_EPS * kappaW * opnorm(M) / g
        end
        d_eig = norm(eta_eig(fam.M_plus, mu + ep).eta - eta_eig(fam.M_minus, mu + ep).eta)
        @test abs(d_eig - fam.diameter) <= 512 * _AMB_EPS * kappaW * opnorm(fam.M) / g
        # The DEGENERATE limit map's cluster: its set (exact) contains both endpoints'
        # etas, along 20 random directions, and the envelope kind is a caller choice.
        cl = _st3_cluster(fam.M, exp(-im * mu), 0.2)
        @test cl.multiplicity == 2
        set = Octopus._dispersion_ambiguity_set(cl.U; kind=:orientation_envelope)
        @test set.kind === :orientation_envelope
        @test norm(set.center - fam.center) <= 64 * _AMB_EPS * cl.kappa_frame
        @test norm(set.factor * transpose(set.factor) - fam.F * transpose(fam.F)) <= 64 * _AMB_EPS * cl.kappa_frame^2
        @test abs(2 * svdvals(set.factor)[1] - fam.diameter) <= 64 * _AMB_EPS * cl.kappa_frame
        for k in 1:20
            a = randn(rng, 4)
            lo, hi = dispersion_interval(set, a)
            tol = 64 * _AMB_EPS * cl.kappa_frame * norm(a)
            @test lo - tol <= dot(a, fam.eta_plus) <= hi + tol
            @test lo - tol <= dot(a, fam.eta_minus) <= hi + tol
        end
        # The endpoints are support points of the set along the axis direction:
        # a = F axis gives lo and hi attained by eta_minus and eta_plus.
        a_ax = fam.F * fam.axis
        lo, hi = dispersion_interval(set, a_ax)
        @test abs(dot(a_ax, fam.eta_plus) - hi) <= 64 * _AMB_EPS * cl.kappa_frame * norm(a_ax)
        @test abs(dot(a_ax, fam.eta_minus) - lo) <= 64 * _AMB_EPS * cl.kappa_frame * norm(a_ax)
        # A SPLIT endpoint map treated as one cluster (radius covering mu +- eps,
        # the explicit-partition reading): its envelope contains BOTH of its members.
        cs = _st3_cluster(fam.M_plus, exp(-im * mu), 0.2; explicit=true)
        @test cs.multiplicity == 2
        @test cs.internal_gap > 0
        kind_s = Octopus._ambiguity_kind(cs.internal_gap, max(_amb_rho(fam.M_plus), cs.schur_backward_error))
        @test kind_s === :orientation_envelope
        set_s = Octopus._dispersion_ambiguity_set(cs.U; kind=kind_s)
        for (phase, eta_exp) in ((mu + ep, fam.eta_plus),)
            r = eta_eig(fam.M_plus, phase)
            for k in 1:20
                a = randn(rng, 4)
                lo, hi = dispersion_interval(set_s, a)
                tol = 256 * _AMB_EPS * cs.kappa_frame * norm(a) * opnorm(fam.M_plus) / g
                @test lo - tol <= dot(a, r.eta) <= hi + tol
            end
        end
        # The partner member (phase mu - eps) of the split map is in its envelope too.
        r2 = eta_eig(fam.M_plus, mu - ep)
        for k in 1:20
            a = randn(rng, 4)
            lo, hi = dispersion_interval(set_s, a)
            tol = 256 * _AMB_EPS * cs.kappa_frame * norm(a) * opnorm(fam.M_plus) / g
            @test lo - tol <= dot(a, r2.eta) <= hi + tol
        end
        n_eps += 1
    end
    @test n_eps == 4
    # Injection witness (i05): the SAME spinor at both endpoints gives two maps
    # with equal eta and zero diameter; the diameter check above must go red then.
    fam_same = _st3_isospectral_family(MersenneTwister(_AMB_SEED + 15), 1e-5;
                                      spinors=(_st3_spinor([0.0, 0.0, 1.0]), _st3_spinor([0.0, 0.0, 1.0])))
    @test norm(fam_same.eta_plus - fam_same.eta_minus) <= 64 * _AMB_EPS
    @test fam_same.diameter > 0.1                                # the fixture's diameter is F's, not the etas'
end
@testset "Ambiguity set: N15 indefinite family and the N16/N17 negative controls of 13.7" begin
    S6 = _st3_symplectic_form(6)
    mu, gam = 0.73, 1.41
    # N15: an indefinite group's members have unbounded canonical dispersion; the
    # ambiguity set refuses the group (no (N4) frame exists) instead of bounding it.
    Mi = _st3_indefinite_6d()
    for t in (0.0, 0.5, 1.0, 2.0, 4.0)
        u = _st3_n15_vector(t)
        @test norm(Mi * u - exp(im * mu) * u) <= 64 * _AMB_EPS * norm(u)^2
        @test abs(dot(u, S6 * u) + 2im) <= 64 * _AMB_EPS * norm(u)^2
        eta = Octopus._sampled_mode_dispersion(reshape(u, 6, 1), [1.0])
        @test abs(eta[1] + sinh(t) * cosh(t)) <= 64 * _AMB_EPS * norm(u)^2
        @test abs(_amb_h_d12(u) - cosh(t)^2) <= 64 * _AMB_EPS * norm(u)^2
    end
    F = schur(complex(Mi))
    sel = [abs(z - exp(im * mu)) < 0.2 for z in F.values]
    @test count(sel) == 2
    Q = ordschur(F, sel).Z[:, 1:2]
    H = (im / 2) * (Q' * S6 * Q); H = (H + H') / 2
    @test norm(sort(eigvals(Hermitian(H))) - [-0.5, 0.5]) <= 64 * _AMB_EPS
    # _mode_clusters: the x and z pairs share their eigenvalues, so the circle
    # selects one member of each; the cluster is INDEFINITE (both Krein signs),
    # has no frame, and the thin method refuses it naming the reason.
    ci = _st3_cluster(Mi, exp(-im * mu), 0.2)
    @test ci.multiplicity == 2 && ci.cluster.classification === :indefinite
    @test ci.cluster.reason === :indefinite_cluster && ci.U === nothing && ci.G === nothing
    @test sort(ci.cluster.krein_signs) == [-1, 1]
    @test norm(sort(ci.gram_eigenvalues) - [-0.5, 0.5]) <= 64 * _AMB_EPS
    mi = try; Octopus._dispersion_ambiguity_set(ci.cluster); ""; catch e; e isa ArgumentError ? e.msg : "WRONG_TYPE"; end
    @test occursin("indefinite", mi) && occursin("reason :indefinite_cluster", mi) && occursin("$(ci.cluster.members)", mi)
    @test_throws ArgumentError Octopus._dispersion_ambiguity_set(ci.report, ci.index)
    for t in (0.5, 2.0)
        Ut = hcat(_st3_n15_vector(0.0), _st3_n15_vector(t))
        @test_throws ArgumentError Octopus._dispersion_ambiguity_set(Ut; kind=:exact_set)
    end
    # The near collision diag(R(0.73), R(1.41), R(-0.73 - 1e-9)): still no one-sign frame.
    Mn = _st3_near_collision_6d(1e-9)
    # Treated as one group (explicit partition) it is not definite: no set, never
    # two definite modes below the chord from that group.
    cn = _st3_cluster(Mn, exp(-im * mu), 0.2; explicit=true)
    @test cn.multiplicity == 2 && cn.cluster.classification === :indefinite       # D7b through the g_int arm of mp_tol (review 2026-09-12)
    @test cn.U === nothing
    @test_throws ArgumentError Octopus._dispersion_ambiguity_set(cn.cluster)
    # N16/N17 on diag(R(mu), R(gam), R(mu)): the polynomial kernel is not sufficient.
    M = _st3_definite_pair_6d()
    tau_s = 2cos(mu)
    poly = M * M - tau_s * M + I
    @test abs(det(poly[1:4, 1:4])) <= 64 * _AMB_EPS * max(1.0, opnorm(poly))^4   # (N16): (D19) coefficient singular; measured 0
    for t in (1.0, 0.1, 1e-2, 1e-4, 1e-6, 1e-8)
        D = zeros(4, 2); D[1, 1] = 1.0; D[2, 2] = -1 + t
        @test norm(poly * vcat(D, I)) <= 64 * _AMB_EPS                 # polynomial residual 0 for every t
        r = Octopus._graph_invariance_residual(M, D)
        expected = sqrt(2) * abs(sin(mu)) * abs(2 - t)
        @test abs(r.raw - expected) <= 64 * _AMB_EPS * max(1.0, expected)   # (D14) residual is NOT 0
        @test r.normalized > 0.1                                       # not invariant on the normalized value either
    end
    # The true invariant graphs a I_2 + b S_2 in the x rows have eta on the disc of radius 1/2.
    for (a, b) in ((0.3, 0.2), (0.0, 0.5), (1.0, 0.0), (-0.7, 0.4))
        D = zeros(4, 2); D[1:2, 1:2] = a * I + b * _ST3_J2
        @test Octopus._graph_invariance_residual(M, D).raw <= 64 * _AMB_EPS * (1 + a^2 + b^2)
        h = 1 / (1 + dot(D[:, 1], _st3_symplectic_form(4) * D[:, 2]))
        eta = h * D[:, 2]
        @test abs(h - 1 / (1 + a^2 + b^2)) <= 64 * _AMB_EPS
        @test eta[1]^2 + eta[2]^2 <= 0.25 + 64 * _AMB_EPS
        # and every such eta lies in the ambiguity set of the cluster (interval on e_x).
        cf = _st3_cluster(M, exp(-im * mu), 0.2)
        set = Octopus._dispersion_ambiguity_set(cf.U; kind=:exact_set)
        lo, hi = dispersion_interval(set, [1.0, 0.0, 0.0, 0.0])
        @test lo - 64 * _AMB_EPS <= eta[1] <= hi + 64 * _AMB_EPS
    end
    # Pseudoinverse counterexample after the thin crab similarity (k = 0.3).
    k = 0.3
    Ck = Matrix{Float64}(I, 6, 6); Ck[2, 5] = -k; Ck[6, 1] = -k
    @test norm(transpose(Ck) * S6 * Ck - S6) <= 64 * _AMB_EPS
    Mk = Ck * M / Ck
    polyk = Mk * Mk - tau_s * Mk + I
    Dmp = -pinv(polyk[1:4, 1:4]; rtol=1e-12) * polyk[1:4, 5:6]
    @test norm(Dmp) <= 64 * _AMB_EPS * opnorm(polyk)                  # the minimum-norm solution is D = 0; measured 0
    rk = Octopus._graph_invariance_residual(Mk, Dmp)
    @test abs(rk.raw - sqrt(2) * k * sin(mu)) <= 64 * _AMB_EPS
    @test abs(rk.raw - 0.28293) <= 5e-6                               # the theory's quoted value
    @test rk.normalized > 0.1
    # The crab fixture of trial 011 and its critical kick (a chord-table row for Part D).
    @test abs(_st3_crab_kc() - 0.1002018291014) <= 1e-12
    Mc = _st3_crab_map(0.5 * _st3_crab_kc())
    @test norm(transpose(Mc) * S6 * Mc - S6) <= 64 * _AMB_EPS
    # Far from k_c the x and z pairs are two resolved definite singletons of opposite
    # Krein sign: each half-cluster alone has a one-sign Gram, together they do not.
    vals = eigvals(Mc)
    @test all(abs.(abs.(vals) .- 1) .<= 64 * _AMB_EPS)
    # The crab kick moves the x and z phases to 0.843 and 0.757 (trial 011's
    # (a +- sqrt(d)) / 2 at eps = 1/2); the circle picks the oriented member of
    # each pair from the computed spectrum, radius 0.04 (their distance is 0.086).
    zx = vals[argmin(abs.(vals .- exp(-im * 0.85)))]
    zz = vals[argmin(abs.(vals .- exp(+im * 0.75)))]
    @test abs(zx - exp(-im * 0.85)) < 0.02 && abs(zz - exp(+im * 0.75)) < 0.02
    cx = _st3_cluster(Mc, zx, 0.04)
    @test cx.multiplicity == 1 && cx.cluster.resolved && Octopus._check_cluster_frame(cx.U).kappa >= 2 - 64 * _AMB_EPS
    cz = _st3_cluster(Mc, zz, 0.04)                                       # oriented member of the z pair
    @test cz.multiplicity == 1 && cz.cluster.resolved && Octopus._check_cluster_frame(cz.U).kappa >= 2 - 64 * _AMB_EPS
    @test abs(cx.eigenvalues[1] - zx) <= 64 * _AMB_EPS && abs(cz.eigenvalues[1] - zz) <= 64 * _AMB_EPS
    # The two together (explicit partition): mixed Krein signs, not definite, no set.
    cxz = _st3_cluster(Mc, (zx + conj(zz)) / 2, 0.06; explicit=true)
    @test cxz.multiplicity == 2 && cxz.cluster.classification === :indefinite       # D7b: mixed signs above the floor, r_mp 0.027 <= mp_tol
    @test sort(cxz.cluster.krein_signs) == [-1, 1]
    # A SPLIT indefinite group (g_int 0.087): the signed basis is a Krein-signed basis of the invariant
    # subspace, not eigenvectors of the by-index eigenvalues; the 13.8 reconstruction check says so
    # (measured 0.025, of order the split), while normalization and isotropy stay at roundoff.
    fr_xz = determined_value(cxz.cluster.frame_residuals)
    @test cxz.cluster.internal_gap / 10 < fr_xz.eigenvector < 10 * cxz.cluster.internal_gap
    @test fr_xz.normalization <= 64 * _AMB_EPS * determined_value(cxz.cluster.kappa_eig) && fr_xz.isotropy <= 64 * _AMB_EPS * determined_value(cxz.cluster.kappa_eig)
    @test_throws ArgumentError Octopus._dispersion_ambiguity_set(cxz.cluster)
    # The defective spectator is symplectic, on the circle, and its powers grow.
    Jd = _st3_defective_spectator(0.72)
    S4 = _st3_symplectic_form(4)
    @test norm(transpose(Jd) * S4 * Jd - S4) <= 64 * _AMB_EPS
    @test all(abs.(abs.(eigvals(Jd)) .- 1) .<= 1e-7)                  # roundoff splits by sqrt(eps)
    @test opnorm(Jd^400) / opnorm(Jd) > 40
end
# Twiss analysis stage 4a: the 6D dispersion routes, the coasting branch, the
# mode labels (src/analysis/dispersion_routes.jl; dossier E1-E10), the
# canonical separation, the 6D normalizer, the projected optics, the matched
# covariance and the Ohmi factor (src/analysis/canonical_separation.jl;
# E11-E12), and the integrator's chaining methods (Part C). The measurements
# behind every tolerance are in docs/history/twiss_dispersion_analysis_history.md,
# "2026-09-12: stage 4a landed", sections "Part A", "Part B", "Part C" and
# "Derived windows" (the standalone runners it names are git-ignored and
# substitute for neither lane). Every tolerance below is c eps kappa with c
# measured there. The `_st4_` block first: the shared test-local fixture
# library of the fixture table (seed 20260911, no git-ignored file); the
# stage 3 builders (`_st3_rot`, `_st3_block_diag`, `_st3_defective_spectator`,
# `_st3_crab_map`) are reused, not duplicated.
const _ST4_SEED = 20260911
const _st4_S4 = Octopus._symplectic_form(4)
const _st4_S2 = Octopus._symplectic_form(2)
const _st4_S6 = Octopus._symplectic_form(6)
const _st4_rot = _st3_rot
const _st4_R = _st3_rot
const _st4_block_diag = _st3_block_diag
_st4_bd(As...) = _st3_block_diag(As...)
_st4_blockrot(m1, m2, m3) = _st3_block_diag(_st3_rot(m1), _st3_rot(m2), _st3_rot(m3))
_st4_rho0(M; rho1=0.0) = Octopus._perturbation_scale(M, Octopus._symplectic_defect(M).frobenius; user_uncertainty=rho1).scale
"M_cal = M_zeta M_eta (D3) built test-locally (independent of the source's `_dispersion_transformation`); the coasting family."
function _st4_mcal(zeta, eta)
    S4 = Octopus._symplectic_form(4)
    Meta = Matrix(1.0I, 6, 6); Meta[1:4, 6] = eta; Meta[5, 1:4] = transpose(eta) * S4
    Mzeta = Matrix(1.0I, 6, 6); Mzeta[1:4, 5] = zeta; Mzeta[6, 1:4] = -transpose(zeta) * S4
    return Mzeta * Meta
end
"Dense elliptic map k (fixture table row 1): W random symplectic (scale 0.12), phases (0.47 + 0.009k, 1.6 + 0.008k, -0.87 - 0.003k); exact graph D = W_rl / W_ll, h by (D8)."
function _st4_dense(k::Integer; rng=MersenneTwister(_ST4_SEED + k), scale=0.12,
                    mus=(0.47 + 0.009k, 1.6 + 0.008k, -0.87 - 0.003k))
    W = Octopus._manufactured_symplectic_map(rng, 6; scale=scale).M
    M = W * _st4_blockrot(mus...) * Octopus._symplectic_inverse(W)
    D = W[1:4, 5:6] / W[5:6, 5:6]
    h = 1 / (1 + dot(D[:, 1], _st4_S4 * D[:, 2]))                      # (D8)
    return (M=M, W=W, D=D, zeta=D[:, 1], eta=h .* D[:, 2], h=h, mus=mus)
end
"Prescribed-h map (row 2): zeta = (1, 0.2, 0.1, 0), eta = (0, 1 - h, 0, 0), phases (0.63, 1.74, -0.94)."
const _st4_prescribed_h = (-2.0, -1.0, -0.3, 0.05, 0.5, 1.0, 2.0)
function _st4_prescribed(h::Real; mus=(0.63, 1.74, -0.94))
    zeta = [1.0, 0.2, 0.1, 0.0]; eta = [0.0, 1 - h, 0.0, 0.0]
    t = Octopus._dispersion_transformation(zeta, eta)
    Mi = Octopus._dispersion_transformation_inverse(zeta, eta, h)
    M = t.M_cal * _st4_blockrot(mus...) * Mi
    return (M=M, M_cal=t.M_cal, zeta=zeta, eta=eta, h=Float64(h), mus=mus)
end
"Coasting map (row 5): zeta = 0, random eta (scale 0.2), a stable random 4D block and the shear s."
function _st4_coasting(s::Real; seed=_ST4_SEED)
    rng = MersenneTwister(seed)
    eta = 0.2 * randn(rng, 4)
    A4 = Octopus._manufactured_symplectic_map(rng, 4; scale=0.3, stable=true).M
    Mc = _st4_mcal(zeros(4), eta)
    return (M=Mc * _st4_block_diag(A4, [1.0 s; 0.0 1.0]) * Octopus._symplectic_inverse(Mc), eta=eta, shear=Float64(s), A=A4)
end
"The clusters report of a scaled matrix with the default rho_M0 (or the declared one)."
function _st4_clusters(M; rho_M0=nothing, kwargs...)
    r0 = rho_M0 === nothing ? _st4_rho0(M) : rho_M0
    return Octopus._mode_clusters(M; rho_M0=r0, kwargs...)
end
_st4_route(rep, name) = rep.routes[findfirst(r -> r.route === name, rep.routes)]
_st4_val(d) = Octopus.determined_value(d)
"The Part B chain on one map from a given triple (the pieces `_transverse_optics_6d` chains, spelled out so the thin method is checked against them)."
function _st4_chain(M, zeta, eta, h; emittances=(1e-9, 2e-9, 3e-6), resolution_chord=Octopus._DEFAULT_RESOLUTION_CHORD)
    sep = Octopus._canonical_separation(M, zeta, eta, h)
    rho_bar = _st4_rho0(sep.transverse_map; rho1=_st4_rho0(M))
    e4 = Octopus._eigenmodes_4d(sep.transverse_map; rho_M0=rho_bar, resolution_chord=resolution_chord)
    frame = Octopus.determined_value(e4.frame)
    lon = Octopus.determined_value(Octopus._longitudinal_normalizer(sep.longitudinal_map))
    optics = Octopus._full_normalizer_6d(sep, frame.normalizer, lon.normalizer, (frame.tunes[1], frame.tunes[2], lon.tune))
    cov = Octopus._matched_covariance_6d(M, optics, emittances, frame.covariances, eta)
    ohmi = Octopus._ohmi_factorization(M, zeta, eta, h, sep.transformation, hcat(zeta, eta ./ h))
    return (sep=sep, e4=e4, frame=frame, lon=lon, optics=optics, cov=cov, ohmi=ohmi)
end
_st4_kappa_sep(sep, M) = max(1.0, norm(M)) * norm(sep.transformation) * norm(sep.inverse)
_st4_wrap(mu) = mod(mu, 2pi)
@testset "Dispersion routes: vocabulary pin and the dense elliptic maps (all five routes, agreement, cubic roots, labels)" begin
    @test Octopus.DISPERSION_ROUTES == (:eigenplane, :polynomial, :projector, :newton, :fixed_point)
    @test length(unique(Octopus.DISPERSION_ROUTES)) == 5
    # c measured over k = 0..199 (report_A.md): direct routes and Newton <= 401 eps kappa (projector h),
    # the (I1) normalized residual <= 94 eps kappa, agreement <= 935 eps kappa, cubic residual <= 11 eps ||M||^3.
    c_route = 1024.0; c_agree = 2048.0; c_cubic = 64.0; c_fp = 4096.0
    n_fp_noncontractive = 0
    for k in 0:199
        f = _st4_dense(k)
        cl = _st4_clusters(f.M)
        rep = Octopus._dispersion_routes(f.M, cl)
        kappa = max(1, norm(f.M)) * max(1, norm(f.D))^2
        tol = c_route * eps() * kappa
        @test rep.primary === :eigenplane
        @test length(rep.routes) == 5 && [r.route for r in rep.routes] == collect(Octopus.DISPERSION_ROUTES)
        @test rep.coasting.holds == false && rep.coasting.margin > 1
        @test norm(_st4_val(rep.graph) - f.D) <= tol
        @test norm(_st4_val(rep.zeta) - f.zeta, Inf) <= tol && norm(_st4_val(rep.eta) - f.eta, Inf) <= tol && abs(_st4_val(rep.h) - f.h) <= tol
        for r in rep.routes
            if r.route === :fixed_point && r.status === :not_invariant
                # theory 8.6: the fixed point contracts only when 2 ||M_lr|| ||D|| / sigma_min(op) < 1; the graph is still reported
                @test occursin("contraction ratio", r.detail) && Octopus.is_determined(r.graph)
                n_fp_noncontractive += 1
                continue
            end
            @test r.status === :none
            c = r.route === :fixed_point ? c_fp : c_route
            @test norm(_st4_val(r.zeta) - f.zeta, Inf) <= c * eps() * kappa
            @test norm(_st4_val(r.eta) - f.eta, Inf) <= c * eps() * kappa
            @test abs(_st4_val(r.h) - f.h) <= c * eps() * kappa
            # the (I1) normalized residual against the TEST's own kappa and c (measured 93.3 eps kappa over the 994
            # :none routes of the 200 maps, both gate arms; c_route = 1024): the former line re-evaluated the kernel's
            # own acceptance inequality (`_ROUTE_INVARIANCE_MULTIPLIER * eps() * _kappa_route(...)`), which a :none
            # status already implies, so a moved multiplier or a changed `_kappa_route` moved both sides together
            # (2026-10-18 audit F-153/U29-6); the kernel's floor is probed at its edge by the 0.99/1.01 g_edge test
            # and the garbage-graph test below
            @test _st4_val(r.invariance_residual).normalized <= c_route * eps() * kappa
            @test abs(_st4_val(r.trace_residual)) <= c_route * eps() * kappa
            @test r.converged
            r.route in (:newton, :fixed_point) ? (@test r.iterations >= 1) : (@test r.iterations == 0 && r.halvings == 0)
        end
        # h_alternative: (D12) for the eigenplane, (D8) of the projector graph
        @test abs(_st4_val(_st4_route(rep, :eigenplane).h_alternative) - f.h) <= tol
        @test abs(_st4_val(_st4_route(rep, :projector).h_alternative) - f.h) <= tol
        # agreement: every pair of unique routes, infinity-norm differences
        nu = count(r -> Octopus.is_determined(r.zeta), rep.routes)
        @test length(rep.agreement) == nu * (nu - 1) / 2
        @test all(max(a.zeta, a.eta, a.h) <= c_agree * eps() * kappa for a in rep.agreement)
        # tau_s and the trace cubic (D17): 2 cos mu_s is a root
        @test abs(_st4_val(rep.tau_s) - 2cos(f.mus[3])) <= c_route * eps() * max(1, norm(f.M))
        @test length(rep.trace_cubic_roots) == 3
        @test rep.trace_cubic_residual <= c_cubic * eps() * max(1, norm(f.M))^3
        @test minimum(abs.(rep.trace_cubic_roots .- _st4_val(rep.tau_s))) <= c_cubic * eps() * max(1, norm(f.M))^3
        # labels (K12): row and column sums one, the longitudinal mode has the largest z-area
        lb = _st4_val(rep.labels)
        @test norm(lb.row_sums .- 1, Inf) <= 64 * eps() * max(1, norm(f.W)^2)
        @test norm(lb.column_sums .- 1, Inf) <= 64 * eps() * max(1, norm(f.W)^2)
        @test lb.longitudinal == argmax(lb.signed_areas[:, 3]) && lb.rule === :max_signed_z_area && !lb.tie
        @test lb.signed_areas[lb.transverse[1], 1] >= lb.signed_areas[lb.transverse[2], 1]
        @test length(rep.tunes) == 3 && abs(rep.tunes[3] - mod(f.mus[3], 2pi)) <= 64 * eps() * max(1, norm(f.M))
        @test abs(rep.tunes[1] - f.mus[1]) <= 64 * eps() * max(1, norm(f.M)) && abs(rep.tunes[2] - f.mus[2]) <= 64 * eps() * max(1, norm(f.M))
    end
    @test n_fp_noncontractive <= 8       # 6 of 200 measured (ratio 5 to 19 near coincident betatron / synchrotron traces)
    # The (I1) floor's kappa, re-derived 2026-09-14 (`_kappa_route`): ONE helper for the kernel, the diagnostics mirror,
    # the identity contract, the stage 4a driver and the tests. Only the definitional tests below spell the formula out.
    @testset "the kappa_route helper on dense map 0: definition, monotonicity, the Determined method, map_norm, guards" begin
        f = _st4_dense(0)
        M = f.M; D = f.D
        nM = max(1.0, norm(M))
        # N(D) = max(1, ||M_rr D||_F, ||M_rl||_F, ||D (M_lr D + M_ll)||_F) is the normalizer the residual divides by,
        # so it is raw / normalized of `_graph_invariance_residual` (the division rounds: rtol 1e-12)
        res = Octopus._graph_invariance_residual(M, D)
        @test res.raw > 0
        N = res.raw / res.normalized
        k1 = Octopus._kappa_route(M, D, 1.0)
        @test isapprox(k1, nM * max(1.0, norm(D)^2 / N); rtol=1e-12)
        # KB >= max(1, ||M||_F) for every amplification factor: the kernel docstring's c_stop <= c_inv argument needs it
        @test all(Octopus._kappa_route(M, D, g) >= nM for g in (0.5, 1.0, 7.0))
        @test Octopus._kappa_route(M, D, 0.5) == k1                                       # max(1, gamma) clips below 1
        @test Octopus._kappa_route(M, D, 7.0) >= 7 * nM
        # the Determined method: an unavailable condition counts as 1 (the direct kernel call's default), a unique one is its value
        @test Octopus._kappa_route(M, D, Octopus.Determined{Float64}(:not_derived_for_cluster, "no linear solve in this route")) == k1
        @test isapprox(Octopus._kappa_route(M, D, Octopus.Determined(5.0)), 5 * k1; rtol=1e-14)
        # map_norm stands in for ||M||_F (the contract's c_d14 row hands the scaled matrix's norm with the physical
        # normalizer); a symplectic 6x6 map has ||M||_F >= sqrt(6) > 1, so doubling it doubles the kappa
        @test isapprox(Octopus._kappa_route(M, D, 1.0; map_norm=2 * norm(M)), 2 * k1; rtol=1e-14)
        @test_throws ArgumentError Octopus._kappa_route(M, D, NaN)
        @test_throws ArgumentError Octopus._kappa_route(M, D, Inf)
        @test_throws ArgumentError Octopus._kappa_route(M, D, -1.0)
        @test_throws ArgumentError Octopus._kappa_route(M[1:4, 1:4], D, 1.0)
        @test_throws ArgumentError Octopus._kappa_route(M, hcat(D, D[:, 1]), 1.0)
    end
    @testset "the kappa_route bracket is bounded on scaled graphs of dense map 0; the landed ||D||_F^2 form is not" begin
        f = _st4_dense(0)
        M = f.M; D = f.D
        nM = max(1.0, norm(M))
        Mrr = M[1:4, 1:4]
        for s in (1e2, 1e4, 1e8)
            Ds = s .* D
            kb = Octopus._kappa_route(M, Ds, 1.0)
            # the bracket ||Ds||_F^2 / N(Ds) tends to ||D||_F^2 / ||D M_lr D||_F as s grows (the quadratic term of N),
            # a limit independent of s: on this fixture kb / max(1, ||M||_F) is 30.0, 25.8, 25.6 at the three scales
            # (the same three digits in both CPU arms, 2026-09-14), against the extreme 42.6 over the 160 stalled rows per arm of
            # the route dump (||D||_F up to 1.74e21); 1e3 is the bound with margin
            @test kb <= 1e3 * nM
            # the landed form grows like s^2 while the derived kappa is bounded: once s ||D||_F >= 1 and the bracket
            # exceeds 1 (both hold here) the ratio landed / kb equals N(Ds) exactly, and N(Ds) >= ||M_rr Ds||_F =
            # s ||M_rr D||_F (the linear term of N; the quadratic term takes over from s ~ 1e3 on this fixture, where
            # the ratio is 33.5 at s = 1e2 and 3.9e5 at s = 1e4)
            landed = nM * max(1.0, norm(Ds))^2
            @test landed >= (1 - 1e-12) * s * norm(Mrr * D) * kb
            @test landed >= 10 * kb
        end
    end
    @testset "a vacuous (I1) floor is a refusal: c_inv eps kappa_route at or above the residual's cap is :singular_coefficient (stage 9, S2b-1)" begin
        # The normalized (I1) residual is at most 3 by the triangle inequality (worst 2.19 over 3000 random pairs, 2026-09-16),
        # so a floor at or above 3 accepts every graph, and one at or above 1 the zero graph (owner decision 14, 2026-12-05,
        # moved _INVARIANCE_RESIDUAL_CAP from 3 to 1; the zero graph's own testset follows this block). On this fixture (an
        # M_cal-folded map whose synchrotron trace is 1e-7 from a betatron trace) the projector route's amplification reaches
        # 5e14 and its floor 70.7; on 7711a8a a garbage graph with normalized residual 0.24 was :none there.
        @test Octopus._INVARIANCE_RESIDUAL_CAP == 1.0
        rng = MersenneTwister(20260916)
        @test maximum(Octopus._graph_invariance_residual(randn(rng, 6, 6), randn(rng, 4, 2) * 10.0^k).normalized for _ in 1:100, k in -8:4:8) <= 3
        rot(mu) = Octopus._rotation2(mu)
        Mcal = Octopus._dispersion_transformation(zeros(4), [0.3, 0.0, 0.1, 0.0]).M_cal
        Mw = Mcal * cat(rot(0.61), rot(0.43), rot(0.43 + 1e-7); dims=(1, 2)) * Octopus._symplectic_inverse(Mcal)
        r = analyze(TwissDispersionAnalysis(strict=false, dispersion_routes=(:eigenplane, :projector)), Mw)
        pr = _st4_route(r.dispersion, :projector)
        @test _st4_route(r.dispersion, :eigenplane).status === :none
        @test pr.status === :singular_coefficient && occursin("admits the zero graph", pr.detail) && !Octopus.is_determined(pr.zeta)
        @test Octopus.is_determined(pr.graph) && Octopus.is_determined(pr.invariance_residual)     # reported beside the refusal, as for :not_invariant
        @test _st4_val(pr.coefficient_condition) > 1e13
        @test r.dispersion.primary === :eigenplane && Octopus.is_determined(r.dispersion.eta)
        # the kernel on the same map: an amplification of 1e15 refuses even the exact graph, 1e10 judges (exact :none, garbage :not_invariant)
        Ms = r.matrix_scaled; tau_s = 2cos(0.43 + 1e-7); Dx = _st4_val(_st4_route(r.dispersion, :eigenplane).graph)
        Dg = [1.0 2.0; -3.0 0.5; 0.7 -1.1; 2.2 0.9]
        rho1 = r.clusters.rho_M1
        kernel(D, g; kw...) = Octopus._route_from_graph(:projector, Ms, D, tau_s; rho_M1=rho1, coefficient_condition=Octopus.Determined(g), kw...).status
        @test kernel(Dx, 1e15) === :singular_coefficient && kernel(Dg, 1e15) === :singular_coefficient
        @test kernel(Dx, 1e10) === :none && kernel(Dg, 1e10) === :not_invariant
        # the edge: the guard fires exactly where c_inv eps kappa_route reaches the cap (below it the band where the
        # floor reaches the zero graph's own residual stays admitted: the owner's rule is open, plan step 5b)
        g_edge = Octopus._INVARIANCE_RESIDUAL_CAP / (Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * Octopus._kappa_route(Ms, Dx, 1.0))
        @test kernel(Dx, 1.01 * g_edge) === :singular_coefficient && kernel(Dx, 0.99 * g_edge) === :none
        # an UNCONVERGED iterate keeps the flag's verdict whatever the floor (M1's rule, 2026-09-13)
        @test kernel(Dx, 1e15; converged=false) === :not_invariant
        # the polynomial route: traces 1e-13 apart give amplification 4.7e13 and floor 6.6 (a graph with normalized residual
        # 3.8e-4 was :none on 7711a8a); at 1e-1 apart the solve is well conditioned and the route is accepted (negative control)
        S6 = Octopus._symplectic_form(6)
        G = zeros(6, 6); G[1, 6] = G[6, 1] = 0.25; G[2, 5] = G[5, 2] = -0.1; G[3, 6] = G[6, 3] = 0.07
        Mc = exp(S6 * G)
        M13 = Mc * cat(rot(0.73), rot(1.41), rot(0.73 + 1e-13); dims=(1, 2)) * inv(Mc)
        p13 = Octopus._polynomial_route(M13, 2cos(0.73 + 1e-13); rho_M1=1.5e-15)
        @test p13.status === :singular_coefficient && _st4_val(p13.coefficient_condition) > 1e13 && Octopus.is_determined(p13.graph)
        M1 = Mc * cat(rot(0.73), rot(1.41), rot(0.83); dims=(1, 2)) * inv(Mc)
        @test Octopus._polynomial_route(M1, 2cos(0.83); rho_M1=1.5e-15).status === :none
    end
    @testset "the two extended coefficient conditions are the routes' amplification factors (dense map 0)" begin
        f = _st4_dense(0)
        cl = _st4_clusters(f.M)
        rep = Octopus._dispersion_routes(f.M, cl)
        # polynomial: ||M||_F^2 / sigma_min(A_s), A_s from (D19) with the report's tau_s. The old cond(A_s) under-stated
        # the amplification: the formation error of A_s is eps ||M||_F^2, so cond(A_s) misses ||M||_F^2 / ||A_s||_2
        Mrr = f.M[1:4, 1:4]; Mrl = f.M[1:4, 5:6]; Mlr = f.M[5:6, 1:4]
        tau_s = _st4_val(rep.tau_s)
        As = Mrr * Mrr + Mrl * Mlr - tau_s * Mrr + Matrix(1.0I, 4, 4)
        pc = _st4_route(rep, :polynomial).coefficient_condition
        @test Octopus.is_determined(pc)
        @test isapprox(_st4_val(pc), norm(f.M)^2 / svdvals(As)[end]; rtol=1e-12)
        # projector (FORMED graph): max(1, cc)^2 max(1, ||P_s||_2 / |h|) with cc the trace-separation condition
        # max(1, ||Z||_2) / min |tau_s - tau_k|, Z = M + M^-1 and the gaps the route's reported singular_values.
        # Formed on map 0 (every direct route is :none in the loop above); else the first dense map 0:5 where it is
        kp = 0; fp = f; repp = rep
        while !Octopus.is_determined(_st4_route(repp, :projector).graph) && kp < 5
            kp += 1; fp = _st4_dense(kp); repp = Octopus._dispersion_routes(fp.M, _st4_clusters(fp.M))
        end
        pr = _st4_route(repp, :projector)
        @test Octopus.is_determined(pr.graph) && Octopus.is_determined(pr.coefficient_condition) && length(pr.singular_values) == 2
        Z = fp.M + Octopus._symplectic_inverse(fp.M)
        cc_trace = max(1.0, opnorm(Z)) / minimum(pr.singular_values)
        taus = [Octopus._cluster_trace(c) for c in _st4_clusters(fp.M).clusters]; s = repp.longitudinal_cluster; Ps = prod(((Z - taus[k] * I) / (taus[s] - taus[k]) for k in eachindex(taus) if k != s); init=Matrix(1.0I, 6, 6))   # P_s as the route forms it, from the clusters' traces (the report's tau_s is 2 cos mu_s, equal only up to roundoff)
        @test isapprox(_st4_val(pr.coefficient_condition), max(1.0, cc_trace)^2 * max(1.0, opnorm(Ps) / abs(tr(Ps[5:6, 5:6]) / 2)); rtol=1e-10)
    end
    @testset "the diagnostics mirror of the (I1) floor is the kernel's helper (dense map 0 through analyze)" begin
        f = _st4_dense(0)
        res = analyze(TwissDispersionAnalysis(strict=false), f.M)
        @test res.dispersion !== nothing
        if res.dispersion !== nothing
            pr = res.dispersion.routes[findfirst(r -> r.route === res.dispersion.primary, res.dispersion.routes)]
            @test Octopus.is_determined(pr.graph) && Octopus.is_determined(pr.invariance_residual)
            i = findfirst(x -> x[1] == "primary route invariance (I1)", res.diagnostics.residuals)
            @test i !== nothing
            if i !== nothing && Octopus.is_determined(pr.graph)
                # the mirror calls the same helper with the same arguments as the kernel: the matrix the routes ran on
                # (result.matrix_scaled), the primary route's graph and its reported condition. EXACT equality (==)
                @test res.diagnostics.residuals[i][3] == Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * Octopus._kappa_route(res.matrix_scaled, _st4_val(pr.graph), pr.coefficient_condition)
                @test res.diagnostics.residuals[i][2] == _st4_val(pr.invariance_residual).normalized
            end
        end
    end
end
@testset "Dispersion routes: the (I1) cap is 1, so a floor that admits the zero graph certifies nothing (owner decision 14, 2026-12-05)" begin
    # The zero graph D = 0 has normalized (I1) residual ||M_rl||_F / max(1, ||M_rl||_F) (the first two terms of the
    # residual vanish and the normalizer is max(1, ||M_rl||_F)): exactly 1 when ||M_rl||_F >= 1. Under the cap 3 (stage 9,
    # S2b-1) a converged graph whose floor c_inv eps kappa_route lay in [1, 3) was judged by that floor, which admits the
    # zero graph: on this kernel fixture (floor 2) the zero graph came back :none with Determined zeta, eta and h on
    # c3b1034. Owner decision 14 (docs/history/owner_decisions_2026_12_05.md) moved the cap to 1 whatever the measurement;
    # validation/twiss_invariance_floor_census.jl lists the valid cases of the tree the move refuses.
    @test Octopus._INVARIANCE_RESIDUAL_CAP == 1.0
    rot(mu) = Octopus._rotation2(mu)
    eta = [2.5, 0.6, 0.0, 0.0]
    Mcal = Octopus._dispersion_transformation(zeros(4), eta).M_cal
    M = Mcal * cat(rot(0.61), rot(1.37), rot(0.05); dims=(1, 2)) * Octopus._symplectic_inverse(Mcal)
    tau_s = 2cos(0.05); rho1 = 1.0e-15
    @test norm(M[1:4, 5:6]) >= 1                                              # so the zero graph's residual is exactly 1
    D0 = zeros(4, 2)
    @test Octopus._graph_invariance_residual(M, D0).normalized == 1.0
    unit = Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * max(1.0, norm(M))  # the floor at gamma = 1 (D0's bracket is 1)
    floor_at(g) = Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * Octopus._kappa_route(M, D0, g)
    kernel(D, g) = Octopus._route_from_graph(:projector, M, D, tau_s; rho_M1=rho1, coefficient_condition=Octopus.Determined(g))
    # a floor of 2: it admits the zero graph (1 <= 2), so the graph is refused by the cap, by name, with the graph reported
    g2 = 2.0 / unit
    @test 1.99 < floor_at(g2) < 2.01
    r = kernel(D0, g2)
    @test r.status === :singular_coefficient
    @test !Octopus.is_determined(r.zeta) && !Octopus.is_determined(r.eta) && !Octopus.is_determined(r.h)
    @test Octopus.is_determined(r.graph) && Octopus.is_determined(r.invariance_residual)   # reported beside the refusal
    @test occursin("admits the zero graph", r.detail) && occursin("cap 1.0", r.detail) && occursin("owner decision 14", r.detail)
    # the edge: at the cap the floor admits the zero graph (refused); just below it the floor judges and rejects it
    @test kernel(D0, 1.01 / unit).status === :singular_coefficient
    @test kernel(D0, 0.99 / unit).status === :not_invariant
    # negative control: the exact graph [zeta eta / h] = [0 eta] of the same map is certified at a modest amplification
    Dx = hcat(zeros(4), eta)
    @test Octopus._graph_invariance_residual(M, Dx).normalized < 1.0e-14
    @test kernel(Dx, 1.0e3).status === :none
end
@testset "Dispersion routes: maps with zero, roundoff or suppressed dispersion keep every route certified below the cap" begin
    # Plan step 5b measured two readings of the owner's answer 2 of 2026-12-06 (refuse a floor below the cap that
    # reaches the zero graph's own residual ||M_rl||_F) and shipped neither (the record, section 4): the literal rule
    # refuses every route of a dispersion-free map (the floor is absolute, M_rl = 0), and an exemption for maps whose
    # zero graph their own unamplified floor admits refused every route, the primary included, of a valid
    # dispersion-suppressed point (block betas 20 / 5 / 300, dispersion 1e-11 and 1e-10 m: eta unavailable) between an
    # exempt 1e-12 m and a judged 1e-9 m (review lead R1-1). Whatever rule the owner chooses, these maps are valid and
    # their dispersion is certified: a pin for the next rule, held on today's cap-only predicate.
    rot(mu) = Octopus._rotation2(mu)
    blk(mu, b) = [cos(mu) b*sin(mu); -sin(mu)/b cos(mu)]
    analysis = TwissDispersionAnalysis(strict=false, dispersion_routes=Octopus.DISPERSION_ROUTES)
    certified(Mx) = (res = analyze(analysis, Mx); (all(rt -> rt.status === :none, res.dispersion.routes) &&
                                                  length(res.dispersion.routes) == 5 && Octopus.is_determined(res.dispersion.eta), res))
    D0 = zeros(4, 2)
    # a dispersion-free map (M_rl = 0 exactly) and the same map with M_rl at roundoff
    eta = [0.25, 0.06, 0.0, 0.0]
    Mcal = Octopus._dispersion_transformation(zeros(4), eta).M_cal
    M0 = cat(rot(0.61), rot(1.37), rot(0.05); dims=(1, 2))
    Mback = Octopus._symplectic_inverse(Mcal) * (Mcal * M0 * Octopus._symplectic_inverse(Mcal)) * Mcal
    for (label, Mz) in (("M_rl = 0", M0), ("M_rl at roundoff", Mback))
        @testset let map = label
            ok, res = certified(Mz)
            @test ok
            @test maximum(abs, Octopus.determined_value(res.dispersion.eta)) <= 1.0e-14
        end
    end
    # the dispersion-suppressed point, dispersion 1e-12 .. 1e-9 m (R1-1's band is 1e-11 and 1e-10), and the default
    # strict analysis there too
    # (`e` is the fixture's dispersion argument; the analysis's eta_x is linear in it, 0.0689 e on this map, so
    # the value is pinned as linear across the four, which a certified zero graph would break: review lead R2-13)
    Mip = cat(blk(0.61, 20.0), blk(1.37, 5.0), blk(0.05, 300.0); dims=(1, 2))
    ipmap(e) = (Mc = Octopus._dispersion_transformation(zeros(4), [e, 0.0, 0.0, 0.0]).M_cal; Mc * Mip * Octopus._symplectic_inverse(Mc))
    _, res9 = certified(ipmap(1.0e-9))
    slope = Octopus.determined_value(res9.dispersion.eta)[1] / 1.0e-9
    @test 0.06 < slope < 0.08
    for e in (1.0e-12, 1.0e-11, 1.0e-10, 1.0e-9)
        @testset let dispersion = e
            M = ipmap(e)
            @test 0 < Octopus._graph_invariance_residual(M, D0).normalized < Octopus._INVARIANCE_RESIDUAL_CAP
            ok, res = certified(M)
            @test ok
            @test isapprox(Octopus.determined_value(res.dispersion.eta)[1], slope * e; rtol=1.0e-8)
            strict = analyze(TwissDispersionAnalysis(), M).dispersion.eta
            @test Octopus.is_determined(strict) && isapprox(Octopus.determined_value(strict)[1], slope * e; rtol=1.0e-8)
        end
    end
end
@testset "Dispersion routes: a certified graph states the error its (I1) floor admits, below the cap and at the zero graph (owner's answer 1, 2026-12-07)" begin
    # The owner's answer 1 of 2026-12-07: below the cap 1 the zero graph is certified (the verdict stays the cap
    # alone, no new acceptance constant) and the route's floor is reported as the stated error of the dispersion.
    # Theory 8.9: e_D = floor N(D) / sigma_min(J_D), J_D X = (M_rr - D M_lr) X - X (M_ll + M_lr D) (the operator of
    # (D16) at D = 0), is the first-order bound on the distance from a graph the acceptance admits to the invariant
    # graph; `PhysicalOptics` carries it to the caller's coordinates component by component. Before the answer a
    # certified route stated no error (on f726c0c `hasproperty(route, :graph_error)` is false), so the wrong graph
    # below was certified as 25 cm of dispersion on a dispersion-free map (plan step 5b, review lead R1-2).
    rot(mu) = Octopus._rotation2(mu)
    blk(mu, b) = [cos(mu) b*sin(mu); -sin(mu)/b cos(mu)]
    dv = Octopus.determined_value
    floor_of(M, D, g) = Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * Octopus._kappa_route(M, D, g)
    sylvester(M, D) = kron(Matrix(1.0I, 2, 2), M[1:4, 1:4] - D * M[5:6, 1:4]) - kron(transpose(M[5:6, 5:6] + M[5:6, 1:4] * D), Matrix(1.0I, 4, 4))
    # (1) the plan step 5b witness: the wrong graph [0 eta] on the dispersion-free M0 (true graph 0), certified at
    # the floor 0.5; its stated error covers its distance 0.257 to the true graph. On M0 (rotations, M_lr = 0) the
    # smallest singular value of J is the nearest eigenvalue chord 2 sin((0.61 - 0.05) / 2) and N(Dw) = 1, so the
    # stated error is 0.5 / 0.5527 = 0.905 analytically (the a-priori reading floor / (||M||_F (1 + ||D||_F)) = 0.162
    # would not cover it).
    M0 = cat(rot(0.61), rot(1.37), rot(0.05); dims=(1, 2))
    Dw = hcat(zeros(4), [0.25, 0.06, 0.0, 0.0])
    g = 0.5 / (Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * max(1.0, norm(M0)))
    r = Octopus._route_from_graph(:projector, M0, Dw, 2cos(0.05); rho_M1=1.0e-15, coefficient_condition=Octopus.Determined(g))
    @test r.status === :none                                      # certified, as the answer keeps it
    @test hasproperty(r, :graph_error) && Octopus.is_determined(r.graph_error)
    if hasproperty(r, :graph_error) && Octopus.is_determined(r.graph_error)
        @test dv(r.graph_error) >= norm(Dw)                       # the certificate no longer overstates
        @test isapprox(dv(r.graph_error), floor_of(M0, Dw, g) / (2sin(0.28)); rtol=1.0e-12)
        @test 0.85 < dv(r.graph_error) < 0.95                    # measured 0.9046
    end
    # (2) the bound is first-order sharp: a graph whose residual sits exactly at a floor along J's weakest direction
    # lies at 1.000 of its stated error (measured 1.0000 on both maps); a random direction lies inside it
    analysis = TwissDispersionAnalysis(strict=false, dispersion_routes=Octopus.DISPERSION_ROUTES)
    Mip = cat(blk(0.61, 20.0), blk(1.37, 5.0), blk(0.05, 300.0); dims=(1, 2))
    ipmap(e) = (Mc = Octopus._dispersion_transformation(zeros(4), [e, 0.0, 0.0, 0.0]).M_cal; Mc * Mip * Octopus._symplectic_inverse(Mc))
    rng = MersenneTwister(20261207)
    for (label, Mx) in (("M0", M0), ("suppressed point 1e-10 m", ipmap(1.0e-10)))
        @testset let map = label
            res = analyze(analysis, Mx)
            Ms = res.matrix_scaled
            Dstar = dv(res.dispersion.routes[1].graph)          # the certified primary graph: within 1e-15 of D*
            fl = 1.0e-6
            for (dir, x) in (("weakest", svd(sylvester(Ms, Dstar)).V[:, end]), ("random", normalize(randn(rng, 8))))
                X = reshape(x, 4, 2)
                t = 1.0e-3 * fl / Octopus._graph_invariance_residual(Ms, Dstar + 1.0e-3 * X).normalized
                D = Dstar + t * X
                distance = norm(D - Dstar) / dv(Octopus._graph_stated_error(Ms, D, fl))
                @test distance <= 1 + 1.0e-6
                dir == "weakest" && @test distance > 0.999
            end
        end
    end
    # (3) the dispersion-suppressed point across the decades (plan step 5b's witnesses 1e-12 .. 1e-9 m and both sides,
    # zero and roundoff included): every route certified with its stated error; the primary's eta_x error flat
    # (3.000e-10 m, no non-monotone step at the zero-graph band 1e-11 .. 1e-10 m), covering the analysis's own error,
    # above the dispersion where it is not resolved and far below it where it is
    Mcal = Octopus._dispersion_transformation(zeros(4), [0.25, 0.06, 0.0, 0.0]).M_cal
    Mback = Octopus._symplectic_inverse(Mcal) * (Mcal * Mip * Octopus._symplectic_inverse(Mcal)) * Mcal
    errs = Float64[]
    for (e, Mx) in vcat([(0.0, Mip), (0.0, Mback)], [(e, ipmap(e)) for e in (1.0e-16, 1.0e-14, 1.0e-12, 1.0e-11, 1.0e-10, 1.0e-9, 1.0e-8, 1.0e-6, 1.0e-4)])
        @testset let dispersion = e
            res = analyze(analysis, Mx)
            @test all(rt -> rt.status === :none && Octopus.is_determined(rt.graph_error), res.dispersion.routes)
            ee = res.physical.eta_error
            @test Octopus.is_determined(ee) && Octopus.is_determined(res.physical.graph_error)
            if Octopus.is_determined(ee)
                push!(errs, dv(ee)[1])
                @test abs(dv(res.physical.eta)[1] - e) <= dv(ee)[1]
                e >= 1.0e-8 && @test dv(ee)[1] <= 0.05 * e                         # resolved: the error far below it
                0 < e <= 1.0e-10 && @test dv(ee)[1] > e                            # not resolved: certified, with a stated error above it
            end
        end
    end
    @test length(errs) == 11 && maximum(errs) <= (1 + 1.0e-6) * minimum(errs)
    @test 2.5e-10 < minimum(errs) && maximum(errs) < 3.5e-10                       # measured 3.000e-10 m
    # (4) maps with a known dispersion: every certified route's graph lies within its stated error of the primary's
    # (both bound the distance to the one invariant graph), and the primary's physical eta error covers the
    # analysis's own error component by component (measured on 200 such maps in plan step 6: the largest actual
    # error 9.6e-3 of the stated one)
    for k in 1:20
        A = cat(blk(2pi * rand(rng), 0.2 + 30rand(rng)), blk(2pi * rand(rng), 0.2 + 30rand(rng)); dims=(1, 2))
        Mb = cat(A, blk(2pi * (0.002 + 0.3rand(rng)), 0.5 + 500rand(rng)); dims=(1, 2))
        zeta = 1.0e-3 .* randn(rng, 4); eta = randn(rng, 4) .* 10.0^(-4 + 4rand(rng))
        T = Octopus._dispersion_transformation(zeta, eta)
        res = analyze(analysis, T.M_cal * Mb * Octopus._symplectic_inverse(T.M_cal))
        Octopus.is_determined(res.physical.eta_error) || continue
        @test all(abs.(dv(res.physical.eta) .- eta) .<= dv(res.physical.eta_error))
        @test all(abs.(dv(res.physical.zeta) .- zeta) .<= dv(res.physical.graph_error)[:, 1])
        pr = res.dispersion.routes[1]
        for rt in res.dispersion.routes
            rt.status === :none || continue
            @test norm(dv(rt.graph) - dv(pr.graph)) <= dv(rt.graph_error) + dv(pr.graph_error)
        end
    end
    # (5) where no floor bounds a graph the error is unavailable by name, never a number standing in
    refused = Octopus._route_from_graph(:projector, M0, zeros(4, 2), 2cos(0.05); rho_M1=1.0e-15, coefficient_condition=Octopus.Determined(2.0 * g))
    @test refused.status === :singular_coefficient && refused.graph_error.reason === :singular_coefficient
    @test Octopus._graph_stated_error(zeros(6, 6), zeros(4, 2), 0.1).reason === :error_not_bounded      # plan step 7 (was :singular_coefficient)
    @test_throws ArgumentError Octopus._graph_stated_error(M0, Dw, -1.0)
    @test_throws ArgumentError Octopus._graph_stated_error(M0, Dw, Inf)
    one = analyze(TwissDispersionAnalysis(strict=false, dispersion_routes=(:eigenplane,)), ipmap(1.0e-9))
    @test all(rt -> rt.route === :eigenplane || rt.graph_error.reason === :route_not_selected, one.dispersion.routes)
    coasting = analyze(TwissDispersionAnalysis(strict=false), cat(blk(0.61, 20.0), blk(1.37, 5.0), [1.0 0.7; 0.0 1.0]; dims=(1, 2)))
    @test Octopus.is_determined(coasting.physical.eta) && coasting.physical.eta_error.reason === :coasting_structure
    flat = analyze(TwissDispersionAnalysis(), Mip[1:4, 1:4])
    @test flat.physical.eta_error.reason === :not_requested && flat.physical.graph_error.reason === :not_requested
end
@testset "Dispersion routes: the stated error is the Newton-Kantorovich bound of the quadratic (I1) residual, unavailable where its condition fails (plan step 6, review lead R1-6)" begin
    # Review lead R1-6 of plan step 6: the stated error e_D = floor N(D) / sigma_min(J_D) (QA's (D30)) was first
    # order, while the (I1) residual is quadratic, R(D + X) = R(D) + J_D X - X M_lr X; on d50fb93 a graph certified
    # below the cap lay 0.80 from every invariant graph with a stated error of 0.66 (R1's probe; QA's witness has
    # M_lr = 0, where (D30) is exact). Theory 8.9 now: D -> J_D is Lipschitz with 2 ||M_lr||_2 (Frobenius operator
    # norm), so with theta = 2 ||M_lr||_2 e_D / sigma_min(J_D) <= 1/2 Kantorovich puts an invariant graph within
    # 2 e_D / (1 + sqrt(1 - 2 theta)) <= 2 e_D of D; above 1/2 the error is unavailable (:singular_coefficient, by
    # name). (D31) for eta is closed the same way (the canonical area moves by at most e (||D~||_F + e / 2)).
    dv = Octopus.determined_value
    S6 = Octopus._symplectic_form(6)
    sylvester(M, D) = kron(Matrix(1.0I, 2, 2), M[1:4, 1:4] - D * M[5:6, 1:4]) - kron(transpose(M[5:6, 5:6] + M[5:6, 1:4] * D), Matrix(1.0I, 4, 4))
    # the real invariant 2-planes that are graphs over (z, pz), one per conjugate eigenpair: every solution of (D14)
    function invariant_graphs(M)
        F = eigen(M); out = Matrix{Float64}[]
        for k in eachindex(F.values)
            imag(F.values[k]) > 0 || continue
            V = hcat(real(F.vectors[:, k]), imag(F.vectors[:, k]))
            abs(det(V[5:6, :])) < 1.0e-12 && continue
            push!(out, V[1:4, :] / V[5:6, :])
        end
        return out
    end
    # (1) R1's family: stable maps exp(S H 0.35) with M_lr != 0, a graph D* + s t X along J's weakest direction,
    # certified at its own normalized residual as the floor. On d50fb93 the first-order e_D was stated on every row
    # and the distance to the NEAREST invariant graph exceeded it on 69 of the 192 (measured; worst 1.085): red at the
    # coverage line below. Now every stated error covers the distance (worst 0.968) and the 98 rows outside the
    # condition are unavailable.
    rng = MersenneTwister(20261207)
    rows = 0; stated_rows = 0; unavailable_rows = 0; beyond_first_order = 0; above_eD = 0
    route_witness = nothing
    for k in 1:8
        H = randn(rng, 6, 6); H = H + H' + 8I
        H[1:4, 5:6] .*= 0.6; H[5:6, 1:4] .*= 0.6
        M = exp(S6 * H * 0.35)
        gs = invariant_graphs(M)
        length(gs) == 3 || continue
        lip = 2 * opnorm(M[5:6, 1:4])
        for Dstar in gs, s in (-1, 1), t in (0.05, 0.1, 0.2, 0.4)
            D = Dstar + s * t * reshape(svd(sylvester(M, Dstar)).V[:, end], 4, 2)
            f = Octopus._graph_invariance_residual(M, D).normalized
            f < 1 || continue
            rows += 1
            smin = svdvals(sylvester(M, D))[end]
            eD = f * Octopus._graph_residual_terms(M, D).N / smin
            theta = lip * eD / smin
            dist = minimum(norm(D - g) for g in gs)
            dist > eD && (beyond_first_order += 1)
            e = Octopus._graph_stated_error(M, D, f)
            if Octopus.is_determined(e)
                stated_rows += 1
                @test dist <= dv(e) * (1 + 1.0e-9)                                   # the bound covers: red on d50fb93
                @test theta <= 0.5 && isapprox(dv(e), 2eD / (1 + sqrt(1 - 2theta)); rtol=1.0e-9)
                dv(e) > eD && (above_eD += 1)
            else
                unavailable_rows += 1
                @test e.reason === :error_not_bounded && theta > 0.5 && occursin("Kantorovich", e.detail)     # plan step 7 (was :singular_coefficient)
                if route_witness === nothing && 0.5 < theta && 2f < 1
                    route_witness = (M=M, D=D, Dstar=Dstar, f=f)
                end
            end
        end
    end
    @test rows > 100 && beyond_first_order > 0           # the family reaches the quadratic term (192 rows, 69 beyond e_D, measured)
    @test stated_rows > 0 && unavailable_rows > 0 && above_eD > 0
    # (2) at the route: a graph the (I1) acceptance certifies (status :none) whose floor admits graphs beyond the
    # condition reports no error, by name; the eta and the graph are still reported. The floor is twice the graph's
    # residual, through the amplification gamma = 2 f / (c_inv eps kappa_route(gamma = 1)).
    @test route_witness !== nothing
    if route_witness !== nothing
        w = route_witness
        g = 2w.f / (Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * Octopus._kappa_route(w.M, w.D, 1.0))
        r = Octopus._route_from_graph(:projector, w.M, w.D, tr(w.M[5:6, 1:4] * w.Dstar + w.M[5:6, 5:6]); rho_M1=1.0e-15,
                                      coefficient_condition=Octopus.Determined(g))
        @test r.status === :none && Octopus.is_determined(r.graph)
        @test r.graph_error.status === :unavailable && r.graph_error.reason === :error_not_bounded           # plan step 7 (was :singular_coefficient)
        @test occursin("Kantorovich", r.graph_error.detail) && occursin("not a bound", r.graph_error.detail)
        @test_throws Octopus.UndeterminedQuantityError dv(r.graph_error)              # never a number standing in
    end
    # (3) M_lr = 0: theta = 0 and the bound is e_D exactly (QA's witness, the wrong graph on the dispersion-free M0)
    M0 = cat(Octopus._rotation2(0.61), Octopus._rotation2(1.37), Octopus._rotation2(0.05); dims=(1, 2))
    Dw = hcat(zeros(4), [0.25, 0.06, 0.0, 0.0])
    @test dv(Octopus._graph_stated_error(M0, Dw, 0.5)) == 0.5 * Octopus._graph_residual_terms(M0, Dw).N / svdvals(sylvester(M0, Dw))[end]
    # (4) (D31) for eta is a bound, not a first-order estimate: a graph D* of canonical area 0.1 (h = 10) and a graph D
    # within 0.3 of it of area 1: eta moves by 3, the first-order (D31) stated 0.3 (red on d50fb93), the closed form
    # (|h| graph + |eta| |h| delta) / (1 - |h| delta), delta = e (||D~||_F + e / 2) = 0.945, states 5.45; where
    # |h| delta reaches 1 (area 0.01 within 0.33) a graph within the error may be isotropic and the bound is unavailable
    rec = Octopus.ReciprocalScaling(:none, [1.0, 1.0, 1.0], 6)
    etab(err) = err.eta isa Octopus.Determined ? (Octopus.is_determined(err.eta) ? dv(err.eta) : nothing) : err.eta
    D1 = [3.0 0.0; 0.0 0.0; 0.0 0.0; 0.0 0.0]
    for (b, covered) in ((-0.3, true), (-0.33, false))
        Ds = [3.0 0.0; 0.0 b; 0.0 0.0; 0.0 0.0]
        err = Octopus._unscale_dispersion_error(rec, norm(D1 - Ds), D1)
        de = abs.(Octopus._graph_to_dispersion(D1).eta .- Octopus._graph_to_dispersion(Ds).eta)
        if covered
            @test etab(err) !== nothing && all(de .<= etab(err))                      # red on d50fb93: 0.3 < 3
            e = norm(D1 - Ds)
            @test etab(err) !== nothing && isapprox(etab(err)[2], e / (1 - e * (norm(D1) + e / 2)); rtol=1.0e-12)
        else
            @test err.eta isa Octopus.Determined && err.eta.reason === :error_not_bounded && occursin("isotropic", err.eta.detail)   # plan step 7
        end
        @test err.graph == fill(norm(D1 - Ds), 4, 2)                                   # the graph's bound is linear: exact
    end
    # (5) the analysis follows: the physical eta of maps with a known dispersion stays covered by its stated error
    # and the graph's (QA's 20 of the 200, M_lr != 0; measured worst 9.6e-3 of the bound before and after)
    analysis = TwissDispersionAnalysis(strict=false, dispersion_routes=Octopus.DISPERSION_ROUTES)
    blk(mu, bb) = [cos(mu) bb*sin(mu); -sin(mu)/bb cos(mu)]
    for k in 1:20
        A = cat(blk(2pi * rand(rng), 0.2 + 30rand(rng)), blk(2pi * rand(rng), 0.2 + 30rand(rng)); dims=(1, 2))
        Mb = cat(A, blk(2pi * (0.002 + 0.3rand(rng)), 0.5 + 500rand(rng)); dims=(1, 2))
        zeta = 1.0e-3 .* randn(rng, 4); eta = randn(rng, 4) .* 10.0^(-4 + 4rand(rng))
        T = Octopus._dispersion_transformation(zeta, eta)
        res = analyze(analysis, T.M_cal * Mb * Octopus._symplectic_inverse(T.M_cal))
        @test Octopus.is_determined(res.physical.eta_error) && Octopus.is_determined(res.physical.graph_error)
        Octopus.is_determined(res.physical.eta_error) || continue
        @test all(abs.(dv(res.physical.eta) .- eta) .<= dv(res.physical.eta_error))
        @test all(abs.(dv(res.physical.zeta) .- zeta) .<= dv(res.physical.graph_error)[:, 1])
    end
end
@testset "Dispersion routes: the a-posteriori error beside the guarantee, the error of h, the coasting eta's error, and :error_not_bounded (plan step 7, the owner's answers 10 and 11)" begin
    # Plan step 7 (the owner's answers 10, 11a-c of 2026-12-07; theory 8.10, (D32)-(D34)): beside the guarantee of
    # (D30), the bound every graph the floor admits, each certified route reports the same Kantorovich radius at its
    # graph's ACTUAL raw residual (with the evaluation's and the scaling's rounding bounded), PhysicalOptics carries it
    # (and the guarantee's and the a-posteriori error of h) to the caller's coordinates, the coasting (D24) eta has
    # its stated error, and "certified, but no error is bounded" is `:error_not_bounded`. On e3eb90d none of these
    # fields exists (`hasproperty` is false): red at the `@test have` lines below.
    dv = Octopus.determined_value
    isdet = Octopus.is_determined
    blk(mu, b) = [cos(mu) b*sin(mu); -sin(mu)/b cos(mu)]
    sylvester(M, D) = kron(Matrix(1.0I, 2, 2), M[1:4, 1:4] - D * M[5:6, 1:4]) - kron(transpose(M[5:6, 5:6] + M[5:6, 1:4] * D), Matrix(1.0I, 4, 4))
    analysis = TwissDispersionAnalysis(strict=false, dispersion_routes=Octopus.DISPERSION_ROUTES)
    new_fields = (:h_error, :graph_error_aposteriori, :eta_error_aposteriori, :h_error_aposteriori)
    have = all(f -> f in fieldnames(Octopus.PhysicalOptics), new_fields) &&
           :graph_error_aposteriori in fieldnames(Octopus.DispersionRoute) && :error_not_bounded in Octopus.DETERMINATION_REASONS
    @test have
    if have
        # (1) the guarantee and the a-posteriori error differ by decades: the dispersion-suppressed point of theory 8.9
        # (block betas 20 / 5 / 300). The guarantee of eta_x is flat at 3.0e-10 m; the a-posteriori error is 0 on the exactly
        # dispersion-free map (the zero graph's residual is exactly zero) and measured 2.2e-24 .. 9.0e-15 m elsewhere,
        # covering the analysis's actual error (below 6e-19 m, measured). Pinned: at least three decades below the
        # guarantee (measured four and a half at the least, 9.0e-15 against 3.0e-10).
        Mip = cat(blk(0.61, 20.0), blk(1.37, 5.0), blk(0.05, 300.0); dims=(1, 2))
        ipmap(e) = (Mc = Octopus._dispersion_transformation(zeros(4), [e, 0.0, 0.0, 0.0]).M_cal; Mc * Mip * Octopus._symplectic_inverse(Mc))
        for e in (0.0, 1.0e-12, 1.0e-10, 1.0e-8, 1.0e-4)
            @testset let dispersion = e
                res = analyze(analysis, ipmap(e)); p = res.physical
                @test all(rt -> rt.status === :none && isdet(rt.graph_error) && isdet(rt.graph_error_aposteriori) &&
                                dv(rt.graph_error_aposteriori) <= dv(rt.graph_error), res.dispersion.routes)
                @test isdet(p.eta_error) && isdet(p.eta_error_aposteriori) && isdet(p.h_error) && isdet(p.h_error_aposteriori)
                @test abs(dv(p.eta)[1] - e) <= dv(p.eta_error_aposteriori)[1]
                @test dv(p.eta_error_aposteriori)[1] <= 1.0e-3 * dv(p.eta_error)[1]
                e == 0 && @test dv(p.eta_error_aposteriori)[1] == 0.0
                @test abs(dv(p.h) - 1) <= dv(p.h_error_aposteriori) && abs(dv(p.h) - 1) <= dv(p.h_error)
                # the h bounds carry the division's rounding: never below 2 eps |h| (the guarantee's delta alone stated 2e-22)
                @test dv(p.h_error) >= 2eps() && dv(p.h_error_aposteriori) >= 2eps()
            end
        end
        # (2) a witness where the neglected term is non-zero (M_lr != 0): graphs displaced from each invariant graph of
        # stable maps exp(S H 0.35) along J's weakest and a random direction. (D32) covers the distance to the nearest
        # invariant graph on every row where it holds (measured over 40 maps: worst 0.99999964 of the bound), the
        # first-order R / sigma_min under-covers some rows (738 of 3840 measured), and where its condition fails it is
        # unavailable with :error_not_bounded, the detail naming Kantorovich.
        S6 = Octopus._symplectic_form(6)
        function invariant_graphs(M)
            F = eigen(M); out = Matrix{Float64}[]
            for k in eachindex(F.values)
                imag(F.values[k]) > 0 || continue
                V = hcat(real(F.vectors[:, k]), imag(F.vectors[:, k]))
                abs(det(V[5:6, :])) < 1.0e-12 && continue
                push!(out, V[1:4, :] / V[5:6, :])
            end
            return out
        end
        rng = MersenneTwister(20261208)
        covered = 0; beyond_first_order = 0; unavailable_rows = 0
        for k in 1:8
            H = randn(rng, 6, 6); H = H + H' + 8I
            H[1:4, 5:6] .*= 0.6; H[5:6, 1:4] .*= 0.6
            M = exp(S6 * H * 0.35)
            gs = invariant_graphs(M)
            length(gs) == 3 || continue
            for Dstar in gs, t in (1.0e-4, 0.01, 0.1, 0.2, 0.4), weakest in (true, false)
                X = weakest ? reshape(svd(sylvester(M, Dstar)).V[:, end], 4, 2) : reshape(normalize(randn(rng, 8)), 4, 2)
                D = Dstar + t * X
                dist = minimum(norm(D - g) for g in gs)
                dist > Octopus._graph_invariance_residual(M, D).raw / svdvals(sylvester(M, D))[end] && (beyond_first_order += 1)
                e = Octopus._graph_aposteriori_error(M, D)
                if isdet(e)
                    covered += 1
                    @test dist <= dv(e) * (1 + 1.0e-9)
                else
                    unavailable_rows += 1
                    @test e.reason === :error_not_bounded && occursin("Kantorovich", e.detail)
                end
            end
        end
        @test covered > 50 && beyond_first_order > 0 && unavailable_rows > 0
        # (3) the D12 weak cavity (the identity contract's construction; its exact graph is [0 eta] for every
        # longitudinal block): the guarantee is unavailable (:error_not_bounded, theta 1503 at the primary), and so is
        # the PRIMARY (eigenplane) graph's own a-posteriori radius (theta 2.88 at its actual residual), rightly: its eta
        # is 2.5e-7 m off the exact one although its residual is at roundoff (sigma_min(J) = 1.1e-7). Newton's graph
        # carries a radius (1.9e-8 scaled), and the physical a-posteriori error is formed through it by the triangle
        # inequality: measured (5.2, 4.5, 4.3, 5.2)e-7 against the actual (2.5, 2.3, 1.9, 1.8)e-7.
        c = TwissDispersionIdentityContract()
        co = Octopus._identity_contract_coasting(c.seed)
        Mcw = Octopus._identity_contract_mcal(zeros(4), co.eta)
        weak = Mcw * Octopus._identity_contract_blockdiag(co.A4, [1.0 0.7; -1e-6 1 - 0.7e-6]) * Octopus._symplectic_inverse(Mcw)
        rw = analyze(analysis, weak); pw = rw.physical
        prw = rw.dispersion.routes[findfirst(rt -> rt.route === rw.dispersion.primary, rw.dispersion.routes)]
        @test prw.status === :none && prw.graph_error.reason === :error_not_bounded
        @test prw.graph_error_aposteriori.reason === :error_not_bounded && occursin("actual residual", prw.graph_error_aposteriori.detail)
        nw = rw.dispersion.routes[findfirst(rt -> rt.route === :newton, rw.dispersion.routes)]
        @test nw.status === :none && isdet(nw.graph_error_aposteriori)
        @test pw.eta_error.reason === :error_not_bounded && pw.h_error.reason === :error_not_bounded
        @test isdet(pw.eta_error_aposteriori) && occursin("through route", pw.eta_error_aposteriori.detail)
        @test all(abs.(dv(pw.eta) .- co.eta) .<= dv(pw.eta_error_aposteriori))
        @test maximum(abs.(dv(pw.eta) .- co.eta)) > 1.0e-8                 # the primary IS that far off (measured 2.5e-7)
        @test abs(dv(pw.h) - 1) <= dv(pw.h_error_aposteriori)
        # (4) maps with a known dispersion (QA's family, 20 of the 200): both h errors and the a-posteriori eta error
        # cover the analysis's own error, and the a-posteriori eta error never exceeds the guarantee (measured 51 to
        # 1.35e5 times below it over the 200)
        for k in 1:20
            A = cat(blk(2pi * rand(rng), 0.2 + 30rand(rng)), blk(2pi * rand(rng), 0.2 + 30rand(rng)); dims=(1, 2))
            Mb = cat(A, blk(2pi * (0.002 + 0.3rand(rng)), 0.5 + 500rand(rng)); dims=(1, 2))
            zeta = 1.0e-3 .* randn(rng, 4); eta = randn(rng, 4) .* 10.0^(-4 + 4rand(rng))
            T = Octopus._dispersion_transformation(zeta, eta)
            hstar = 1 - dot(zeta, Octopus._symplectic_form(4) * eta)
            p = analyze(analysis, T.M_cal * Mb * Octopus._symplectic_inverse(T.M_cal)).physical
            @test isdet(p.eta_error_aposteriori) && isdet(p.h_error_aposteriori) && isdet(p.h_error)
            isdet(p.eta_error_aposteriori) || continue
            @test all(abs.(dv(p.eta) .- eta) .<= dv(p.eta_error_aposteriori))
            @test all(abs.(dv(p.zeta) .- zeta) .<= dv(p.graph_error_aposteriori)[:, 1])
            @test abs(dv(p.h) - hstar) <= dv(p.h_error_aposteriori) && abs(dv(p.h) - hstar) <= dv(p.h_error)
            isdet(p.eta_error) && @test all(dv(p.eta_error_aposteriori) .<= dv(p.eta_error))
        end
        # (5) the coasting (D24) eta: no guarantee (:coasting_structure), the stated error the a-posteriori one, a linear
        # residual bound; zeta = 0 and h = 1 exactly on the branch (errors 0). Measured eta_x on this map (the D12
        # construction without its M[6, 5], cond(I - M_rr) = 2.3e5): 4.8e-10 against an actual 1.9e-12. A singular
        # (D24) coefficient leaves the kernel's error unavailable by name.
        coast = Mcw * Octopus._identity_contract_blockdiag(co.A4, [1.0 0.7; 0.0 1.0]) * Octopus._symplectic_inverse(Mcw)
        rc = analyze(analysis, coast); pc = rc.physical
        @test rc.coasting.holds && isdet(rc.dispersion.coasting.eta_error_aposteriori)
        @test pc.eta_error.reason === :coasting_structure && pc.h_error.reason === :coasting_structure && pc.graph_error.reason === :coasting_structure
        @test isdet(pc.eta_error_aposteriori) && all(abs.(dv(pc.eta) .- co.eta) .<= dv(pc.eta_error_aposteriori))
        @test dv(pc.eta_error_aposteriori)[1] < 1.0e-8                     # measured 4.8e-10
        @test dv(pc.graph_error_aposteriori)[:, 1] == zeros(4) && dv(pc.h_error_aposteriori) == 0.0
        Msing = Octopus._identity_contract_blockdiag(blk(0.3, 1.0), [1.0 0.2; 0.0 1.0], [1.0 0.7; 0.0 1.0])
        es = Octopus._coasting_eta_aposteriori_error(Msing, zeros(4))
        @test es.reason === :error_not_bounded && occursin("sigma_min(I - M_rr)", es.detail)
        # (6) a 4x4 map has none; the guarantee's own unavailable returns name the new reason, its values unchanged
        flat = analyze(TwissDispersionAnalysis(), Mip[1:4, 1:4]).physical
        @test all(f -> getfield(flat, f).reason === :not_requested, new_fields)
        @test Octopus._graph_stated_error(zeros(6, 6), zeros(4, 2), 0.1).reason === :error_not_bounded
        @test Octopus._graph_aposteriori_error(zeros(6, 6), zeros(4, 2)).reason === :error_not_bounded
    end
end
@testset "The Twiss census's suite selection names every block of the suite that calls a route, in every gate" begin
    # validation/twiss_invariance_floor_census.jl checks its by-title selection against the parser before it runs
    # (plan step 5b, item (i)), but only when someone runs the census: review lead R2-5 found a route-calling block
    # this batch added that would have stopped it, with every gate green. The same check runs here, from the
    # census file's own definitions evaluated in a sandbox module (loading the whole file installs its recorder in
    # this process), and is shown red on a synthetic route-calling block the list does not name. Plan step 6 (the
    # owner's answer 11 of 2026-12-07): the contract-driven block "4b-B registry, description, snapshot lines, the
    # real validate" (it reaches `analyze` only through `validate`) is listed with its `_CENSUS_CONTRACT_DRIVEN`
    # entry, the parser enumerates the blocks that call `validate` on a route-reaching contract (derived from
    # src/contracts by `_census_route_contracts`), and the selection is shown red when that block is dropped again,
    # when only its title is dropped, and when the derivation loses its contract.
    root = pkgdir(Octopus)
    path = joinpath(root, "validation", "twiss_invariance_floor_census.jl")
    wanted = Set([:_CENSUS_ROUTE_CALLEES, :_CENSUS_SUITE_TITLES, :_CENSUS_CONTRACT_DRIVEN, :_census_route_contracts,
                  :_census_callee, :_census_calls!, :_census_suite_selection])
    # the name a top-level definition binds: `const X = ...`, `function f(...)`, `f(...) = ...`, either with a
    # `where` clause or under a docstring (review lead R2-14)
    callname(sig) = sig isa Expr && sig.head === :where ? callname(sig.args[1]) :
                    sig isa Expr && sig.head === :call ? sig.args[1] : nothing
    defname(ex) = !(ex isa Expr) ? nothing :
                  ex.head === :macrocall && length(ex.args) >= 4 && ex.args[1] == GlobalRef(Core, Symbol("@doc")) ? defname(ex.args[4]) :
                  ex.head === :const && ex.args[1] isa Expr && ex.args[1].head === :(=) ? ex.args[1].args[1] :
                  ex.head in (:function, :(=)) ? callname(ex.args[1]) : nothing
    # `const X = (a, b, ...)` with the members `drop` selects removed (a synthetic omission of a list's member)
    without(ex, drop) = Expr(:const, Expr(:(=), ex.args[1].args[1], Expr(:tuple, filter(!drop, ex.args[1].args[2].args)...)))
    is_entry(title) = a -> a isa Expr && a.head === :tuple && any(p -> p isa Expr && p.head === :(=) && p.args[1] === :title && p.args[2] == title, a.args)
    function sandbox(; drop_title=nothing, drop_entry=nothing)
        m = Module(:TwissCensusSelection)
        Core.eval(m, :(include(p) = Base.include($m, p)))
        Base.include(m, joinpath(root, "test", "suite_structure.jl"))
        Core.eval(m, :(const _CENSUS_ROOT = $root))
        found = Set{Symbol}()
        for ex in Meta.parseall(read(path, String)).args
            n = defname(ex)
            n in wanted || continue
            n === :_CENSUS_SUITE_TITLES && drop_title !== nothing && (ex = without(ex, ==(drop_title)))
            n === :_CENSUS_CONTRACT_DRIVEN && drop_entry !== nothing && (ex = without(ex, is_entry(drop_entry)))
            Core.eval(m, ex)
            push!(found, n)
        end
        return m, found
    end
    selection_error(m, args...; kw...) = try Base.invokelatest(getfield(m, :_census_suite_selection), args...; kw...); nothing catch e; e end
    box, found = sandbox()
    @test found == wanted
    select = getfield(box, :_census_suite_selection)
    titles = Base.invokelatest(select)
    @test length(titles) == length(getfield(box, :_CENSUS_SUITE_TITLES)) >= 46
    block = "4b-B registry, description, snapshot lines, the real validate"
    @test block in titles
    # the derived route-reaching contracts, and the answer 11 block selected through its entry
    reaching = Base.invokelatest(getfield(box, :_census_route_contracts))
    @test reaching == Set([:TwissDispersionIdentityContract, :TwissExternalReferenceContract, :AnalysisOptionEffectivenessContract])
    entry = only(filter(e -> e.title == block, collect(getfield(box, :_CENSUS_CONTRACT_DRIVEN))))
    @test entry.selected
    mktempdir() do dir
        for f in filter(f -> endswith(f, ".jl"), readdir(joinpath(root, "test", "suite")))
            cp(joinpath(root, "test", "suite", f), joinpath(dir, f))
        end
        write(joinpath(dir, "zz_synthetic.jl"), "@testset \"a synthetic block that calls a route\" begin\n    analyze(nothing)\nend\n" *
              "@testset \"a synthetic block that validates a Twiss contract\" begin\n    validate(TwissDispersionIdentityContract())\nend\n")
        err = selection_error(box, dir)
        @test err isa ErrorException && occursin("\"a synthetic block that calls a route\" calls a route but is not in", err.msg)
        @test err isa ErrorException && occursin("\"a synthetic block that validates a Twiss contract\" reaches a route through validate", err.msg)
    end
    # red when the block is dropped again (title and entry: the state before answer 11), naming it ...
    dropped, _ = sandbox(drop_title=block, drop_entry=block)
    err = selection_error(dropped)
    @test err isa ErrorException && occursin(repr(block) * " reaches a route through validate", err.msg) &&
          occursin("no entry in _CENSUS_CONTRACT_DRIVEN", err.msg)
    # ... when only its title is dropped (the entry says selected) ...
    untitled, _ = sandbox(drop_title=block)
    err = selection_error(untitled)
    @test err isa ErrorException && occursin("entry $(repr(block)): selected = true but the title is not in", err.msg)
    # ... and when the derivation loses the contract the block validates (AnalysisOptionEffectivenessContract hands
    # `analyze` to its probe as a value: a copy of src/contracts with that name renamed in its file)
    mktempdir() do dir
        for f in filter(f -> endswith(f, ".jl"), readdir(joinpath(root, "src", "contracts")))
            text = read(joinpath(root, "src", "contracts", f), String)
            f == "analysis_effectiveness.jl" && (text = replace(text, r"\banalyze\b" => "renamed_verb"))
            write(joinpath(dir, f), text)
        end
        @test Base.invokelatest(getfield(box, :_census_route_contracts), dir) ==
              Set([:TwissDispersionIdentityContract, :TwissExternalReferenceContract])
        err = selection_error(box; contracts_dir=dir)
        @test err isa ErrorException && occursin("entry $(repr(block))", err.msg) &&
              occursin("no longer calls validate on a route-reaching contract", err.msg)
    end
end
@testset "Dispersion routes: the prescribed-h maps (every direct route returns the triple; h negative included)" begin
    # c measured (report_A.md): eigenplane <= 5.0, polynomial <= 22.4, projector <= 9.6 eps kappa over the seven h;
    # Newton and the fixed point from the (D15) start reach the triple for h in (1, 2) (fixed point 42 eps kappa)
    # and converge on ANOTHER invariant plane for h <= 0.5 (trace residual 0.44: flagged :not_invariant).
    c_direct = 64.0; c_fp = 256.0
    for h in (-2.0, -1.0, -0.3, 0.05, 0.5, 1.0, 2.0)
        f = _st4_prescribed(h)
        @test abs(dot(f.zeta, Octopus._symplectic_form(4) * f.eta) - (1 - h)) <= 4eps()
        @test Octopus._symplectic_defect(f.M).frobenius <= 64eps()
        cl = _st4_clusters(f.M)
        @test cl.degeneracy_status === :all_resolved
        # the synchrotron mode is the oriented eigenvalue e^{-i mu_s} = e^{+0.94 i}; the caller names it (E3, E9)
        idx = argmin(abs.(cl.eigenvalues .- exp(0.94im)))
        rep = Octopus._dispersion_routes(f.M, cl; longitudinal=idx)
        @test rep.longitudinal == idx && _st4_val(rep.labels).rule === :explicit
        @test occursin("named by the caller", rep.labels.detail) && occursin("canonical index $(idx)", rep.labels.detail)
        D = [f.zeta f.eta / h]; kappa = max(1, norm(f.M)) * max(1, norm(D))^2; tol = c_direct * eps() * kappa
        for name in (:eigenplane, :polynomial, :projector)
            r = _st4_route(rep, name)
            @test r.status === :none
            @test norm(_st4_val(r.zeta) - f.zeta, Inf) <= tol && norm(_st4_val(r.eta) - f.eta, Inf) <= tol && abs(_st4_val(r.h) - h) <= tol
            @test norm(_st4_val(r.graph) - D) <= tol
        end
        @test abs(_st4_val(rep.h) - h) <= tol
        for name in (:newton, :fixed_point)
            r = _st4_route(rep, name)
            if r.status === :none
                @test norm(_st4_val(r.zeta) - f.zeta, Inf) <= c_fp * eps() * kappa && abs(_st4_val(r.h) - h) <= c_fp * eps() * kappa
            else
                @test r.status === :not_invariant && Octopus.is_determined(r.graph)
                @test occursin("another branch", r.detail) || occursin("contraction ratio", r.detail)
                @test r.route === :fixed_point || abs(_st4_val(r.trace_residual)) > 0.1   # Newton: an exact plane of another mode
            end
        end
        if h in (1.0, 2.0)
            @test _st4_route(rep, :newton).status === :none && _st4_route(rep, :fixed_point).status === :none
        end
        # the default rule (largest signed z-area) is a heuristic: on this fixture the betatron z-areas are (1 - h, 0), so it
        # picks a betatron mode iff h < 1/2 and ties at h = 1/2 (in general a betatron win is forced only for h < 1/3)
        repd = Octopus._dispersion_routes(f.M, cl)
        lb = _st4_val(repd.labels)
        @test lb.rule === :max_signed_z_area
        # the mis-selection on this fixture is (K12) kappa_sz = h at work; the report says so (theory 10.4, 13.5)
        @test occursin("uncertified heuristic", repd.labels.detail) && occursin("kappa_sz = h", repd.labels.detail)
        @test (repd.longitudinal == idx) == (h > 0.5) || h == 0.5
        @test abs(lb.signed_areas[findfirst(m -> m == idx || cl.conjugate_partner[m] == idx, [mm.index for c in cl.clusters for mm in _st4_val(c.modes)]), 3] - h) <= 64 * eps() * max(1, norm(f.M_cal)^2)
    end
end
@testset "Dispersion routes: repeated betatron and the defective spectator (design row 3: the dispersion is unique)" begin
    # c measured: repeated betatron <= 7.7 eps kappa (fixed point), spectator <= 12.6 eps kappa
    c = 64.0
    for k in 0:3
        rng = MersenneTwister(_ST4_SEED + 1000 + k)
        W = Octopus._manufactured_symplectic_map(rng, 6; scale=0.1).M
        M = W * _st4_blockrot(0.72, 0.72, -1.3) * Octopus._symplectic_inverse(W)
        D = W[1:4, 5:6] / W[5:6, 5:6]; h = det(W[5:6, 5:6])
        cl = _st4_clusters(M)
        @test cl.degeneracy_status === :degenerate
        rep = Octopus._dispersion_routes(M, cl)
        cl_long = cl.clusters[rep.longitudinal_cluster]
        @test cl_long.resolved && length(cl_long.half_members) == 1
        @test any(c -> c.classification === :definite && !c.resolved && length(c.half_members) == 2, cl.clusters)
        @test !Octopus.is_determined(rep.labels) && rep.labels.reason === :cluster_unresolved
        kappa = max(1, norm(M)) * max(1, norm(D))^2
        for r in rep.routes
            @test r.status === :none
            @test norm(_st4_val(r.zeta) - D[:, 1], Inf) <= c * eps() * kappa
            @test norm(_st4_val(r.eta) - h * D[:, 2], Inf) <= c * eps() * kappa
            @test abs(_st4_val(r.h) - h) <= c * eps() * kappa
        end
        @test length(rep.agreement) == 10
        @test length(rep.tunes) == 1 && abs(rep.tunes[1] - mod(-1.3, 2pi)) <= 64eps()
        # the projector retained the repeated betatron factor: both trace gaps equal the betatron / synchrotron gap
        r = _st4_route(rep, :projector)
        @test length(r.singular_values) == 2 && abs(r.singular_values[1] - r.singular_values[2]) <= 64 * eps() * max(1, norm(M))
    end
    rng = MersenneTwister(_ST4_SEED + 2000)
    W = Octopus._manufactured_symplectic_map(rng, 6; scale=0.1).M
    M = W * _st4_block_diag(_st3_defective_spectator(0.9), _st4_rot(-1.3)) * Octopus._symplectic_inverse(W)
    D = W[1:4, 5:6] / W[5:6, 5:6]; h = det(W[5:6, 5:6])
    cl = _st4_clusters(M)
    @test cl.degeneracy_status === :unresolved
    rep = Octopus._dispersion_routes(M, cl)
    @test any(c -> c.classification === :unresolved && c.reason === :unresolved_defective, cl.clusters)
    @test cl.clusters[rep.longitudinal_cluster].resolved
    kappa = max(1, norm(M)) * max(1, norm(D))^2
    for r in rep.routes
        @test r.status === :none
        @test norm(_st4_val(r.zeta) - D[:, 1], Inf) <= c * eps() * kappa && abs(_st4_val(r.h) - h) <= c * eps() * kappa
    end
    # the spectator's common trace comes from the trace identity tr M = sum tau_j (its eigenvalues are sqrt(eps) accurate)
    r = _st4_route(rep, :projector)
    @test occursin("||P^2 - P||", r.detail)
    @test all(abs(g - abs(2cos(0.9) - 2cos(-1.3))) <= 64 * eps() * max(1, norm(M)) for g in r.singular_values)
    @test rep.labels.reason === :unresolved_defective
end
@testset "Dispersion routes: a Krein quartet contributes no trace, the projector route is blocked with the cluster's reason (stage 9, U5-2-3)" begin
    S4 = Octopus._symplectic_form(4); S6 = Octopus._symplectic_form(6)
    rng = MersenneTwister(4); A4 = randn(rng, 4, 4); A4 = (A4 + A4') / 2
    Q4 = exp(0.4 * S4 * A4)                                   # a Krein quartet: complex eigenvalues off the unit circle
    @test all(abs(abs(l) - 1) > 0.1 && abs(imag(l)) > 0.1 for l in eigvals(Q4))
    rng = MersenneTwister(11); A6 = randn(rng, 6, 6); A6 = (A6 + A6') / 2; T = exp(0.05 * S6 * A6)
    M = T * _st4_block_diag(Q4, _st4_rot(-0.94)) * inv(T)
    cl = _st4_clusters(M)
    qi = findfirst(c -> length(c.members) == 4, cl.clusters)
    @test qi !== nothing && cl.clusters[qi].classification === :unstable && length(cl.clusters[qi].half_members) == 2
    # Re(rho + 1 / rho) is shared by the quartet, but rho + 1 / rho is not real: (Z - tau I) annihilates none of its modes
    rho = cl.clusters[qi].eigenvalues[1]
    @test abs(imag(rho + 1 / rho)) > 1e-3 && all(abs(real(l + 1 / l) - real(rho + 1 / rho)) <= 1e-8 for l in cl.clusters[qi].eigenvalues)
    r = _st4_route(Octopus._dispersion_routes(M, cl), :projector)
    @test r.status === :unstable_spectrum && occursin("needs three mode traces, found 1", r.detail) && occursin("is unstable", r.detail)
    # the control: the real hyperbolic pair keeps the reason it always had
    Hx = [cosh(0.5) sinh(0.5); sinh(0.5) cosh(0.5)]
    Mh = T * _st4_block_diag(Hx, _st4_rot(1.74), _st4_rot(-0.94)) * inv(T)
    rh = _st4_route(Octopus._dispersion_routes(Mh, _st4_clusters(Mh)), :projector)
    @test rh.status === :unstable_spectrum && occursin("needs three mode traces, found 2", rh.detail)
end
@testset "Stage 9 audit: conditions beyond Float64, non-finite graphs and scaling quotients" begin
    # U5-1-3: a quotient of singular values that overflows Float64 is unavailable, never an Inf value
    c = Octopus._condition_number(1.0, 5e-324, "x")
    @test !Octopus.is_determined(c) && c.reason === :singular_coefficient && occursin("beyond the largest Float64", c.detail)
    @test Octopus.determined_value(Octopus._condition_number(2.0, 1.0, "x")) == 2.0
    @test !Octopus.is_determined(Octopus._operator_condition([1e200 0.0; 0.0 1e-200], "d"))
    z = Octopus._operator_condition(zeros(2, 2), "z")
    @test !Octopus.is_determined(z) && z.reason === :singular_coefficient && occursin("exactly 0", z.detail)
    @test Octopus.determined_value(Octopus._operator_condition([3.0 0.0; 0.0 1.0], "d")) == 3.0
    @test Octopus._condition_text(Octopus.Determined(2.5)) == "2.5" && Octopus._condition_text(z) == "infinite"
    # the identity map: the (D16) operator I kron I - I kron I is exactly zero, so both iterative routes refuse up
    # front with the operator's own condition and converged = false (the refusal used to drop the condition and
    # report converged = true, and the fixed point went on to divide by sigma_min = 0)
    I6 = Matrix(1.0I, 6, 6); tau = 2cos(0.7)
    for (f, name) in ((Octopus._newton_route, :newton), (Octopus._fixed_point_route, :fixed_point))
        rt = f(I6, tau; rho_M1=1e-15)
        @test rt.route === name && rt.status === :singular_coefficient && !rt.converged && rt.iterations == 0
        @test !Octopus.is_determined(rt.coefficient_condition) && rt.coefficient_condition.reason === :singular_coefficient
    end
    rfp = Octopus._fixed_point_route(I6, tau; rho_M1=1e-15, D0=zeros(4, 2))
    @test rfp.status === :singular_coefficient && !rfp.converged && occursin("singular to working precision", rfp.detail)
    rnw = Octopus._newton_route(I6, tau; rho_M1=1e-15, D0=zeros(4, 2))
    @test rnw.iterations == 0 && !Octopus.is_determined(rnw.coefficient_condition)   # converged at the start; the condition is carried, not invented
    # U5-1-4: a graph with a non-finite entry is refused at the door of _route_from_graph
    rn = Octopus._route_from_graph(:eigenplane, I6, fill(NaN, 4, 2), tau; rho_M1=1e-15)
    @test rn.status === :singular_coefficient && !rn.converged && occursin("non-finite entry", rn.detail) && !Octopus.is_determined(rn.graph)
    # U2a-1: a row pair whose norm quotient overflows keeps the factor 1 (the zero-row convention), not Inf
    Mo = Matrix(1.0I, 4, 4); Mo[1, :] .= 1e-200; Mo[2, :] .= 1e200
    @test Octopus._auto_scaling_factors(Mo) == [1.0, 1.0]
    @test Octopus._auto_scaling_factors(Matrix(Diagonal([1.0, 4.0, 1.0, 1.0]))) == [2.0, 1.0]
    # U2a-5: a non-square M is an ArgumentError, not a DimensionMismatch deep in the product
    @test_throws ArgumentError Octopus._invariance_residual(ones(2, 3), ones(3, 1), ones(1, 1))
end
@testset "Stage 9 audit U4a-2-2: the indefinite cluster's signed basis pairs each column with its own eigenvalue" begin
    for Mi in (_mc_bd(_mc_R(0.73), _mc_R(1.41), _mc_R(-0.73 - 1e-9)), _mc_bd(_mc_R(-0.73 - 1e-9), _mc_R(1.41), _mc_R(0.73)))
        ri = Octopus._mode_clusters(Mi; rho_M0=1e-12)
        ci = ri.clusters[findfirst(c -> length(c.half_members) == 2, ri.clusters)]
        @test ci.classification === :indefinite && length(ci.members) == 4
        Wb = Octopus.determined_value(ci.signed_basis)
        # the by-index pairing put this residual at the split (1e-9); every column is now an eigenvector of the
        # eigenvalue it is paired with, at the map error
        @test Octopus.determined_value(ci.frame_residuals).eigenvector <= 64 * _MC_EPS
        @test length(ci.eigenvalues) == size(Wb, 2)
        for k in 1:size(Wb, 2)
            @test norm(Mi * Wb[:, k] - ci.eigenvalues[k] * Wb[:, k]) <= 64 * _MC_EPS * norm(Wb[:, k])
            @test abs(abs(ci.eigenvalues[k]) - 1) <= 64 * _MC_EPS
            @test any(abs(abs(angle(ci.eigenvalues[k])) - t) <= 1e-11 for t in (0.73, 0.73 + 1e-9))
        end
    end
end
@testset "Stage 9 audit: the constructor rejects Bool stand-ins and repeated cluster indices with ArgumentErrors" begin
    for (kw, msg) in ((Dict(:strict => 1), "strict must be true or false"), (Dict(:strict => :yes), "strict must be true or false"),
                      (Dict(:preferred_form => true), "preferred_form"), (Dict(:longitudinal_mode => true), "longitudinal_mode must be"),
                      (Dict(:newton_max_iterations => true), "newton_max_iterations must be an integer"),
                      (Dict(:clusters => [[1, 6], [1, 5], [3, 4]]), "clusters repeats an index"),
                      (Dict(:clusters => [Any[true, 6]]), "vectors of positive integers"),
                      (Dict(:longitudinal_mode => 7.0), "synchrotron tune must lie in (0, 2pi)"),
                      (Dict(:dispersion_routes => (:eigenplane, :nope)), "names an unknown route :nope"),
                      (Dict(:dispersion_routes => [:eigenplane]), "non-empty tuple of route symbols"))
        err = try
            TwissDispersionAnalysis(; kw...); nothing
        catch e
            e
        end
        @test err isa ArgumentError && occursin(msg, err.msg)
    end
    @test TwissDispersionAnalysis(strict=false).strict === false && TwissDispersionAnalysis(clusters=[[1, 6], [2, 5], [3, 4]]).clusters == [[1, 6], [2, 5], [3, 4]]
end
@testset "Stage 9 audit: a non-finite external-reference difference is an infinite worst ratio, not a NaN one" begin
    rows = Octopus._ExtRefRow[]
    contract = TwissExternalReferenceContract()
    @test !Octopus._extref_compare!(rows, contract, :madx, "fx", "q_nan", NaN, 1.0, 1e-9, "TOL-A"; rel=true)
    @test Octopus._extref_compare!(rows, contract, :madx, "fx", "q_ok", 1.0, 1.0, 1e-9, "TOL-A"; rel=true)
    res = Octopus._extref_result(rows, Dict{Symbol,String}())
    @test res.metrics[:worst_ratio] == Inf && res.metrics[:worst_TOL_A] == Inf && res.metrics[:failed] == 1
    @test occursin("q_nan", res.metrics[:worst_row])
end
@testset "Dispersion routes: coasting maps, the weak cavity, and the DBA cell at delta = +-1e-4" begin
    # c measured: coasting eta <= 0.03 eps kappa (kappa includes cond(I - M_rr)), shear exact, M_rr symplectic <= 0.43 eps
    for s in (-0.4, 0.0, 0.7)
        f = _st4_coasting(s)
        cl = _st4_clusters(f.M)
        rep = Octopus._dispersion_routes(f.M, cl)
        c = rep.coasting
        @test c.holds && c.margin < 1e-3
        @test c.residuals.z_column == 0 || c.residuals.z_column <= c.tolerance
        kappa = max(1, norm(f.M)) * max(1, norm(f.eta))^2 * _st4_val(c.coefficient_condition)
        @test norm(_st4_val(c.eta) - f.eta, Inf) <= 4 * eps() * kappa
        @test abs(c.shear - s) <= 4 * eps() * kappa && c.longitudinal_map == [1.0 c.shear; 0.0 1.0]
        @test c.transverse_map == f.M[1:4, 1:4] && c.transverse_symplecticity <= 16eps()
        @test c.symplectic_consistency <= 16 * eps() * max(1, norm(f.M))
        @test _st4_val(c.solve_residual) <= 16eps()
        @test all(r.status === :coasting_structure for r in rep.routes) && isempty(rep.agreement)
        @test _st4_val(rep.zeta) == zeros(4) && _st4_val(rep.h) == 1.0 && _st4_val(rep.eta) == _st4_val(c.eta)
        @test rep.labels.reason === :coasting_structure && rep.longitudinal == 0
        @test Octopus.is_determined(rep.graph) && _st4_val(rep.graph) == hcat(zeros(4), _st4_val(c.eta))     # (D7) with zeta = 0, h = 1
        @test rep.tau_s.reason === :coasting_structure
    end
    # (D24) singular coefficient: M_rr with a unit eigenvalue (a shear in the y plane) while the coasting structure holds.
    # eta is :singular_coefficient, the condition number is unavailable (no Inf), (D25) needs eta so no shear is reported,
    # the graph carries eta's reason, and the chain refuses naming the coasting branch (review 2026-09-12).
    fs = _st4_coasting(0.7); Mcs = _st4_mcal(zeros(4), fs.eta)
    Msing = Mcs * _st4_block_diag(_st4_block_diag(_st4_R(0.3), [1.0 0.2; 0.0 1.0]), [1.0 0.7; 0.0 1.0]) * Octopus._symplectic_inverse(Mcs)
    cls = _st4_clusters(Msing); reps = Octopus._dispersion_routes(Msing, cls); cs = reps.coasting
    @test cs.holds && cs.margin < 1e-3 && svdvals(I - Msing[1:4, 1:4])[end] == 0
    @test cs.eta.reason === :singular_coefficient && cs.solve_residual.reason === :singular_coefficient
    @test !Octopus.is_determined(cs.coefficient_condition) && cs.coefficient_condition.reason === :singular_coefficient
    @test cs.longitudinal_map == zeros(2, 2) && cs.shear == 0.0 && cs.transverse_map == Msing[1:4, 1:4]
    @test reps.graph.reason === :singular_coefficient && _st4_val(reps.zeta) == zeros(4) && _st4_val(reps.h) == 1.0
    @test all(r.status === :coasting_structure for r in reps.routes)
    errs = try; Octopus._canonical_separation(Msing, reps); nothing; catch e; e; end
    @test errs isa ArgumentError && occursin("the coasting branch", errs.msg) && occursin("singular_coefficient", errs.msg)
    @test !occursin("primary route", errs.msg)
    # the weak cavity (M[6, 5] = -1e-6 folded symplectically) must NOT take the branch (design step 3)
    f = _st4_coasting(0.7); Mc = _st4_mcal(zeros(4), f.eta)
    Mw = Mc * _st4_block_diag(f.A, [1.0 0.7; -1e-6 1 - 0.7e-6]) * Octopus._symplectic_inverse(Mc)
    @test Octopus._symplectic_defect(Mw).frobenius <= 16eps()
    cl = _st4_clusters(Mw)
    rep = Octopus._dispersion_routes(Mw, cl)
    @test !rep.coasting.holds && rep.coasting.margin > 1e5
    @test rep.coasting.eta.reason === :not_derived_for_cluster && occursin("absent", rep.coasting.eta.detail)
    @test cl.degeneracy_status === :all_resolved                  # a resolved synchrotron pair, tune sqrt(0.7e-6)
    # c eps kappa: the synchrotron tune sits 1 / sin(mu_s) = 1195 from the unit eigenvalue and the eigenplane's
    # cond(U_ls) = 837 amplifies the eigenvector roundoff; measured tau_s 0.06, eta 0.06, h - 1 4e-5 of eps kappa
    mus = sqrt(0.7e-6); kappa_tau = max(1, norm(Mw)) / sin(mus)
    kappa_w = kappa_tau * _st4_val(_st4_route(rep, :eigenplane).coefficient_condition)
    @test abs(_st4_val(rep.tau_s) - 2cos(mus)) <= 16 * eps() * kappa_tau
    @test _st4_route(rep, :eigenplane).status === :none
    # the exact graph of M_cal diag(A, B) M_cal^-1 is [0, eta] for EVERY longitudinal block B: eta and h = 1 are exact
    @test norm(_st4_val(rep.eta) - f.eta, Inf) <= 16 * eps() * kappa_w && abs(_st4_val(rep.h) - 1) <= 16 * eps() * kappa_w
    # the polynomial route sees the near-coincident traces (N16) through a regular but ill-conditioned solve. Its
    # reported `coefficient_condition` is the route's amplification ||M||_F^2 / sigma_min(A_s) (re-derived 2026-09-14;
    # the old cond(A_s) = 1.1e4 under-stated it, missing ||M||_F^2 / ||A_s||_2), and the (I1) floor carries that
    # amplification: the formed graph, whose normalized residual is eps-scale times it, is inside the floor and
    # ACCEPTED, while Newton and the fixed point converge. Measured on this UNSCALED Mw through _dispersion_routes
    # in both CPU arms (2026-09-14): polynomial :none, amplification 1.26e6, multiplier-1 ratio 5.1e-4 native |
    # 5.0e-4 haswell; through analyze (scaling :auto, the identity contract's D12 row) the same map reports 1.1e8 in
    # both arms. The graph stays determined either way.
    @test _st4_route(rep, :polynomial).status === :none && Octopus.is_determined(_st4_route(rep, :polynomial).graph)
    @test _st4_route(rep, :newton).status === :none && _st4_route(rep, :fixed_point).status === :none
    @test _st4_val(_st4_route(rep, :polynomial).coefficient_condition) > 1e3     # 1.26e6 = ||M||_F^2 / sigma_min(A_s) (cond(A_s) was 1.1e4)
    # the coasting-structure absent fields are all present (dossier Part A)
    @test rep.coasting.longitudinal_map == zeros(2, 2) && rep.coasting.shear == 0.0 && rep.coasting.transverse_map == Mw[1:4, 1:4]
    # DBA cell (benchmark 12.2-3), test-local Newton closed orbit at delta = +-1e-4
    NST = 4; ORDER = 4
    bend = compile_runtime(SBendSpec(L=1.0, h=0.2, b0=0.2, nst=NST, integrator_order=ORDER))
    qf = compile_runtime(QuadrupoleSpec(L=0.35, kn=(0.0, 1.5), nst=NST, integrator_order=ORDER))
    qd = compile_runtime(QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=NST, integrator_order=ORDER))
    dr = compile_runtime(DriftSpec(L=0.6))
    cell = (qd, dr, bend, dr, qf, dr, bend, dr, qd)
    lin = one_turn_matrix(cell)
    @test lin.provenance.map_uncertainty == 0.0
    M = lin.matrix
    cl = _st4_clusters(M)
    rep = Octopus._dispersion_routes(M, cl)
    @test rep.coasting.holds && rep.coasting.margin < 1e-3
    function closed_orbit(cell, delta)
        x = zeros(4); best = (Inf, x)
        for it in 1:12
            l = one_turn_matrix(cell; point=(x[1], x[2], x[3], x[4], 0.0, delta))
            r4 = collect(l.provenance.fixed_point_residual)[1:4]; rn = maximum(abs, r4)
            rn < best[1] && (best = (rn, copy(x))); rn == 0.0 && break
            x = x - (l.matrix[1:4, 1:4] - I) \ r4
        end
        return best
    end
    step = 1e-4; xp = closed_orbit(cell, step); xm = closed_orbit(cell, -step)
    @test xp[1] <= 1e-12 && xm[1] <= 1e-12
    eta_fd = (xp[2] - xm[2]) / (2step)
    # FD tolerance: step^2 truncation (the orbit's second derivative ~ 1) plus roundoff 1e-12 / step
    @test norm(eta_fd - _st4_val(rep.coasting.eta), Inf) <= 4 * step^2 + 1e-12 / step      # measured 3.3e-9
    @test abs(_st4_val(rep.coasting.eta)[1] - 0.7063) <= 1e-3                                # stage 1 record: x_co / delta = 0.706
    @test abs(rep.coasting.shear - (-0.3896)) <= 1e-3                                         # stage 1 record: z slip / delta = -0.390
end
@testset "Dispersion routes: singular projection, isotropic graph, degeneracy rejection (theory 13.7, E9)" begin
    # zeta = e_x, eta = e_px: h = 1 - zeta' S_4 eta = 0; the synchrotron mode (tune -0.9) has zero z-area, so it is named
    zeta = [1.0, 0.0, 0.0, 0.0]; eta = [0.0, 1.0, 0.0, 0.0]
    @test 1 - dot(zeta, Octopus._symplectic_form(4) * eta) == 0
    Mc = _st4_mcal(zeta, eta)
    Ms = Mc * _st4_blockrot(0.73, 1.41, -0.9) * Octopus._symplectic_inverse(Mc)
    cl = _st4_clusters(Ms)
    @test cl.degeneracy_status === :all_resolved
    idx = argmin(abs.(cl.eigenvalues .- exp(0.9im)))
    rep = Octopus._dispersion_routes(Ms, cl; longitudinal=idx)
    @test rep.longitudinal == idx
    r = _st4_route(rep, :eigenplane)
    @test r.status === :singular_longitudinal_projection && !Octopus.is_determined(r.graph) && rep.eta.reason === :singular_longitudinal_projection
    @test length(r.singular_values) == 2 && r.singular_values[end] <= Octopus._GRAPH_SINGULARITY_MULTIPLIER * cl.rho_M1 * max(1, 1.0)
    @test Octopus.is_determined(r.coefficient_condition)                       # the diagnostics stay
    @test _st4_route(rep, :polynomial).status === :singular_coefficient        # (N16): h = 0
    @test _st4_route(rep, :projector).status === :singular_longitudinal_projection
    @test occursin("||P^2 - P||", _st4_route(rep, :projector).detail)
    # the mode itself is retained in the cluster report (design return table row 6)
    @test abs(Octopus._signed_z_area(_st4_val(cl.clusters[rep.longitudinal_cluster].modes)[1].vector)) <= 64eps()
    @test Octopus.is_determined(rep.labels)
    # isotropic graph: the kernel refuses an exactly zero area; a route with a formed isotropic graph is :graph_isotropic
    Diso = [1.0 0.0; 0.0 -1.0; 0.0 0.0; 0.0 0.0]
    @test 1 + dot(Diso[:, 1], Octopus._symplectic_form(4) * Diso[:, 2]) == 0
    @test_throws ArgumentError Octopus._graph_to_dispersion(Diso)
    Md = _st4_blockrot(0.73, 1.41, 0.73)
    r = Octopus._route_from_graph(:eigenplane, Md, Diso, 2cos(0.73); rho_M1=1e-15)
    @test r.status === :graph_isotropic && Octopus.is_determined(r.graph) && Octopus.is_determined(r.canonical_area)
    @test _st4_val(r.canonical_area) == 0 && !Octopus.is_determined(r.h) && r.h.reason === :graph_isotropic
    @test Octopus.is_determined(r.invariance_residual) && Octopus.is_determined(r.trace_residual)
    # a stalled iterate is judged by convergence before isotropy: the same isotropic graph with converged = false is
    # :not_invariant, not :graph_isotropic (M1; stage 9, U5-2-1)
    rs = Octopus._route_from_graph(:eigenplane, Md, Diso, 2cos(0.73); rho_M1=1e-15, converged=false)
    @test rs.status === :not_invariant && !rs.converged && occursin("stopped short", rs.detail) && _st4_val(rs.canonical_area) == 0
    # degeneracy rejection: the false graph [diag(1, -0.5); 0] solves the polynomial kernel but not (D14)
    Dfalse = [1.0 0.0; 0.0 -0.5; 0.0 0.0; 0.0 0.0]
    res = Octopus._route_residuals(Md, Dfalse, 2cos(0.73))
    @test abs(res.invariance.raw - 1.5 * sqrt(2) * sin(0.73)) <= 16eps()
    r = Octopus._route_from_graph(:polynomial, Md, Dfalse, 2cos(0.73); rho_M1=1e-15)
    @test r.status === :not_invariant && Octopus.is_determined(r.graph) && !Octopus.is_determined(r.zeta)
    # the direct kernel call carries no coefficient condition, so its amplification factor is 1.0: this is the exact kernel floor
    @test _st4_val(r.invariance_residual).normalized > Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * Octopus._kappa_route(Md, Dfalse, 1.0)
    # the pseudoinverse graph of the degenerate map is 0 with raw residual ||M_rl|| = 0 here; the design's 0.28293 belongs to the crab similarity
    cld = _st4_clusters(Md)
    @test cld.degeneracy_status === :degenerate
    repd = Octopus._dispersion_routes(Md, cld)
    c_long = cld.clusters[repd.longitudinal_cluster]
    @test c_long.classification === :definite && !c_long.resolved && length(c_long.half_members) == 2
    @test Octopus.is_ambiguous(repd.eta) && repd.eta.reason === :cluster_unresolved
    setref = Octopus._dispersion_ambiguity_set(c_long)
    @test all(getfield(repd.eta.set, n) == getfield(setref, n) for n in fieldnames(typeof(setref)))
    # against the construction, not the kernel (theory 13.6, the design probe's oracle): the degenerate x-z pair
    # u = a u_x + b u_z, |a|^2 + |b|^2 = 1, gives eta = (-Im(conj(b) a), -Re(conj(b) a), 0, 0), the disc of radius
    # |a||b| <= 1/2 in the (x, px) plane: center 0, shape (1/2)^2 I on x, px and 0 on y, py; multiplicity 2
    @test norm(repd.eta.set.center) <= 64eps() && norm(repd.eta.set.shape - Diagonal([0.25, 0.25, 0.0, 0.0])) <= 64eps()
    @test repd.eta.set.multiplicity == 2
    @test !Octopus.is_determined(repd.zeta) && repd.zeta.reason === :cluster_unresolved && repd.h.reason === :cluster_unresolved
    @test _st4_route(repd, :polynomial).status === :singular_coefficient && _st4_route(repd, :projector).status === :singular_coefficient
    @test _st4_route(repd, :eigenplane).status === :cluster_unresolved && _st4_route(repd, :newton).status === :cluster_unresolved
    @test _st4_route(repd, :fixed_point).status === :cluster_unresolved && repd.longitudinal == 0
    @test abs(_st4_val(repd.tau_s) - 2cos(0.73)) <= 16eps()
    # crab similarity k = 0.3 of the same degenerate map: the design's pseudoinverse residual 0.28293 is a documented number
    k = 0.3; Ck = Matrix(1.0I, 6, 6); Ck[2, 5] = -k; Ck[6, 1] = -k
    Mk = Md * Ck
    # M_rr = diag(R(0.73), R(1.41)) and M_ll = R(0.73) share a spectrum: the (D15) operator is singular (named)
    @test_throws ArgumentError Octopus._sylvester_initializer(Mk)
    @test Octopus._newton_route(Mk, 2cos(0.73); rho_M1=1e-15).status === :singular_coefficient
    @test Octopus._fixed_point_route(Mk, 2cos(0.73); rho_M1=1e-15).status === :singular_coefficient
    @test occursin("no initializer", Octopus._newton_route(Mk, 2cos(0.73); rho_M1=1e-15).detail)
    # the (I1) raw residual of the zero graph is ||M_rl||_F = k on Md C_k (the crab kick moves -k Md[1:4, 2] into column 5)
    @test abs(Octopus._graph_invariance_residual(Mk, zeros(4, 2)).raw - norm(Mk[1:4, 5:6])) <= 16eps()
    @test abs(norm(Mk[1:4, 5:6]) - k) <= 16eps()
    # the design's 0.28293 = sqrt(2) k sin 0.73 (theory 13.7) is the zero graph's raw residual on the crab SIMILARITY
    # C_k Md C_k^-1, whose degenerate pair keeps the same ambiguity set (C_k is symplectic and leaves u_z, u_x, so eta,
    # unchanged): the set center and shape of Md are pinned there too, and the algebraic routes stay :singular_coefficient
    Mks = Ck * Md / Ck
    @test abs(Octopus._graph_invariance_residual(Mks, zeros(4, 2)).raw - sqrt(2) * k * sin(0.73)) <= 64eps()
    clks = _st4_clusters(Mks); repks = Octopus._dispersion_routes(Mks, clks)
    @test clks.degeneracy_status === :degenerate && Octopus.is_ambiguous(repks.eta) && repks.eta.reason === :cluster_unresolved
    @test norm(repks.eta.set.center) <= 64eps() && norm(repks.eta.set.shape - Diagonal([0.25, 0.25, 0.0, 0.0])) <= 256eps()
    @test _st4_route(repks, :polynomial).status === :singular_coefficient && _st4_route(repks, :projector).status === :singular_coefficient
end
@testset "Dispersion routes: non-definite longitudinal clusters (E9): indefinite, unit-eigenvalue, hyperbolic" begin
    # Every route and the triple carry the longitudinal cluster's reason; the chain refuses. The default rule finds a
    # real-class synchrotron pair through the z-content the complex-class clusters leave (1 - sum kappa_z = h by (K12)),
    # so a betatron mode's graph is never published as the dispersion (review 2026-09-12: before the fix the shear and
    # the hyperbolic pair below selected a betatron mode with a UNIQUE triple). c: the hyperbolic-x triple <= 1.2 eps kappa.
    function e9_pins(M, reason, members)
        cl = _st4_clusters(M); rep = Octopus._dispersion_routes(M, cl)
        @test !rep.coasting.holds
        @test cl.clusters[rep.longitudinal_cluster].members == members && cl.clusters[rep.longitudinal_cluster].reason === reason
        @test rep.longitudinal == 0 && rep.labels.reason === reason
        for d in (rep.zeta, rep.eta, rep.h, rep.graph)
            @test !Octopus.is_determined(d) && d.reason === reason && occursin("longitudinal candidate cluster", d.detail)
        end
        @test all(r.status === reason for r in rep.routes) && isempty(rep.agreement)
        @test Octopus.is_determined(rep.tau_s)
        err = try; Octopus._canonical_separation(M, rep); nothing; catch e; e; end
        @test err isa ArgumentError && occursin(string(reason), err.msg) && occursin("primary route :eigenplane", err.msg)
        return (cl=cl, rep=rep)
    end
    # indefinite: diag(R(0.73), R(1.41), R(-0.73)) (the stage 3 builder): the x-z pair has opposite Krein signs
    e9_pins(_st3_indefinite_6d(), :indefinite_cluster, [1, 2, 5, 6])
    # unit eigenvalue with a NON-zero crab dispersion: not coasting (M[1:4, 5] = zeta (M_ll - 1) ... != 0), the shear pair
    zeta_u = [0.1, 0.0, 0.05, 0.0]; eta_u = [0.0, 0.3, 0.0, 0.0]; Mcu = _st4_mcal(zeta_u, eta_u)
    Mu = Mcu * _st4_block_diag(_st4_R(0.5), _st4_R(1.6), [1.0 0.7; 0.0 1.0]) * Octopus._symplectic_inverse(Mcu)
    ru = e9_pins(Mu, :unit_eigenvalue, [1, 6])
    @test ru.rep.coasting.margin > 1e6 && abs(_st4_val(ru.rep.tau_s) - 2) <= 64eps()
    # hyperbolic synchrotron pair conjugated by a random W: the two real eigenvalues are separate clusters; the first wins
    W = Octopus._manufactured_symplectic_map(MersenneTwister(_ST4_SEED + 5), 6; scale=0.12).M
    Mh = W * _st4_block_diag(_st4_R(0.5), _st4_R(1.6), [2.0 0.0; 0.0 0.5]) * Octopus._symplectic_inverse(W)
    rh = e9_pins(Mh, :unstable_spectrum, [1])
    @test count(c -> c.classification === :unstable, rh.cl.clusters) == 2
    @test abs(_st4_val(rh.rep.tau_s) - 2.5) <= 64eps()                          # rho + 1 / rho of the real pair
    # the explicit index still overrides: a betatron index on the hyperbolic map runs that mode's eigenplane (E9)
    idx3 = findfirst(c -> c.classification === :definite, rh.cl.clusters)
    ex = Octopus._dispersion_routes(Mh, rh.cl; longitudinal=rh.cl.clusters[idx3].members[1])
    @test ex.longitudinal_cluster == idx3 && Octopus.is_determined(ex.zeta) && _st4_route(ex, :eigenplane).status === :none
    @test _st4_route(ex, :projector).status === :unstable_spectrum              # three traces do not exist
    # a hyperbolic BETATRON plane with an elliptic synchrotron mode: the dispersion is that mode's eigenplane (unique),
    # the labels are :unstable_spectrum (no three resolved modes), the projector route needs three traces
    Mx = W * _st4_block_diag([2.0 0.0; 0.0 0.5], _st4_R(1.6), _st4_R(-0.8)) * Octopus._symplectic_inverse(W)
    clx = _st4_clusters(Mx); repx = Octopus._dispersion_routes(Mx, clx)
    Dx = W[1:4, 5:6] / W[5:6, 5:6]; hx = 1 / (1 + dot(Dx[:, 1], _st4_S4 * Dx[:, 2])); kx = max(1, norm(Mx)) * max(1, norm(Dx))^2
    @test clx.clusters[repx.longitudinal_cluster].classification === :definite && repx.labels.reason === :unstable_spectrum
    @test norm(_st4_val(repx.graph) - Dx) <= 64 * eps() * kx && abs(_st4_val(repx.h) - hx) <= 64 * eps() * kx
    for name in (:eigenplane, :polynomial, :newton, :fixed_point)
        @test _st4_route(repx, name).status === :none
    end
    @test _st4_route(repx, :projector).status === :unstable_spectrum
    sx = Octopus._canonical_separation(Mx, repx)                                # the separation holds; Mbar_beta carries the hyperbolic plane
    @test sx.status === :none && norm(sort(abs.(eigvals(sx.transverse_map))) - [0.5, 1.0, 1.0, 2.0], Inf) <= 64 * eps() * kx * cond(W)
    @test abs(tr(sx.transverse_map) - (2.5 + 2cos(1.6))) <= 64 * eps() * kx * cond(W)
end
@testset "Dispersion routes: the trial-011 crab map against its analytic eta_+" begin
    # c measured with kappa_d = max(1, ||M||) max(1, ||D||)^2 (cos 0.85 - cos(-0.75))^2 / d: eta <= 1202, agreement <= 4154
    c_eta = 4096.0; c_agree = 16384.0
    kc = _st3_crab_kc()                                                  # 0.1002018291014, asserted by the stage 3 pins
    prev_cond = 0.0
    for e in (1e-1, 1e-2, 1e-3, 1e-4, 1e-5, 1e-6)
        k = kc * (1 - e)
        M = _st3_crab_map(k)                                             # trial 011: diag(R(0.85), R(2.1), R(-0.75)) C_k
        @test Octopus._symplectic_defect(M).frobenius <= 16eps()
        cl = _st4_clusters(M)
        @test cl.degeneracy_status === :all_resolved
        rep = Octopus._dispersion_routes(M, cl)
        d = (cos(0.85) - cos(-0.75))^2 + k^2 * sin(0.85) * sin(-0.75)
        @test d > 0
        eta_plus = [0.0, -k * sin(-0.75), 0.0, 0.0] / (2sqrt(d))
        kappa_d = max(1, norm(M)) * max(1, norm(_st4_val(rep.graph)))^2 * (cos(0.85) - cos(-0.75))^2 / d
        # the (D12) sign agrees with the theory's eta_+ (recorded in report_A.md: no sign flip)
        @test norm(_st4_val(rep.eta) - eta_plus, Inf) <= c_eta * eps() * kappa_d
        @test _st4_val(rep.eta)[2] > 0 && abs(_st4_val(rep.eta)[1]) <= c_eta * eps() * kappa_d && abs(_st4_val(rep.eta)[3]) <= c_eta * eps() * kappa_d
        for name in (:eigenplane, :polynomial, :projector, :newton)
            @test _st4_route(rep, name).status === :none
        end
        @test all(max(a.zeta, a.eta, a.h) <= c_agree * eps() * kappa_d for a in rep.agreement)
        # near k_c the projector's trace separation shrinks: its condition grows monotonically
        pc = _st4_val(_st4_route(rep, :projector).coefficient_condition)
        @test pc > prev_cond
        prev_cond = pc
        @test _st4_val(rep.h) > 1
        # the fixed point stops contracting near k_c (ratio > 1) and says so
        fp = _st4_route(rep, :fixed_point)
        @test fp.status in (:none, :not_invariant) && occursin("contraction ratio", fp.detail)
    end
end
@testset "Dispersion routes: linear-map line versus matrix, and the DBA cell with RF and a thin crab cavity" begin
    # three linear-map elements around a Linear6DSpec rotation (digest DETAIL 3: the inverse shears first)
    rot = compile_runtime(Linear6DSpec(beta1=(1, 1, 1), dmu=(0.63, 1.74, -0.94)))
    zt = (0.3, -0.1, 0.1, 0.2); et = (0.2, 0.1, -0.1, 0.05)
    mz = compile_runtime(CrabDispersionSpec(zeta1=zt[1], zeta2=zt[2], zeta3=zt[3], zeta4=zt[4]))
    mzi = compile_runtime(CrabDispersionSpec(zeta1=-zt[1], zeta2=-zt[2], zeta3=-zt[3], zeta4=-zt[4]))
    me = compile_runtime(MomentumDispersionSpec(eta1=et[1], eta2=et[2], eta3=et[3], eta4=et[4]))
    mei = compile_runtime(MomentumDispersionSpec(eta1=-et[1], eta2=-et[2], eta3=-et[3], eta4=-et[4]))
    lin = one_turn_matrix((mzi, mei, rot, me, mz))
    @test lin.provenance.map_uncertainty == 0.0
    M = lin.matrix
    Mref = _st4_mcal(collect(zt), collect(et)) * _st4_blockrot(0.63, 1.74, -0.94) * Octopus._symplectic_inverse(_st4_mcal(collect(zt), collect(et)))
    @test norm(M - Mref) <= 64eps()
    h = 1 - dot(collect(zt), Octopus._symplectic_form(4) * collect(et))
    cl = _st4_clusters(M)
    idx = argmin(abs.(cl.eigenvalues .- exp(0.94im)))
    rep = Octopus._dispersion_routes(M, cl; longitudinal=idx)
    kappa = max(1, norm(M)) * max(1, norm(_st4_val(rep.graph)))^2
    @test norm(_st4_val(rep.zeta) - collect(zt), Inf) <= 64 * eps() * kappa           # measured 0.9 eps
    @test norm(_st4_val(rep.eta) - collect(et), Inf) <= 64 * eps() * kappa            # measured 0.8 eps
    @test abs(_st4_val(rep.h) - h) <= 64 * eps() * kappa
    @test all(r.status === :none for r in rep.routes)
    # here the synchrotron mode also carries the largest z-area (h = 0.94), so the default rule agrees
    @test Octopus._dispersion_routes(M, cl).longitudinal == idx
    # the same map as a matrix through Linear6DSpec(matrix=M) gives the same result to the bit
    M2 = one_turn_matrix((compile_runtime(Linear6DSpec(matrix=M)),)).matrix
    @test M2 == M
    rep2 = Octopus._dispersion_routes(M2, _st4_clusters(M2); longitudinal=idx)
    @test _st4_val(rep2.zeta) == _st4_val(rep.zeta) && _st4_val(rep2.eta) == _st4_val(rep.eta) && _st4_val(rep2.h) == _st4_val(rep.h)
    # DBA cell + RF + thin crab (benchmark 12.2-4 moved onto a cell with z slip: a FODO has M[5, 6] = 0 and its
    # longitudinal plane is parabolic with any RF; recorded in report_A.md)
    NST = 4; ORDER = 4
    bend = compile_runtime(SBendSpec(L=1.0, h=0.2, b0=0.2, nst=NST, integrator_order=ORDER))
    qf = compile_runtime(QuadrupoleSpec(L=0.35, kn=(0.0, 1.5), nst=NST, integrator_order=ORDER))
    qd = compile_runtime(QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=NST, integrator_order=ORDER))
    dr = compile_runtime(DriftSpec(L=0.6))
    dba = (qd, dr, bend, dr, qf, dr, bend, dr, qd)
    b0, g0 = reference_beta_gamma(3.0e9, PMASS_EV)
    rf = compile_runtime(ThinRFCavitySpec(400.0e6; strength=0.02, gamma0=g0))
    for k in (0.05, 0.3)
        crab = compile_runtime(ThinCrabCavitySpec{1}(400.0e6; strengthX=(-k,)))     # pitfall 9: the kernel's sign
        M = one_turn_matrix((dba..., rf, crab)).matrix
        @test abs(M[2, 5] - k) <= 16eps()                                              # the theory's +k convention
        # the stability witness is the 6D spectrum on the unit circle (measured max |abs(rho) - 1| = 0.68 and 0.23
        # eps ||M|| for the two k, both gate arms; c = 16), not the (z, pz) sub-block's trace: that trace is 2.02 and
        # 2.20 here (the sub-block is not the synchrotron mode's block in a coupled map) and the former `< 2 + 0.3`
        # was a bound widened to the data (2026-10-18 audit F-152/U29-1). The cell's z slip, the reason the DBA
        # replaced the FODO whose M[5, 6] is zero, is asserted as such.
        @test maximum(abs.(abs.(eigvals(M)) .- 1)) <= 16 * eps() * norm(M)
        @test abs(M[5, 6]) > 0.01                                                      # R56 = -0.0814: a cell with z slip
        @test Octopus._symplectic_defect(M).frobenius <= 16eps()
        cl = _st4_clusters(M)
        @test cl.degeneracy_status === :all_resolved
        rep = Octopus._dispersion_routes(M, cl)
        @test !rep.coasting.holds && rep.coasting.margin > 1e6
        @test all(r.status === :none for r in rep.routes)
        kappa = max(1, norm(M)) * max(1, norm(_st4_val(rep.graph)))^2
        @test all(max(a.zeta, a.eta, a.h) <= 64 * eps() * kappa for a in rep.agreement)        # measured <= 7.6
        z = _st4_val(rep.zeta)
        @test norm(z) > 0.01 && abs(z[3]) <= 1e-12 && abs(z[4]) <= 1e-12
        k == 0.3 && @test z[1] > 0                # zeta_x = +0.164 for k = 0.3 (recorded against the theory's +k)
        @test abs(_st4_val(rep.eta)[1] - 0.75) < 0.02                                        # the DBA's eta_x ~ 0.74-0.76
        @test Octopus.is_determined(rep.labels) && length(rep.tunes) == 3
    end
end
@testset "Dispersion routes: route selection, newton_max_iterations READ, rho_M1 READ, scaling (E13)" begin
    f = _st4_dense(3)
    cl = _st4_clusters(f.M)
    rep = Octopus._dispersion_routes(f.M, cl; routes=(:polynomial, :eigenplane))
    @test [r.route for r in rep.routes] == collect(Octopus.DISPERSION_ROUTES)
    for r in rep.routes
        if r.route in (:polynomial, :eigenplane)
            @test r.status === :none
        else
            @test r.status === :route_not_selected && !Octopus.is_determined(r.graph) && r.graph.reason === :route_not_selected
            @test r.zeta.reason === :route_not_selected && r.coefficient_condition.reason === :route_not_selected
        end
    end
    @test length(rep.agreement) == 1 && rep.agreement[1].first === :eigenplane && rep.agreement[1].second === :polynomial
    # a single route: no agreement entries
    @test isempty(Octopus._dispersion_routes(f.M, cl; routes=(:newton,)).agreement)
    # newton_max_iterations READ: the dense map needs 3 Newton steps from the Sylvester start (measured); cap it at 1
    full = _st4_route(Octopus._dispersion_routes(f.M, cl; routes=(:newton,)), :newton)
    @test full.status === :none && full.converged && full.iterations >= 2
    capped = _st4_route(Octopus._dispersion_routes(f.M, cl; routes=(:newton,), newton_max_iterations=1), :newton)
    @test capped.status === :not_invariant && !capped.converged && capped.iterations == 1
    @test Octopus.is_determined(capped.graph) && Octopus.is_determined(capped.invariance_residual)
    @test _st4_val(capped.invariance_residual).normalized > _st4_val(full.invariance_residual).normalized
    @test norm(_st4_val(capped.graph) - f.D) < 1e-3 && norm(_st4_val(capped.graph) - f.D) > 1e-9      # one step: quadratic, not exact
    @test occursin("iteration cap 1", capped.detail)
    # the fixed point has its own cap; capped at 1 it stops short and is :not_invariant with its graph reported: an
    # unconverged iterate is judged by its flag, not by the (I1) floor (M1, 2026-09-13; before the fix a stopped
    # iterate within the floor was :none). The whole rule is pinned in the M1 testset below.
    fp1 = _st4_route(Octopus._dispersion_routes(f.M, cl; routes=(:fixed_point,), fixed_point_max_iterations=1), :fixed_point)
    @test fp1.iterations == 1 && !fp1.converged && fp1.halvings == 0
    @test fp1.status === :not_invariant && Octopus.is_determined(fp1.graph) && occursin("converged = false", fp1.detail)
    # the halving rule (E7): from D0 = D_exact + 100 the full Newton step increases the residual; with halvings
    # (10 measured) the iteration still reaches the exact graph. Accepting a residual increase breaks this.
    far = Octopus._newton_route(f.M, _st4_val(rep.tau_s); rho_M1=cl.rho_M1, D0=f.D .+ 100.0, max_iterations=100)
    @test far.status === :none && far.converged && far.halvings >= 1 && far.halvings <= 2 * far.iterations
    @test norm(_st4_val(far.graph) - f.D) <= 1024 * eps() * max(1, norm(f.M)) * max(1, norm(f.D))^2
    # the halving CAP (_MAX_HALVINGS, PROVISIONAL): a step none of whose halved trials decreases the residual is a
    # stall (converged = false, :not_invariant with the last accepted graph reported). Measured on the far start over
    # the 200 dense maps: 162 stall at the cap (k = 50: iteration 3, exactly 40 halved trials), 38 converge.
    # `max_halvings` READ: with 0 halvings allowed k = 3 stalls at iteration 4 instead of converging at 14.
    f50 = _st4_dense(50); cl50 = _st4_clusters(f50.M); tau50 = _st4_val(Octopus._dispersion_routes(f50.M, cl50; routes=(:newton,)).tau_s)
    far50 = Octopus._newton_route(f50.M, tau50; rho_M1=cl50.rho_M1, D0=f50.D .+ 100.0, max_iterations=100)
    @test far50.status === :not_invariant && !far50.converged && far50.halvings == Octopus._MAX_HALVINGS
    @test Octopus.is_determined(far50.graph) && occursin("stalled", far50.detail) && occursin("within $(Octopus._MAX_HALVINGS) halvings", far50.detail)
    zero_h = Octopus._newton_route(f.M, _st4_val(rep.tau_s); rho_M1=cl.rho_M1, D0=f.D .+ 100.0, max_iterations=100, max_halvings=0)
    @test zero_h.status === :not_invariant && !zero_h.converged && zero_h.halvings == 0 && zero_h.iterations < far.iterations
    @test occursin("within 0 halvings", zero_h.detail)
    @test_throws ArgumentError Octopus._newton_route(f.M, _st4_val(rep.tau_s); rho_M1=cl.rho_M1, max_halvings=-1)
    @test Octopus._MAX_HALVINGS isa Int && Octopus._MAX_HALVINGS >= 1
    # a start that converges on another invariant plane is flagged (trace residual -1.38 = tau_k - tau_s)
    other = Octopus._newton_route(f.M, _st4_val(rep.tau_s); rho_M1=cl.rho_M1, D0=f.D .+ 3.0 * [1.0 -1; -1 1; 1 -1; -1 1], max_iterations=100)
    @test other.status === :not_invariant && other.converged && occursin("another branch", other.detail)
    @test abs(_st4_val(other.trace_residual)) > 0.5 && _st4_val(other.invariance_residual).normalized <= Octopus._ITERATION_STOP_MULTIPLIER * eps() * max(1, norm(f.M))
    # rho_M1 READ through the clusters: a declared rho_M0 = 1e-6 moves the coasting tolerance and the floors
    cl6 = _st4_clusters(f.M; rho_M0=1e-6)
    @test cl6.rho_M1 >= 1e-6 && cl.rho_M1 < 1e-12
    rep6 = Octopus._dispersion_routes(f.M, cl6)
    @test rep6.coasting.tolerance > 1e6 * rep.coasting.tolerance && rep6.coasting.margin < 1e-6 * rep.coasting.margin
    @test !rep6.coasting.holds
    r = Octopus._eigenplane_route(f.M, _st4_val(cl.clusters[rep.longitudinal_cluster].modes)[1].vector, _st4_val(rep.tau_s); rho_M1=0.5)
    @test r.status === :singular_longitudinal_projection                # the floor 64 * 0.5 swallows sigma_min(U_ls) ~ 1
    @test Octopus._polynomial_route(f.M, _st4_val(rep.tau_s); rho_M1=0.5).status === :singular_coefficient
    # scaling (E13): three reciprocal scalings, the back-transformation rows for D, zeta, eta, h; c measured <= 0.07
    f = _st4_dense(21)
    for fac in ((2.0, 0.5, 3.0), (0.1, 0.2, 5.0), (0.5, 4.0, 0.25))
        rec = Octopus._reciprocal_scaling(f.M, fac)
        Ms = Octopus._scale_map(rec, f.M)
        reps = Octopus._dispersion_routes(Ms, _st4_clusters(Ms))
        kappa = max(1, norm(Ms)) * max(1, norm(_st4_val(reps.graph)))^2 * maximum(fac)^2 / minimum(fac)^2
        @test norm(Octopus._unscale_graph(rec, _st4_val(reps.graph)) - f.D) <= 16 * eps() * kappa
        @test norm(Octopus._unscale_crab_dispersion(rec, _st4_val(reps.zeta)) - f.zeta) <= 16 * eps() * kappa
        @test norm(Octopus._unscale_momentum_dispersion(rec, _st4_val(reps.eta)) - f.eta) <= 16 * eps() * kappa
        @test abs(Octopus._unscale_longitudinal_factor(rec, _st4_val(reps.h)) - f.h) <= 16 * eps() * kappa
        # the coasting eta likewise
        fc = _st4_coasting(0.7); recc = Octopus._reciprocal_scaling(fc.M, fac); Mcs = Octopus._scale_map(recc, fc.M)
        cc = Octopus._coasting_structure(Mcs; rho_M1=_st4_clusters(Mcs).rho_M1)
        @test cc.holds
        @test norm(Octopus._unscale_momentum_dispersion(recc, _st4_val(cc.eta)) - fc.eta) <= 16 * eps() * max(1, norm(Mcs)) * _st4_val(cc.coefficient_condition) * maximum(fac)^2 / minimum(fac)^2
    end
end
@testset "Dispersion routes: an unconverged iterate is :not_invariant whatever the (I1) floor says (M1, 2026-09-13)" begin
    # M1 (the stage 6 record's carried item 1, fixed 2026-09-13 in form A2): `_route_from_graph` judged every FORMED
    # graph by the (I1) floor, then 256 eps max(1, ||M||_F) max(1, ||D||_F)^2, and read `converged` in the branch test
    # only. The residual it compares is the NORMALIZED (I1) residual (divided by the norms of its terms, so bounded by
    # a small constant for ANY graph) while that floor grew with ||D||_F^2: once ||D||_F was large the acceptance was
    # vacuous, and a fixed-point iterate that stopped short (a stall or the cap) with a garbage graph was reported
    # :none with Determined zeta, eta, h. The rule the Newton and `_MAX_HALVINGS` docstrings already promised: an
    # iterate with converged = false is :not_invariant regardless of the floor; graph, canonical_area,
    # invariance_residual and trace_residual are still reported, zeta, eta, h unavailable with reason :not_invariant.
    # All three forms below are RED on 180ce70 (the unfixed tree). The floor's kappa was re-derived 2026-09-14
    # (`_kappa_route`: bounded on garbage graphs, see the 1e8 D block of (i)); the flag rule stands because a stall can
    # sit inside a bounded floor too (the trial-011 crab stall at ratio 3.60 of eps kappa_route in both arms).
    # (i) the unit form: the EXACT graph of a dense map (its residual far inside the floor) passed with converged = false
    f = _st4_dense(0)
    cl = _st4_clusters(f.M)
    rep = Octopus._dispersion_routes(f.M, cl)
    tau = _st4_val(rep.tau_s)
    kappa = max(1, norm(f.M)) * max(1, norm(f.D))^2            # the forward-error kappa of the h bound below, not the (I1) floor
    r = Octopus._route_from_graph(:fixed_point, f.M, f.D, tau; rho_M1=cl.rho_M1, converged=false)
    @test r.status === :not_invariant && !r.converged
    @test Octopus.is_determined(r.graph) && Octopus.is_determined(r.canonical_area)
    @test Octopus.is_determined(r.invariance_residual) && Octopus.is_determined(r.trace_residual)
    @test !Octopus.is_determined(r.zeta) && r.zeta.reason === :not_invariant
    @test !Octopus.is_determined(r.eta) && !Octopus.is_determined(r.h) && r.h.reason === :not_invariant
    @test occursin("converged = false", r.detail)
    # the residual IS inside the floor: the status comes from the flag alone (the direct call has no coefficient
    # condition, so the kernel's amplification factor is 1.0 and this is its exact floor)
    @test _st4_val(r.invariance_residual).normalized <= Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * Octopus._kappa_route(f.M, f.D, 1.0)
    # the same call with converged = true (the direct routes' default) is :none: the direct routes are unchanged
    r_ok = Octopus._route_from_graph(:fixed_point, f.M, f.D, tau; rho_M1=cl.rho_M1, converged=true)
    @test r_ok.status === :none && r_ok.converged && Octopus.is_determined(r_ok.zeta) && Octopus.is_determined(r_ok.eta)
    @test abs(_st4_val(r_ok.h) - f.h) <= 1024 * eps() * kappa
    # the same flag on a garbage graph of large norm (1e8 D). Under the landed kappa max(1, ||M||_F) max(1, ||D||_F)^2
    # the floor here was ~1.4e2 against a normalized residual bounded by 3, so the floor alone accepted the garbage and
    # only the flag refused it. The re-derived kappa (`_kappa_route`, 2026-09-14) is BOUNDED on garbage graphs: its
    # bracket ||D||_F^2 / N(D) does not grow with the scale of D because the normalizer N >= ||D (M_lr D + M_ll)||_F is
    # of order ||D||_F^2 ||M_lr||_F for a large D, so the floor stays eps-scale (asserted below 1e-6) while the
    # residual of Dbig is O(1): converged = true is now :not_invariant from the floor, converged = false from the
    # flag; neither is :graph_isotropic (the canonical area is 1e16 times the exact graph's). This is the direct
    # kernel call in the regime M1 fixed; the census runs of (ii) reach it only through `analyze` (review 2026-09-14).
    Dbig = 1e8 .* f.D
    floor_big = Octopus._ROUTE_INVARIANCE_MULTIPLIER * eps() * Octopus._kappa_route(f.M, Dbig, 1.0)
    @test floor_big < 1e-6
    rb = Octopus._route_from_graph(:fixed_point, f.M, Dbig, tau; rho_M1=cl.rho_M1, converged=false)
    @test rb.status === :not_invariant && !rb.converged && !Octopus.is_determined(rb.h) && rb.h.reason === :not_invariant
    @test _st4_val(rb.invariance_residual).normalized > floor_big
    rbt = Octopus._route_from_graph(:fixed_point, f.M, Dbig, tau; rho_M1=cl.rho_M1, converged=true)
    @test rbt.status === :not_invariant && rbt.converged && Octopus.is_determined(rbt.graph) && !Octopus.is_determined(rbt.h)
    @test _st4_val(rbt.invariance_residual).normalized > floor_big && occursin("exceeds the floor", rbt.detail)
    # (ii) the census form (the stage 6 route census of 2026-09-13, recorded per map in the history's section
    # "2026-09-14: M1, an unconverged iterate is :not_invariant (fix(analysis) commit)", "The defect"; its re-run
    # after the fix, 0 of 400, in "The fingerprint before and after"): on the
    # contract's 200-map family (seed 20260911, the fixture builder's stream; the 4x4 count does not move the 6x6
    # draws) the fixed point stopped short on map 89 (both scalings), map 157 (both) and map 165 (scaling = :none):
    # converged = false after 3-4 iterations, normalized residual 1.0, ||zeta|| ~ 1e11, h ~ 1e-24, and the unfixed
    # tree reported them :none, pairing the garbage into dispersion.agreement (worst pair 7.4e20). The headline (the
    # primary route, :eigenplane) never carried it. The fix does not move the iteration, so the flags are the census's;
    # a run whose fixed point converges is checked for the headline only, and at least three of the six stay unconverged.
    c = TwissDispersionIdentityContract(dense_maps=200, dense_maps_4d=0)
    fx = Octopus._identity_contract_fixtures(c)
    n_unconverged = 0
    for name in ("F6a dense 6x6 map 89", "F6a dense 6x6 map 157", "F6a dense 6x6 map 165")
        i = findfirst(t -> t.name == name, fx)
        @test i !== nothing
        i === nothing && continue
        for scaling in (:auto, :none)
            rr = analyze(TwissDispersionAnalysis(strict=false, emittances=c.emittances, scaling=scaling), fx[i].input)
            @test rr.dispersion !== nothing
            rr.dispersion === nothing && continue
            fp = rr.dispersion.routes[findfirst(x -> x.route === :fixed_point, rr.dispersion.routes)]
            # the diagnostics row carries the flag (the :converged field, added with the fix) beside the status
            row = rr.diagnostics.routes[findfirst(x -> x.route === :fixed_point, rr.diagnostics.routes)]
            @test row.converged == fp.converged && row.status === fp.status
            if !fp.converged
                n_unconverged += 1
                @testset let name = name, scaling = scaling
                    @test fp.status === :not_invariant && Octopus.is_determined(fp.graph)
                    @test !Octopus.is_determined(fp.h) && fp.h.reason === :not_invariant
                    @test !Octopus.is_determined(fp.zeta) && !Octopus.is_determined(fp.eta)
                    @test !any(p -> p.first === :fixed_point || p.second === :fixed_point, rr.dispersion.agreement)
                    @test row.status === :not_invariant && row.converged == false
                end
            end
            # the headline is untouched either way
            @test rr.dispersion.primary === :eigenplane && Octopus.is_determined(rr.dispersion.eta) && Octopus.is_determined(rr.dispersion.h)
        end
    end
    @test n_unconverged >= 3       # the census: 5 of the 6 runs
    # (iii) the whole-family invariant (400 analyses): no route that did not converge is :none; the offenders are named
    offenders = String[]
    n_analyses = 0
    for t in fx
        startswith(t.name, "F6a") || continue
        for scaling in (:auto, :none)
            rr = analyze(TwissDispersionAnalysis(strict=false, emittances=c.emittances, scaling=scaling), t.input)
            rr.dispersion === nothing && continue
            n_analyses += 1
            for x in rr.dispersion.routes
                (!x.converged && x.status === :none) && push!(offenders, "$(t.name) scaling=$(scaling) $(x.route)")
            end
        end
    end
    @test n_analyses == 2 * c.dense_maps
    @testset let offenders = offenders
        @test isempty(offenders)
    end
end
@testset "Dispersion routes: argument errors, label ties, and the kernels' loud inputs" begin
    f = _st4_dense(3); cl = _st4_clusters(f.M); g = _st4_dense(4); clg = _st4_clusters(g.M)
    @test_throws ArgumentError Octopus._dispersion_routes(f.M[1:4, 1:4], cl)
    Mnan = copy(f.M); Mnan[2, 5] = NaN
    @test_throws ArgumentError Octopus._dispersion_routes(Mnan, cl)
    @test_throws ArgumentError Octopus._dispersion_routes(f.M, clg)                       # clusters of another matrix
    @test_throws ArgumentError Octopus._dispersion_routes(f.M, cl; routes=())
    @test_throws ArgumentError Octopus._dispersion_routes(f.M, cl; routes=(:eigenplane, :eigenplane))
    @test_throws ArgumentError Octopus._dispersion_routes(f.M, cl; routes=(:eigenplane, :spectral))
    @test_throws ArgumentError Octopus._dispersion_routes(f.M, cl; routes=[:eigenplane])   # not a tuple
    @test_throws ArgumentError Octopus._dispersion_routes(f.M, cl; longitudinal=0)
    @test_throws ArgumentError Octopus._dispersion_routes(f.M, cl; longitudinal=7)
    @test_throws ArgumentError Octopus._dispersion_routes(f.M, cl; newton_max_iterations=0)
    @test_throws ArgumentError Octopus._dispersion_routes(f.M, cl; fixed_point_max_iterations=0)
    err = try; Octopus._dispersion_routes(f.M, cl; routes=(:spectral,)); catch e; e; end
    @test occursin("DISPERSION_ROUTES", err.msg)
    # the explicit index may name either member of the conjugate pair; both select the same oriented mode
    idx = rep_idx = Octopus._dispersion_routes(f.M, cl).longitudinal
    @test Octopus._dispersion_routes(f.M, cl; longitudinal=cl.conjugate_partner[idx]).longitudinal == idx
    @test _st4_val(Octopus._dispersion_routes(f.M, cl; longitudinal=idx).labels).rule === :explicit
    # kernels
    @test_throws ArgumentError Octopus._coasting_structure(f.M[1:4, 1:4]; rho_M1=1e-15)
    @test_throws ArgumentError Octopus._coasting_structure(f.M; rho_M1=-1.0)
    @test_throws ArgumentError Octopus._eigenplane_route(f.M, ComplexF64[1, 0, 0, 0], 1.0; rho_M1=1e-15)
    @test_throws ArgumentError Octopus._eigenplane_route(f.M, zeros(ComplexF64, 6), 1.0; rho_M1=-1.0)
    @test Octopus._eigenplane_route(f.M, zeros(ComplexF64, 6), 1.0; rho_M1=1e-15).status === :singular_longitudinal_projection
    @test_throws ArgumentError Octopus._projector_route(f.M, [1.0, 2.0], 1; rho_M1=1e-15)
    @test_throws ArgumentError Octopus._projector_route(f.M, [1.0, 2.0, 0.5], 4; rho_M1=1e-15)
    @test_throws ArgumentError Octopus._newton_route(f.M, 1.0; rho_M1=1e-15, max_iterations=0)
    @test_throws ArgumentError Octopus._newton_route(f.M, 1.0; rho_M1=1e-15, D0=zeros(2, 4))
    @test_throws ArgumentError Octopus._fixed_point_route(f.M, 1.0; rho_M1=1e-15, D0=[NaN 0; 0 0; 0 0; 0 0])
    @test_throws ArgumentError Octopus._mode_labels_6d([ComplexF64[1, -im, 0, 0, 0, 0]], [0.5])
    @test_throws ArgumentError Octopus._unavailable_route(:spectral, :none, "")
    # a given D0 that already solves (D14): zero iterations, converged
    r = Octopus._newton_route(f.M, _st4_val(Octopus._dispersion_routes(f.M, cl).tau_s); rho_M1=cl.rho_M1, D0=f.D)
    @test r.iterations == 0 && r.converged && r.status === :none && occursin("given D0", r.detail)
    # label ties: the 45-degree roll of two equal-tune betatron modes shares the x-area exactly
    u1 = ComplexF64[1, -im, 0, 0, 0, 0]; u2 = ComplexF64[0, 0, 1, -im, 0, 0]; u3 = ComplexF64[0, 0, 0, 0, 1, -im]
    v1 = (u1 + u2) / sqrt(2); v2 = (u1 - u2) / sqrt(2)
    lb = Octopus._mode_labels_6d([v1, v2, u3], [0.73, 0.73, 5.4])
    @test lb.tie && lb.transverse_margin == 0 && lb.longitudinal == 3 && lb.transverse == (1, 2)   # the given order is kept
    @test lb.signed_areas == [0.5 0.5 0; 0.5 0.5 0; 0 0 1] || norm(lb.signed_areas - [0.5 0.5 0; 0.5 0.5 0; 0 0 1]) <= 4eps()
    @test lb.row_sums == ones(3) || norm(lb.row_sums - ones(3)) <= 4eps()
    lb = Octopus._mode_labels_6d([u2, u1, u3], [1.41, 0.73, 5.4])
    @test !lb.tie && lb.transverse == (2, 1) && lb.longitudinal == 3 && lb.rule === :max_signed_z_area
    @test lb.longitudinal_margin == 1.0 && lb.transverse_margin == 1.0 && lb.tie_tolerance == Octopus._LABEL_TIE_MULTIPLIER * eps()
    lb = Octopus._mode_labels_6d([u2, u1, u3], [1.41, 0.73, 5.4]; longitudinal=1)
    @test lb.rule === :explicit && lb.longitudinal == 1 && lb.longitudinal_margin == -1.0 && lb.transverse == (2, 3)
    # an explicit selection with a negative z-area margin is not a tie: the transverse order follows the x-areas (stage 9, U5-1-2)
    lb = Octopus._mode_labels_6d([u2, u3, u1], [1.41, 5.4, 0.73]; longitudinal=1)
    @test lb.rule === :explicit && !lb.tie && lb.longitudinal_margin == -1.0 && lb.transverse_margin == 1.0 && lb.transverse == (3, 2)
    lb = Octopus._mode_labels_6d([u1, u1, u3], [0.73, 0.73, 5.4]; longitudinal=3)     # a transverse tie still keeps the given order
    @test lb.tie && lb.transverse_margin == 0 && lb.transverse == (1, 2) && lb.longitudinal_margin == 1.0
    # a longitudinal tie: two modes with equal z-area (a 45-degree y-z roll)
    w2 = (u2 + u3) / sqrt(2); w3 = (u2 - u3) / sqrt(2)
    lb = Octopus._mode_labels_6d([u1, w2, w3], [0.73, 1.41, 5.4])
    @test lb.tie && lb.longitudinal_margin <= lb.tie_tolerance && lb.longitudinal == 2       # the first of the tied rows
    # the signed area is used, never |kappa| (pitfall 8): a mode with negative z-area loses to zero
    lb = Octopus._mode_labels_6d([u1, u2, conj(u3)], [0.73, 1.41, 5.4])
    @test lb.signed_areas[3, 3] == -1.0 && lb.longitudinal != 3
end
@testset "Dispersion routes: a coasting map refuses a bad longitudinal index before its early return (F-178)" begin
    # The coasting branch returned a normal report (longitudinal = 0) for longitudinal = 99, 0, -3, 7, although the
    # docstring promises an ArgumentError for a bad `longitudinal`: the range check lived in `_longitudinal_candidate`,
    # which the branch never reached (2026-10-18 audit, F-178). The index is checked before the coasting test now; a
    # VALID index on a coasting map stays accepted and unused (the public option is declared inactive there).
    fc = _st4_coasting(0.7); clc = _st4_clusters(fc.M)
    @test Octopus._coasting_structure(fc.M; rho_M1=clc.rho_M1).holds
    n = length(clc.eigenvalues)
    for bad in (99, 0, -3, n + 1)
        err = try; Octopus._dispersion_routes(fc.M, clc; longitudinal=bad); nothing; catch e; e; end
        @test err isa ArgumentError && occursin("longitudinal = $(bad)", err.msg) && occursin("1:$(n)", err.msg)
    end
    # the dense control: the same ArgumentError, the same text, on the bunched path
    fd = _st4_dense(3); cld = _st4_clusters(fd.M)
    errd = try; Octopus._dispersion_routes(fd.M, cld; longitudinal=99); nothing; catch e; e; end
    @test errd isa ArgumentError && occursin("longitudinal = 99", errd.msg) && occursin("1:$(length(cld.eigenvalues))", errd.msg)
    # a valid index on a coasting map: accepted, not used; the report equals the index-free one
    rep0 = Octopus._dispersion_routes(fc.M, clc)
    for idx in 1:n
        rep = Octopus._dispersion_routes(fc.M, clc; longitudinal=idx)
        @test rep.coasting.holds && rep.longitudinal == 0 && rep.longitudinal_cluster == 0 && isempty(rep.executed)
        @test all(r -> r.status === :coasting_structure, rep.routes) && !Octopus.is_determined(rep.labels)
        @test Octopus.determined_value(rep.eta) == Octopus.determined_value(rep0.eta) && Octopus.determined_value(rep.h) == 1.0
    end
    # through `analyze` the declared-inactive option on a coasting map is accepted as before (the effectiveness
    # contract's exemption (:coasting, :longitudinal_mode)) and the report says so
    r = analyze(TwissDispersionAnalysis(longitudinal_mode=3, strict=false), fc.M)
    @test r.coasting !== nothing && r.coasting.holds && r.dispersion.longitudinal == 0
    @test r.configuration[findfirst(e -> e.name === :longitudinal_mode, r.configuration)].status === :inactive_dependency
end
@testset "Canonical separation: (D3) block form, (K2) inverse and (K1) for every h" begin
    rng = MersenneTwister(_ST4_SEED)
    for trial in 1:40
        zeta = randn(rng, 4); eta = randn(rng, 4)
        t = Octopus._dispersion_transformation(zeta, eta)
        h = t.h
        @test h == 1 - dot(zeta, _st4_S4 * eta)
        # the displayed block form of (D3)
        B = zeros(6, 6)
        B[1:4, 1:4] .= I(4) + zeta * transpose(transpose(_st4_S4) * eta)
        B[1:4, 5] .= zeta; B[1:4, 6] .= eta
        B[5, 1:4] .= transpose(_st4_S4) * eta; B[5, 5] = 1.0
        B[6, 1:4] .= -(transpose(_st4_S4) * zeta); B[6, 6] = h
        @test norm(t.M_cal - B) <= 4 * eps() * max(1.0, norm(B))
        # the factor order: M_zeta M_eta, never the reverse (the reverse differs when zeta' S_4 eta != 0)
        f = Octopus._dispersion_factors(zeta, eta)
        @test t.M_cal == f.M_zeta * f.M_eta
        # (K2)
        Mi = Octopus._dispersion_transformation_inverse(zeta, eta, h)
        @test norm(t.M_cal * Mi - I) <= 16 * eps() * norm(t.M_cal) * norm(Mi)
        @test norm(Mi * t.M_cal - I) <= 16 * eps() * norm(t.M_cal) * norm(Mi)
        # (K1) for whatever sign h took
        @test norm(transpose(t.M_cal) * _st4_S6 * t.M_cal - _st4_S6) <= 16 * eps() * norm(t.M_cal)^2
    end
    # (K1) and (K2) on the prescribed-h family, negative h included
    for h in _st4_prescribed_h
        p = _st4_prescribed(h)
        Mi = Octopus._dispersion_transformation_inverse(p.zeta, p.eta, h)
        @test norm(transpose(p.M_cal) * _st4_S6 * p.M_cal - _st4_S6) <= 16 * eps() * norm(p.M_cal)^2
        @test norm(p.M_cal * Mi - I) <= 16 * eps() * norm(p.M_cal) * norm(Mi)
        @test abs(p.M_cal[6, 6] - h) <= 4 * eps() * max(1.0, abs(h))     # the product (D3) forms h in roundoff
    end
    @test_throws ArgumentError Octopus._dispersion_factors([1.0, 0, 0], [0.0, 0, 0, 0])
end
@testset "Canonical separation: dense maps (K4), (K5), (K7), (K8), raw defect" begin
    worst_off = 0.0; worst_k7 = 0.0; worst_k8 = 0.0
    for k in 0:199
        f = _st4_dense(k)
        sep = Octopus._canonical_separation(f.M, f.zeta, f.eta, f.h)
        ks = _st4_kappa_sep(sep, f.M)
        @test sep.status === :none
        @test sep.off_diagonal_residual <= 64 * eps() * ks
        worst_off = max(worst_off, sep.off_diagonal_residual / (eps() * ks))
        @test sep.inverse_residual <= 16 * eps() * norm(sep.transformation) * norm(sep.inverse)
        @test sep.symplecticity <= 16 * eps() * norm(sep.transformation)^2
        @test sep.transverse_symplecticity <= 64 * eps() * norm(sep.transverse_map)^2
        @test sep.longitudinal_symplecticity <= 64 * eps() * norm(sep.longitudinal_map)^2
        @test is_determined(sep.k7_difference)
        @test sep.k7_difference.value <= 256 * eps() * ks * max(1.0, 1 / abs(f.h))
        worst_k7 = max(worst_k7, sep.k7_difference.value / (eps() * ks * max(1.0, 1 / abs(f.h))))
        @test sep.k8_residual <= 64 * eps() * max(1.0, norm(f.M))^2
        worst_k8 = max(worst_k8, sep.k8_residual / (eps() * max(1.0, norm(f.M))^2))
        # the raw transverse defect equals the symplectic defect of M_rr (K8)
        Mrr = f.M[1:4, 1:4]
        @test abs(sep.raw_transverse_defect - norm(transpose(Mrr) * _st4_S4 * Mrr - _st4_S4)) <= 64 * eps() * max(1.0, norm(f.M))^2
        # the barred blocks are exactly the blocks of `separated`
        @test sep.transverse_map == sep.separated[1:4, 1:4]
        @test sep.longitudinal_map == sep.separated[5:6, 5:6]
        @test sep.triple_consistency <= 8 * eps() * max(1.0, norm(f.zeta) * norm(f.eta))
        # the longitudinal block carries the prescribed synchrotron tune
        @test abs(tr(sep.longitudinal_map) - 2cos(f.mus[3])) <= 64 * eps() * ks
    end
    @info "dense separation multipliers (worst over 200): off/(eps kappa_sep)=$(worst_off) k7=$(worst_k7) k8=$(worst_k8)"
end
@testset "Canonical separation: prescribed-h maps, (K8) on every symplectic map, h = 0" begin
    for h in _st4_prescribed_h
        p = _st4_prescribed(h)
        sep = Octopus._canonical_separation(p.M, p.zeta, p.eta, h)
        ks = _st4_kappa_sep(sep, p.M)
        @test sep.status === :none
        @test sep.h == h && sep.zeta == p.zeta && sep.eta == p.eta
        @test sep.symplecticity <= 16 * eps() * norm(sep.transformation)^2       # (K1) for negative h too
        @test sep.off_diagonal_residual <= 64 * eps() * ks
        @test sep.transverse_symplecticity <= 64 * eps() * norm(sep.transverse_map)^2
        @test sep.longitudinal_symplecticity <= 64 * eps() * norm(sep.longitudinal_map)^2
        @test is_determined(sep.k7_difference)
        @test sep.k7_difference.value <= 256 * eps() * ks * max(1.0, 1 / abs(h))
        # the barred blocks are the prescribed rotations (the construction is block diagonal in barred coordinates)
        @test norm(sep.transverse_map - _st4_bd(_st4_R(p.mus[1]), _st4_R(p.mus[2]))) <= 64 * eps() * ks
        @test norm(sep.longitudinal_map - _st4_R(p.mus[3])) <= 64 * eps() * ks
        # h = 1 is the control where zeta' S_4 eta = 0
        h == 1 && @test dot(p.zeta, _st4_S4 * p.eta) == 0
    end
    # (K8) is an identity of every symplectic 6D map, not only the separated ones
    rng = MersenneTwister(_ST4_SEED + 7)
    for k in 1:200
        M = Octopus._manufactured_symplectic_map(rng, 6; scale=0.3).M
        Mrr = M[1:4, 1:4]; Mlr = M[5:6, 1:4]
        @test norm(transpose(Mrr) * _st4_S4 * Mrr + transpose(Mlr) * _st4_S2 * Mlr - _st4_S4) <= 64 * eps() * max(1.0, norm(M))^2
    end
    # h = 0: the separation still exists ((K1)-(K5) need no h != 0), (K7) is unavailable
    zeta = [1.0, 0, 0, 0]; eta = [0.0, 1, 0, 0]
    t = Octopus._dispersion_transformation(zeta, eta)
    @test t.h == 0
    M0 = t.M_cal * _st4_bd(_st4_R(0.7), _st4_R(0.31), _st4_R(0.05)) * Octopus._dispersion_transformation_inverse(zeta, eta, 0.0)
    sep0 = Octopus._canonical_separation(M0, zeta, eta, 0.0)
    @test sep0.status === :none
    @test sep0.k7_difference.status === :unavailable && sep0.k7_difference.reason === :singular_longitudinal_projection
    @test sep0.symplecticity <= 16 * eps() * norm(sep0.transformation)^2
end
@testset "Canonical separation: 4D pipeline on Mbar_beta and the longitudinal normalizer" begin
    for k in (0, 50, 100, 150, 199)
        f = _st4_dense(k)
        sep = Octopus._canonical_separation(f.M, f.zeta, f.eta, f.h)
        rho_bar = _st4_rho0(sep.transverse_map; rho1=_st4_rho0(f.M))
        e4 = Octopus._eigenmodes_4d(sep.transverse_map; rho_M0=rho_bar)
        @test is_determined(e4.frame)
        fr = Octopus.determined_value(e4.frame)
        ks = _st4_kappa_sep(sep, f.M)
        @test abs(fr.tunes[1] - _st4_wrap(f.mus[1])) <= 256 * eps() * ks
        @test abs(fr.tunes[2] - _st4_wrap(f.mus[2])) <= 256 * eps() * ks
        # rho_M0_bar READ: a large 6D user uncertainty propagates into the barred block's scale
        @test _st4_rho0(sep.transverse_map; rho1=1e-3) > rho_bar
        ln = Octopus._longitudinal_normalizer(sep.longitudinal_map)
        @test is_determined(ln)
        l = ln.value
        @test abs(l.tune - _st4_wrap(f.mus[3])) <= 256 * eps() * ks
        @test l.beta > 0 && abs(l.beta * l.gamma - l.alpha^2 - 1) <= 64 * eps() * max(1.0, l.beta * l.gamma)
        @test l.reconstruction <= 64 * eps()
        B = l.normalizer
        @test norm(B \ sep.longitudinal_map * B - _st4_R(l.tune)) <= 256 * eps() * max(1.0, norm(B) * norm(inv(B)))
        @test norm(transpose(B) * _st4_S2 * B - _st4_S2) <= 16 * eps() * norm(B)^2
    end
    # :unit_eigenvalue on a shear and on a hyperbolic block; the multiplier is READ
    sh = Octopus._longitudinal_normalizer([1.0 0.3; 0.0 1.0])
    @test sh.status === :unavailable && sh.reason === :unit_eigenvalue
    hy = Octopus._longitudinal_normalizer([2.0 0.0; 0.0 0.5])
    @test hy.status === :unavailable && hy.reason === :unit_eigenvalue
    near = _st4_R(1e-7)                       # tr = 2 - 1e-14, inside the 64 eps band
    @test Octopus._longitudinal_normalizer(near).reason === :unit_eigenvalue
    @test is_determined(Octopus._longitudinal_normalizer(near; multiplier=0.0))
    for mu in (1e-6, -1e-6, pi-1e-6, 0.005185214318267682)
        t = determined_value(Octopus._longitudinal_normalizer(_st4_R(mu)))
        @test abs(t.beta-1) < 1e-12 && abs(t.gamma-1) < 1e-12
        @test abs(cis(t.tune)-cis(mu)) < 1e-12
    end
    @test_throws ArgumentError Octopus._longitudinal_normalizer(zeros(3, 3))
    @test_throws ArgumentError Octopus._longitudinal_normalizer([1.0 0.3; 0.0 1.0]; multiplier=-1.0)
end
@testset "Canonical separation: (K9) U_6 symplectic, reconstructs the rotations, equals W up to phase" begin
    worst_sym = 0.0; worst_rec = 0.0; worst_g = 0.0
    for k in 0:9:199
        f = _st4_dense(k)
        c = _st4_chain(f.M, f.zeta, f.eta, f.h)
        o = c.optics
        kU = max(1.0, norm(o.normalizer))^2
        @test o.symplecticity <= 64 * eps() * kU
        @test o.reconstruction.normalized <= 64 * eps() * max(1.0, norm(f.M))
        worst_sym = max(worst_sym, o.symplecticity / (eps() * kU))
        worst_rec = max(worst_rec, o.reconstruction.normalized / (eps() * max(1.0, norm(f.M))))
        # U_6 = M_cal diag(Ubar_beta, Ubar_s) to the bit (it is how it was built)
        @test o.normalizer == c.sep.transformation * _st4_bd(c.frame.normalizer, c.lon.normalizer)
        # U_6^-1 M U_6 is the block rotation
        Rot = _st4_bd(_st4_R(o.tunes[1]), _st4_R(o.tunes[2]), _st4_R(o.tunes[3]))
        @test norm(o.normalizer \ f.M * o.normalizer - Rot) <= 256 * eps() * max(1.0, norm(f.M)) * kU
        @test all(abs.(collect(o.tunes) .- _st4_wrap.(collect(f.mus))) .<= 256 * eps() * _st4_kappa_sep(c.sep, f.M))
        # the vectors are (E6) inverted and (E3)-normalized
        for j in 1:3
            u = o.vectors[j]
            @test u == ComplexF64.(o.normalizer[:, 2j-1]) .- im .* o.normalizer[:, 2j]
            @test abs(dot(u, _st4_S6 * u) + 2im) <= 64 * eps() * norm(u)^2       # (E3) u^dagger S u = -2i
            # G_j and P_j equal W's mode pair up to the within-mode phase
            Wj = f.W[:, 2j-1:2j]
            wj = ComplexF64.(Wj[:, 1]) .- im .* Wj[:, 2]
            @test norm(o.covariances[j] - Wj * transpose(Wj)) <= 64 * eps() * max(1.0, norm(f.W))^2
            @test norm(o.projectors[j] + imag(wj * wj') * _st4_S6) <= 64 * eps() * max(1.0, norm(f.W))^2
            worst_g = max(worst_g, norm(o.covariances[j] - Wj * transpose(Wj)) / (eps() * max(1.0, norm(f.W))^2))
        end
        # the three projectors resolve the identity and commute with M
        @test norm(sum(o.projectors) - I) <= 64 * eps() * kU
        @test all(norm(f.M * P - P * f.M) <= 64 * eps() * max(1.0, norm(f.M)) * kU for P in o.projectors)
    end
    @info "U_6 multipliers: symplecticity=$(worst_sym) reconstruction=$(worst_rec) G_j vs W=$(worst_g)"
    # argument errors
    f = _st4_dense(3); sep = Octopus._canonical_separation(f.M, f.zeta, f.eta, f.h)
    @test_throws ArgumentError Octopus._full_normalizer_6d(sep, zeros(3, 3), Matrix(1.0I, 2, 2), (0.1, 0.2, 0.3))
    @test_throws ArgumentError Octopus._full_normalizer_6d(sep, Matrix(1.0I, 4, 4), zeros(3, 3), (0.1, 0.2, 0.3))
    @test_throws ArgumentError Octopus._full_normalizer_6d(sep, Matrix(1.0I, 4, 4), Matrix(1.0I, 2, 2), (0.1, NaN, 0.3))
end
@testset "Canonical separation: the (K12) 3x3 array, (M5) and (K13)" begin
    worst_sum = 0.0; worst_ksz = 0.0; worst_m5 = 0.0; worst_k13 = 0.0
    fixtures = vcat([_st4_dense(k) for k in 0:19:199], [(M=p.M, zeta=p.zeta, eta=p.eta, h=p.h) for p in _st4_prescribed.(_st4_prescribed_h)])
    for f in fixtures
        c = _st4_chain(f.M, f.zeta, f.eta, f.h)
        o = c.optics
        kU = max(1.0, norm(o.normalizer))^2
        @test size(o.beta) == (3, 3) && size(o.signed_areas) == (3, 3)
        @test all(abs.(o.row_sums .- 1) .<= 64 * eps() * kU)
        @test all(abs.(o.column_sums .- 1) .<= 64 * eps() * kU)
        @test o.row_sums == vec(sum(o.signed_areas; dims=2)) && o.column_sums == vec(sum(o.signed_areas; dims=1))
        @test abs(o.kappa_sz_minus_h) <= 64 * eps() * kU                     # kappa_sz = h
        @test o.kappa_sz_minus_h == o.signed_areas[3, 3] - f.h
        @test all(o.beta .>= 0) && all(o.gamma .>= 0)
        @test o.m5_residual <= 64 * eps() * kU^2
        @test o.k13_residual <= 256 * eps() * max(1.0, norm(f.M)) * kU
        worst_sum = max(worst_sum, maximum(abs.(vcat(o.row_sums, o.column_sums) .- 1)) / (eps() * kU))
        worst_ksz = max(worst_ksz, abs(o.kappa_sz_minus_h) / (eps() * kU))
        worst_m5 = max(worst_m5, o.m5_residual / (eps() * kU^2))
        worst_k13 = max(worst_k13, o.k13_residual / (eps() * max(1.0, norm(f.M)) * kU))
        # the array is read from the vectors, not from a formula with |.|: a negative area must survive
        @test all(o.signed_areas[j, a] == -imag(conj(o.vectors[j][2a-1]) * o.vectors[j][2a]) for j in 1:3, a in 1:3)
        @test all(o.beta[j, a] == abs2(o.vectors[j][2a-1]) for j in 1:3, a in 1:3)
    end
    # a prescribed-h map with h = 2 forces a negative area somewhere (row sums one, kappa_sz = 2)
    c2 = _st4_chain(_st4_prescribed(2.0).M, [1.0, 0.2, 0.1, 0.0], [0.0, -1.0, 0.0, 0.0], 2.0)
    @test c2.optics.signed_areas[3, 3] > 1 && minimum(c2.optics.signed_areas) < 0
    @info "(K12)/(K13) multipliers: sums=$(worst_sum) kappa_sz-h=$(worst_ksz) m5=$(worst_m5) k13=$(worst_k13)"
end
@testset "Canonical separation: matched covariance (K10), (K12), (K14), bunch length" begin
    worst_clos = 0.0; worst_k14 = 0.0
    for k in 0:13:199
        f = _st4_dense(k)
        emit = (1e-9, 2e-9, 3e-6)
        c = _st4_chain(f.M, f.zeta, f.eta, f.h; emittances=emit)
        cv = c.cov; o = c.optics
        kS = max(1.0, norm(f.M))^2 * norm(cv.sigma)
        @test cv.emittances == emit
        @test cv.closure_residual <= 64 * eps() * kS                                  # M Sigma M' = Sigma
        @test cv.decomposition_residual <= 64 * eps() * norm(cv.sigma)                # sum eps_j G_j = Sigma
        @test cv.symmetry_residual <= 16 * eps() * norm(cv.sigma)
        @test cv.min_eigenvalue >= -64 * eps() * norm(cv.sigma)                        # PSD
        @test cv.min_eigenvalue > 0
        @test abs(cv.bunch_length_squared - cv.sigma[5, 5]) <= 64 * eps() * norm(cv.sigma)
        @test cv.bunch_length_squared == sum(emit[j] * o.covariances[j][5, 5] for j in 1:3)
        @test cv.k14_residual <= 64 * eps() * max(1.0, norm(o.normalizer))^2 * max(1.0, norm(f.eta))^2
        worst_clos = max(worst_clos, cv.closure_residual / (eps() * kS))
        worst_k14 = max(worst_k14, cv.k14_residual / (eps() * max(1.0, norm(o.normalizer))^2 * max(1.0, norm(f.eta))^2))
        # (K14) written out: (G_j)_zz = eta' S_4 Gbar_j S_4' eta for j = 1, 2
        for j in 1:2
            w = transpose(_st4_S4) * f.eta
            @test abs(o.covariances[j][5, 5] - dot(w, c.frame.covariances[j] * w)) <= 64 * eps() * max(1.0, norm(o.normalizer))^2 * max(1.0, norm(f.eta))^2
        end
        # the sigma is built from all three emittances: dropping eps_s changes sigma_z^2
        c0 = _st4_chain(f.M, f.zeta, f.eta, f.h; emittances=(1e-9, 2e-9, 0.0))
        @test c0.cov.bunch_length_squared < cv.bunch_length_squared
        @test c0.cov.min_eigenvalue >= -64 * eps() * norm(cv.sigma)                  # PSD with a zero emittance
        # equal emittances: Sigma = eps U_6 U_6'
        ce = _st4_chain(f.M, f.zeta, f.eta, f.h; emittances=(2e-9, 2e-9, 2e-9))
        @test norm(ce.cov.sigma - 2e-9 .* o.normalizer * transpose(o.normalizer)) <= 64 * eps() * norm(ce.cov.sigma)
    end
    @info "covariance multipliers: closure=$(worst_clos) k14=$(worst_k14)"
    # argument errors on emittances and shapes
    f = _st4_dense(1); c = _st4_chain(f.M, f.zeta, f.eta, f.h)
    @test_throws ArgumentError Octopus._matched_covariance_6d(f.M, c.optics, (1e-9, 2e-9), c.frame.covariances, f.eta)
    @test_throws ArgumentError Octopus._matched_covariance_6d(f.M, c.optics, (1e-9, -2e-9, 3e-6), c.frame.covariances, f.eta)
    @test_throws ArgumentError Octopus._matched_covariance_6d(f.M, c.optics, (1e-9, NaN, 3e-6), c.frame.covariances, f.eta)
    @test_throws ArgumentError Octopus._matched_covariance_6d(f.M, c.optics, (1e-9, Inf, 3e-6), c.frame.covariances, f.eta)
    @test_throws ArgumentError Octopus._matched_covariance_6d(f.M, c.optics, [1e-9, 2e-9, 3e-6], c.frame.covariances, f.eta)
    @test_throws ArgumentError Octopus._matched_covariance_6d(f.M, c.optics, (1e-9, 2e-9, 3e-6), c.frame.covariances, f.eta[1:3])
    @test_throws ArgumentError Octopus._matched_covariance_6d(f.M[1:4, 1:4], c.optics, (1e-9, 2e-9, 3e-6), c.frame.covariances, f.eta)
end
@testset "Canonical separation: Ohmi factorization (O2)-(O5), h < 0 and h = 0" begin
    worst = zeros(5)
    fixtures = vcat([_st4_dense(k) for k in 0:17:199], [(M=p.M, zeta=p.zeta, eta=p.eta, h=p.h) for p in _st4_prescribed.((0.05, 0.5, 1.0, 2.0))])
    for f in fixtures
        @test f.h > 0
        sep = Octopus._canonical_separation(f.M, f.zeta, f.eta, f.h)
        D = hcat(f.zeta, f.eta ./ f.h)
        oh = Octopus._ohmi_factorization(f.M, f.zeta, f.eta, f.h, sep.transformation, D)
        @test is_determined(oh)
        o = oh.value
        kO = max(1.0, norm(o.transformation))^2
        @test o.inverse_residual <= 64 * eps() * kO
        @test o.symplecticity <= 64 * eps() * kO
        @test o.separated_off_diagonal <= 256 * eps() * max(1.0, norm(f.M)) * kO
        @test o.chart_change_off_diagonal <= 64 * eps() * kO * max(1.0, norm(sep.transformation))
        @test o.chart_change_block_symplecticity <= 64 * eps() * norm(o.chart_change)^2
        @test o.graph_difference == 0                                                    # (O4) against the exact graph
        worst .= max.(worst, [o.inverse_residual / (eps() * kO), o.symplecticity / (eps() * kO),
                              o.separated_off_diagonal / (eps() * max(1.0, norm(f.M)) * kO),
                              o.chart_change_off_diagonal / (eps() * kO * max(1.0, norm(sep.transformation))),
                              o.chart_change_block_symplecticity / (eps() * norm(o.chart_change)^2)])
        # (O2) displayed entries: the longitudinal block is sqrt(h) I_2, the crab column sqrt(h) zeta, the eta column eta / sqrt(h)
        r = sqrt(f.h)
        @test o.transformation[5:6, 5:6] == r * Matrix(1.0I, 2, 2)
        @test o.transformation[1:4, 5] == r .* f.zeta && o.transformation[1:4, 6] == f.eta ./ r
        @test o.inverse[1:4, 5] == -r .* f.zeta && o.inverse[1:4, 1:4] == o.transformation[1:4, 1:4]
        # (O5) displayed blocks
        C = o.chart_change
        @test norm(C[5:6, 5:6] - Diagonal([1 / r, r])) <= 16 * eps() * max(1.0, 1 / r, r)
        zS = transpose(_st4_S4) * f.zeta; eS = transpose(_st4_S4) * f.eta
        B4 = I(4) + f.zeta * transpose(eS) ./ (1 + r) + f.eta * transpose(zS) ./ (r * (1 + r))
        @test norm(C[1:4, 1:4] - B4) <= 64 * eps() * kO * max(1.0, norm(sep.transformation))
        # unit-scale statement of the design: 1e-12 on these maps
        @test max(o.inverse_residual, o.symplecticity, o.separated_off_diagonal, o.chart_change_off_diagonal) < 1e-12
        # a wrong graph is seen
        @test Octopus._ohmi_factorization(f.M, f.zeta, f.eta, f.h, sep.transformation, D .+ 1e-3).value.graph_difference > 1e-3
    end
    @info "Ohmi multipliers (inverse, symplecticity, O1, O5 off, O5 sym): $(worst)"
    for h in (-2.0, -1.0, -0.3)
        p = _st4_prescribed(h)
        oh = Octopus._ohmi_factorization(p.M, p.zeta, p.eta, h, p.M_cal, hcat(p.zeta, p.eta ./ h))
        @test oh.status === :unavailable && oh.reason === :form_inadmissible
        @test occursin("outside the positive-root representation (O2) for this mode selection", oh.detail)
    end
    p0 = (zeta=[1.0, 0, 0, 0], eta=[0.0, 1, 0, 0])
    Mc0 = Octopus._dispersion_transformation(p0.zeta, p0.eta).M_cal
    oh0 = Octopus._ohmi_factorization(Matrix(1.0I, 6, 6), p0.zeta, p0.eta, 0.0, Mc0, zeros(4, 2))
    @test oh0.status === :unavailable && oh0.reason === :singular_longitudinal_projection
    @test Octopus._ohmi_factorization(Matrix(1.0I, 6, 6), p0.zeta, p0.eta, 1e-15, Mc0, zeros(4, 2)).reason === :singular_longitudinal_projection
    @test Octopus._ohmi_factorization(Matrix(1.0I, 6, 6), p0.zeta, p0.eta, -1e-15, Mc0, zeros(4, 2)).reason === :singular_longitudinal_projection
    @test_throws ArgumentError Octopus._ohmi_factorization(Matrix(1.0I, 6, 6), p0.zeta, p0.eta, 0.5, Mc0, zeros(4, 3))
    @test_throws ArgumentError Octopus._ohmi_factorization(Matrix(1.0I, 4, 4), p0.zeta, p0.eta, 0.5, Mc0, zeros(4, 2))
end
@testset "Canonical separation: scaling back-transformation (E13) for U_6, Sigma, P_j, G_j" begin
    f = _st4_dense(11)
    ref = _st4_chain(f.M, f.zeta, f.eta, f.h)
    for factors in ((2.0, 0.5, 3.0), (0.1, 10.0, 1.0), (1.7, 1.7, 0.03))
        rec = Octopus._reciprocal_scaling(f.M, factors)
        Ms = Octopus._scale_map(rec, f.M)
        b = Octopus._transverse_block(rec)
        # the scaled triple by the design table (forward direction inverted): zeta~ = C_r zeta / a_3, eta~ = a_3 C_r eta
        zs = b.Cr * f.zeta ./ b.a3; es = b.a3 .* (b.Cr * f.eta)
        @test abs(1 - dot(zs, _st4_S4 * es) - f.h) <= 64 * eps() * max(1.0, norm(zs) * norm(es))
        c = _st4_chain(Ms, zs, es, f.h)
        @test c.sep.h == f.h
        # tunes and traces invariant
        @test all(abs.(collect(c.optics.tunes) .- collect(ref.optics.tunes)) .<= 1e3 * eps() * max(1.0, norm(Ms)))
        @test abs(tr(c.sep.transverse_map) - tr(ref.sep.transverse_map)) <= 256 * eps() * max(1.0, norm(Ms)) * max(1.0, norm(f.M))
        # back-transformed U_6 equals the reference up to the within-mode phase: compare G_j and P_j
        kU = max(1.0, norm(c.optics.normalizer))^2 * max(1.0, maximum(factors), 1 / minimum(factors))^2
        for j in 1:3
            @test norm(Octopus._unscale_covariance(rec, c.optics.covariances[j]) - ref.optics.covariances[j]) <= 256 * eps() * kU
            @test norm(Octopus._unscale_projector(rec, c.optics.projectors[j]) - ref.optics.projectors[j]) <= 256 * eps() * kU
        end
        Ub = Octopus._unscale_normalizer(rec, c.optics.normalizer)
        @test norm(Ub * transpose(Ub) - ref.optics.normalizer * transpose(ref.optics.normalizer)) <= 256 * eps() * kU
        @test norm(Octopus._unscale_covariance(rec, c.cov.sigma) - ref.cov.sigma) <= 256 * eps() * kU * norm(ref.cov.sigma)
        # the unscaled zeta, eta return to the physical ones
        @test norm(Octopus._unscale_crab_dispersion(rec, zs) - f.zeta) <= 16 * eps() * norm(f.zeta) * kU
        @test norm(Octopus._unscale_momentum_dispersion(rec, es) - f.eta) <= 16 * eps() * norm(f.eta) * kU
        # residuals are scaled-coordinate quantities: reported, not transformed (they may differ from the reference)
        @test c.sep.status === :none
    end
end
@testset "Canonical separation: a perturbed triple is :not_invariant, an inconsistent triple throws" begin
    f = _st4_dense(5)
    for delta in (1e-3, 1e-6, 1e-9)
        zp = f.zeta .+ delta .* [1.0, -1.0, 0.5, 0.25]
        hp = 1 - dot(zp, _st4_S4 * f.eta)                                    # keep the triple (D8)-consistent
        sep = Octopus._canonical_separation(f.M, zp, f.eta, hp)
        @test sep.status === :not_invariant
        @test sep.off_diagonal_residual > Octopus._SEPARATION_RESIDUAL_MULTIPLIER * eps() * _st4_kappa_sep(sep, f.M)
        # everything is still reported: (K1), (K2) exact, blocks present, (K7) unique
        @test sep.symplecticity <= 16 * eps() * norm(sep.transformation)^2
        @test sep.inverse_residual <= 16 * eps() * norm(sep.transformation) * norm(sep.inverse)
        @test size(sep.transverse_map) == (4, 4) && size(sep.longitudinal_map) == (2, 2)
        @test is_determined(sep.k7_difference)
        @test sep.k8_residual <= 64 * eps() * max(1.0, norm(f.M))^2
    end
    # the residual is monotone in the perturbation (the acceptance READS the residual, not the input)
    r(d) = Octopus._canonical_separation(f.M, f.zeta .+ d .* [1.0, 0, 0, 0], f.eta, 1 - dot(f.zeta .+ d .* [1.0, 0, 0, 0], _st4_S4 * f.eta)).off_diagonal_residual
    @test r(1e-3) > r(1e-6) > r(1e-9)
    # the consistency check: h not matching zeta' S_4 eta is loud
    @test_throws ArgumentError Octopus._canonical_separation(f.M, f.zeta, f.eta, f.h + 1e-6)
    @test_throws ArgumentError Octopus._canonical_separation(f.M, f.zeta, f.eta, -f.h)
    @test_throws ArgumentError Octopus._canonical_separation(f.M, f.zeta, f.eta, f.h + 1e-12)
    # shape and finiteness errors
    @test_throws ArgumentError Octopus._canonical_separation(f.M[1:4, 1:4], f.zeta, f.eta, f.h)
    @test_throws ArgumentError Octopus._canonical_separation(f.M, f.zeta[1:3], f.eta, f.h)
    @test_throws ArgumentError Octopus._canonical_separation(f.M, f.zeta, f.eta, NaN)
    Mn = copy(f.M); Mn[1, 1] = Inf
    @test_throws ArgumentError Octopus._canonical_separation(Mn, f.zeta, f.eta, f.h)
    # the reasons and statuses used here are in the stage 1 vocabulary
    @test :not_invariant in Octopus.DETERMINATION_REASONS && :unit_eigenvalue in Octopus.DETERMINATION_REASONS
    @test :form_inadmissible in Octopus.DETERMINATION_REASONS && :singular_longitudinal_projection in Octopus.DETERMINATION_REASONS
end
@testset "Stage 4a chain: _canonical_separation(M, routes) and _transverse_optics_6d on dense, repeated-betatron and coasting maps (E1, E12a)" begin
    # c measured over the 200 dense maps (report_integrator.md, probes_C/measure_chain.jl): triple <= 54.7 eps kappa,
    # W-frame G_j <= 132 and P_j <= 54 eps kappa_W, tunes <= 4.0 eps, kappa_sz - h <= 2 eps, closed-form tune
    # difference <= 776 eps (the 1e-8 guards); bounds at least ten times above.
    c_triple = 1024.0; c_frame = 2048.0; c_tune = 64.0; c_cf = 8192.0
    gaps = (min_trace_gap=1e-8, stability_atol=1e-8)                      # the stage 2 guards, the suite's test choice
    for k in 0:10:199
        f = _st4_dense(k); cl = _st4_clusters(f.M)
        rep = Octopus._dispersion_routes(f.M, cl)
        sep = Octopus._canonical_separation(f.M, rep)
        kappa = max(1, norm(f.M)) * max(1, norm(f.D))^2
        # the thin method reads the PRIMARY graph: zeta and eta bit for bit, h the (D8) value of the same graph (the
        # report's h is the eigenplane's det U_ls (D11); the two differ by roundoff times cond(U_ls), measured <= 2 eps kappa here)
        @test sep.zeta == _st4_val(rep.zeta) && sep.eta == _st4_val(rep.eta) && sep.h == Octopus._graph_to_dispersion(_st4_val(rep.graph)).h
        @test abs(sep.h - _st4_val(rep.h)) <= 64 * eps() * kappa * _st4_val(_st4_route(rep, :eigenplane).coefficient_condition)
        @test norm(sep.zeta - f.zeta, Inf) <= c_triple * eps() * kappa && abs(sep.h - f.h) <= c_triple * eps() * kappa
        @test sep.status === :none
        t = Octopus._transverse_optics_6d(sep; rho_M1=cl.rho_M1, gaps...)
        @test t.rho_M0_bar == _st4_rho0(sep.transverse_map; rho1=cl.rho_M1)
        @test t.eigenmodes isa Octopus.Eigenmodes4D && t.eigenmodes.clusters.matrix == sep.transverse_map
        @test all(Octopus.is_determined, (t.frame, t.closed_form, t.mais_ripken, t.edwards_teng_normalizer,
                                          t.edwards_teng_map, t.edwards_teng_direct, t.longitudinal, t.optics))
        fr = _st4_val(t.frame); cf = _st4_val(t.closed_form); lon = _st4_val(t.longitudinal); o = _st4_val(t.optics)
        # the stage 2 thin methods exactly as stage 2 defines them
        @test _st4_val(t.mais_ripken).beta == Octopus._mais_ripken(fr).beta
        @test cf.tune_difference <= c_cf * eps()
        @test _st4_val(t.edwards_teng_map).route === Octopus._edwards_teng_from_map(fr; min_trace_gap=gaps.min_trace_gap).route
        @test _st4_val(t.edwards_teng_direct).form1.area_weight == Octopus._edwards_teng_direct(fr).form1.area_weight
        # the projected optics reproduce the manufactured W up to the within-mode phase: G_j, P_j, tunes
        kW = max(1, norm(f.W))^2
        for j in 1:3
            w = f.W[:, 2j-1] - im * f.W[:, 2j]
            @test norm(o.covariances[j] - real(w * w')) <= c_frame * eps() * kW
            @test norm(o.projectors[j] + imag(w * w') * _st4_S6) <= c_frame * eps() * kW
        end
        @test norm(_st4_wrap.(collect(o.tunes)) .- _st4_wrap.(collect(f.mus)), Inf) <= c_tune * eps()
        @test o.tunes == (fr.tunes[1], fr.tunes[2], lon.tune)
        @test abs(o.kappa_sz_minus_h) <= c_tune * eps() * max(1, abs(f.h))
        # against the spelled-out chain from the exact triple: phase-invariant pieces (the within-mode phase of the
        # 4D frame is a convention that can flip by a quarter turn between two Mbar_beta that differ at roundoff: k = 151)
        cb = _st4_chain(f.M, f.zeta, f.eta, f.h)
        @test maximum(norm(o.covariances[j] - cb.optics.covariances[j]) for j in 1:3) <= c_frame * eps() * kW
        @test maximum(norm(o.projectors[j] - cb.optics.projectors[j]) for j in 1:3) <= c_frame * eps() * kW
        @test norm(collect(o.tunes) .- collect(cb.optics.tunes), Inf) <= c_tune * eps()
    end
    # repeated betatron (design row 3): the dispersion is unique, the transverse optics are :cluster_unresolved
    for k in 0:3
        W = Octopus._manufactured_symplectic_map(MersenneTwister(_ST4_SEED + 1000 + k), 6; scale=0.1).M
        M = W * _st4_blockrot(0.72, 0.72, -1.3) * Octopus._symplectic_inverse(W)
        D = W[1:4, 5:6] / W[5:6, 5:6]; h = 1 / (1 + dot(D[:, 1], _st4_S4 * D[:, 2]))
        cl = _st4_clusters(M); rep = Octopus._dispersion_routes(M, cl)
        @test rep.labels.reason === :cluster_unresolved && Octopus.is_determined(rep.eta) && rep.eta.status === :unique
        sep = Octopus._canonical_separation(M, rep)
        kappa = max(1, norm(M)) * max(1, norm(D))^2
        @test norm(sep.zeta - D[:, 1], Inf) <= c_triple * eps() * kappa && abs(sep.h - h) <= c_triple * eps() * kappa && sep.status === :none
        t = Octopus._transverse_optics_6d(sep; rho_M1=cl.rho_M1, gaps...)
        @test t.frame.reason === :cluster_unresolved && t.eigenmodes.clusters.degeneracy_status !== :all_resolved
        for piece in (t.closed_form, t.mais_ripken, t.edwards_teng_normalizer, t.edwards_teng_map, t.edwards_teng_direct, t.optics)
            @test !Octopus.is_determined(piece) && piece.reason === :cluster_unresolved && piece.detail == t.frame.detail
        end
        lon = _st4_val(t.longitudinal)                                     # the synchrotron block is still elliptic
        @test abs(cos(lon.tune) - cos(1.3)) <= c_tune * eps() && lon.reconstruction <= c_tune * eps()
        # resolution_chord READ: Inf forces the resolution of the repeated pair (stage 3 D1: `forced` marks it), so the
        # frame, the stage 2 routes and the optics become unique on the same separation
        ti = Octopus._transverse_optics_6d(sep; rho_M1=cl.rho_M1, resolution_chord=Inf, gaps...)
        @test ti.eigenmodes.clusters.resolution_chord == Inf && any(c -> c.forced, ti.eigenmodes.clusters.clusters)
        @test Octopus.is_determined(ti.frame) && Octopus.is_determined(ti.mais_ripken) && Octopus.is_determined(ti.optics)
        @test abs(_st4_val(ti.optics).kappa_sz_minus_h) <= c_tune * eps() * max(1, abs(h))
    end
    # the trial-011 crab ladder down to eps = 1e-6 (|h| = 354, cond(U_ls) large): every route :none and the chain runs
    # (before the fix the (D11) h of the report failed the E11 gate at eps = 1e-6 by 316 eps h; review 2026-09-12)
    kc = _st3_crab_kc()
    for e in (1e-1, 1e-2, 1e-3, 1e-4, 1e-5, 1e-6)
        M = _st3_crab_map(kc * (1 - e)); cl = _st4_clusters(M); rep = Octopus._dispersion_routes(M, cl)
        @test _st4_route(rep, :eigenplane).status === :none
        sep = Octopus._canonical_separation(M, rep)
        @test sep.status === :none && sep.zeta == _st4_val(rep.zeta) && sep.eta == _st4_val(rep.eta)
        @test sep.triple_consistency <= Octopus._TRIPLE_CONSISTENCY_MULTIPLIER * eps() * max(1, norm(sep.zeta) * norm(sep.eta))
        t = Octopus._transverse_optics_6d(sep; rho_M1=cl.rho_M1, gaps...)
        @test Octopus.is_determined(t.frame) && Octopus.is_determined(t.optics)
        # C_k is a kick, not a similarity: the x and s tunes move with k (0.80 and 5.48 at eps = 1e-5) while the untouched
        # y plane keeps 2.1; the optics tunes are the report's label-ordered tunes (mode 1, mode 2, s) to roundoff
        @test norm(_st4_wrap.(collect(_st4_val(t.optics).tunes)) .- _st4_wrap.(rep.tunes), Inf) <= c_tune * eps() * max(1, abs(sep.h))
        @test abs(_st4_wrap(_st4_val(t.optics).tunes[2]) - 2.1) <= c_tune * eps()
    end
    # a prescribed |h| = 0.05 map with the synchrotron mode named (the default rule would take a betatron mode, E3 heuristic)
    for h in (0.05, -0.3)
        f = _st4_prescribed(h); cl = _st4_clusters(f.M)
        idx = argmin(abs.(cl.eigenvalues .- exp(0.94im)))
        rep = Octopus._dispersion_routes(f.M, cl; longitudinal=idx)
        sep = Octopus._canonical_separation(f.M, rep)
        kappa = max(1, norm(f.M)) * max(1, norm(hcat(f.zeta, f.eta ./ h)))^2
        @test sep.status === :none && abs(sep.h - h) <= c_triple * eps() * kappa && norm(sep.eta - f.eta, Inf) <= c_triple * eps() * kappa
        t = Octopus._transverse_optics_6d(sep; rho_M1=cl.rho_M1, gaps...)
        @test Octopus.is_determined(t.optics) && abs(_st4_val(t.optics).kappa_sz_minus_h) <= c_tune * eps() * max(1, norm(f.M_cal)^2)
    end
    # coasting maps: the thin method takes the coasting triple (zeta = 0, h = 1, eta of (D24)); no separation beyond M_rr
    for s in (-0.4, 0.0, 0.7)
        c = _st4_coasting(s); cl = _st4_clusters(c.M); rep = Octopus._dispersion_routes(c.M, cl)
        @test rep.coasting.holds && all(r.status === :coasting_structure for r in rep.routes)
        sep = Octopus._canonical_separation(c.M, rep)
        @test sep.zeta == zeros(4) && sep.h == 1.0 && sep.eta == _st4_val(rep.coasting.eta)
        @test norm(sep.transverse_map - c.M[1:4, 1:4]) <= 16 * eps() * max(1, norm(c.M)) * max(1, norm(c.eta))^2
        @test norm(sep.longitudinal_map - [1.0 rep.coasting.shear; 0.0 1.0]) <= 16 * eps() * max(1, norm(c.M)) * max(1, norm(c.eta))^2
        t = Octopus._transverse_optics_6d(sep; rho_M1=cl.rho_M1, gaps...)
        @test Octopus.is_determined(t.frame) && Octopus.is_determined(t.mais_ripken)      # the 4D optics of M_rr
        @test t.longitudinal.reason === :unit_eigenvalue && t.optics.reason === :unit_eigenvalue   # the shear has no U_6
        @test t.optics.detail == t.longitudinal.detail
    end
    # loud on a non-unique primary triple (the ambiguity set), on a foreign matrix, on a bad rho_M1; rho_M1 READ
    Md = _st3_definite_pair_6d(); cld = _st4_clusters(Md); repd = Octopus._dispersion_routes(Md, cld)
    @test repd.eta.status === :ambiguous_set && repd.eta.reason === :cluster_unresolved
    err = try; Octopus._canonical_separation(Md, repd); nothing; catch e; e; end
    @test err isa ArgumentError && occursin("cluster_unresolved", err.msg) && occursin("eigenplane", err.msg)
    f = _st4_dense(7); cl = _st4_clusters(f.M); rep = Octopus._dispersion_routes(f.M, cl)
    @test_throws ArgumentError Octopus._canonical_separation(Md, rep)
    sep = Octopus._canonical_separation(f.M, rep)
    @test_throws ArgumentError Octopus._transverse_optics_6d(sep; rho_M1=-1.0, gaps...)
    @test_throws ArgumentError Octopus._transverse_optics_6d(sep; rho_M1=Inf, gaps...)
    @test_throws UndefKeywordError Octopus._transverse_optics_6d(sep; rho_M1=cl.rho_M1)
    t1 = Octopus._transverse_optics_6d(sep; rho_M1=cl.rho_M1, gaps...)
    t2 = Octopus._transverse_optics_6d(sep; rho_M1=1e-6, gaps...)
    @test t2.rho_M0_bar >= 1e-6 > t1.rho_M0_bar
    @test t2.eigenmodes.clusters.rho_M0 == t2.rho_M0_bar
    # a separation that does not hold: the frame of the reported block is still formed, the optics are :not_invariant
    zp = f.zeta + 1e-6 * [1.0, -1.0, 0.5, 0.25]; hp = 1 - dot(zp, _st4_S4 * f.eta)
    sepp = Octopus._canonical_separation(f.M, zp, f.eta, hp)
    @test sepp.status === :not_invariant
    tp = Octopus._transverse_optics_6d(sepp; rho_M1=cl.rho_M1, gaps...)
    @test tp.optics.reason === :not_invariant && occursin("off-diagonal residual", tp.optics.detail)
    @test tp.eigenmodes.clusters.matrix == sepp.transverse_map
end
@testset "Dispersion routes and canonical separation: pinned vocabulary, documented structs, functions and consts, PROVISIONAL constants" begin
    # The stage 3 pins (review 2026-09-12, repository lens: the 4a block had none of them, and an injected tree with a
    # dropped vocabulary bullet, a PROVISIONAL marker removed and a docstring deleted ran 17413 / 17413 green).
    doc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, :DISPERSION_ROUTES)))
    listed = Symbol[]
    for m in eachmatch(r"^\s*\* `:(\w+)`"m, doc)
        push!(listed, Symbol(m.captures[1]))
    end
    @test Set(listed) == Set(Octopus.DISPERSION_ROUTES) && length(listed) == length(Octopus.DISPERSION_ROUTES)
    @test Octopus.DISPERSION_ROUTES[1] === :eigenplane                     # the primary (E10)
    # the two source files, DERIVED from the method tables (never a hand-copied path)
    stage4a_paths = unique(String(first(methods(f)).file) for f in (Octopus._dispersion_routes, Octopus._canonical_separation))
    @test length(stage4a_paths) == 2 && all(isfile, stage4a_paths)
    sources = Dict(path => read(path, String) for path in stage4a_paths)
    # every struct of the two files (derived from `^struct Name`): documented, and every field named as `field`
    structs = Symbol[]
    for (path, txt) in sources, m in eachmatch(r"^struct (\w+)"m, txt)
        push!(structs, Symbol(m.captures[1]))
    end
    @test length(structs) == 9 && :SignedAreaAssignment in structs && :DispersionRoutes in structs && :CanonicalSeparation in structs
    for s in structs
        T = getfield(Octopus, s)
        sdoc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, s)))
        @test !occursin("No documentation found", sdoc)
        for f in fieldnames(T)
            @test occursin("`$(f)`", sdoc)
        end
    end
    # every function whose methods live in the two files is documented (derived from the method tables)
    undocumented = String[]; ndefined = 0
    for n in names(Octopus; all=true)
        s = String(n)
        (startswith(s, "#") || !isdefined(Octopus, n)) && continue
        obj = getfield(Octopus, n)
        obj isa Function || continue
        any(m -> String(m.file) in stage4a_paths, methods(obj)) || continue
        ndefined += 1
        occursin("No documentation found", string(Base.Docs.doc(Base.Docs.Binding(Octopus, n)))) && push!(undocumented, s)
    end
    @test undocumented == String[]
    @test ndefined >= 30                                                      # 37 functions on 2026-09-12
    # every `const _NAME = ` of the two files has a docstring IN THE SOURCE (the line above it closes a docstring; the
    # Docs lookup falls through to Base's NamedTuple docs for a type alias, so the text is the evidence), and every
    # threshold constant (MULTIPLIER, MAX_ITERATIONS, MAX_HALVINGS) says PROVISIONAL
    consts = Symbol[]; thresholds = Symbol[]; undocumented_consts = String[]
    for (path, txt) in sources
        lines = split(txt, "\n")
        for (i, line) in enumerate(lines)
            m = match(r"^const (_[A-Z][A-Z0-9_]*) = ", line)
            m === nothing && continue
            name = Symbol(m.captures[1]); push!(consts, name)
            prev = strip(lines[i - 1])
            (endswith(prev, "\"\"\"") || (startswith(prev, "\"") && endswith(prev, "\"") && length(prev) > 2)) || push!(undocumented_consts, String(name))
            occursin(r"MULTIPLIER|MAX_ITERATIONS|MAX_HALVINGS", String(name)) && push!(thresholds, name)
        end
    end
    @test undocumented_consts == String[]
    @test length(consts) == 21 && :_MODE_ASSIGNMENTS in consts && :_MODE_PERMUTATIONS in consts &&
          :_DISPERSION_ROUTES_ARGUMENT_HELP in consts && :_LONG_NORMALIZER_T in consts &&
          :_INVARIANCE_RESIDUAL_CAP in consts
    @test length(thresholds) == 13 && :_MAX_HALVINGS in thresholds && :_FIXED_POINT_MAX_ITERATIONS in thresholds
    for c in thresholds
        @test occursin("PROVISIONAL", string(Base.Docs.doc(Base.Docs.Binding(Octopus, c))))
        @test getfield(Octopus, c) isa Real && getfield(Octopus, c) > 0
    end
    # DETERMINATION_REASONS is untouched: every reason the two files use is already a member (derived from the source)
    used = Set{Symbol}()
    for (path, txt) in sources, m in eachmatch(r":([a-z_]+)", txt)
        s = Symbol(m.captures[1])
        s in Octopus.DETERMINATION_REASONS && push!(used, s)
    end
    for r in (:singular_longitudinal_projection, :singular_coefficient, :graph_isotropic, :not_invariant, :cluster_unresolved,
              :coasting_structure, :route_not_selected, :form_inadmissible, :not_derived_for_cluster, :unit_eigenvalue, :none)
        @test r in used && r in Octopus.DETERMINATION_REASONS
    end
    @test length(Octopus.DETERMINATION_REASONS) == 17               # 16 + :error_not_bounded (plan step 7)
end
# Twiss analysis stage 4b: the analysis object `TwissDispersionAnalysis`, the
# three `analyze` methods, the result tree, the verdict, the receipts and the
# configuration report (src/analysis/twiss_dispersion_analysis.jl; dossier_4b
# F1-F7, F13; Part A), and the validator block, the AbstractAnalysis tree
# guard and the table-driven `AnalysisOptionEffectivenessContract`
# (src/tasks/strongstrong/interface.jl, src/contracts/analysis_effectiveness.jl;
# F8-F9; Part B). The measurements behind every tolerance are in
# docs/history/twiss_dispersion_analysis_history.md, "2026-09-12: stage 4b
# landed" (the standalone runners it names are git-ignored and substitute for
# neither lane). Every tolerance below is c eps kappa with c measured there.
# The unified `_st4b_` block first: Part A's fixture library (`_st4b_a_`, the
# dossier's fixture table rebuilt from committed constructors, seed 20260911,
# no measured number typed by hand) and Part B's scratch verb and validator
# mirror (`_st4b_b_`); the two prefixes are distinct and no helper is defined
# twice (integrator grep at the fold). Part A's testsets follow the helpers,
# then Part B's.
const _ST4B_SEED = 20260911
_st4b_a_rot(mu::Real) = [cos(mu) sin(mu); -sin(mu) cos(mu)]
function _st4b_a_bd(ms::AbstractMatrix...)
    n = sum(size(m, 1) for m in ms); B = zeros(n, n); k = 0
    for m in ms; r = size(m, 1); B[k+1:k+r, k+1:k+r] = m; k += r; end
    return B
end
_st4b_a_blockrot(m1, m2, m3) = _st4b_a_bd(_st4b_a_rot(m1), _st4b_a_rot(m2), _st4b_a_rot(m3))
const _st4b_a_S4 = Octopus._symplectic_form(4)
"M_cal = M_zeta M_eta (D3), test-local."
function _st4b_a_mcal(zeta, eta)
    Meta = Matrix(1.0I, 6, 6); Meta[1:4, 6] = eta; Meta[5, 1:4] = transpose(eta) * _st4b_a_S4
    Mzeta = Matrix(1.0I, 6, 6); Mzeta[1:4, 5] = zeta; Mzeta[6, 1:4] = -transpose(zeta) * _st4b_a_S4
    return Mzeta * Meta
end
"Fixture table row 1: the dense stable 6D map (heuristic selection degraded; passes once certified)."
_st4b_a_dense6() = Octopus._manufactured_symplectic_map(MersenneTwister(_ST4B_SEED), 6; stable=true)[1]
"The dense stable 4x4 map (row 5)."
_st4b_a_dense4() = Octopus._manufactured_symplectic_map(MersenneTwister(_ST4B_SEED), 4; stable=true)[1]
"""
Three pairs of which one rotates in the OPPOSITE sense (tunes 0.73, -1.41, -0.94), conjugated by a random
symplectic W (scale 0.1): the auto partition is three definite singletons, and the explicit union of a
same-sense pair with the opposite one is :indefinite (Gram signs [-1, 1]), which no union of the dense stable
6D map's pairs is (2026-10-18 audit F-157/U30-2).
"""
function _st4b_a_opposite6()
    W = Octopus._manufactured_symplectic_map(MersenneTwister(_ST4B_SEED + 77), 6; scale=0.1).M
    return W * _st4b_a_blockrot(0.73, -1.41, -0.94) * Octopus._symplectic_inverse(W)
end
"Coasting map (row 6, stage 4a builder): zeta = 0, random eta, stable random 4D block, shear s."
function _st4b_a_coasting(s::Real; seed=_ST4B_SEED)
    rng = MersenneTwister(seed); eta = 0.2 * randn(rng, 4)
    A4 = Octopus._manufactured_symplectic_map(rng, 4; scale=0.3, stable=true).M
    Mc = _st4b_a_mcal(zeros(4), eta)
    return (M=Mc * _st4b_a_bd(A4, [1.0 s; 0.0 1.0]) * Octopus._symplectic_inverse(Mc), eta=eta, A=A4)
end
"Prescribed-h map (row 7, stage 4a builder): zeta = (1, 0.2, 0.1, 0), eta = (0, 1 - h, 0, 0), phases (0.63, 1.74, -0.94)."
function _st4b_a_prescribed(h::Real; mus=(0.63, 1.74, -0.94))
    zeta = [1.0, 0.2, 0.1, 0.0]; eta = [0.0, 1 - h, 0.0, 0.0]
    t = Octopus._dispersion_transformation(zeta, eta)
    Mi = Octopus._dispersion_transformation_inverse(zeta, eta, h)
    return (M=t.M_cal * _st4b_a_blockrot(mus...) * Mi, zeta=zeta, eta=eta, h=Float64(h), mus=mus)
end
"Repeated betatron (row 8, stage 4a): W blockrot(0.72, 0.72, -1.3) W^-1."
function _st4b_a_repeated(k::Integer=0)
    W = Octopus._manufactured_symplectic_map(MersenneTwister(_ST4B_SEED + 1000 + k), 6; scale=0.1).M
    return W * _st4b_a_blockrot(0.72, 0.72, -1.3) * Octopus._symplectic_inverse(W)
end
"Indefinite (row 9, the stage 3 builder): diag(R(0.73), R(1.41), R(-0.73))."
_st4b_a_indefinite() = _st4b_a_blockrot(0.73, 1.41, -0.73)
"Hyperbolic synchrotron pair (row 10) and the shear pair with a non-zero crab dispersion (unit eigenvalue, not coasting)."
function _st4b_a_hyperbolic()
    W = Octopus._manufactured_symplectic_map(MersenneTwister(_ST4B_SEED + 5), 6; scale=0.12).M
    return W * _st4b_a_bd(_st4b_a_rot(0.5), _st4b_a_rot(1.6), [2.0 0.0; 0.0 0.5]) * Octopus._symplectic_inverse(W)
end
function _st4b_a_shear_unit()
    Mcu = _st4b_a_mcal([0.1, 0.0, 0.05, 0.0], [0.0, 0.3, 0.0, 0.0])
    return Mcu * _st4b_a_bd(_st4b_a_rot(0.5), _st4b_a_rot(1.6), [1.0 0.7; 0.0 1.0]) * Octopus._symplectic_inverse(Mcu)
end
"Singular projection (row 12): zeta = e_x, eta = e_px, h = 0; the synchrotron tune is -0.9 (eigenvalue e^{+0.9 i})."
function _st4b_a_singular()
    Mc = _st4b_a_mcal([1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0])
    return Mc * _st4b_a_blockrot(0.73, 1.41, -0.9) * Octopus._symplectic_inverse(Mc)
end
"Near-non-symplectic (row 11): the dense map plus a 1e-6 random perturbation."
_st4b_a_perturbed(scale=1e-6) = _st4b_a_dense6() .+ scale .* randn(MersenneTwister(_ST4B_SEED + 7), 6, 6)
"The FODO cell of validation/lattice_cells.jl (kq = 1.6, detuned 1e-3 on the defocusing quad) and its sextupole variant."
function _st4b_a_fodo(; detune=1e-3)
    qf = compile_runtime(QuadrupoleSpec(L=0.3, kn=(0.0, 1.6), nst=4, integrator_order=4))
    qd = compile_runtime(QuadrupoleSpec(L=0.3, kn=(0.0, -1.6 * (1 + detune)), nst=4, integrator_order=4))
    dr = compile_runtime(DriftSpec(L=1.2))
    return (qf, dr, qd, dr)
end
_st4b_a_fodo_sext() = (_st4b_a_fodo()..., compile_runtime(SextupoleSpec(L=0.2, kn=(0.0, 0.0, 8.0), nst=4, integrator_order=4)))
"The DBA cell of validation/lattice_cells.jl (kf = 1.5, kd = -1.1) at delta = 0: a coasting map with dispersion."
function _st4b_a_dba()
    bend = compile_runtime(SBendSpec(L=1.0, h=0.2, b0=0.2, nst=4, integrator_order=4))
    qf = compile_runtime(QuadrupoleSpec(L=0.35, kn=(0.0, 1.5), nst=4, integrator_order=4))
    qd = compile_runtime(QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4))
    d = compile_runtime(DriftSpec(L=0.6))
    return (qd, d, bend, d, qf, d, bend, d, qd)
end
_st4b_a_val(d) = Octopus.determined_value(d)
_st4b_a_entry(result, name) = result.configuration[findfirst(e -> e.name === name, result.configuration)]
_st4b_a_receipts(audit, consumer) = filter(r -> r.consumer === consumer, execution_receipts(audit))
"The certified analysis of the dense map: the heuristic's index passed back as an Int."
function _st4b_a_certified(M; kwargs...)
    r = analyze(TwissDispersionAnalysis(strict=false), M)
    lm = r.dispersion.longitudinal == 0 ? :max_signed_z_area : r.dispersion.longitudinal   # a coasting map selects nothing
    return TwissDispersionAnalysis(; longitudinal_mode=lm, kwargs...)
end
# Part B helpers (`_st4b_b_`): the input-form classifier, the scratch verb that mimics
# the receipts (F5) and the report (F6) of `analyze` without physics, and the validator-block mirror.
"Scratch exception standing in for OpticsAnalysisError in the injected-run tests (carries result and failures)."
struct _St4bBError <: Exception
    result
    failures::Vector{String}
end
"Input form of a probe input the way the contract's fixtures are built (a LinearizedMap, a 4x4, a coasting 6x6, a dense 6x6)."
function _st4b_b_form(input)
    input isa Octopus.LinearizedMap && return :linearized
    size(input, 1) == 4 && return :matrix4
    return input[6, :] == [0, 0, 0, 0, 0, 1.0] && input[:, 5] == [0, 0, 0, 0, 1.0, 0] ? :coasting : :matrix
end
# the matched covariance the fake run reports for a tuple: U = I, Sigma = diag(eps_j, eps_j), whose
# eigen-emittances ARE the tuple (times `scale` for the :emittances_doubled defect)
_st4b_b_covariance(d, em, scale) = Matrix(Diagonal(repeat(scale .* collect(Float64, em)[1:div(d, 2)], inner=2)))
"""
    _st4b_b_fake_run(analysis, input; defect=:none) -> result-like NamedTuple

Mimics `analyze`'s receipts and configuration report from the options alone.
`defect` selects a plumbing defect for the negative tests: `:echo_option`
(a receipt echoes the option's default instead of the value read),
`:wrong_consumer` (the labels receipt is issued by another consumer),
`:closed_orbit_on_matrix` (the closed-orbit receipt on a bare matrix),
`:report_resolved_inactive` (the report calls an inactive option
`:resolved`), `:zeta_moves` (scaling moves the physical zeta), `:no_move`
(preferred_form ignored), `:strict_returns` (strict = true returns the
failed result instead of throwing), `:index_dropped` (an explicit
`longitudinal_mode` index is reported as honoured -- receipt and selection
flags explicit and certified, `selected` the request -- while the result
keeps the heuristic's selection and its dispersion; 2026-10-18 audit, F-140),
`:emittances_doubled` (the covariance is built from twice the requested tuple
while the receipt records the tuple: the value defect of F-145).
The result carries `dispersion.longitudinal` and an `eta` that depend on the
selection the verb actually made, as `analyze`'s do, and a covariance whose
eigen-emittances are the tuple the verb actually used (`_st4b_b_covariance`).
"""
function _st4b_b_fake_run(a::TwissDispersionAnalysis, input; defect::Symbol=:none)
    M = input isa Octopus.LinearizedMap ? input.matrix : input
    d = size(M, 1)
    form = _st4b_b_form(input)
    rec(c, v) = Octopus._record_execution!(c, Octopus.CPUThreadsBackend, v)
    mode = a.scaling isa Symbol ? a.scaling : :explicit
    factors = ntuple(_ -> 1.0, div(d, 2))
    rec(:analysis_scaling, (scaling=a.scaling, mode=mode, factors=factors))
    degradations = String[]
    rule = a.symplectic_rtol === nothing ? :row_ratio : :frobenius
    # a tolerance at or below 1e-9 is below the mimicked defect (the failing fixture at 1e-9, the dense map at 1e-20)
    tight = a.symplectic_rtol !== nothing && a.symplectic_rtol <= 1e-9
    tight && a.nonsymplectic === :error && throw(ArgumentError("scratch verb: rule :frobenius above the tolerance $(a.symplectic_rtol)"))
    failing = tight && a.nonsymplectic === :flag
    failing && push!(degradations, "nonsymplectic = :flag: the symplectic defect exceeds the tolerance")
    rec(:analysis_symplectic_check, (symplectic_rtol=defect === :echo_option ? nothing : a.symplectic_rtol,
        nonsymplectic=a.nonsymplectic, rule=rule, defect=(frobenius=1e-16, row_ratio=0.1, row_residual=1e-16, row_tolerance=1e-15),
        action=failing ? :flagged : :accepted))
    warned = false
    if form === :linearized || defect === :closed_orbit_on_matrix
        residual = input isa Octopus.LinearizedMap ? maximum(abs, input.provenance.fixed_point_residual) : 0.0
        atol = a.closed_orbit_atol === nothing ? 1e-14 : a.closed_orbit_atol
        if residual > atol
            a.closed_orbit === :require && throw(ArgumentError("scratch verb: closed_orbit: the point is not a fixed point (residual $(residual))"))
            warned = true; push!(degradations, "closed_orbit = :warn: the fixed-point residual exceeds the tolerance")
        end
        rec(:analysis_closed_orbit, (closed_orbit=a.closed_orbit, closed_orbit_atol=a.closed_orbit_atol, residual=residual,
            action=warned ? :warned : :accepted))
    end
    rec(:analysis_cluster_resolution, (resolution_chord=a.resolution_chord, map_uncertainty=a.map_uncertainty,
        clusters=a.clusters, rho_M0=1e-15 + a.map_uncertainty, rho_M1=1e-15, forced=isinf(a.resolution_chord)))
    bunched6 = form in (:matrix, :linearized)
    newton = bunched6 && :newton in a.dispersion_routes
    lrule = a.longitudinal_mode isa Symbol ? :max_signed_z_area : :explicit
    # the selection the receipt REPORTS (the request) and the one the result CARRIES: equal unless the
    # verb drops the index and keeps the heuristic's 2 (the F-140 defect)
    reported_sel = a.longitudinal_mode isa Int ? a.longitudinal_mode : a.mode_assignment === :sequential ? 2 : 3
    actual_sel = (defect === :index_dropped || (defect === :assignment_dropped && a.mode_assignment !== :sequential)) ? 2 : reported_sel
    if bunched6
        rec(defect === :wrong_consumer ? :analysis_scaling : :analysis_labels,
            (longitudinal_mode=a.longitudinal_mode, rule=lrule, certified=!(a.longitudinal_mode isa Symbol),
             selected=reported_sel, weights=[0.03, 0.88, 0.08], mode_assignment=a.mode_assignment))
        rec(:analysis_dispersion_routes, (dispersion_routes=a.dispersion_routes, executed=a.dispersion_routes))
        newton && rec(:analysis_newton, (newton_max_iterations=a.newton_max_iterations, used=min(4, a.newton_max_iterations)))
    end
    reported = (a.preferred_form === :auto || defect === :no_move) ? 1 : a.preferred_form
    rec(:analysis_edwards_teng, (preferred_form=a.preferred_form, reported=reported, admissible=(true, true)))
    a.emittances === nothing || rec(:analysis_covariance, (emittances=a.emittances,))
    status = failing ? :failed : (warned ? :degraded : :passed)
    rec(:analysis_strictness, (strict=a.strict, outcome=status))
    inactive(n) = (n in (:closed_orbit, :closed_orbit_atol) && form !== :linearized) ||
        (n in (:longitudinal_mode, :mode_assignment, :dispersion_routes) && !bunched6) || (n === :newton_max_iterations && !newton) ||
        (n === :emittances && a.emittances === nothing)
    st(n) = inactive(n) && !(defect === :report_resolved_inactive && n === :closed_orbit) ? :inactive_dependency : :resolved
    conf = [Octopus.ConfigurationEntry(n, getproperty(a, n), getproperty(a, n), st(n), "", m.consumer)
            for (n, m) in pairs(Octopus.analysis_option_schema(a))]
    D(x) = Octopus.Determined(x)
    zeta = [1.0, 0.2, 0.1, 0.0] .+ ((defect === :zeta_moves && a.scaling === :none) ? 1e-3 : 0.0)
    # the dispersion read off the selected mode moves with the selection, as the real analysis's does
    eta = actual_sel == 2 ? [0.0, 0.5, 0.0, 0.0] : [0.1 * actual_sel, 0.2, 0.0, 0.0]
    physical = (zeta=D(zeta), eta=D(eta), h=D(0.5), tunes=[0.47, 1.6, 0.87])
    covariance = a.emittances === nothing ? Octopus.Determined{Matrix{Float64}}(:unavailable, nothing, nothing, :not_requested, "") :
        D(_st4b_b_covariance(d, a.emittances, defect === :emittances_doubled ? 2.0 : 1.0))
    groups = a.clusters === :auto ? (d == 6 ? [[1, 6], [2, 5], [3, 4]] : [[1, 4], [2, 3]]) : a.clusters
    clusters = (partition_source=(a.clusters === :auto ? :auto : :explicit),
                clusters=[(members=g, forced=isinf(a.resolution_chord)) for g in groups])
    result = (configuration=conf, physical=physical, transverse=D((preferred_form=D(reported),)),
              covariance=covariance, status=status, degradations=degradations,
              scaling=(mode=mode, factors=collect(factors)), matrix=M, matrix_scaled=(mode === :none ? M : 1.5 .* M),
              clusters=clusters, dispersion=(longitudinal=(bunched6 ? actual_sel : 0),),
              diagnostics=(longitudinal_selection=D((rule=lrule, certified=lrule === :explicit)),))
    failing && a.strict && defect !== :strict_returns && throw(_St4bBError(result, ["frame residual above acceptance"]))
    return result
end
"""
    _st4b_b_block_errors(schema, default_object, T) -> Vector{String}

The validator block of validate_configuration_metadata (interface.jl, the
LongitudinalSlicing form) applied to a SCRATCH schema, so a drift can be
injected without touching the source: keys == fields, every default isequal
to the constructed object's field, every consumer named.
"""
function _st4b_b_block_errors(schema, default_object, T)
    errors = String[]
    Set(keys(schema)) == Set(fieldnames(T)) || push!(errors, "$(nameof(T)) fields and metadata keys disagree")
    for (name, meta) in pairs(schema)
        meta.consumer === :unspecified && push!(errors, "$(nameof(T)).$(name) has no runtime consumer")
        hasfield(T, name) || continue
        isequal(getproperty(default_object, name), meta.default) ||
            push!(errors, "$(nameof(T)).$(name) metadata default disagrees with constructor")
    end
    return errors
end
@testset "Analysis object: constructor rules, option schema, exports, the status vocabulary (F1, F2)" begin
    @test Octopus.ANALYSIS_STATUSES == (:passed, :degraded, :failed)
    src = read(String(first(methods(Octopus._analyze_matrix)).file), String)   # the file under test, package or script mode
    @test occursin("const ANALYSIS_STATUSES = (:passed, :degraded, :failed)", src)
    a = TwissDispersionAnalysis()
    @test a isa Octopus.AbstractAnalysis
    schema = analysis_option_schema(TwissDispersionAnalysis)
    @test schema === analysis_option_schema(a)
    @test Set(keys(schema)) == Set(fieldnames(TwissDispersionAnalysis)) && length(schema) == 15
    for (name, meta) in pairs(schema)
        @test isequal(meta.default, getproperty(a, name))          # the validator block's logic (F8), in the suite too
        @test meta.consumer in Octopus._ANALYSIS_CONSUMERS
        @test meta.category in (:execution, :numerical, :physics)
        @test CPUThreadsBackend in meta.supported_backends
    end
    @test analysis_option_schema(Octopus.PlaceholderAnalysis) === NamedTuple()
    @test analysis_option_schema(Octopus.PlaceholderAnalysis()) === NamedTuple()
    @test Set(Octopus._ANALYSIS_CONSUMERS) == Set(meta.consumer for meta in values(schema))
    # every export of the file is documented: the names are DERIVED from the file's own `export` statement
    # (2026-10-18 audit F-154/U29-7: a hand-typed list of nine names equal to the export line could not see a tenth
    # export). The statement runs over its comma-continued lines; the parse is shown to have hit it (`analyze` is in it).
    tda_src = read(joinpath(pkgdir(Octopus), "src", "analysis", "twiss_dispersion_analysis.jl"), String)
    tda_export = match(r"^export[ \t]+((?:[^\n]*,[ \t]*\n)*[^\n]*)"m, tda_src)
    @test tda_export !== nothing
    tda_exports = [Symbol(strip(n)) for n in split(replace(tda_export.captures[1], '\n' => ' '), ','; keepempty=false)]
    @test :analyze in tda_exports && length(tda_exports) >= 9
    for name in tda_exports
        @test name in names(Octopus)
        @test Base.Docs.hasdoc(Octopus, name)
    end
    @test !isempty(Octopus.description(TwissDispersionAnalysis))
    # one argument error per constructor rule
    @test_throws ArgumentError TwissDispersionAnalysis(scaling=:explicit)
    @test_throws ArgumentError TwissDispersionAnalysis(scaling=(1.0, -1.0))
    @test_throws ArgumentError TwissDispersionAnalysis(scaling=(1.0, 2.0, 3.0, 4.0))
    @test_throws ArgumentError TwissDispersionAnalysis(symplectic_rtol=-1e-9)
    @test_throws ArgumentError TwissDispersionAnalysis(symplectic_rtol=Inf)
    @test_throws ArgumentError TwissDispersionAnalysis(nonsymplectic=:repair)
    @test_throws ArgumentError TwissDispersionAnalysis(closed_orbit=:ignore)
    @test_throws ArgumentError TwissDispersionAnalysis(closed_orbit_atol=-1.0)
    @test_throws ArgumentError TwissDispersionAnalysis(map_uncertainty=NaN)
    @test_throws ArgumentError TwissDispersionAnalysis(resolution_chord=0.0)
    @test_throws ArgumentError TwissDispersionAnalysis(resolution_chord=2.5)
    @test TwissDispersionAnalysis(resolution_chord=Inf).resolution_chord == Inf
    @test_throws ArgumentError TwissDispersionAnalysis(clusters=:manual)
    @test_throws ArgumentError TwissDispersionAnalysis(clusters=[[1, 2], Int[]])
    @test_throws ArgumentError TwissDispersionAnalysis(clusters=[[0, 1]])
    @test_throws ArgumentError TwissDispersionAnalysis(clusters=Vector{Int}[])
    @test_throws ArgumentError TwissDispersionAnalysis(mode_assignment=:greedy)
    @test_throws ArgumentError TwissDispersionAnalysis(mode_assignment=true)
    @test_throws ArgumentError TwissDispersionAnalysis(longitudinal_mode=:min_signed_z_area)
    @test_throws ArgumentError TwissDispersionAnalysis(longitudinal_mode=0)
    @test_throws ArgumentError TwissDispersionAnalysis(longitudinal_mode=pi)
    @test_throws ArgumentError TwissDispersionAnalysis(longitudinal_mode=-0.5)
    @test TwissDispersionAnalysis(longitudinal_mode=3).longitudinal_mode === 3
    @test TwissDispersionAnalysis(longitudinal_mode=0.9).longitudinal_mode === 0.9
    @test_throws ArgumentError TwissDispersionAnalysis(preferred_form=3)
    @test_throws ArgumentError TwissDispersionAnalysis(preferred_form=:first)
    @test_throws ArgumentError TwissDispersionAnalysis(dispersion_routes=())
    @test_throws ArgumentError TwissDispersionAnalysis(dispersion_routes=(:eigenplane, :eigenplane))
    @test_throws ArgumentError TwissDispersionAnalysis(dispersion_routes=(:eigenplane, :secant))
    @test_throws ArgumentError TwissDispersionAnalysis(dispersion_routes=[:eigenplane])
    @test_throws ArgumentError TwissDispersionAnalysis(dispersion_routes=(:polynomial,))                  # the primary route is required (stage 9, S3-3)
    @test_throws ArgumentError TwissDispersionAnalysis(dispersion_routes=(:polynomial, :projector))
    @test TwissDispersionAnalysis(dispersion_routes=(:polynomial, :eigenplane)).dispersion_routes == (:polynomial, :eigenplane)
    @test_throws ArgumentError TwissDispersionAnalysis(newton_max_iterations=0)
    @test_throws ArgumentError TwissDispersionAnalysis(emittances=(1e-9,))
    @test_throws ArgumentError TwissDispersionAnalysis(emittances=(1e-9, -1e-9))
    @test_throws ArgumentError TwissDispersionAnalysis(emittances=(1e-9, 1e-9, 1e-9, 1e-9))
    @test TwissDispersionAnalysis(emittances=(1, 2)).emittances === (1.0, 2.0)
    # the static report: every option :unresolved until analysed
    rep = configuration_report(a)
    @test length(rep) == length(fieldnames(TwissDispersionAnalysis)) && all(e.status === :unresolved for e in rep)
    @test all(e.status in Octopus.CONFIGURATION_STATUSES for e in rep)
    # the verb refuses the wrong size and non-finite entries before any result exists
    @test_throws ArgumentError analyze(a, zeros(5, 5))
    @test_throws ArgumentError analyze(a, zeros(4, 6))
    Mn = _st4b_a_dense4(); Mn[1, 1] = NaN
    @test_throws ArgumentError analyze(a, Mn)
end
@testset "TwissDispersionAnalysis: _with_longitudinal_mode carries every other option" begin
    # the one rebuild behind the contract's certified re-run and the suite's n4 verb (carried item 11b): only
    # longitudinal_mode is replaced, every other field is carried by derivation over the fields (a hand-typed keyword
    # list would reset a future option to its default on every certified re-run), and the constructor's rules still
    # judge the index (0 is refused: an explicit index must be positive)
    # every option away from its default, and asserted so: a fixture at a default cannot tell a carried field from
    # one reset to its default (the review of 2026-09-14; the first fixture set four of the thirteen)
    a = TwissDispersionAnalysis(scaling=:none, symplectic_rtol=1e-9, nonsymplectic=:flag, closed_orbit=:warn,
                                closed_orbit_atol=1e-7, map_uncertainty=1e-10, resolution_chord=Inf,
                                clusters=[[1, 2], [3, 4], [5, 6]], mode_assignment=:global_signed_area, preferred_form=2, dispersion_routes=(:eigenplane,),
                                newton_max_iterations=7, emittances=(1e-9, 2e-9, 3e-9), strict=false)
    default = TwissDispersionAnalysis()
    b = Octopus._with_longitudinal_mode(a, 3)
    @test b isa TwissDispersionAnalysis && b.longitudinal_mode == 3
    for f in fieldnames(TwissDispersionAnalysis)
        f === :longitudinal_mode && continue
        @testset let f = f
            @test !isequal(getfield(a, f), getfield(default, f))
            @test getfield(a, f) == getfield(b, f)
        end
    end
    @test_throws ArgumentError Octopus._with_longitudinal_mode(a, 0)
    # the suite's local name is the same rebuild (n4 reads the local name)
    @test all(getfield(_st6_with_longitudinal(a, 3), f) == getfield(b, f) for f in fieldnames(TwissDispersionAnalysis))
end
@testset "validation/twiss_dispersion_identities.jl: the reporting code on a fake result (dry run)" begin
    # the check behind the TW-NORMALIZER record (carried item 5) as a suite testset rather than a scratch driver under
    # result/ (review 2026-09-14): with Main.IDENT_DRY_RUN defined the script defines its constants and functions and
    # skips the contract run; a fake result with two identity slugs and the two normalizer keys prints two
    # TW-NORMALIZER lines between the TW-IDENT rows and TW-DIAG and writes 2 + 2 TSV rows; the same fake without the
    # keys prints NaN and does not throw; TW-DIGEST is the same in both (the normalizer metrics are not digest
    # inputs). The TW-TENTH line (the freezing-set decision of 2026-09-14) counts the rows above 0.1, 0.25, 0.5 and 1
    # with strict inequalities: the fake's a_row at exactly 0.1 is not counted, b_row at 0.2 is, and neither exceeds
    # a quarter. The script is included into a module of its own (it defines constants and functions); it loads Printf,
    # a test dependency since this testset (Pkg.test runs without @stdlib in the load path). The dry-run hook is set
    # ON THAT MODULE (`IDENT_DRY_RUN_HOOK`), never on `Main`: a `const IDENT_DRY_RUN` in `Main` outlived the testset,
    # and a later `include` of the script in the same process (the stage runner, a REPL) ran no contract and printed
    # nothing (2026-10-18 audit F-155/U29-8); the script now also prints a loud line when it is dry.
    dry = Module(:IdentDryRun)
    Core.eval(dry, :(using Octopus))
    Core.eval(dry, :(const IDENT_DRY_RUN_HOOK = true))
    @test !isdefined(Main, :IDENT_DRY_RUN)                            # nothing leaks into the process
    # the include's stdout, captured the way "Loss accounting reports itself" captures (drained on a task)
    function dry_capture_stdout(f)
        original = stdout
        rd, wr = redirect_stdout()
        reader = @async read(rd, String)
        try
            f()
        finally
            redirect_stdout(original)
            close(wr)
        end
        return fetch(reader)
    end
    dry_out = dry_capture_stdout() do
        Base.include(dry, joinpath(pkgdir(Octopus), "validation", "twiss_dispersion_identities.jl"))
    end
    @test dry.IDENT_DRY_RUN && occursin("IDENT_DRY_RUN", dry_out) && occursin("SKIPPED", dry_out)   # the skip is loud
    @test !isdefined(Main, :IDENT_DRY_RUN)
    slugs = [:b_row, :a_row]
    mult = Dict(:a_row => 8.0, :b_row => 16.0, :r_u6_reconstruction => 64.0, :r_u6_symplecticity => 32.0)
    m = Dict{Symbol,Any}(:max_a_row => 0.1, :maxval_a_row => 1e-12, :argmax_a_row => "map 1",
                         :max_b_row => 0.2, :maxval_b_row => 2e-12, :argmax_b_row => "map 2",
                         :normalizer_ratio_u6_reconstruction => 3.5, :normalizer_ratio_u6_symplecticity => 1.25)
    fake = (metrics=m, status=:passed, message="ok", residual=0.0)
    io = IOBuffer(); d1 = dry.report_identities(fake, io; multipliers=mult, slugs=slugs)
    lines = split(String(take!(io)), "\n")
    @test count(l -> startswith(l, "TW-NORMALIZER"), lines) == 2
    @test lines[1] == "TW-IDENT " * rpad("a_row", 40) * " max=1.000000e-12 ratio=1.000000e-01 c=8 argmax=map 1"
    @test lines[3] == "TW-NORMALIZER u6_reconstruction ratio=3.500000e+00 c=64"
    @test lines[4] == "TW-NORMALIZER u6_symplecticity  ratio=1.250000e+00 c=32"
    @test lines[5] == "TW-TENTH above_tenth=1 above_quarter=0 above_half=0 above_one=0 of 2 [b_row]"
    @test startswith(lines[6], "TW-DIAG") && startswith(lines[7], "TW-KINDS") && startswith(lines[8], "TW-PINS")
    @test lines[8] == "TW-PINS dense6_unresolved=NA dense4_skipped=NA verdicts_consistent=NA verdicts_inconsistent=NA absolute_pins_checked=NA" && startswith(lines[9], "TW-DIGEST")
    path = joinpath(mktempdir(), "dry.tsv")
    @test dry.write_identities_tsv(fake, path; multipliers=mult, slugs=slugs) == 4
    rows = readlines(path)
    @test length(rows) == 5 && startswith(rows[2], "a_row\t") && startswith(rows[3], "b_row\t")
    @test rows[4] == "normalizer_u6_reconstruction\t3.50000000e+00\tNaN\t64\tanalysis normalizer"
    @test rows[5] == "normalizer_u6_symplecticity\t1.25000000e+00\tNaN\t32\tanalysis normalizer"
    delete!(m, :normalizer_ratio_u6_reconstruction); delete!(m, :normalizer_ratio_u6_symplecticity)
    io2 = IOBuffer(); d2 = dry.report_identities(fake, io2; multipliers=mult, slugs=slugs); s2 = String(take!(io2))
    @test occursin("TW-NORMALIZER u6_reconstruction ratio=NaN c=64\n", s2) && occursin("TW-NORMALIZER u6_symplecticity  ratio=NaN c=32\n", s2)
    @test occursin("TW-TENTH above_tenth=1 above_quarter=0 above_half=0 above_one=0 of 2 [b_row]\n", s2)
    @test d1 == d2 && d1 == dry.identity_digest(fake, [:a_row, :b_row])
    path2 = joinpath(mktempdir(), "dry2.tsv")
    @test dry.write_identities_tsv(fake, path2; multipliers=mult, slugs=slugs) == 4
    @test startswith(readlines(path2)[4], "normalizer_u6_reconstruction\tNaN\tNaN\t64\t")
end
@testset "Dense 6D map: the default path is :degraded by the uncertified heuristic, certified it :passed (F3, F4, dossier row 1)" begin
    M6 = _st4b_a_dense6()
    a = TwissDispersionAnalysis(strict=false)
    r = analyze(a, M6)
    @test r isa TwissDispersionResult && r isa Octopus.AbstractAnalysisResult
    @test r.status === :degraded && isempty(r.failures) && length(r.degradations) == 1
    @test occursin("uncertified", r.degradations[1]) && occursin("longitudinal_mode", r.degradations[1])
    @test occursin("canonical eigenvalue $(r.dispersion.longitudinal)", r.degradations[1]) && occursin("z-area", r.degradations[1])
    @test r.input == (form=:matrix, dimension=6, provenance=nothing)
    @test r.matrix == M6 && r.scaling.mode === :auto && r.matrix_scaled == Octopus._scale_map(r.scaling, M6)
    @test r.closed_orbit.reason === :not_requested && !Octopus.is_determined(r.closed_orbit)
    @test r.coasting isa Octopus.CoastingStructure && !r.coasting.holds
    @test r.dispersion isa Octopus.DispersionRoutes && r.dispersion.primary === :eigenplane
    @test all(x.status === :none for x in r.dispersion.routes)
    @test Octopus.is_determined(r.separation) && _st4b_a_val(r.separation).status === :none
    @test Octopus.is_determined(r.projected_optics) && Octopus.is_determined(r.ohmi) && Octopus.is_determined(r.transverse)
    @test r.covariance.reason === :not_requested && r.covariance_6d.reason === :not_requested
    @test r.diagnostics.symplectic_rule === :row_ratio && r.diagnostics.rho_M1 == r.clusters.rho_M1
    @test all(v <= t for (_, v, t) in r.diagnostics.residuals)
    @test Set(first.(r.diagnostics.residuals)) >= Set(["frame reconstruction (I1)", "frame symplecticity (E7)", "separation off-diagonal (K5)", "U_6 reconstruction", "U_6 symplecticity"])
    @test length(r.diagnostics.routes) == 5 && Octopus.is_determined(r.diagnostics.projection)
    proj = _st4b_a_val(r.diagnostics.projection)
    @test proj.h_difference == abs(proj.h_report - proj.h_separation) && proj.h_separation == _st4b_a_val(r.separation).h
    sel = _st4b_a_val(r.diagnostics.longitudinal_selection)
    @test !sel.certified && sel.rule === :max_signed_z_area && sel.selected == r.dispersion.longitudinal && length(sel.weights) == 3
    # certified by the index and by the tune: :passed, the same physics
    idx = r.dispersion.longitudinal
    mu_s = abs(angle(r.clusters.eigenvalues[idx]))                # the tune in (0, pi): the pair exp(-+ i mu_s) is one mode
    for lm in (idx, mu_s)
        rc = analyze(TwissDispersionAnalysis(longitudinal_mode=lm), M6)
        @test rc.status === :passed && isempty(rc.degradations) && isempty(rc.failures)
        @test _st4b_a_val(rc.diagnostics.longitudinal_selection).certified
        @test rc.dispersion.longitudinal in (idx, r.clusters.conjugate_partner[idx]) && rc.dispersion.longitudinal_cluster == r.dispersion.longitudinal_cluster
        @test _st4b_a_val(rc.physical.h) == _st4b_a_val(r.physical.h)
        @test _st4b_a_val(rc.physical.eta) == _st4b_a_val(r.physical.eta)
    end
    # the physical quantities: the analytic graph of the manufactured map is recovered through the back-transformation
    rec = r.scaling
    @test _st4b_a_val(r.physical.normalizer) == Octopus._unscale_normalizer(rec, _st4b_a_val(r.projected_optics).normalizer)
    @test _st4b_a_val(r.physical.zeta) == Octopus._unscale_crab_dispersion(rec, _st4b_a_val(r.separation).zeta)
    @test _st4b_a_val(r.physical.h) == Octopus._unscale_longitudinal_factor(rec, _st4b_a_val(r.separation).h)
    @test size(_st4b_a_val(r.physical.beta)) == (3, 3) && length(_st4b_a_val(r.physical.projectors)) == 3
    @test r.physical.tunes == collect(_st4b_a_val(r.projected_optics).tunes)
    # the physical graph: the back-transformed scaled graph, invariant under the physical matrix, consistent with
    # the physical zeta, eta and h (stage 9, U11b-1-1: the two lines here used to compute a scaled graph and drop it)
    sep = _st4b_a_val(r.separation); ph = r.physical
    @test Octopus.is_determined(ph.graph) && size(_st4b_a_val(ph.graph)) == (4, 2)
    Dp = _st4b_a_val(ph.graph)
    @test Dp == Octopus._unscale_graph(rec, hcat(sep.zeta, sep.eta ./ sep.h))
    @test Octopus._graph_invariance_residual(M6, Dp).normalized <= 64 * eps(Float64)
    @test isapprox(Dp, hcat(_st4b_a_val(ph.zeta), _st4b_a_val(ph.eta) ./ _st4b_a_val(ph.h)); rtol=1e-12)
    # normal modes: three, the third the synchrotron one, every vector an eigenvector of the scaled matrix
    for j in 1:3
        nm = normal_mode(r, j)
        @test nm isa NormalMode && nm.index == j && length(nm.vector) == 6 && length(nm.beta) == 3
        @test abs(nm.eigenvalue - exp(-im * nm.tune)) <= 4eps()
        @test nm.eigenvector_residual.normalized <= 64 * r.rho_M0 * cond(_st4b_a_val(r.projected_optics).normalizer)
        @test nm.real_pair == (real.(nm.vector), -imag.(nm.vector))
        @test abs(dot(nm.vector, Octopus._symplectic_form(6) * nm.vector) + 2im) <= 64eps() * norm(nm.vector)^2   # u' S u = -2i
    end
    @test normal_mode(r, 3).tune == r.physical.tunes[3]
    @test_throws ArgumentError normal_mode(r, 4)
    @test_throws ArgumentError normal_mode(r, 0)
    # matched covariance: the accessor and the option agree, both in the caller's coordinates
    em = (1e-9, 2e-9, 3e-6)
    Sigma = matched_covariance(r, em)
    re = analyze(TwissDispersionAnalysis(emittances=em, strict=false), M6)
    @test Octopus.is_determined(re.covariance) && Octopus.is_determined(re.covariance_6d)
    @test _st4b_a_val(re.physical.covariance) == Sigma
    @test _st4b_a_val(re.covariance) == _st4b_a_val(re.covariance_6d).sigma
    @test any(n == "covariance closure" for (n, _, _) in re.diagnostics.residuals)
    @test any(n == "(K14) zz identity" for (n, _, _) in re.diagnostics.residuals)
    # the judged closure is the RAW ||Ms Sigma Ms' - Sigma||_F (theory (K14) is the emittance-free zz identity, reported only)
    cl = re.diagnostics.residuals[findfirst(x -> x[1] == "covariance closure", re.diagnostics.residuals)]
    @test cl[2] == _st4b_a_val(re.covariance_6d).closure_residual && cl[2] <= cl[3]
    @test cl[3] == Octopus._COVARIANCE_ACCEPTANCE_MULTIPLIER * re.diagnostics.rho_M1 * cond(_st4b_a_val(re.projected_optics).normalizer) * max(1.0, norm(_st4b_a_val(re.covariance)))
    k14 = re.diagnostics.residuals[findfirst(x -> x[1] == "(K14) zz identity", re.diagnostics.residuals)]
    @test k14[2] == _st4b_a_val(re.covariance_6d).k14_residual && !("(K14) zz identity" in Octopus._VERDICT_RESIDUALS)
    # the closure scales with the emittances, the identity does not; the tolerance follows the closure
    re3 = analyze(TwissDispersionAnalysis(emittances=(1e3, 2e3, 3e3), longitudinal_mode=idx), M6)
    cl3 = re3.diagnostics.residuals[findfirst(x -> x[1] == "covariance closure", re3.diagnostics.residuals)]
    @test cl3[2] > 1e6 * cl[2] && cl3[3] > 1e3 * cl[3] && cl3[2] <= cl3[3]     # ||Sigma|| < 1 at the small emittances: max(1, .) = 1 there
    @test norm(M6 * Sigma * transpose(M6) - Sigma) <= 64 * eps() * cond(_st4b_a_val(re.physical.normalizer)) * norm(Sigma) * max(1, norm(M6))^2
    # a tune that matches no eigenvalue identifies no mode: refused at the boundary, naming the tunes
    for far in (2.5, 3.0)
        chords = sort([abs(l - exp(-im * far)) for l in r.clusters.eigenvalues])
        @test chords[1] > 0.5 * chords[3]                                  # the data: no half-gap margin (the partner is chords[2] or worse)
        efar = try; analyze(TwissDispersionAnalysis(longitudinal_mode=far), M6); nothing; catch e; e; end
        @test efar isa ArgumentError && occursin("identifies no mode", efar.msg) && occursin(string(round(r.physical.tunes[1]; digits=6))[1:6], efar.msg)
    end
    # a tune on a coasting map: the option is inactive there (its schema), so no tune is refused and the map is
    # analyzed as coasting exactly as under the default rule (stage 9, U7-1-6)
    Mco = _st4b_a_coasting(0.3).M
    rco0 = analyze(TwissDispersionAnalysis(), Mco)
    for lm in (0.05, 0.3, 1.5)
        rco = analyze(TwissDispersionAnalysis(longitudinal_mode=lm), Mco)
        @test rco.status === :passed && rco.coasting.holds && rco.dispersion.longitudinal == 0
        @test rco.diagnostics.longitudinal_selection.reason === :coasting_structure
        @test _st4b_a_entry(rco, :longitudinal_mode).status === _st4b_a_entry(rco0, :longitudinal_mode).status
        @test _st4b_a_val(rco.physical.eta) == _st4b_a_val(rco0.physical.eta)
    end
    rct = analyze(TwissDispersionAnalysis(longitudinal_mode=mu_s), M6)
    tc = _st4b_a_val(rct.diagnostics.longitudinal_selection).tune_chords
    @test tc isa Tuple && tc[1] <= 64eps() && tc[1] <= 0.5 * tc[2] && tc[2] > 0.1
    @test _st4b_a_val(r.diagnostics.longitudinal_selection).tune_chords === nothing
    @test _st4b_a_val(analyze(TwissDispersionAnalysis(longitudinal_mode=idx), M6).diagnostics.longitudinal_selection).tune_chords === nothing
    @test_throws ArgumentError matched_covariance(r, (1e-9, 2e-9))
    @test_throws ArgumentError matched_covariance(r, (1e-9, -2e-9, 1e-6))
    @test_throws ArgumentError analyze(TwissDispersionAnalysis(emittances=(1e-9, 2e-9)), M6)
end
@testset "Dense 4x4 map: no longitudinal notions, two normal modes, the 4D matched covariance, the presented form (F3 step 8, F7)" begin
    M4 = _st4b_a_dense4()
    r = analyze(TwissDispersionAnalysis(), M4)
    @test r.status === :passed && isempty(r.degradations)
    @test r.input.dimension == 4 && r.input.form === :matrix
    @test r.dispersion === nothing && r.separation === nothing && r.projected_optics === nothing
    @test r.ohmi === nothing && r.covariance_6d === nothing && r.coasting === nothing
    @test Octopus.is_determined(r.transverse)
    t = _st4b_a_val(r.transverse)
    @test t isa Octopus.TransverseOptics4D && Octopus.is_determined(t.frame) && Octopus.is_determined(t.closed_form)
    @test Octopus.is_determined(t.mais_ripken) && Octopus.is_determined(t.edwards_teng_normalizer)
    @test Octopus.is_determined(t.edwards_teng_map) && Octopus.is_determined(t.edwards_teng_direct)
    @test _st4b_a_val(t.preferred_form) in (1, 2) && t.rho_M0 == r.rho_M0
    @test r.physical.h.reason === :not_requested && r.physical.zeta.reason === :not_requested
    @test r.physical.eta.reason === :not_requested && r.physical.graph.reason === :not_requested
    @test r.diagnostics.longitudinal_selection.reason === :not_requested && r.diagnostics.projection.reason === :not_requested
    @test isempty(r.diagnostics.routes) && length(r.physical.tunes) == 2
    @test Set(first.(r.diagnostics.residuals)) == Set(["frame reconstruction (I1)", "frame symplecticity (E7)"])
    for name in (:longitudinal_mode, :mode_assignment, :dispersion_routes, :newton_max_iterations, :closed_orbit, :closed_orbit_atol, :emittances)
        @test _st4b_a_entry(r, name).status === :inactive_dependency
    end
    for name in (:scaling, :symplectic_rtol, :nonsymplectic, :map_uncertainty, :resolution_chord, :clusters, :preferred_form, :strict)
        @test _st4b_a_entry(r, name).status === :resolved
    end
    f = _st4b_a_val(t.frame)
    @test _st4b_a_val(r.physical.normalizer) == Octopus._unscale_normalizer(r.scaling, f.normalizer)
    @test size(_st4b_a_val(r.physical.beta)) == (2, 2)
    for j in 1:2
        nm = normal_mode(r, j)
        @test nm.index == j && nm.vector == f.vectors[j] && nm.tune == f.tunes[j] && nm.eigenvalue == f.eigenvalues[j]
        @test nm.projector == f.projectors[j] && nm.covariance == f.covariances[j]
        @test nm.beta == f.beta[j, :] && nm.signed_area == f.signed_areas[j, :] && nm.eigenvector_residual == f.eigenvector_residuals[j]
    end
    @test_throws ArgumentError normal_mode(r, 3)
    em = (1e-9, 2e-9)
    Sigma = matched_covariance(r, em)
    @test Sigma == Octopus._unscale_covariance(r.scaling, Octopus._matched_covariance_4d(f.normalizer, em))
    re = analyze(TwissDispersionAnalysis(emittances=em), M4)
    @test _st4b_a_val(re.physical.covariance) == Sigma && _st4b_a_val(re.covariance) == Octopus._matched_covariance_4d(f.normalizer, em)
    @test norm(M4 * Sigma * transpose(M4) - Sigma) <= 64 * eps() * cond(f.normalizer) * norm(Sigma) * max(1, norm(M4))^2
    cl4 = re.diagnostics.residuals[findfirst(x -> x[1] == "covariance closure", re.diagnostics.residuals)]
    @test cl4[2] <= cl4[3] && cl4[2] == norm(re.matrix_scaled * _st4b_a_val(re.covariance) * transpose(re.matrix_scaled) - _st4b_a_val(re.covariance))
    @test cl4[3] == Octopus._COVARIANCE_ACCEPTANCE_MULTIPLIER * re.diagnostics.rho_M1 * cond(f.normalizer) * max(1.0, norm(_st4b_a_val(re.covariance)))
    @test !any(x -> x[1] == "(K14) zz identity", re.diagnostics.residuals)     # a 4x4 map has no (K14)
    # the detuned FODO 4x4 (forms admissible (true, false)): an inadmissible Int form is unavailable :form_inadmissible
    # through analyze, the receipt reports 0, the report stays :resolved (F3 step 9); :auto presents form 1
    M4f = one_turn_matrix(_st4b_a_fodo()).matrix[1:4, 1:4]
    rfa = analyze(TwissDispersionAnalysis(), M4f)
    pf = _st4b_a_val(_st4b_a_val(rfa.transverse).edwards_teng_normalizer)
    @test (pf.form1.admissible, pf.form2.admissible) == (true, false) && _st4b_a_val(_st4b_a_val(rfa.transverse).preferred_form) == 1
    audit_f = ExecutionAudit()
    rfi = Ref{Any}(nothing)
    with_execution_audit(audit_f) do; rfi[] = analyze(TwissDispersionAnalysis(preferred_form=2), M4f); end
    tfi = _st4b_a_val(rfi[].transverse)
    @test !Octopus.is_determined(tfi.preferred_form) && tfi.preferred_form.reason === :form_inadmissible
    @test rfi[].physical.edwards_teng_R.reason === :form_inadmissible && rfi[].status === :passed
    @test _st4b_a_val(rfi[].diagnostics.edwards_teng).requested == 2 && _st4b_a_val(rfi[].diagnostics.edwards_teng).reported == 0
    vfi = _st4b_a_receipts(audit_f, :analysis_edwards_teng)
    @test length(vfi) == 1 && vfi[1].values.preferred_form == 2 && vfi[1].values.reported == 0 && vfi[1].values.admissible == (true, false)
    @test _st4b_a_entry(rfi[], :preferred_form).status === :resolved
    @test_throws ArgumentError matched_covariance(r, (1e-9, 2e-9, 3e-6))
    @test_throws ArgumentError analyze(TwissDispersionAnalysis(emittances=(1e-9, 2e-9, 3e-6)), M4)
    # the presented form follows the option; both forms are always computed
    pair = _st4b_a_val(t.edwards_teng_normalizer)
    auto = pair.form2.area_weight > pair.form1.area_weight ? 2 : 1
    @test _st4b_a_val(t.preferred_form) == auto
    for form in (1, 2)
        rf = analyze(TwissDispersionAnalysis(preferred_form=form), M4)
        tf = _st4b_a_val(rf.transverse)
        @test _st4b_a_val(tf.preferred_form) == form
        R = form == 1 ? pair.form1.R : pair.form2.R
        @test _st4b_a_val(rf.physical.edwards_teng_R) == Octopus._unscale_edwards_teng_R(rf.scaling, _st4b_a_val(R))
        @test _st4b_a_val(rf.diagnostics.edwards_teng).reported == form && _st4b_a_val(rf.diagnostics.edwards_teng).requested == form
    end
    @test _st4b_a_val(r.diagnostics.edwards_teng).route === :normalizer
    @test Octopus.is_determined(r.diagnostics.phase_validity)
end
@testset "Scaling: :none, :auto and an explicit tuple give the same physical quantities row by row (F3 step 11, F13)" begin
    # c measured on the dense 6D and 4x4 maps and the coasting map (report_4b_A.md, "Scaling invariance"; the fixer's
    # re-measurement with the normalizer row in report_4b_fixer.md): the worst row ratio is recorded there;
    # kappa = cond(U) max(1, ||M||)^2. D1 (measurement_table_4b.md section 2, c_scaling_test): the largest accepted
    # ratio over 332 rows of 11 fixtures at :auto and an explicit tuple is 110.7 (alpha, dense seed 20260912), so
    # the one-tenth rule puts c at or above 1107; 2048 (was 256, below the window). The normalizer row U -> C^-1 U~ of the design table is pinned DIRECTLY since the
    # stage 4b fix of the frame's phase convention (theory 6.2, `_rephase_mode`): before it the frame carried the
    # Schur solver's phases and the row differed by O(1) mode phases between scalings.
    c = 2048.0
    worst = Ref((0.0, :none))
    function rows(r)
        p = r.physical
        d = Dict{Symbol,Any}(:tunes => p.tunes)
        for name in (:normalizer, :beta, :alpha, :gamma, :edwards_teng_R, :covariance, :zeta, :eta, :h, :graph)
            q = getproperty(p, name)
            Octopus.is_determined(q) ? (d[name] = _st4b_a_val(q)) : (d[Symbol(name, :_reason)] = q.reason)   # a coasting map has no U_6 (its rows are the frame's on M_rr)
        end
        if Octopus.is_determined(p.projectors)
            for j in eachindex(_st4b_a_val(p.projectors))
                d[Symbol("P", j)] = _st4b_a_val(p.projectors)[j]; d[Symbol("G", j)] = _st4b_a_val(p.covariances)[j]
            end
        end
        return d
    end
    for (M, em) in ((_st4b_a_dense6(), (1e-9, 2e-9, 3e-6)), (_st4b_a_dense4(), (1e-9, 2e-9)), (_st4b_a_coasting(0.3).M, (1e-9, 2e-9, 3e-6)))
        d = size(M, 1)
        lm = d == 6 ? _st4b_a_certified(M).longitudinal_mode : :max_signed_z_area
        explicit = d == 6 ? (1.7, 0.4, 3.1) : (1.7, 0.4)
        results = [analyze(TwissDispersionAnalysis(scaling=s, longitudinal_mode=lm, emittances=em, strict=false), M) for s in (:none, :auto, explicit)]
        @test results[1].scaling.mode === :none && results[1].matrix_scaled == M
        @test results[2].scaling.mode === :auto
        @test results[3].scaling.mode === :explicit && results[3].scaling.factors == collect(explicit)
        @test all(r.status === results[1].status for r in results)
        ref = rows(results[1])
        pn = results[1].physical.normalizer                                # U_6, or the transverse frame's U_4 on a coasting map
        U = Octopus.is_determined(pn) ? _st4b_a_val(pn) : _st4b_a_val(_st4b_a_val(results[1].transverse).frame).normalizer
        kappa = cond(U) * max(1.0, norm(M))^2
        for r in results[2:3], (name, value) in rows(r)
            value isa Symbol && (@test value === ref[name]; continue)
            ratio = norm(value - ref[name]) / (eps() * kappa * max(1.0, norm(ref[name])))
            ratio > worst[][1] && (worst[] = (ratio, name))
            @test ratio <= c
        end
        # the receipt certifies the requested value under the option's own name
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            analyze(TwissDispersionAnalysis(scaling=explicit, longitudinal_mode=lm, strict=false), M)
        end
        rc = _st4b_a_receipts(audit, :analysis_scaling)
        @test length(rc) == 1 && rc[1].values.scaling == explicit && rc[1].values.mode === :explicit && rc[1].values.factors == explicit
        @test rc[1].backend === CPUThreadsBackend
    end
    @info "stage 4b Part A scaling invariance: worst row ratio (c eps kappa units)" worst[]
    # an explicit tuple of the wrong length for the dimension is refused at the boundary
    @test_throws ArgumentError analyze(TwissDispersionAnalysis(scaling=(1.0, 2.0)), _st4b_a_dense6())
    @test_throws ArgumentError analyze(TwissDispersionAnalysis(scaling=(1.0, 2.0, 3.0)), _st4b_a_dense4())
    # residuals stay in scaled coordinates: the defect is the scaled matrix's
    r = analyze(TwissDispersionAnalysis(scaling=(1.7, 0.4, 3.1), strict=false), _st4b_a_dense6())
    @test r.symplectic_defect == Octopus._DEFECT_T(Octopus._symplectic_defect(r.matrix_scaled))
    @test r.diagnostics.symplectic_defect == r.symplectic_defect
end
@testset "Linearized inputs: the :linearized form, the closed-orbit options, the finite-difference rule, the tuple form (F2, F3 steps 3 and 5)" begin
    M6 = _st4b_a_dense6()
    lm6 = one_turn_matrix((compile_runtime(Linear6DSpec(matrix=M6)),))
    @test lm6 isa LinearizedMap && lm6.provenance.map_uncertainty == 0.0
    r = analyze(TwissDispersionAnalysis(strict=false), lm6)
    @test r.input.form === :linearized && r.input.dimension == 6 && r.input.provenance === lm6.provenance
    @test Octopus.is_determined(r.closed_orbit) && _st4b_a_val(r.closed_orbit) == 0.0
    @test _st4b_a_entry(r, :closed_orbit).status === :resolved && _st4b_a_entry(r, :closed_orbit_atol).status === :resolved
    @test r.diagnostics.reference_point == lm6.provenance.point
    rb = analyze(TwissDispersionAnalysis(strict=false), M6)
    @test rb.diagnostics.reference_point == ntuple(_ -> 0.0, 6)
    @test _st4b_a_val(r.physical.h) == _st4b_a_val(rb.physical.h) || abs(_st4b_a_val(r.physical.h) - _st4b_a_val(rb.physical.h)) <= 64 * eps() * max(1, norm(M6))^2
    # the closed-orbit receipt exists ONLY on linearized input
    for (input, expected) in ((lm6, 1), (M6, 0))
        audit = ExecutionAudit()
        with_execution_audit(audit) do; analyze(TwissDispersionAnalysis(strict=false), input); end
        rc = _st4b_a_receipts(audit, :analysis_closed_orbit)
        @test length(rc) == expected
        expected == 1 && @test rc[1].values.closed_orbit === :require && rc[1].values.closed_orbit_atol === nothing && rc[1].values.residual == 0.0 && rc[1].values.action === :accepted
    end
    # the FODO tuple (a coasting map) through every entry form
    fodo = _st4b_a_fodo()
    lmf = one_turn_matrix(fodo)
    @test lmf.provenance.fixed_point_residual == ntuple(_ -> 0.0, 6)
    rf = analyze(TwissDispersionAnalysis(), lmf)
    rt = analyze(TwissDispersionAnalysis(), fodo)
    @test rf.status === :passed && rt.status === :passed && rt.input.form === :linearized
    @test rf.coasting.holds && rt.matrix == rf.matrix && rt.physical.tunes == rf.physical.tunes
    @test length(rf.physical.tunes) == 2 && all(0 < mu < pi for mu in rf.physical.tunes)
    rm = analyze(TwissDispersionAnalysis(), fodo; method=ComplexStepLinearization(), point=ntuple(_ -> 0.0, 6))
    @test rm.matrix == rf.matrix
    # a displaced expansion point on a nonlinear tuple: :require throws, :warn degrades with exactly one warning
    sx = _st4b_a_fodo_sext()
    lms = one_turn_matrix(sx; point=(1e-3, 0.0, 0.0, 0.0, 0.0, 0.0))
    # the residual is judged in SCALED coordinates (design "Input boundary" item 4): C r in the max norm
    res_phys = maximum(abs, lms.provenance.fixed_point_residual)
    res = maximum(abs, Octopus._scaling_matrix(Octopus._reciprocal_scaling(lms.matrix, :auto)) * collect(lms.provenance.fixed_point_residual))
    @test res > 0 && res != res_phys
    @test_throws ArgumentError analyze(TwissDispersionAnalysis(), lms)
    err = try; analyze(TwissDispersionAnalysis(), lms); nothing; catch e; e; end
    @test occursin("closed_orbit", err.msg) && occursin(string(res), err.msg) && !occursin(string(res_phys), err.msg)
    rw = @test_logs (:warn, r"not a fixed point") match_mode=:any analyze(TwissDispersionAnalysis(closed_orbit=:warn), lms)
    @test rw.status === :degraded && length(rw.degradations) == 1 && occursin("closed_orbit = :warn", rw.degradations[1])
    @test _st4b_a_val(rw.closed_orbit) == res
    audit = ExecutionAudit()
    @test_logs (:warn, r"not a fixed point") match_mode=:any with_execution_audit(audit) do
        analyze(TwissDispersionAnalysis(closed_orbit=:warn, closed_orbit_atol=1e-12), lms)
    end
    rc = _st4b_a_receipts(audit, :analysis_closed_orbit)
    @test length(rc) == 1 && rc[1].values.closed_orbit === :warn && rc[1].values.closed_orbit_atol == 1e-12 && rc[1].values.action === :warned
    @test rc[1].values.residual == res                                       # the scaled norm, as the result carries it
    # a generous explicit atol accepts the displaced point
    ra = analyze(TwissDispersionAnalysis(closed_orbit_atol=1.0), lms)
    @test ra.status === :passed && Octopus.is_determined(ra.closed_orbit)
    # the default atol rule at its consumer, on THIS fixture (2026-10-18 audit F-158/U30-3: the line here was
    # `_CLOSED_ORBIT_ATOL_MULTIPLIER * eps() * 1.0 > 0`, true for any positive constant): the :warn run's diagnostic
    # carries the tolerance it applied, its source :default, and the rule c eps max(1, max|C point|) in the SCALED
    # coordinates (the displaced point's max|C p| = 6.4e-4 here, so the floor 1 is the active factor); the residual
    # exceeds it, which is why the run warned
    co_default = _st4b_a_val(rw.diagnostics.closed_orbit)
    @test co_default.tolerance_source === :default && co_default.action === :warned
    @test co_default.tolerance == Octopus._CLOSED_ORBIT_ATOL_MULTIPLIER * eps() *
                                  max(1.0, maximum(abs, Octopus._scaling_matrix(rw.scaling) * collect(lms.provenance.point)))
    @test co_default.residual == res && co_default.residual > co_default.tolerance
    # finite differences: the truncation error is not roundoff, so a number is required
    lfd = one_turn_matrix(fodo; method=FiniteDifferenceLinearization(1e-6))
    @test lfd.provenance.method isa FiniteDifferenceLinearization
    @test_throws ArgumentError analyze(TwissDispersionAnalysis(), lfd)
    errfd = try; analyze(TwissDispersionAnalysis(), lfd); nothing; catch e; e; end
    @test occursin("symplectic_rtol", errfd.msg)
    rfd = analyze(TwissDispersionAnalysis(symplectic_rtol=1e-3), lfd)
    @test rfd.status === :passed && rfd.diagnostics.symplectic_rule === :frobenius && rfd.symplectic_defect.frobenius <= 1e-3
    # the provenance uncertainty folds into rho_M0
    @test rfd.rho_M0 >= lfd.provenance.map_uncertainty
    # the solenoid-bearing line of the stage 1 block runs under the default method (its map complex-steps cleanly)
    sol = (compile_runtime(DriftSpec(L=0.5)), compile_runtime(SolenoidSpec(L=1.3, ks=0.35)))
    rs = analyze(TwissDispersionAnalysis(strict=false), sol)
    @test rs isa TwissDispersionResult && rs.input.form === :linearized
end
@testset "Coasting maps: the stage 4a fixture and the DBA cell run the same separation path, not degraded, route options inactive (F3, F4, F6)" begin
    cst = _st4b_a_coasting(0.3)
    for (name, M) in (("stage 4a coasting", cst.M), ("DBA", one_turn_matrix(_st4b_a_dba()).matrix))
        r = analyze(TwissDispersionAnalysis(), M)
        @test r.status === :passed && isempty(r.degradations)
        @test r.coasting.holds
        @test all(x.status === :coasting_structure for x in r.dispersion.routes)
        @test r.dispersion.longitudinal == 0 && !Octopus.is_determined(r.dispersion.labels)
        @test Octopus.is_determined(r.separation)
        sep = _st4b_a_val(r.separation)
        @test sep.h == 1.0 && sep.zeta == zeros(4) && sep.status === :none
        @test sep.transverse_map == r.coasting.transverse_map              # the same code path: Mbar_beta == M_rr to the bit
        @test Octopus.is_determined(r.transverse) && Octopus.is_determined(_st4b_a_val(r.transverse).frame)
        @test _st4b_a_val(_st4b_a_val(r.transverse).frame).matrix == r.coasting.transverse_map
        @test !Octopus.is_determined(r.projected_optics) && r.projected_optics.reason === :unit_eigenvalue
        # design return table: "the transverse optics of M_rr" ARE presented in the caller's coordinates (the 4D frame's rows)
        fr_c = _st4b_a_val(_st4b_a_val(r.transverse).frame)
        rec4 = Octopus.ReciprocalScaling(r.scaling.mode, r.scaling.factors[1:2], 4)
        @test Octopus.is_determined(r.physical.normalizer) && _st4b_a_val(r.physical.normalizer) == Octopus._unscale_normalizer(rec4, fr_c.normalizer)
        @test size(_st4b_a_val(r.physical.beta)) == (2, 2) && size(_st4b_a_val(r.physical.alpha)) == (2, 2) && size(_st4b_a_val(r.physical.gamma)) == (2, 2)
        @test length(_st4b_a_val(r.physical.projectors)) == 2 && all(size(P) == (4, 4) for P in _st4b_a_val(r.physical.projectors))
        @test _st4b_a_val(r.physical.covariances) == [Octopus._unscale_covariance(rec4, G) for G in fr_c.covariances]
        # analyze(M_rr) as a 4x4 (M_rr of the coasting report is in SCALED coordinates, hence scaling = :none): the same frame
        r4c = analyze(TwissDispersionAnalysis(scaling=:none), r.coasting.transverse_map)
        b4c = _st4b_a_val(_st4b_a_val(r4c.transverse).frame).beta
        @test norm(b4c - fr_c.beta) <= 256 * eps() * cond(fr_c.normalizer) * norm(fr_c.beta)
        @test norm(_st4b_a_val(r4c.physical.beta) - fr_c.beta) <= 256 * eps() * cond(fr_c.normalizer) * norm(fr_c.beta)
        @test Octopus.is_determined(r.physical.eta) && Octopus.is_determined(r.physical.zeta) && _st4b_a_val(r.physical.h) == 1.0
        @test _st4b_a_val(r.physical.eta) == Octopus._unscale_momentum_dispersion(r.scaling, sep.eta)
        @test length(r.physical.tunes) == 2                                  # the transverse frame's tunes
        @test r.diagnostics.longitudinal_selection.reason === :coasting_structure
        for opt in (:longitudinal_mode, :mode_assignment, :dispersion_routes, :newton_max_iterations)
            @test _st4b_a_entry(r, opt).status === :inactive_dependency
        end
        @test _st4b_a_entry(r, :preferred_form).status === :resolved       # the frame on M_rr presents a pair
        audit = ExecutionAudit()
        with_execution_audit(audit) do; analyze(TwissDispersionAnalysis(), M); end
        @test isempty(_st4b_a_receipts(audit, :analysis_labels))
        @test isempty(_st4b_a_receipts(audit, :analysis_dispersion_routes))
        @test isempty(_st4b_a_receipts(audit, :analysis_newton))
        @test length(_st4b_a_receipts(audit, :analysis_edwards_teng)) == 1
        # modes 1 and 2 come from the frame on M_rr; mode 3 needs the 6D normalizer
        @test normal_mode(r, 1).vector == _st4b_a_val(_st4b_a_val(r.transverse).frame).vectors[1]
        @test_throws UndeterminedQuantityError normal_mode(r, 3)
        err = try; normal_mode(r, 3); nothing; catch e; e; end
        @test err.reason === :unit_eigenvalue
        @test_throws UndeterminedQuantityError matched_covariance(r, (1e-9, 2e-9, 3e-6))
        re = analyze(TwissDispersionAnalysis(emittances=(1e-9, 2e-9, 3e-6)), M)
        @test re.status === :passed && re.covariance.reason === :unit_eigenvalue && re.covariance_6d.reason === :unit_eigenvalue
        @test _st4b_a_entry(re, :emittances).status === :resolved
        # the DBA's dispersion is non-zero (bends), the stage 4a fixture's is the built eta
        @test norm(_st4b_a_val(r.physical.eta)) > 0
    end
    r = analyze(TwissDispersionAnalysis(), cst.M)
    S = _st4b_a_val(r.separation)
    kappa = max(1, norm(cst.M)) * norm(S.transformation) * norm(S.inverse)
    # c by the one-tenth rule of the Scaling testset above: measured 115.9 natively and 36.5 on the Haswell arm (fix
    # batch 4b, probes/TS/logs/measure_*.log), so c >= 1159, 2048; the former 256 sat 2.2x above the native value
    # inside the window that rule forbids (2026-10-18 audit F-159/U30-6)
    @test norm(_st4b_a_val(r.physical.eta) - cst.eta) <= 2048 * eps() * kappa
end
@testset "Coupled 6D assignment separates transverse ties and propagates the winning eigenplanes" begin
    U = kron([1 -1 0; 1 1 0; 0 0 sqrt(2)] / sqrt(2), I(2))
    M = U * _st4b_a_blockrot(0.73, 1.41, 0.27) * U'
    for policy in (:sequential, :global_signed_area), lm in (:max_signed_z_area, 0.27)
        r = analyze(TwissDispersionAnalysis(mode_assignment=policy, longitudinal_mode=lm), M)
        sel = determined_value(r.diagnostics.longitudinal_selection)
        lb = determined_value(r.dispersion.labels)
        @test !sel.tie && !sel.longitudinal_tie && sel.transverse_tie
        @test lb.tie && lb.transverse_tie && !lb.longitudinal_tie
        @test sel.certified == (lm isa Float64)
        @test sel.spectral_status === :all_resolved && sel.selected_resolved && sel.projection_regular
        @test abs(determined_value(sel.projection_condition) - 1) < 1e-12
        @test !any(occursin("longitudinal label tie", d) for d in r.degradations)
        @test norm(determined_value(r.physical.eta)) < 1e-12
    end
    f = Octopus._analysis_contract_fixtures(UInt64(20260911))
    @test analyze(TwissDispersionAnalysis(), f.assignment).dispersion.longitudinal == 2
    em = (1., 3., 7.)
    for lm in (:max_signed_z_area, 2, 5, 0.81)
        a = TwissDispersionAnalysis(mode_assignment=:global_signed_area, longitudinal_mode=lm, emittances=em)
        r = analyze(a, f.assignment)
        lb = determined_value(r.dispersion.labels)
        g = lb.assignment
        @test length(unique(row.permutation for row in g.scores)) == factorial(3)
        @test all(sort(collect(row.permutation)) == [1,2,3] for row in g.scores)
        @test all(row.score ≈ sum(lb.signed_areas[row.permutation[i], i] for i in 1:3) for row in g.scores)
        ranked = sort(filter(row -> row.eligible, g.scores); by=row -> -row.score)
        @test length(ranked) == (lm isa Symbol ? 6 : 2)
        @test g.winner == ranked[1].permutation == (lb.transverse..., lb.longitudinal)
        @test g.cycle === (lm isa Symbol ? :identity : :swap)
        @test g.score_gap ≈ ranked[1].score - ranked[2].score
        @test g.score_gap > g.tie_tolerance && !lb.tie
        @test r.dispersion.longitudinal == (lm isa Symbol ? 3 : 2)
        @test determined_value(r.diagnostics.longitudinal_selection).certified == !(lm isa Symbol)
        @test r.physical.tunes ≈ r.dispersion.tunes atol=1e-12
        modes = [normal_mode(r,i) for i in 1:3]
        @test all(norm(modes[i].signed_area - lb.signed_areas[g.winner[i],:]) < 1e-12 for i in 1:3)
        @test modes[3].projector[1:4,6] ≈ determined_value(r.dispersion.eta) atol=1e-12
        @test sum(em[i]*modes[i].covariance for i in 1:3) ≈ determined_value(r.covariance) atol=1e-12
    end
    a = TwissDispersionAnalysis(mode_assignment=:global_signed_area)
    for X in (f.coasting, f.matrix4, f.repeated)
        r = analyze(a, X)
        @test _st4b_a_entry(r, :mode_assignment).status === :inactive_dependency
        @test r.dispersion === nothing || !is_determined(r.dispersion.labels)
    end
    # The barred frame's larger x-area can belong to the other
    # physical mode. Unequal emittances must follow the assigned rows.
    function mix(i,j,t)
        A = Matrix(1.0I,3,3)
        A[[i,j],[i,j]] = _st4b_a_rot(-t)
        return kron(A,I(2))
    end
    for (angles, options, order) in (
        ((0.5,-0.8,1.4), (;), (3,2,1)),
        ((0.9,-0.2,1.1), (;mode_assignment=:global_signed_area,longitudinal_mode=1.27), (2,1,3)),
        ((0.1,-0.5,0.7), (;clusters=[[1,2,5,6],[3,4]]), (1,2,3)))
        W = mix(1,2,angles[1])*mix(1,3,angles[2])*mix(2,3,angles[3])
        mu = [0.37,0.81,1.27]
        r = analyze(TwissDispersionAnalysis(;options..., emittances=em, scaling=:none), W*_st4b_a_blockrot(mu...)*W')
        @test r.physical.tunes ≈ mu[collect(order)] atol=1e-12
        @test r.physical.tunes ≈ r.dispersion.tunes atol=1e-12
        @test r.dispersion.longitudinal == order[3]
        expected = sum(em[i] * (W[:,2j-1:2j] * W[:,2j-1:2j]') for (i,j) in enumerate(order))
        @test determined_value(r.covariance) ≈ expected atol=1e-11
    end
    repeated = _st4b_a_blockrot(0.73,1.41,0.73)
    for lm in (:max_signed_z_area, 0.73, 1)
        r = analyze(TwissDispersionAnalysis(mode_assignment=:global_signed_area, longitudinal_mode=lm), repeated)
        @test !is_determined(r.dispersion.labels) && is_ambiguous(r.physical.eta)
        @test !determined_value(r.diagnostics.longitudinal_selection).certified
    end
    for opts in ((;resolution_chord=Inf), (;resolution_chord=2.), (;clusters=[[1,6],[2,5],[3,4]]))
        @test_throws ArgumentError analyze(TwissDispersionAnalysis(;mode_assignment=:global_signed_area,opts...), repeated)
    end
    # The spectator at 1.41 stays outside a close unresolved doublet.
    W = mix(2,3,0.06)*mix(1,3,0.3)
    nearby = W * _st4b_a_blockrot(0.73-1e-13,1.41,0.73) * W'
    doublet = analyze(TwissDispersionAnalysis(scaling=:none,mode_assignment=:global_signed_area),nearby)
    @test ambiguity_set(doublet.physical.eta).multiplicity == 2
    @test length(doublet.clusters.clusters) == 2
    # RF scan point where the separated frame lost accuracy at small h.
    # The acceptance checks must still use the original 6D input map.
    path = joinpath(pkgdir(Octopus),"validation","reference","coupled_6d","maps.tsv")
    row = only(filter(line -> startswith(line,"ring_235\t"),readlines(path)))
    ring = reshape(parse.(Float64,split(last(split(row,'\t')),',')),6,6)
    for policy in (:sequential, :global_signed_area)
        r = analyze(TwissDispersionAnalysis(mode_assignment=policy, longitudinal_mode=1, scaling=:none,
                    symplectic_rtol=1e-10, dispersion_routes=(:eigenplane,)), ring)
        @test r.status === :passed
        @test 0.001 < determined_value(r.physical.h) < 0.002
        o = determined_value(r.projected_optics)
        R = _st4b_a_blockrot(o.tunes...)
        @test o.reconstruction == Octopus._invariance_residual(ring,o.normalizer,R)
    end
    tie = analyze(a, _st4b_a_prescribed(0.5).M)
    @test determined_value(tie.dispersion.labels).assignment.longitudinal_tie
    @test determined_value(tie.diagnostics.longitudinal_selection).tie
end
@testset "Prescribed h = 0.05: the heuristic is uncertified and degraded, the tune certifies and recovers the analytic triple (F4 amendment, row 7)" begin
    p = _st4b_a_prescribed(0.05)
    r = analyze(TwissDispersionAnalysis(strict=false), p.M)
    @test r.status === :degraded && isempty(r.failures)
    unc = filter(s -> occursin("uncertified", s), r.degradations)
    @test length(unc) == 1 && occursin("longitudinal_mode", unc[1]) && occursin("z-area", unc[1]) && occursin("certify", unc[1])
    sel = _st4b_a_val(r.diagnostics.longitudinal_selection)
    @test !sel.certified && sel.rule === :max_signed_z_area && sel.selected == r.dispersion.longitudinal
    # by (K12) kappa_sz = h = 0.05: the heuristic picks a betatron mode, so the eigenplane it publishes is NOT the prescribed one
    @test abs(_st4b_a_val(r.physical.h) - p.h) > 0.1
    # the tune certifies: the synchrotron eigenvalue is exp(-i mu_s) with mu_s = -mus[3] = 0.94
    mu_s = -p.mus[3]
    rc = analyze(TwissDispersionAnalysis(longitudinal_mode=mu_s), p.M)
    # the certified run is :degraded by exactly the "another branch" Newton degradation (record item 2; pinned, no escape)
    @test rc.status === :degraded && length(rc.degradations) == 1 && occursin("another invariant plane", rc.degradations[1]) && occursin(":newton", rc.degradations[1])
    @test !any(occursin("label tie", s) for s in rc.degradations)          # a tie limits the heuristic only; under the tune rule no z-area tie is declared (stage 9, U5-1-2)
    # the tie has a positive fixture: h = 1/2 gives z-areas (1/2, 1/2, 0), the heuristic declares the tie and is degraded by it
    r_tie = analyze(TwissDispersionAnalysis(strict=false), _st4b_a_prescribed(0.5).M)
    @test r_tie.status === :degraded && count(s -> occursin("label tie", s), r_tie.degradations) == 1
    @test _st4b_a_val(r_tie.diagnostics.longitudinal_selection).tie && !_st4b_a_val(r_tie.diagnostics.longitudinal_selection).certified
    r_tie_c = analyze(TwissDispersionAnalysis(longitudinal_mode=mu_s, strict=false), _st4b_a_prescribed(0.5).M)
    @test !any(occursin("label tie", s) for s in r_tie_c.degradations) && !_st4b_a_val(r_tie_c.diagnostics.longitudinal_selection).tie   # explicit selection: no z-area tie (U5-1-2)
    @test _st4b_a_val(rc.diagnostics.longitudinal_selection).certified
    @test abs(abs(angle(rc.clusters.eigenvalues[rc.dispersion.longitudinal])) - mu_s) <= 64eps()
    sep = _st4b_a_val(rc.separation)
    kappa = max(1, norm(p.M)) * norm(sep.transformation) * norm(sep.inverse)
    @test abs(_st4b_a_val(rc.physical.h) - p.h) <= 64 * eps() * kappa
    @test norm(_st4b_a_val(rc.physical.zeta) - p.zeta) <= 64 * eps() * kappa
    @test norm(_st4b_a_val(rc.physical.eta) - p.eta) <= 64 * eps() * kappa
    @test norm(_st4b_a_val(rc.physical.graph) - hcat(p.zeta, p.eta ./ p.h)) <= 64 * eps() * kappa / p.h
    @test abs(mod(rc.physical.tunes[3], 2pi) - mod(p.mus[3], 2pi)) <= 64eps()   # the kernel reports the synchrotron tune in [0, 2pi)
    # the labels receipt certifies the tune under the option's own name
    audit = ExecutionAudit()
    with_execution_audit(audit) do; analyze(TwissDispersionAnalysis(longitudinal_mode=mu_s), p.M); end
    rc_l = _st4b_a_receipts(audit, :analysis_labels)
    @test length(rc_l) == 1 && rc_l[1].values.longitudinal_mode == mu_s && rc_l[1].values.certified && rc_l[1].values.selected == rc.dispersion.longitudinal
    @test rc_l[1].values.rule === :explicit && length(rc_l[1].values.weights) == 3
    # the same by index
    ri = analyze(TwissDispersionAnalysis(longitudinal_mode=rc.dispersion.longitudinal, strict=false), p.M)
    @test _st4b_a_val(ri.physical.h) == _st4b_a_val(rc.physical.h)
    # an index outside the spectrum is refused at the boundary
    @test_throws ArgumentError analyze(TwissDispersionAnalysis(longitudinal_mode=7), p.M)
    # the iterative routes on the heuristic's mode: neither lands on another branch here (the set is EMPTY on this
    # fixture, asserted; 2026-10-18 audit F-157/U30-5: the loop below iterated nothing and the comment promised a
    # check the data does not provide), so the heuristic run carries no "another invariant plane" degradation at
    # all; the route-naming rule (record item 2) is pinned non-vacuously on the certified run, `other_c` below
    other = [x.route for x in r.dispersion.routes if x.route in (:newton, :fixed_point) && x.status === :not_invariant && occursin("another branch", x.detail)]
    @test isempty(other) && !any(s -> occursin("another invariant plane", s), r.degradations)
    # a route that simply did not converge is NOT an "another branch" degradation
    nonconv = [x.route for x in r.dispersion.routes if x.status === :not_invariant && !occursin("another branch", x.detail)]
    for route in nonconv
        @test !any(s -> occursin(":$(route)", s), r.degradations)
    end
    # the certified run's Newton found another branch (the (D15) initializer starts elsewhere): degraded, named, no escape
    other_c = [x.route for x in rc.dispersion.routes if x.route in (:newton, :fixed_point) && x.status === :not_invariant && occursin("another branch", x.detail)]
    @test other_c == [:newton]
    @test all(any(s -> occursin("another invariant plane", s) && occursin(":$(route)", s), rc.degradations) for route in other_c)
    # the diagnostics carry both h values and every route's coefficient condition (record items 3, 5)
    proj = _st4b_a_val(rc.diagnostics.projection)
    @test abs(proj.h_report - p.h) <= 64 * eps() * kappa && proj.h_separation == sep.h
    @test length(rc.diagnostics.routes) == 5 && all(Octopus.is_determined(row.coefficient_condition) && _st4b_a_val(row.coefficient_condition) >= 0 for row in rc.diagnostics.routes)
end
@testset "Stage 9 follow-up (the DBA-ring example check): the heuristic's degradation message is unconditional and names the index semantics" begin
    # Finding 1 of the example check (2026-09-16): the message said "uncertified for h < 1/2" while the code never certifies
    # the heuristic for any h (`lm isa Symbol -> certified = false`); the example printed it beside h = 1.03. It now says so
    # unconditionally, and says which index `longitudinal_mode` takes (finding 2: the canonical eigenvalue index, the
    # position in result.clusters.eigenvalues, not the normal_mode number). Three fixtures: h = 1.03 (the example's ring,
    # the DBA cell closed by a thin RF cavity), h = 0.05 (a betatron mode wins the z-area) and the dense stable map.
    beta0, gamma0 = reference_beta_gamma(3.0e9, PMASS_EV)
    ring = (_st4b_a_dba()..., compile_runtime(ThinRFCavitySpec(400.0e6; strength=0.02, gamma0=gamma0)))
    for M in (ring, _st4b_a_prescribed(0.05).M, _st4b_a_dense6())
        r = analyze(TwissDispersionAnalysis(strict=false), M)
        @test r.status === :degraded && isempty(r.failures)
        unc = filter(s -> occursin("uncertified longitudinal selection", s), r.degradations)
        @test length(unc) == 1
        @test occursin("never certified on its own, whatever h", unc[1])
        @test !occursin("uncertified for h", unc[1])
        @test occursin("canonical eigenvalue index, the position in result.clusters.eigenvalues, not the normal_mode number", unc[1])
        @test occursin("canonical eigenvalue $(r.dispersion.longitudinal) (cluster", unc[1]) && occursin("z-area", unc[1])
        sel = _st4b_a_val(r.diagnostics.longitudinal_selection)
        @test !sel.certified && "uncertified longitudinal selection: " * sel.detail == unc[1]
    end
    # h = 1.03 on the ring: the heuristic's pick IS the synchrotron mode (normal_mode 3). The reported index is the pair
    # member with Im > 0 (the cluster half, mode_clusters.jl), which is the oriented eigenvalue exp(-i mu_3) only when
    # mu_3 > pi: true on the ring (mu_s = 6.01), false on the reversed ring (inv(M), mu_s = 0.27), where the oriented
    # member is the partner (the review of the example check, R2 major). The example prints the pair (echoed member,
    # partner) and checks membership, not equality; either member certifies the same mode.
    rr = analyze(TwissDispersionAnalysis(strict=false), ring)
    @test _st4b_a_val(rr.physical.h) > 0.5
    for (M, above_pi) in ((ring, true), (inv(rr.matrix), false))
        r = analyze(TwissDispersionAnalysis(strict=false), M)
        L = r.dispersion.longitudinal
        @test L > 0 && imag(r.clusters.eigenvalues[L]) > 0
        rc = analyze(TwissDispersionAnalysis(strict=false, longitudinal_mode=L), M)
        @test rc.status === :passed && rc.dispersion.longitudinal == L
        m3 = normal_mode(rc, 3)
        k3 = argmin(abs.(rc.clusters.eigenvalues .- m3.eigenvalue))
        @test (m3.tune > pi) == above_pi
        @test (k3 == L) == above_pi && L in (k3, rc.clusters.conjugate_partner[k3])
        rp = analyze(TwissDispersionAnalysis(strict=false, longitudinal_mode=rc.clusters.conjugate_partner[L]), M)
        @test rp.status === :passed && rp.dispersion.longitudinal == L
        @test isapprox(_st4b_a_val(rp.physical.h), _st4b_a_val(rc.physical.h); rtol=1e-12)
    end
    # the example's guard (finding 3): with no RF the DBA cell is coasting and nothing is selected (longitudinal == 0,
    # the selection unavailable with :coasting_structure); with the opposite RF sign the longitudinal cluster is
    # unstable and again nothing is selected, so the guard reports the analysis's reason instead of calling it coasting
    r0 = analyze(TwissDispersionAnalysis(strict=false), _st4b_a_dba())
    @test r0.status === :passed && r0.dispersion.longitudinal == 0
    @test r0.diagnostics.longitudinal_selection.reason === :coasting_structure
    rneg = analyze(TwissDispersionAnalysis(strict=false),
                   (_st4b_a_dba()..., compile_runtime(ThinRFCavitySpec(400.0e6; strength=-0.02, gamma0=gamma0))))
    @test rneg.status === :degraded && rneg.dispersion.longitudinal == 0
    @test rneg.diagnostics.longitudinal_selection.reason !== :coasting_structure && any(s -> occursin("unstable", s), rneg.degradations)
    # the rule constant's docstring carries the same two statements
    doc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, :_LONGITUDINAL_RULES)))
    @test occursin("NEVER certified on its own", doc) && occursin("not the `normal_mode` number", doc)
end
@testset "Reason table: one fixture per reason the pipeline can emit, the set seen equals DETERMINATION_REASONS minus :none and the three kernel-level reasons (F13)" begin
    # DERIVED from the constant (2026-10-18 audit F-158/U30-9: a hand-written 12-member literal under a title that
    # said "the set the docstrings claim"; the docstring tie is the `documented(:DETERMINATION_REASONS)` pin of the
    # vocabulary testset): every reason the constant declares must be seen here, except :none and the three
    # kernel-level reasons (:graph_isotropic, :zero_projection, :not_derived_for_cluster) that have no
    # analyze-level fixture in this table; their kernels are tested where they are emitted (stage 9, U11b-2-3). A
    # reason added to the constant without a fixture here fails this testset by name.
    kernel_only = Set([:graph_isotropic, :zero_projection, :not_derived_for_cluster])
    @test all(in(Octopus.DETERMINATION_REASONS), kernel_only)
    claimed = setdiff(Set(Octopus.DETERMINATION_REASONS), kernel_only, Set([:none]))
    @test length(claimed) == 13                                     # the twelve analyze-level reasons of 2026-10-18 + :error_not_bounded (plan step 7)
    seen = Set{Symbol}()
    function collect!(r)
        for f in (r.closed_orbit, r.transverse, r.separation, r.projected_optics, r.ohmi, r.covariance_6d, r.covariance,
                  r.physical.normalizer, r.physical.eta, r.physical.h, r.physical.edwards_teng_R, r.diagnostics.longitudinal_selection,
                  r.physical.eta_error, r.physical.eta_error_aposteriori)
            f === nothing && continue
            f.reason === :none || push!(seen, f.reason)
        end
        r.dispersion === nothing && return r
        for x in r.dispersion.routes; x.status in (:none,) || push!(seen, x.status); end
        Octopus.is_determined(r.dispersion.eta) || push!(seen, r.dispersion.eta.reason)
        Octopus.is_determined(r.transverse) && (t = _st4b_a_val(r.transverse); Octopus.is_determined(t.preferred_form) || push!(seen, t.preferred_form.reason))
        return r
    end
    a = TwissDispersionAnalysis(strict=false)
    # synchrotron tune degenerate with a betatron tune: the ambiguity set under :cluster_unresolved; dispersion_interval works on it
    W = Octopus._manufactured_symplectic_map(MersenneTwister(_ST4B_SEED + 1000), 6; scale=0.1).M
    Mamb = W * _st4b_a_blockrot(0.72, -1.3, 0.72) * Octopus._symplectic_inverse(W)
    ramb = collect!(analyze(TwissDispersionAnalysis(longitudinal_mode=0.72, strict=false), Mamb))
    @test ramb.status === :degraded && Octopus.is_ambiguous(ramb.dispersion.eta) && ramb.dispersion.eta.reason === :cluster_unresolved
    @test !Octopus.is_determined(ramb.separation) && ramb.separation.reason === :cluster_unresolved
    @test Octopus.is_ambiguous(ramb.physical.eta)
    lo, hi = dispersion_interval(ramb.physical.eta, [0.0, 1.0, 0.0, 0.0])
    @test lo < hi && isfinite(lo) && isfinite(hi)
    @test any(s -> occursin(":cluster_unresolved", s), ramb.degradations)
    @test _st4b_a_entry(ramb, :preferred_form).status === :inactive_dependency
    # the repeated betatron pair: the synchrotron dispersion is unique (design row 3), the barred frame is not
    rrep = collect!(analyze(a, _st4b_a_repeated()))
    @test rrep.status === :degraded && Octopus.is_determined(rrep.dispersion.eta) && rrep.projected_optics.reason === :cluster_unresolved
    # indefinite, hyperbolic, shear (unit eigenvalue, not coasting): degraded, never failed, the reason on every piece
    for (M, reason) in ((_st4b_a_indefinite(), :indefinite_cluster), (_st4b_a_hyperbolic(), :unstable_spectrum), (_st4b_a_shear_unit(), :unit_eigenvalue))
        r = collect!(analyze(a, M))
        @test r.status === :degraded && isempty(r.failures)
        @test r.transverse.reason === reason && r.separation.reason === reason && r.projected_optics.reason === reason
        @test r.physical.eta.reason === reason && r.physical.h.reason === reason
        @test any(s -> occursin(":$(reason)", s), r.degradations)
        @test !r.coasting.holds
    end
    # the defective spectator (stage 3's Jordan pair inside a coupled 6x6 map): :unresolved_defective on the frame, the
    # normalizer and the presented form, while the dispersion is unique (the longitudinal cluster is resolved) (stage 9, U11b-2-3)
    Wd = Octopus._manufactured_symplectic_map(MersenneTwister(_ST4_SEED + 2000), 6; scale=0.1).M
    rdef = collect!(analyze(a, Wd * _st4_block_diag(_st3_defective_spectator(0.9), _st4_rot(-1.3)) * Octopus._symplectic_inverse(Wd)))
    @test rdef.status === :degraded && rdef.projected_optics.reason === :unresolved_defective && rdef.physical.normalizer.reason === :unresolved_defective
    @test Octopus.is_determined(rdef.dispersion.eta) && any(s -> occursin(":unresolved_defective", s), rdef.degradations)
    @test _st4b_a_val(rdef.transverse).frame.reason === :unresolved_defective && _st4b_a_entry(rdef, :preferred_form).status === :inactive_dependency
    # singular projection (h = 0): the primary route's reason, the polynomial route :singular_coefficient, no separation
    Msg = _st4b_a_singular()
    rsg = collect!(analyze(TwissDispersionAnalysis(longitudinal_mode=0.9, strict=false), Msg))
    @test rsg.status === :degraded && rsg.separation.reason === :singular_longitudinal_projection
    @test any(x -> x.route === :polynomial && x.status === :singular_coefficient, rsg.dispersion.routes)
    @test any(s -> occursin(":singular_longitudinal_projection", s), rsg.degradations)
    # a route subset: the unselected routes are :route_not_selected, not a degradation
    rsub = collect!(analyze(TwissDispersionAnalysis(dispersion_routes=(:eigenplane,), longitudinal_mode=_st4b_a_certified(_st4b_a_dense6()).longitudinal_mode), _st4b_a_dense6()))
    @test rsub.status === :passed && count(x -> x.status === :route_not_selected, rsub.dispersion.routes) == 4
    @test _st4b_a_entry(rsub, :newton_max_iterations).status === :inactive_dependency
    # negative h beyond the positivity floor: the Ohmi factor is :form_inadmissible, the analysis itself is not degraded by it
    pneg = _st4b_a_prescribed(-1.0)
    rneg = collect!(analyze(TwissDispersionAnalysis(longitudinal_mode=-pneg.mus[3], strict=false), pneg.M))
    @test rneg.ohmi.reason === :form_inadmissible && Octopus.is_determined(rneg.separation)
    # coasting and the 4x4 map: :coasting_structure, :unit_eigenvalue and :not_requested
    collect!(analyze(a, _st4b_a_coasting(0.3).M)); collect!(analyze(a, _st4b_a_dense4()))
    # the near-non-symplectic map: :not_invariant on the routes
    collect!(analyze(TwissDispersionAnalysis(nonsymplectic=:flag, symplectic_rtol=1e-3, strict=false), _st4b_a_perturbed()))
    # the D12 weak cavity (the identity contract's construction): certified, its stated error :error_not_bounded (plan step 7)
    let c = TwissDispersionIdentityContract(), co = Octopus._identity_contract_coasting(c.seed)
        Mc = Octopus._identity_contract_mcal(zeros(4), co.eta)
        weak = Mc * Octopus._identity_contract_blockdiag(co.A4, [1.0 0.7; -1e-6 1 - 0.7e-6]) * Octopus._symplectic_inverse(Mc)
        rw = collect!(analyze(a, weak))
        @test Octopus.is_determined(rw.physical.eta) && rw.physical.eta_error.reason === :error_not_bounded
    end
    @test seen == claimed
    @test all(reason in Octopus.DETERMINATION_REASONS for reason in seen)
end
@testset "Verdict and strictness: the near-non-symplectic map fails, strict throws the same result, :flag degrades, :error throws (F4, row 11)" begin
    Mp = _st4b_a_perturbed()
    # :error is the default: a defect above the tolerance is an ArgumentError naming the rule and the tolerance
    err = try; analyze(TwissDispersionAnalysis(), Mp); nothing; catch e; e; end
    @test err isa ArgumentError && occursin("row_ratio", err.msg) && occursin("nonsymplectic", err.msg)
    err2 = try; analyze(TwissDispersionAnalysis(symplectic_rtol=1e-9), Mp); nothing; catch e; e; end
    @test err2 isa ArgumentError && occursin("frobenius", err2.msg) && occursin("1.0e-9", err2.msg)
    # :flag with a loose rtol: the flag degrades, the (K5) separation fails: :failed
    a_false = TwissDispersionAnalysis(nonsymplectic=:flag, symplectic_rtol=1e-9, strict=false)   # the defect (~1e-6) is above 1e-9: flagged
    r = analyze(a_false, Mp)
    @test r.status === :failed && !isempty(r.failures)
    @test any(s -> occursin("nonsymplectic = :flag", s), r.degradations)
    @test r.diagnostics.symplectic_rule === :frobenius && r.symplectic_defect.frobenius > 0
    a_true = TwissDispersionAnalysis(nonsymplectic=:flag, symplectic_rtol=1e-9, strict=true)
    @test_throws OpticsAnalysisError analyze(a_true, Mp)
    e = try; analyze(a_true, Mp); nothing; catch x; x; end
    @test e isa OpticsAnalysisError && e.result isa TwissDispersionResult && e.failures == e.result.failures
    @test e.result.status === :failed && e.result.failures == r.failures && e.result.degradations == r.degradations
    @test e.result.matrix_scaled == r.matrix_scaled && e.result.analysis === a_true
    msg = sprint(showerror, e)
    @test occursin("OpticsAnalysisError", msg) && occursin(string(length(e.failures)), msg) && occursin(".result", msg)
    # the strictness receipt carries the option and the outcome
    audit = ExecutionAudit()
    with_execution_audit(audit) do; analyze(a_false, Mp); end
    rs = _st4b_a_receipts(audit, :analysis_strictness)
    @test length(rs) == 1 && rs[1].values.strict == false && rs[1].values.outcome === :failed
    rsc = _st4b_a_receipts(audit, :analysis_symplectic_check)
    @test length(rsc) == 1 && rsc[1].values.symplectic_rtol == 1e-9 && rsc[1].values.nonsymplectic === :flag
    @test rsc[1].values.rule === :frobenius && rsc[1].values.action === :flagged && rsc[1].values.defect == r.symplectic_defect
    # a passing run: the flag is inactive in effect (accepted), the outcome :passed
    audit2 = ExecutionAudit()
    a_cert = _st4b_a_certified(_st4b_a_dense6(); nonsymplectic=:flag)      # built outside the audit: one run, one receipt
    with_execution_audit(audit2) do; analyze(a_cert, _st4b_a_dense6()); end
    @test _st4b_a_receipts(audit2, :analysis_symplectic_check)[1].values.action === :accepted
    @test _st4b_a_receipts(audit2, :analysis_strictness)[1].values.outcome === :passed
    # the verdict is recomputable from the residual triples: a frame residual above its acceptance is a failure
    r0 = analyze(TwissDispersionAnalysis(), _st4b_a_dense4())
    d0 = r0.diagnostics
    @test Octopus._analysis_verdict(r0.analysis, d0, String[])[1] === :passed
    @test Octopus._analysis_verdict(r0.analysis, d0, ["a limitation"]) == (:degraded, String[])
    bumped = [(n, n == "frame reconstruction (I1)" ? 2t : v, t) for (n, v, t) in d0.residuals]
    dbad = Octopus.AnalysisDiagnostics(d0.convention, d0.reference_point, d0.symplectic_defect, d0.symplectic_rule, d0.unit_circle_departure,
                                       d0.rho_M0, d0.rho_M1, bumped, d0.resolution, d0.longitudinal_selection, d0.edwards_teng,
                                       d0.projection, d0.phase_validity, d0.routes, d0.closed_orbit)
    status, failures = Octopus._analysis_verdict(r0.analysis, dbad, String[])
    @test status === :failed && length(failures) == 1 && occursin("frame reconstruction (I1)", failures[1])
    bumped2 = [(n, n == "frame symplecticity (E7)" ? 2t : v, t) for (n, v, t) in d0.residuals]
    dbad2 = Octopus.AnalysisDiagnostics(d0.convention, d0.reference_point, d0.symplectic_defect, d0.symplectic_rule, d0.unit_circle_departure,
                                        d0.rho_M0, d0.rho_M1, bumped2, d0.resolution, d0.longitudinal_selection, d0.edwards_teng,
                                        d0.projection, d0.phase_validity, d0.routes, d0.closed_orbit)
    @test Octopus._analysis_verdict(r0.analysis, dbad2, String[])[1] === :failed
    @test Octopus._analysis_verdict(r0.analysis, d0, String[]; primary_status=:not_invariant)[1] === :failed
    @test Octopus._analysis_verdict(r0.analysis, d0, String[]; separation_status=:not_invariant)[1] === :failed
    # the acceptance constants are the ones the triples carry; the kappa of a backward error is 1 (the (I1) rows),
    # the symplecticity rows carry cond(U) (experiences.md: the kappa is the condition number of the quantity COMPARED)
    f = _st4b_a_val(_st4b_a_val(r0.transverse).frame)
    tol_of(d, name) = d.residuals[findfirst(x -> x[1] == name, d.residuals)][3]
    @test tol_of(d0, "frame reconstruction (I1)") == Octopus._FRAME_ACCEPTANCE_MULTIPLIER * d0.rho_M1
    @test tol_of(d0, "frame symplecticity (E7)") == Octopus._FRAME_ACCEPTANCE_MULTIPLIER * d0.rho_M1 * cond(f.normalizer)
    r6 = analyze(_st4b_a_certified(_st4b_a_dense6()), _st4b_a_dense6())
    @test tol_of(r6.diagnostics, "U_6 reconstruction") == Octopus._NORMALIZER_ACCEPTANCE_MULTIPLIER * r6.diagnostics.rho_M1
    @test tol_of(r6.diagnostics, "U_6 symplecticity") == Octopus._NORMALIZER_ACCEPTANCE_MULTIPLIER * r6.diagnostics.rho_M1 * cond(_st4b_a_val(r6.projected_optics).normalizer)
    # every name the verdict judges is judged: bump each _VERDICT_RESIDUALS triple of a certified 6D result with
    # emittances (all five names present) and the verdict fails naming it; the reported-only triples are not judged
    r6e = analyze(_st4b_a_certified(_st4b_a_dense6(); emittances=(1e-9, 2e-9, 3e-6)), _st4b_a_dense6())
    d6 = r6e.diagnostics
    @test Set(Octopus._VERDICT_RESIDUALS) <= Set(first.(d6.residuals)) && length(Octopus._VERDICT_RESIDUALS) == 5
    @test Octopus._analysis_verdict(r6e.analysis, d6, String[])[1] === :passed
    rebuild(d, res) = Octopus.AnalysisDiagnostics(d.convention, d.reference_point, d.symplectic_defect, d.symplectic_rule, d.unit_circle_departure,
                                                   d.rho_M0, d.rho_M1, res, d.resolution, d.longitudinal_selection, d.edwards_teng,
                                                   d.projection, d.phase_validity, d.routes, d.closed_orbit)
    for name in Octopus._VERDICT_RESIDUALS
        dj = rebuild(d6, [(n, n == name ? 2t : v, t) for (n, v, t) in d6.residuals])
        st, fl = Octopus._analysis_verdict(r6e.analysis, dj, String[])
        @test st === :failed && length(fl) == 1 && occursin(name, fl[1])
    end
    for name in ("(K14) zz identity", "separation off-diagonal (K5)", "triple consistency (K7)", "primary route invariance (I1)")
        @test any(x -> x[1] == name, d6.residuals)
        @test Octopus._analysis_verdict(r6e.analysis, rebuild(d6, [(n, n == name ? 2t : v, t) for (n, v, t) in d6.residuals]), String[])[1] === :passed
    end
    # the (K7) row carries the tolerance its kernel used, c_K7 eps max(1, ||zeta|| ||eta||), not the K5 kappa (stage 9, U6-2)
    let s6 = _st4b_a_val(r6e.separation)
        k7 = d6.residuals[findfirst(x -> x[1] == "triple consistency (K7)", d6.residuals)]
        k5 = d6.residuals[findfirst(x -> x[1] == "separation off-diagonal (K5)", d6.residuals)]
        @test k7[3] == Octopus._TRIPLE_CONSISTENCY_MULTIPLIER * eps() * max(1.0, norm(s6.zeta) * norm(s6.eta)) && k7[2] <= k7[3]
        @test k5[3] == Octopus._SEPARATION_RESIDUAL_MULTIPLIER * eps() * max(1.0, norm(r6e.clusters.matrix)) * norm(s6.transformation) * norm(s6.inverse)
        @test k7[3] < k5[3]
    end
end
@testset "Receipts: one probe per option, the requested value under the option's own name, absent where inactive (F5)" begin
    M6 = _st4b_a_dense6()
    idx = _st4b_a_certified(M6).longitudinal_mode
    function receipts(analysis, input)
        audit = ExecutionAudit()
        with_execution_audit(audit) do; analyze(analysis, input); end
        return execution_receipts(audit)
    end
    only(rs, consumer) = (v = filter(r -> r.consumer === consumer, rs); @test length(v) == 1; v[1].values)
    rs = receipts(TwissDispersionAnalysis(scaling=:none, symplectic_rtol=1e-6, nonsymplectic=:flag, map_uncertainty=1e-14,
                                          resolution_chord=1e-2, longitudinal_mode=idx, preferred_form=2,
                                          dispersion_routes=(:eigenplane, :newton), newton_max_iterations=7,
                                          emittances=(1e-9, 2e-9, 3e-6), strict=false), M6)
    @test all(r.backend === CPUThreadsBackend for r in rs)
    @test Set(r.consumer for r in rs) == setdiff(Set(Octopus._ANALYSIS_CONSUMERS), Set([:analysis_closed_orbit]))
    v = only(rs, :analysis_scaling); @test v.scaling === :none && v.mode === :none && v.factors == (1.0, 1.0, 1.0)
    v = only(rs, :analysis_symplectic_check); @test v.symplectic_rtol == 1e-6 && v.nonsymplectic === :flag && v.rule === :frobenius && v.action === :accepted
    v = only(rs, :analysis_cluster_resolution)
    @test v.resolution_chord == 1e-2 && v.map_uncertainty == 1e-14 && v.clusters === :auto && v.rho_M0 >= 1e-14 && v.rho_M1 >= v.rho_M0 && v.forced == false
    v = only(rs, :analysis_labels); @test v.longitudinal_mode == idx && v.certified && v.selected == idx && v.rule === :explicit && length(v.weights) == 3
    v = only(rs, :analysis_dispersion_routes); @test v.dispersion_routes == (:eigenplane, :newton) && v.executed == (:eigenplane, :newton)
    v = only(rs, :analysis_newton); @test v.newton_max_iterations == 7 && 0 <= v.used <= 7
    # the cap BINDS: the dense map's Newton route needs more than 3 iterations, so a cap of 3 stops it there
    # (the route is then :not_invariant, not a failure and not an "another branch" degradation)
    rn_cap = Ref{Any}(nothing); audit_cap = ExecutionAudit()
    with_execution_audit(audit_cap) do; rn_cap[] = analyze(TwissDispersionAnalysis(newton_max_iterations=3, longitudinal_mode=idx), M6); end
    v_cap = only(execution_receipts(audit_cap), :analysis_newton)
    @test v_cap.newton_max_iterations == 3 && v_cap.used == 3
    newton_of(r) = r.dispersion.routes[findfirst(x -> x.route === :newton, r.dispersion.routes)]
    @test newton_of(rn_cap[]).iterations == 3 && newton_of(rn_cap[]).status === :not_invariant && rn_cap[].status === :passed
    rn_def = analyze(TwissDispersionAnalysis(longitudinal_mode=idx), M6)
    @test newton_of(rn_def).iterations > 3 && newton_of(rn_def).status === :none
    v = only(rs, :analysis_edwards_teng); @test v.preferred_form == 2 && v.reported == 2 && v.admissible == (true, true)
    v = only(rs, :analysis_covariance); @test v.emittances == (1e-9, 2e-9, 3e-6)
    v = only(rs, :analysis_strictness); @test v.strict == false && v.outcome === :passed
    # the default run: :auto values, no newton receipt when :newton is not selected, no covariance receipt without emittances
    rd = receipts(TwissDispersionAnalysis(dispersion_routes=(:eigenplane, :polynomial), strict=false), M6)
    @test only(rd, :analysis_scaling).scaling === :auto && only(rd, :analysis_scaling).mode === :auto
    @test only(rd, :analysis_symplectic_check).symplectic_rtol === nothing && only(rd, :analysis_symplectic_check).rule === :row_ratio
    @test only(rd, :analysis_labels).longitudinal_mode === :max_signed_z_area && !only(rd, :analysis_labels).certified
    @test only(rd, :analysis_dispersion_routes).executed == (:eigenplane, :polynomial)
    @test isempty(filter(r -> r.consumer === :analysis_newton, rd))
    @test isempty(filter(r -> r.consumer === :analysis_covariance, rd))
    @test only(rd, :analysis_edwards_teng).preferred_form === :auto
    @test only(rd, :analysis_strictness).strict == false && only(rd, :analysis_strictness).outcome === :degraded
    # an explicit partition: the receipt carries the PARTITION the consumer read (F5), not a marker; Inf forces
    r0 = analyze(TwissDispersionAnalysis(strict=false), M6)
    part = [c.members for c in r0.clusters.clusters]
    @test only(receipts(TwissDispersionAnalysis(clusters=part, strict=false), M6), :analysis_cluster_resolution).clusters == part
    rf = receipts(TwissDispersionAnalysis(resolution_chord=Inf, strict=false), _st4b_a_repeated())
    @test only(rf, :analysis_cluster_resolution).resolution_chord == Inf && only(rf, :analysis_cluster_resolution).forced == true
    # map_uncertainty moves rho_M0 in the receipt
    @test only(receipts(TwissDispersionAnalysis(map_uncertainty=1e-9, strict=false), M6), :analysis_cluster_resolution).rho_M0 >= 1e-9
    @test only(receipts(TwissDispersionAnalysis(strict=false), M6), :analysis_cluster_resolution).rho_M0 < 1e-9
    # 4x4: no labels, routes, newton receipts; the Edwards-Teng and covariance ones exist
    r4 = receipts(TwissDispersionAnalysis(emittances=(1e-9, 2e-9)), _st4b_a_dense4())
    @test Set(r.consumer for r in r4) == Set([:analysis_scaling, :analysis_symplectic_check, :analysis_cluster_resolution,
                                              :analysis_edwards_teng, :analysis_covariance, :analysis_strictness])
    @test only(r4, :analysis_covariance).emittances == (1e-9, 2e-9)
    # a blocked frame: no Edwards-Teng receipt (the option is inactive), the report agrees
    ri = receipts(TwissDispersionAnalysis(strict=false), _st4b_a_indefinite())
    @test isempty(filter(r -> r.consumer === :analysis_edwards_teng, ri))
    @test _st4b_a_entry(analyze(TwissDispersionAnalysis(strict=false), _st4b_a_indefinite()), :preferred_form).status === :inactive_dependency
    # outside an audit nothing is recorded and analyze is unaffected
    @test analyze(TwissDispersionAnalysis(strict=false), M6).status === :degraded
    # the receipt's NamedTuple keys are exactly the fixed fields of F5
    fields = Dict(:analysis_scaling => (:scaling, :mode, :factors), :analysis_symplectic_check => (:symplectic_rtol, :nonsymplectic, :rule, :defect, :action),
                  :analysis_cluster_resolution => (:resolution_chord, :map_uncertainty, :clusters, :rho_M0, :rho_M1, :forced),
                  :analysis_labels => (:longitudinal_mode, :rule, :certified, :selected, :weights, :mode_assignment), :analysis_edwards_teng => (:preferred_form, :reported, :admissible),
                  :analysis_dispersion_routes => (:dispersion_routes, :executed), :analysis_newton => (:newton_max_iterations, :used),
                  :analysis_covariance => (:emittances,), :analysis_strictness => (:strict, :outcome))
    for r in rs; @test keys(r.values) == fields[r.consumer]; end
    rl = receipts(TwissDispersionAnalysis(strict=false), one_turn_matrix((compile_runtime(Linear6DSpec(matrix=M6)),)))
    @test keys(only(rl, :analysis_closed_orbit)) == (:closed_orbit, :closed_orbit_atol, :effective_atol, :residual, :action)
end
@testset "Configuration report: the statuses per option on the four input forms, never :inactive (F6)" begin
    M6 = _st4b_a_dense6()
    forms = (matrix=analyze(TwissDispersionAnalysis(strict=false), M6),
             linearized=analyze(TwissDispersionAnalysis(strict=false), one_turn_matrix((compile_runtime(Linear6DSpec(matrix=M6)),))),
             matrix4=analyze(TwissDispersionAnalysis(), _st4b_a_dense4()),
             coasting=analyze(TwissDispersionAnalysis(), _st4b_a_coasting(0.3).M))
    always = (:scaling, :symplectic_rtol, :nonsymplectic, :map_uncertainty, :resolution_chord, :clusters, :strict)
    inactive = Dict(:matrix => Set([:closed_orbit, :closed_orbit_atol, :emittances]),
                    :linearized => Set([:emittances]),
                    :matrix4 => Set([:closed_orbit, :closed_orbit_atol, :longitudinal_mode, :mode_assignment, :dispersion_routes, :newton_max_iterations, :emittances]),
                    :coasting => Set([:closed_orbit, :closed_orbit_atol, :longitudinal_mode, :mode_assignment, :dispersion_routes, :newton_max_iterations, :emittances]))
    for (form, r) in pairs(forms)
        rep = configuration_report(r)
        @test rep === r.configuration && length(rep) == length(fieldnames(TwissDispersionAnalysis))
        @test Set(e.name for e in rep) == Set(fieldnames(TwissDispersionAnalysis))
        @test all(e.status in Octopus.CONFIGURATION_STATUSES for e in rep)
        @test all(e.status !== :inactive for e in rep)
        @test Set(e.name for e in rep if e.status === :inactive_dependency) == inactive[form]
        @test all(e.status === :resolved for e in rep if e.name in always)
        @test all(!isempty(e.reason) for e in rep if e.status === :inactive_dependency)
        @test all(isempty(e.reason) for e in rep if e.status === :resolved)
        for e in rep
            @test e.requested === getproperty(r.analysis, e.name) || isequal(e.requested, getproperty(r.analysis, e.name))
            @test e.consumer === analysis_option_schema(TwissDispersionAnalysis)[e.name].consumer
        end
    end
    # the amendment: resolution_chord stays :resolved under an explicit partition
    part = [c.members for c in forms.matrix.clusters.clusters]
    rp = analyze(TwissDispersionAnalysis(clusters=part, strict=false), M6)
    @test _st4b_a_entry(rp, :resolution_chord).status === :resolved && _st4b_a_entry(rp, :clusters).status === :resolved
    # emittances given: :resolved; newton executed: :resolved
    re = analyze(TwissDispersionAnalysis(emittances=(1e-9, 2e-9, 3e-6), strict=false), M6)
    @test _st4b_a_entry(re, :emittances).status === :resolved && _st4b_a_entry(re, :newton_max_iterations).status === :resolved
    # a blocked frame: preferred_form inactive with a reason
    ri = analyze(TwissDispersionAnalysis(strict=false), _st4b_a_indefinite())
    @test _st4b_a_entry(ri, :preferred_form).status === :inactive_dependency && occursin("Edwards-Teng", _st4b_a_entry(ri, :preferred_form).reason)
    # every status a live report produces is in the declared set (the suite's global check, locally)
    statuses = Set(e.status for r in forms for e in r.configuration)
    @test statuses == Set([:resolved, :inactive_dependency])
end
@testset "Explicit partitions promise the grouping only; a forced resolution is a degradation (F3 steps 6-8, row 14)" begin
    M6 = _st4b_a_dense6()
    r0 = analyze(TwissDispersionAnalysis(strict=false), M6)
    part = [c.members for c in r0.clusters.clusters]
    @test all(length(g) == 2 for g in part) && all(r0.clusters.conjugate_partner[g[1]] == g[2] for g in part)
    rp = analyze(TwissDispersionAnalysis(clusters=part, strict=false), M6)
    @test rp.clusters.partition_source !== :auto && [c.members for c in rp.clusters.clusters] == part
    @test rp.status === r0.status && Octopus.is_determined(rp.separation) && Octopus.is_determined(rp.projected_optics)
    @test _st4b_a_val(rp.physical.h) == _st4b_a_val(r0.physical.h)
    # a partition that is not closed under conjugation is the kernel's ArgumentError, thrown through analyze
    @test_throws ArgumentError analyze(TwissDispersionAnalysis(clusters=[[1, 2], [3, 4], [5, 6]], strict=false), M6)
    # a union of two conjugate pairs: the classification is still COMPUTED (stage 3), the grouping is promised.
    # Both outcomes are ASSERTED on fixtures of their own rather than selected from the artifact (2026-10-18 audit
    # F-157/U30-2: the `if classification in (:indefinite, :unresolved)` guard was false on the dense map, so the
    # degradation-naming assertion never ran). (i) The dense stable map: every pairwise union is :definite (same
    # Krein sense) and no degradation names the cluster.
    union = [vcat(part[1], part[2]), part[3]]
    ru = analyze(TwissDispersionAnalysis(clusters=union, strict=false), M6)
    @test [sort(c.members) for c in ru.clusters.clusters] == [sort(g) for g in union]
    @test ru.clusters.clusters[1].classification === :definite
    @test !any(s -> occursin("cluster 1", s) && occursin("indefinite", s), ru.degradations)   # (the heuristic's own degradation names "(cluster 1; signed z-area ...)")
    # (ii) a same-sense pair forced together with the opposite-sense one: the union is :indefinite, the result is
    # :degraded and the degradation names "cluster 1" (the `clusters` option's docstring: "an explicit union of
    # far-apart pairs with a mixed Gram is :indefinite")
    Mo6 = _st4b_a_opposite6()
    ro = analyze(TwissDispersionAnalysis(strict=false), Mo6)
    parto = [c.members for c in ro.clusters.clusters]
    @test length(parto) == 3 && all(c.classification === :definite for c in ro.clusters.clusters)
    ruo = analyze(TwissDispersionAnalysis(clusters=[vcat(parto[1], parto[2]), parto[3]], strict=false), Mo6)
    @test ruo.clusters.clusters[1].classification === :indefinite
    @test ruo.status === :degraded && count(s -> occursin("cluster 1", s) && occursin("indefinite", s), ruo.degradations) == 1
    # 4x4: the explicit union blocks the frame exactly when _frame_availability of the explicit report returns a reason
    M4 = _st4b_a_dense4()
    r4 = analyze(TwissDispersionAnalysis(strict=false), M4)
    part4 = [c.members for c in r4.clusters.clusters]
    rp4 = analyze(TwissDispersionAnalysis(clusters=part4, strict=false), M4)
    @test Octopus.is_determined(_st4b_a_val(rp4.transverse).frame)
    @test _st4b_a_val(_st4b_a_val(rp4.transverse).frame).normalizer == _st4b_a_val(_st4b_a_val(r4.transverse).frame).normalizer
    # Both arms of that rule are ASSERTED, each on a fixture of its own, rather
    # than selected from the artifact (2026-10-18 audit F-156: on the dense
    # stable 4x4 the explicit union is :definite, so the blocking arm never ran
    # and twiss_dispersion_analysis.jl's "explicit partition blocks the frame"
    # branch was exercised by no test). (i) The dense stable map: same-sense
    # modes, the union classifies :definite, nothing blocks, the frame stands.
    ru4 = analyze(TwissDispersionAnalysis(clusters=[[1, 2, 3, 4]], strict=false), M4)
    @test ru4.clusters.clusters[1].classification === :definite
    @test Octopus._frame_availability(ru4.clusters) === nothing
    @test Octopus.is_determined(_st4b_a_val(ru4.transverse).frame)
    # (ii) Two modes rotating in OPPOSITE senses at distinct tunes (0.73 and
    # -1.41: the auto partition leaves two singletons and the frame is
    # determined), forced into one explicit cluster: the union is :indefinite
    # (Gram signs [-1, 1]), the frame is blocked with the cluster's reason and
    # the "explicit partition" detail, and the presented form reports the
    # inactive dependency.
    Mo4 = _st4b_a_bd(_st4b_a_rot(0.73), _st4b_a_rot(-1.41))
    @test Octopus.is_determined(_st4b_a_val(analyze(TwissDispersionAnalysis(strict=false), Mo4).transverse).frame)
    ro4 = analyze(TwissDispersionAnalysis(clusters=[[1, 2, 3, 4]], strict=false), Mo4)
    blocked = Octopus._frame_availability(ro4.clusters)
    @test blocked !== nothing && blocked[1] === :indefinite_cluster
    @test !Octopus.is_determined(_st4b_a_val(ro4.transverse).frame)
    @test _st4b_a_val(ro4.transverse).frame.reason === :indefinite_cluster
    @test occursin("explicit partition", _st4b_a_val(ro4.transverse).frame.detail)
    @test _st4b_a_entry(ro4, :preferred_form).status === :inactive_dependency
    # the same rule on a genuinely blocked explicit report: the indefinite 4D union of stage 3
    Mi4 = _st4b_a_bd(_st4b_a_rot(0.73), _st4b_a_rot(-0.73))
    ri4 = analyze(TwissDispersionAnalysis(strict=false), Mi4)
    @test ri4.status === :degraded
    # stage 9, U11b-2-1: the earlier line here was a tautology; the frame and the presented form carry the cluster's reason
    @test !Octopus.is_determined(_st4b_a_val(ri4.transverse).frame) && _st4b_a_val(ri4.transverse).frame.reason === :indefinite_cluster
    @test _st4b_a_val(ri4.transverse).preferred_form.reason === :indefinite_cluster && ri4.physical.normalizer.reason === :indefinite_cluster
    # forced: resolution_chord = Inf resolves the repeated betatron pair and the result says so
    rf = analyze(TwissDispersionAnalysis(resolution_chord=Inf, strict=false), _st4b_a_repeated())
    @test any(c.forced for c in rf.clusters.clusters) && rf.status === :degraded
    @test any(s -> occursin("forced", s), rf.degradations)
    @test any(x -> x[1] == "resolution_chord" && x[2] == Inf, rf.diagnostics.resolution)
    @test any(x -> occursin("forced", x[1]) && x[2] == 1.0, rf.diagnostics.resolution)
    rn = analyze(TwissDispersionAnalysis(strict=false), _st4b_a_repeated())
    @test !any(c.forced for c in rn.clusters.clusters) && !any(s -> occursin("forced", s), rn.degradations)
    # map_uncertainty is folded into rho_M0 and every scale downstream
    ru = analyze(TwissDispersionAnalysis(map_uncertainty=1e-8, strict=false), M6)
    @test ru.rho_M0 >= 1e-8 && ru.diagnostics.rho_M0 == ru.rho_M0 && ru.clusters.rho_M0 == ru.rho_M0
    @test ru.diagnostics.rho_M1 >= ru.rho_M0
    @test r0.rho_M0 < 1e-8
end
@testset "Resolved multi-member clusters (fix batch 2026-10-19 W): each mode names its own eigenvalue, longitudinal_mode = k selects it, the projector route keeps per-mode traces, the selection text quotes the selected mode (F-192, F-176, F-177)" begin
    # A weakly coupled block-diagonal map: betatron phases 0.73 and 1.41, synchrotron phase 0.05 (canonical order by angle:
    # 1 = e^{0.05 i}, 2 = e^{0.73 i}, 3 = e^{1.41 i}, 4..6 their conjugates), conjugated by exp(S H) at scale 0.05 so the
    # dispersion is non-zero and every route has work to do. The default chord leaves three singletons; the explicit
    # partitions below merge two same-sense pairs into a definite cluster of multiplicity two that the default chord
    # RESOLVES (its internal chord is ~1e-13), the configuration the audit found tagged by position (F-192), averaged in
    # the projector route's trace list (F-176) and misquoted by the selection text (F-177).
    Msym = Octopus._manufactured_symplectic_map(MersenneTwister(11), 6; scale=0.05).M
    M = Msym * _st4b_a_blockrot(0.73, 1.41, 0.05) * Octopus._symplectic_inverse(Msym)
    ref = analyze(TwissDispersionAnalysis(longitudinal_mode=1, strict=false), M)
    ev = ref.clusters.eigenvalues
    @test ref.status === :passed && all(length(c.half_members) == 1 for c in ref.clusters.clusters)
    @test abs(angle(ev[1]) - 0.05) <= 1e-12 && abs(angle(ev[2]) - 0.73) <= 1e-12 && abs(angle(ev[3]) - 1.41) <= 1e-12
    eps_M = eps() * max(1.0, norm(M))
    # F-192 at the kernel through the public option: the synchrotron pair {1, 6} merged with the x pair {2, 5}
    part_sx = [[1, 2, 5, 6], [3, 4]]
    rp = analyze(TwissDispersionAnalysis(clusters=part_sx, longitudinal_mode=1, strict=false), M)
    big = rp.clusters.clusters[findfirst(c -> length(c.half_members) == 2, rp.clusters.clusters)]
    @test big.classification === :definite && big.resolved && !big.forced && big.half_members == [1, 2]
    @test sort([m.index for m in _st4b_a_val(big.modes)]) == big.half_members
    for m in _st4b_a_val(big.modes)
        @test Octopus._pair_gap(ev[m.index], m.eigenvalue) < big.internal_gap / 2             # the tag's own certification
        @test Octopus._pair_gap(ev[m.index], m.eigenvalue) <= 64 * eps_M                       # measured 0
        @test abs(2cos(m.tune) - 2cos(angle(ev[m.index]))) <= 64 * eps_M                       # the index names the mode's trace
    end
    # F-192 through analyze: longitudinal_mode = k (either member of a conjugate pair) computes the dispersion of the mode
    # k names; the unfixed tree returned the OTHER member of the resolved cluster (tau_s 1.4903 for the synchrotron request,
    # 1.9975 for the betatron one) and reported the swap as a frame failure rather than naming it.
    for (k, mu) in ((1, 0.05), (6, 0.05), (2, 0.73))
        r = analyze(TwissDispersionAnalysis(clusters=part_sx, longitudinal_mode=k, strict=false), M)
        @test r.dispersion.longitudinal == (imag(ev[k]) > 0 ? k : r.clusters.conjugate_partner[k]) && r.dispersion.longitudinal_cluster == 1
        @test abs(_st4b_a_val(r.dispersion.tau_s) - 2cos(mu)) <= 64 * eps_M
        if mu == 0.05
            # the same mode as the auto-clustered reference: the same triple, the same verdict, every route agreeing
            @test r.status === :passed
            @test norm(_st4b_a_val(r.dispersion.eta) - _st4b_a_val(ref.dispersion.eta), Inf) <= 64 * eps_M     # measured 2.2e-16 (ratio 6e-3)
            @test norm(_st4b_a_val(r.dispersion.zeta) - _st4b_a_val(ref.dispersion.zeta), Inf) <= 64 * eps_M   # measured 1.7e-16 (ratio 5e-3)
            @test abs(_st4b_a_val(r.dispersion.h) - _st4b_a_val(ref.dispersion.h)) <= 64 * eps_M                # measured 4.4e-16 (ratio 1.3e-2)
            @test all(rt.status === :none for rt in r.dispersion.routes)
        end
    end
    # F-176: the two betatron pairs merged into a resolved cluster of multiplicity two; the projector route's three traces
    # are the modes' own Re(rho + 1 / rho). The unfixed list repeated the cluster's first trace and then replaced it by the
    # average through the trace identity, so the route ran on wrong factors and reported a garbage graph as :not_invariant
    # (gaps [1.092, 1.092] against the true [0.507, 1.677]) while `degradations` said nothing.
    rb = analyze(TwissDispersionAnalysis(clusters=[[2, 3, 4, 5], [1, 6]], longitudinal_mode=1, strict=false), M)
    cb = rb.clusters.clusters[findfirst(c -> length(c.half_members) == 2, rb.clusters.clusters)]
    @test cb.classification === :definite && cb.resolved && rb.dispersion.longitudinal == 1
    pr = rb.dispersion.routes[findfirst(rt -> rt.route === :projector, rb.dispersion.routes)]
    ep = rb.dispersion.routes[findfirst(rt -> rt.route === :eigenplane, rb.dispersion.routes)]
    @test pr.status === :none && ep.status === :none
    @test norm(sort(pr.singular_values) - sort(abs.(2cos(0.05) .- [2cos(0.73), 2cos(1.41)])), Inf) <= 64 * eps_M
    @test norm(_st4b_a_val(pr.eta) - _st4b_a_val(ep.eta), Inf) <= 64 * eps_M                 # measured 1.2e-16 (ratio 3e-3)
    @test norm(_st4b_a_val(pr.zeta) - _st4b_a_val(ep.zeta), Inf) <= 64 * eps_M               # measured 4.2e-17 (ratio 1e-3)
    @test abs(_st4b_a_val(pr.h) - _st4b_a_val(ep.h)) <= 64 * eps_M                           # measured 1.1e-16 (ratio 3e-3)
    @test rb.status === :passed && all(rt.status === :none for rt in rb.dispersion.routes)
    # the (D17) trace-cubic diagnostic reads the same per-mode traces (its first-eigenvalue rule left one root unmatched and
    # the residual at the trace gap, 0.507, on both partitions; the suite's c_cubic = 64 at kappa max(1, ||M||)^3)
    @test rb.dispersion.trace_cubic_residual <= 64 * eps() * max(1.0, norm(M))^3                    # measured 1.55e-15 (ratio 7e-3; 0.507 unfixed)
    @test rp.dispersion.trace_cubic_residual <= 64 * eps() * max(1.0, norm(M))^3                    # measured 1.55e-15 (ratio 7e-3; 0.507 unfixed)
    # the projector route INSIDE the resolved multi-member cluster (the synchrotron pair merged with the x pair) has three
    # distinct traces too: the selected mode's own, never the cluster's doubled trace (gap 0, :singular_coefficient)
    prp = rp.dispersion.routes[findfirst(rt -> rt.route === :projector, rp.dispersion.routes)]
    @test prp.status === :none && norm(sort(prp.singular_values) - sort(abs.(2cos(0.05) .- [2cos(0.73), 2cos(1.41)])), Inf) <= 64 * eps_M
    # F-177: the synchrotron pair second in canonical order (phase 0.9, between 0.73 and 1.41) and the betatron pairs merged,
    # so the resolved-mode order is (x, y, s) and the selected mode (position 3) is not at its cluster's position (2): the
    # heuristic's text quotes the SELECTED mode's signed z-area, which is h by (K12); the unfixed text quoted the z-area at
    # the cluster position (a betatron mode's, -7e-4 against h = 0.998).
    M2 = Msym * _st4b_a_blockrot(0.73, 1.41, 0.9) * Octopus._symplectic_inverse(Msym)
    rd = analyze(TwissDispersionAnalysis(clusters=[[1, 3, 4, 6], [2, 5]], strict=false), M2)
    sel = _st4b_a_val(rd.diagnostics.longitudinal_selection)
    lb = _st4b_a_val(rd.dispersion.labels)
    @test sel.rule === :max_signed_z_area && rd.dispersion.longitudinal == 2 && rd.dispersion.longitudinal_cluster == 2 && lb.longitudinal == 3
    quoted = match(r"signed z-area (\S+)\)", sel.detail)
    @test quoted !== nothing
    @test quoted !== nothing && parse(Float64, quoted.captures[1]) == sel.weights[lb.longitudinal]
    @test abs(sel.weights[lb.longitudinal] - _st4b_a_val(rd.dispersion.h)) <= 64 * eps() * max(1.0, norm(M2))^2   # (K12) kappa_sz = h; measured 0
end
@testset "Analysis driver (fix batch 3 N): map_uncertainty folds through the scaling gain, the diagnostics list executed routes with Determined residuals, the coasting canonical area, Newton's cap inactive when blocked, the closed-orbit tolerance recorded, the tune domain mod 2pi, the 4x4 LinearizedMap refused (F-194, F-196 to F-199)" begin
    receipts(analysis, input) = (audit = ExecutionAudit(); with_execution_audit(audit) do; analyze(analysis, input); end; execution_receipts(audit))
    only_of(rs, consumer) = (v = filter(r -> r.consumer === consumer, rs); @test length(v) == 1; v[1].values)
    gain_of(rec) = (C = Octopus._scaling_matrix(rec); maximum(C.diag) / minimum(C.diag))
    row(d, name) = (k = findfirst(x -> x[1] == name, d.resolution); k === nothing ? nothing : d.resolution[k][2])
    # --- F-194: a declared uncertainty is in the CALLER's coordinates; the scaled matrix's rho_M0 carries it times the
    # similarity's gain max_ij C_ii / C_jj (the operator norm of dM -> C dM C^-1 in the Frobenius and the 2-norm), which
    # is exactly 1 under scaling = :none. The toy ring beta = (100, 20, 50) m has gain 145.5 (probe N of fix batch 3).
    twiss_block(beta, alpha, mu) = (g = (1 + alpha^2) / beta; [cos(mu)+alpha*sin(mu)  beta*sin(mu); -g*sin(mu)  cos(mu)-alpha*sin(mu)])
    Mt = _st4b_a_bd(twiss_block(100.0, 0.5, 0.7), twiss_block(20.0, -0.3, 1.3), twiss_block(50.0, 0.0, 0.05))
    u = 1e-9
    ra = analyze(TwissDispersionAnalysis(map_uncertainty=u, strict=false), Mt)
    rn = analyze(TwissDispersionAnalysis(map_uncertainty=u, scaling=:none, strict=false), Mt)
    g = gain_of(ra.scaling)
    @test g > 100 && Octopus._scaling_gain(ra.scaling) == g && Octopus._scaling_gain(rn.scaling) == 1.0
    @test ra.rho_M0 == u * g && rn.rho_M0 == u                        # the declared arm wins on this map (the other arms are ~1e-16)
    @test ra.clusters.rho_M0 == ra.rho_M0 && ra.clusters.rho_M1 >= ra.rho_M0
    @test only_of(receipts(TwissDispersionAnalysis(map_uncertainty=u, strict=false), Mt), :analysis_cluster_resolution).rho_M0 == u * g
    @test row(ra.diagnostics, "scaling gain") == g && row(rn.diagnostics, "scaling gain") == 1.0
    @test row(ra.diagnostics, "rho_M0 arm user") == u * g && row(ra.diagnostics, "rho_M0 arm provenance") == 0.0
    @test row(ra.diagnostics, "rho_M0 arm defect") >= 0 && row(ra.diagnostics, "rho_M0 arm roundoff") > 0
    @test ra.rho_M0 == maximum(row(ra.diagnostics, n) for n in ("rho_M0 arm defect", "rho_M0 arm roundoff", "rho_M0 arm user", "rho_M0 arm provenance"))
    @test maximum(abs, ra.physical.tunes .- rn.physical.tunes) <= 1e-12       # the fold moves tolerances, not the physics
    # the provenance arm of a finite-difference map folds the same way (the FODO cell's factors give a gain above 2)
    fodo = _st4b_a_fodo()
    lfd = one_turn_matrix(fodo; method=FiniteDifferenceLinearization(1e-6))
    rfd = analyze(TwissDispersionAnalysis(symplectic_rtol=1e-3), lfd)
    gfd = gain_of(rfd.scaling)
    @test gfd > 2 && rfd.rho_M0 >= lfd.provenance.map_uncertainty * gfd
    @test row(rfd.diagnostics, "rho_M0 arm provenance") == lfd.provenance.map_uncertainty * gfd
    # --- F-196 (U21-3, U21-5) and F-198 (U21-8): ONE definition of "executed" (the kernel's: the routes whose function
    # ran) for the receipt, the diagnostics rows and the Newton cap; no placeholder numbers; the coasting canonical area
    # in the kernel's convention 1 + zeta' S4 (eta / h)
    rc = analyze(TwissDispersionAnalysis(), one_turn_matrix(fodo))
    @test rc.coasting.holds && isempty(rc.dispersion.executed) && isempty(rc.diagnostics.routes)
    sep = _st4b_a_val(rc.separation); proj = _st4b_a_val(rc.diagnostics.projection)
    @test proj.canonical_area == 1 + dot(sep.zeta, _st4b_a_S4 * (sep.eta ./ sep.h)) == 1.0
    @test isempty(filter(r -> r.consumer in (:analysis_dispersion_routes, :analysis_newton), receipts(TwissDispersionAnalysis(), one_turn_matrix(fodo))))
    # a definite UNRESOLVED longitudinal candidate (the theory 13.6 family): the eigenplane, Newton and fixed-point
    # routes are blocked before they run, the polynomial and projector routes run; receipt, rows and the cap agree
    Md = _st4b_a_blockrot(0.7, 1.3, 0.7)
    rd = analyze(TwissDispersionAnalysis(strict=false), Md)
    rsd = receipts(TwissDispersionAnalysis(strict=false), Md)
    @test rd.dispersion.executed == [:polynomial, :projector]
    @test only_of(rsd, :analysis_dispersion_routes).executed == (:polynomial, :projector)
    @test [x.route for x in rd.diagnostics.routes] == [:polynomial, :projector]
    @test isempty(filter(r -> r.consumer === :analysis_newton, rsd))
    e = _st4b_a_entry(rd, :newton_max_iterations)
    @test e.status === :inactive_dependency && occursin("did not execute", e.reason) && occursin("cluster_unresolved", e.reason)
    @test _st4b_a_entry(rd, :dispersion_routes).status === :resolved
    @test Set(x.route for x in rd.dispersion.routes if x.status === :cluster_unresolved) == Set([:eigenplane, :newton, :fixed_point])
    # every row mirrors its kernel route: a residual or condition the kernel left unavailable is unavailable here too
    mirror(result) = for row in result.diagnostics.routes
        k = result.dispersion.routes[findfirst(x -> x.route === row.route, result.dispersion.routes)]
        @test row.status === k.status && row.converged == k.converged && row.iterations == k.iterations
        @test Octopus.is_determined(row.normalized_residual) == Octopus.is_determined(row.raw_residual) == Octopus.is_determined(k.invariance_residual)
        @test Octopus.is_determined(row.coefficient_condition) == Octopus.is_determined(k.coefficient_condition)
        if Octopus.is_determined(k.invariance_residual)
            @test _st4b_a_val(row.normalized_residual) == _st4b_a_val(k.invariance_residual).normalized && _st4b_a_val(row.raw_residual) == _st4b_a_val(k.invariance_residual).raw
        else
            @test row.normalized_residual.reason === k.invariance_residual.reason && row.raw_residual.reason === k.invariance_residual.reason
        end
        Octopus.is_determined(k.coefficient_condition) && @test _st4b_a_val(row.coefficient_condition) == _st4b_a_val(k.coefficient_condition)
    end
    mirror(rd)
    @test any(row -> !Octopus.is_determined(row.normalized_residual), rd.diagnostics.routes)     # the placeholder 0.0 is gone
    # the dense map: every requested route runs, every row carries the kernel's numbers, Newton iterated and its cap is live
    M6 = _st4b_a_dense6()
    r6 = analyze(_st4b_a_certified(M6), M6)
    @test r6.dispersion.executed == collect(Octopus.DISPERSION_ROUTES) && length(r6.diagnostics.routes) == 5
    mirror(r6)
    @test all(Octopus.is_determined(row.normalized_residual) for row in r6.diagnostics.routes)
    @test only_of(receipts(_st4b_a_certified(M6), M6), :analysis_newton).used >= 1
    @test _st4b_a_entry(r6, :newton_max_iterations).status === :resolved
    r2 = analyze(TwissDispersionAnalysis(strict=false, dispersion_routes=(:eigenplane, :polynomial)), M6)
    @test r2.dispersion.executed == [:eigenplane, :polynomial] && _st4b_a_entry(r2, :newton_max_iterations).status === :inactive_dependency
    @test occursin("not among dispersion_routes", _st4b_a_entry(r2, :newton_max_iterations).reason)
    # --- F-197 (U21-6): tunes are reported mod 2pi; the synchrotron tune the result reports certifies its own mode
    beta0, gamma0 = reference_beta_gamma(3.0e9, PMASS_EV)
    ring = (_st4b_a_dba()..., compile_runtime(ThinRFCavitySpec(400.0e6; strength=0.02, gamma0=gamma0)))
    lmr = one_turn_matrix(ring)
    r0 = analyze(TwissDispersionAnalysis(strict=false), lmr)
    rci = analyze(TwissDispersionAnalysis(longitudinal_mode=r0.dispersion.longitudinal), lmr)
    t3 = rci.physical.tunes[3]
    @test pi < t3 < 2pi                              # the DBA ring's synchrotron eigenvalue has Im > 0: tune 6.009 = 2pi - 0.274
    for t in (t3, 2pi - t3)
        rt = analyze(TwissDispersionAnalysis(longitudinal_mode=t), lmr)
        sel = _st4b_a_val(rt.diagnostics.longitudinal_selection)
        @test sel.certified && sel.rule === :explicit && rt.dispersion.longitudinal == rci.dispersion.longitudinal
        @test rt.physical.tunes == rci.physical.tunes
    end
    @test TwissDispersionAnalysis(longitudinal_mode=6.0).longitudinal_mode === 6.0
    for bad in (0.0, pi, 2pi, -0.5, 7.0, Inf, NaN)
        @test_throws ArgumentError TwissDispersionAnalysis(longitudinal_mode=bad)
    end
    err = try; TwissDispersionAnalysis(longitudinal_mode=7.0); nothing; catch e; e; end
    @test err isa ArgumentError && occursin("(0, 2pi)", err.msg) && occursin("2pi - mu", err.msg)
    # --- F-198 (U21-7): the tolerance the closed-orbit check applied is recorded in the receipt and in the diagnostics
    sx = _st4b_a_fodo_sext()
    lms = one_turn_matrix(sx; point=(1e-3, 0.0, 0.0, 0.0, 0.0, 0.0))
    rw = Ref{Any}(nothing); audit = ExecutionAudit()
    @test_logs (:warn, r"not a fixed point") match_mode=:any with_execution_audit(audit) do
        rw[] = analyze(TwissDispersionAnalysis(closed_orbit=:warn), lms)
    end
    v = only_of(execution_receipts(audit), :analysis_closed_orbit)
    C = Octopus._scaling_matrix(rw[].scaling)
    atol_default = Octopus._CLOSED_ORBIT_ATOL_MULTIPLIER * eps() * max(1.0, maximum(abs, C * collect(lms.provenance.point)))
    @test keys(v) == (:closed_orbit, :closed_orbit_atol, :effective_atol, :residual, :action)
    @test v.closed_orbit_atol === nothing && v.effective_atol == atol_default && v.action === :warned
    co = _st4b_a_val(rw[].diagnostics.closed_orbit)
    @test co.residual == _st4b_a_val(rw[].closed_orbit) == v.residual && co.tolerance == atol_default
    @test co.tolerance_source === :default && co.action === :warned && co.residual > co.tolerance
    audit2 = ExecutionAudit()
    @test_logs (:warn, r"not a fixed point") match_mode=:any with_execution_audit(audit2) do
        analyze(TwissDispersionAnalysis(closed_orbit=:warn, closed_orbit_atol=1e-12), lms)
    end
    v2 = only_of(execution_receipts(audit2), :analysis_closed_orbit)
    @test v2.closed_orbit_atol == 1e-12 && v2.effective_atol == 1e-12
    co2 = _st4b_a_val(analyze(TwissDispersionAnalysis(closed_orbit_atol=1.0), lms).diagnostics.closed_orbit)
    @test co2.tolerance == 1.0 && co2.tolerance_source === :option && co2.action === :accepted && co2.residual <= co2.tolerance
    lm0 = one_turn_matrix(sx)
    co0 = _st4b_a_val(analyze(TwissDispersionAnalysis(), lm0).diagnostics.closed_orbit)
    @test co0.residual == 0.0 && co0.tolerance == Octopus._CLOSED_ORBIT_ATOL_MULTIPLIER * eps() && co0.tolerance_source === :default && co0.action === :accepted
    rb = analyze(TwissDispersionAnalysis(strict=false), M6)
    @test !Octopus.is_determined(rb.diagnostics.closed_orbit) && rb.diagnostics.closed_orbit.reason === :not_requested
    # --- F-199 (U21-9): a LinearizedMap is six-dimensional by its provenance; another size is refused at construction
    err4 = try; LinearizedMap(_st4b_a_dense4(), lm0.provenance); nothing; catch e; e; end
    @test err4 isa ArgumentError && occursin("6x6", err4.msg) && occursin("(4, 4)", err4.msg)
    @test_throws ArgumentError LinearizedMap(zeros(6, 5), lm0.provenance)
    @test analyze(TwissDispersionAnalysis(), lm0).input.dimension == size(lm0.matrix, 1) == 6
    # --- F-199 (U21-10 a): every rejected keyword is an ArgumentError naming it, and a Bool is never a number
    for kw in (Dict(:nonsymplectic => "flag"), Dict(:closed_orbit => 1), Dict(:newton_max_iterations => 2.0),
               Dict(:emittances => (true, 1.0)), Dict(:emittances => (1.0, 1.0, false)), Dict(:map_uncertainty => true),
               Dict(:closed_orbit_atol => false), Dict(:symplectic_rtol => true), Dict(:resolution_chord => true))
        err = try; TwissDispersionAnalysis(; kw...); nothing; catch e; e; end
        @test err isa ArgumentError && occursin(string(first(keys(kw))), err.msg)
    end
    @test_throws ArgumentError matched_covariance(r6, (true, 1.0, 1.0))
end
@testset "4b-B validator block and AbstractAnalysis tree guard" begin
    @test Octopus.validate_configuration_metadata() === true
    schema = analysis_option_schema(TwissDispersionAnalysis)
    default = TwissDispersionAnalysis()
    @test isempty(_st4b_b_block_errors(schema, default, TwissDispersionAnalysis))
    @test Set(keys(schema)) == Set(fieldnames(TwissDispersionAnalysis))
    @test length(schema) == 15
    for (name, meta) in pairs(schema)
        @test isequal(getproperty(default, name), meta.default)
        @test meta.consumer in Octopus._ANALYSIS_CONSUMERS
        @test meta.category in (:execution, :numerical, :physics)
        @test meta.supported_backends == (Octopus.CPUThreadsBackend,)
    end
    # injected drift 1: a default that disagrees with the constructor
    m = schema.strict
    drifted = merge(schema, (strict=Octopus.ConfigurationOptionMeta(m.option_type, false, m.meaning;
        category=m.category, supported_backends=m.supported_backends, consumer=m.consumer),))
    e1 = _st4b_b_block_errors(drifted, default, TwissDispersionAnalysis)
    @test length(e1) == 1 && occursin("strict metadata default disagrees with constructor", e1[1])
    # injected drift 2: a missing consumer
    m = schema.scaling
    unowned = merge(schema, (scaling=Octopus.ConfigurationOptionMeta(m.option_type, m.default, m.meaning;
        category=m.category, supported_backends=m.supported_backends),))
    e2 = _st4b_b_block_errors(unowned, default, TwissDispersionAnalysis)
    @test length(e2) == 1 && occursin("scaling has no runtime consumer", e2[1])
    # injected drift 3: a mismatched key (an option the struct does not have)
    renamed = merge(Base.structdiff(schema, NamedTuple{(:strict,)}), (strictness=schema.strict,))
    e3 = _st4b_b_block_errors(renamed, default, TwissDispersionAnalysis)
    @test length(e3) == 1 && occursin("fields and metadata keys disagree", e3[1])
    # the tree guard: the hand list equals the derived concrete set
    derived = Set(Octopus._concrete_octopus_subtypes(AbstractAnalysis))
    @test derived == Set([TwissDispersionAnalysis, RingIntegrationAnalysis, PlaceholderAnalysis])
    @test all(T -> parentmodule(T) === Octopus && isconcretetype(T), derived)
    @test analysis_option_schema(PlaceholderAnalysis) === NamedTuple()
    # The tree guard's refusal has NO executed negative control here, and this testset no longer pretends to one
    # (2026-10-18 audit F-158/U30-4: a loop the test wrote itself over its own `hand` tuple was asserted against the
    # literal it pushed). A concrete subtype of AbstractAnalysis defined in this process would be permanent (a type
    # cannot be undefined) and would break the derived-set pin above and the real `validate` later in the file; the
    # guard's loop is READ in the source below, exactly as the policy tree guard it mirrors is.
    # the block text is in the source
    src = read(String(first(methods(Octopus.validate_configuration_metadata)).file), String)
    @test occursin("_concrete_octopus_subtypes(AbstractAnalysis)", src)
    @test occursin("is a concrete Octopus analysis with no block in", src)
    @test occursin("fields and metadata keys disagree", src)
    for T in derived
        @test Set(keys(analysis_option_schema(T))) == Set(fieldnames(T))
    end
end
@testset "4b-B probe tables: valid non-default alternatives, F6 inactive pairs, F8 tripwire" begin
    alt = Octopus._default_analysis_option_alternatives()
    ina = Octopus._default_analysis_inactive_options()
    schema = analysis_option_schema(TwissDispersionAnalysis)
    default = TwissDispersionAnalysis()
    @test Set(keys(alt)) == union(Set(keys(schema)), keys(analysis_option_schema(RingIntegrationAnalysis)))
    for name in keys(schema)
        value = alt[name]
        @test !isequal(value, getproperty(default, name))            # non-default
        @test getproperty(TwissDispersionAnalysis(; name => value), name) == value   # valid
    end
    @test alt[:clusters] == [[1, 6], [2, 5], [3, 4]]
    @test alt[:longitudinal_mode] === Octopus._ANALYSIS_CONTRACT_LONGITUDINAL_INDEX
    # every F6 inactivity is declared with a non-empty reason
    @test length(ina) == 18   # every inactive pair of the receipt is named below (stage 9, U11b-2-4)
    for pair in ((:matrix, :closed_orbit), (:matrix, :closed_orbit_atol), (:matrix4, :closed_orbit), (:matrix4, :closed_orbit_atol),
                 (:coasting, :closed_orbit), (:coasting, :closed_orbit_atol), (:matrix4, :longitudinal_mode), (:matrix4, :dispersion_routes),
                 (:matrix4, :newton_max_iterations), (:coasting, :longitudinal_mode),
                 (:matrix4, :mode_assignment), (:coasting, :mode_assignment),
                 (:coasting, :dispersion_routes), (:coasting, :newton_max_iterations),
                 (:matrix, :emittances), (:linearized, :emittances), (:matrix4, :emittances), (:coasting, :emittances))
        @test haskey(ina, pair) && !isempty(ina[pair])
    end
    for ((form, name), reason) in ina
        @test form in Octopus._ANALYSIS_CONTRACT_FORMS
        @test haskey(schema, name)
    end
    @test !haskey(ina, (:linearized, :closed_orbit))
    @test !haskey(ina, (:matrix, :longitudinal_mode))
    # the active form of each option
    c = AnalysisOptionEffectivenessContract()
    @test Octopus._analysis_contract_active_form(c, :closed_orbit) === :linearized
    @test Octopus._analysis_contract_active_form(c, :closed_orbit_atol) === :linearized
    @test Octopus._analysis_contract_active_form(c, :emittances) === :matrix
    @test Octopus._analysis_contract_active_form(c, :scaling) === :matrix
    # F8 tripwire: every option of every concrete analysis with a non-empty schema
    # has an alternative or an inactive entry in the default tables
    types = Octopus._analysis_contract_types()
    @test Set(types) == Set((TwissDispersionAnalysis, RingIntegrationAnalysis))
    @test Set(types) == Set(T for T in Octopus._concrete_octopus_subtypes(AbstractAnalysis) if !isempty(analysis_option_schema(T)))
    for T in types, name in keys(analysis_option_schema(T))
        @test haskey(c.alternatives, name) || any(k -> k[2] === name, keys(c.inactive))
    end
    @test c.seed == UInt64(20260911)
    @test Octopus._ANALYSIS_CONTRACT_FORMS == (:matrix, :linearized, :matrix4, :coasting)
    @test Octopus._ANALYSIS_CONTRACT_FIXED_MULTIPLIER == 1024.0   # D1: window [884, 1.9e13] (measurement_table_4b.md, c_contract_fixed); was 64, below the window
    # the recorded value IS the requested value for every option (F5); the clusters receipt carries the partition
    @test Octopus._analysis_contract_recorded(:clusters, [[1, 6], [2, 5], [3, 4]]) == [[1, 6], [2, 5], [3, 4]]
    @test Octopus._ANALYSIS_CONTRACT_PROBE_FORMS == Dict(:resolution_chord => :repeated, :mode_assignment => :assignment)
    @test Octopus._analysis_contract_recorded(:clusters, :auto) === :auto
    @test Octopus._analysis_contract_recorded(:scaling, :none) === :none
    @test Octopus._analysis_contract_recorded(:emittances, (1e-6, 2e-6, 3e-6)) == (1e-6, 2e-6, 3e-6)
end
@testset "4b-B probe fixtures: forms, determinism, coasting structure, exact provenance" begin
    f = Octopus._analysis_contract_fixtures(UInt64(20260911))
    g = Octopus._analysis_contract_fixtures(UInt64(20260911))
    @test keys(f) == (:assignment, :matrix, :linearized, :matrix4, :coasting, :failing, :repeated, :displaced)
    @test f.matrix == g.matrix && f.matrix4 == g.matrix4 && f.coasting == g.coasting && f.failing == g.failing && f.repeated == g.repeated
    # the repeated input: a repeated betatron pair the default chord leaves unresolved and Inf forces
    @test size(f.repeated) == (6, 6) && Octopus._symplectic_defect(f.repeated).row_ratio <= 1
    @test !Octopus.is_determined(analyze(TwissDispersionAnalysis(strict=false), f.repeated).projected_optics)
    @test any(c.forced for c in analyze(TwissDispersionAnalysis(resolution_chord=Inf, strict=false), f.repeated).clusters.clusters)
    @test !any(c.forced for c in analyze(TwissDispersionAnalysis(resolution_chord=Inf, strict=false), f.matrix).clusters.clusters)
    # the displaced input: a linearization about a point that is not a fixed point
    @test f.displaced isa Octopus.LinearizedMap && maximum(abs, f.displaced.provenance.fixed_point_residual) > 1e-6
    @test f.displaced.provenance.point == (1e-3, 0.0, 0.0, 0.0, 0.0, 0.0)
    @test f.linearized.matrix == g.linearized.matrix
    @test size(f.matrix) == (6, 6) && size(f.matrix4) == (4, 4) && size(f.coasting) == (6, 6)
    for M in (f.matrix, f.matrix4, f.coasting)
        @test Octopus._symplectic_defect(M).row_ratio <= 1
        @test maximum(abs.(abs.(eigvals(M)) .- 1)) < 1e-12                     # stable
    end
    @test Octopus._symplectic_defect(f.failing).frobenius > 1e-7                # the strict probe's input fails the rule
    @test Octopus._symplectic_defect(f.failing).frobenius > 1e-9                # and is FLAGGED at the strict probe's symplectic_rtol = 1e-9
    @test f.linearized isa Octopus.LinearizedMap
    @test f.linearized.provenance.method isa Octopus.ComplexStepLinearization
    @test f.linearized.provenance.fixed_point_residual == ntuple(_ -> 0.0, 6)
    @test f.linearized.provenance.map_uncertainty == 0.0
    @test maximum(abs.(f.linearized.matrix .- f.matrix)) <= 8 * eps()          # the same matrix to roundoff
    @test f.coasting[6, :] == [0, 0, 0, 0, 0, 1.0] && f.coasting[:, 5] == [0, 0, 0, 0, 1.0, 0]
    @test f.coasting[5, 6] != 0
    rho(M) = Octopus._perturbation_scale(M, Octopus._symplectic_defect(M).frobenius).scale
    cm = Octopus._mode_clusters(f.matrix; rho_M0=rho(f.matrix))
    @test cm.degeneracy_status === :all_resolved && all(cl -> cl.classification === :definite, cm.clusters)
    @test Set(Set.(Octopus._default_analysis_option_alternatives()[:clusters])) == Set(Set.(cl.members for cl in cm.clusters))
    rm = Octopus._dispersion_routes(f.matrix, cm)
    # the alternative is NOT the heuristic's own selection on the fixture (2026-10-18 audit, F-140): until fix
    # batch 2 this line pinned the opposite ("the certified alternative IS the data's synchrotron mode"), which
    # made "index honoured" and "index ignored" the same optics; the contract's observable refuses a coincidence
    @test rm.longitudinal == 2 && rm.longitudinal != Octopus._ANALYSIS_CONTRACT_LONGITUDINAL_INDEX
    @test Octopus._ANALYSIS_CONTRACT_LONGITUDINAL_INDEX in 1:6 &&
          analyze(TwissDispersionAnalysis(longitudinal_mode=Octopus._ANALYSIS_CONTRACT_LONGITUDINAL_INDEX), f.matrix).dispersion.longitudinal ==
          Octopus._ANALYSIS_CONTRACT_LONGITUDINAL_INDEX
    cc = Octopus._mode_clusters(f.coasting; rho_M0=rho(f.coasting))
    rc = Octopus._dispersion_routes(f.coasting, cc)
    @test rc.coasting.holds && all(r -> r.status === :coasting_structure, rc.routes)
    @test_throws ArgumentError Octopus._mode_clusters(f.matrix; rho_M0=rho(f.matrix), partition=[[1, 2], [3, 4], [5, 6]])
    @test Octopus._analysis_contract_fixtures(UInt64(1)).matrix != f.matrix
end
@testset "4b-B receipt matcher and probe helpers" begin
    R(c, v) = Octopus.ExecutionAuditReceipt(c, Octopus.CPUThreadsBackend, v)
    rs = [R(:analysis_scaling, (scaling=:none, mode=:none)), R(:analysis_labels, (longitudinal_mode=2, certified=true)),
          R(:analysis_symplectic_check, (symplectic_rtol=nothing, rule=:row_ratio))]
    carries = Octopus._analysis_contract_receipt_carries
    @test carries(rs, :analysis_scaling, :scaling, :none)
    @test !carries(rs, :analysis_labels, :scaling, :none)                # the consumer must match
    @test !carries(rs, :analysis_scaling, :scaling, :auto)               # the value must match
    @test !carries(rs, :analysis_scaling, :mode_x, :none)                # the key must exist
    @test carries(rs, :analysis_symplectic_check, :symplectic_rtol, nothing)   # isequal, not ==
    @test carries(rs, :analysis_labels, :longitudinal_mode, 2)
    @test !carries(Octopus.ExecutionAuditReceipt[], :analysis_scaling, :scaling, :none)
    @test Octopus._analysis_contract_receipt_field(rs, :analysis_labels, :certified) === true
    @test Octopus._analysis_contract_receipt_field(rs, :analysis_labels, :absent) === nothing
    @test Octopus._analysis_contract_receipt_field(rs, :analysis_newton, :used) === nothing
    # the injected-run harness: receipts are collected, exceptions are caught
    res, rec, err = Octopus._analysis_contract_run((a, x) -> (Octopus._record_execution!(:t, Octopus.CPUThreadsBackend, (k=1,)); 7), nothing, nothing)
    @test res == 7 && err === nothing && length(rec) == 1 && rec[1].consumer === :t
    res, rec, err = Octopus._analysis_contract_run((a, x) -> error("boom"), nothing, nothing)
    @test res === nothing && err isa ErrorException && isempty(rec)
    # report reading
    entries = [Octopus.ConfigurationEntry(:scaling, :auto, :auto, :resolved, "", :analysis_scaling),
               Octopus.ConfigurationEntry(:closed_orbit, :require, :require, :inactive_dependency, "bare matrix", :analysis_closed_orbit)]
    @test Octopus._analysis_contract_report_status((configuration=entries,), :scaling) === :resolved
    @test Octopus._analysis_contract_report_status((configuration=entries,), :closed_orbit) === :inactive_dependency
    @test Octopus._analysis_contract_report_status((configuration=entries,), :strict) === nothing
    # the fixed comparison: bit identity versus c eps kappa
    D = Octopus.Determined
    P(z) = (zeta=z, eta=[0.0, 0.5, 0.0, 0.0], h=0.5, tunes=[0.47, 1.6, 0.87])
    @test Octopus._analysis_contract_fixed(P([1.0, 0.2]), P([1.0, 0.2]); atol_scale=0) == (true, 0.0)
    @test Octopus._analysis_contract_fixed(P([1.0, 0.2]), P([1.0, nextfloat(0.2)]); atol_scale=0)[1] == false
    ok, ratio = Octopus._analysis_contract_fixed(P([1.0, 0.2]), P([1.0 + 4eps(), 0.2]); atol_scale=1.0)
    @test ok && 3.9 < ratio < 4.1
    @test Octopus._analysis_contract_fixed(P([1.0, 0.2]), P([1.0 + 2 * Octopus._ANALYSIS_CONTRACT_FIXED_MULTIPLIER * eps(), 0.2]); atol_scale=1.0)[1] == false   # D1: derived from the constant (was 100eps against c = 64)
    @test Octopus._analysis_contract_fixed(P([1.0, 0.2]), P(nothing); atol_scale=1.0) == (false, Inf)
    @test Octopus._analysis_contract_fixed(P(nothing), P(nothing); atol_scale=0)[1]
    phys = Octopus._analysis_contract_physics((physical=(zeta=D([1.0]), eta=D{Vector{Float64}}(:unavailable, nothing, nothing, :not_requested, ""), h=D(0.5), tunes=[0.1]),))
    @test phys.zeta == [1.0] && phys.eta === nothing && phys.h == 0.5 && phys.tunes == [0.1]
end
@testset "4b-B contract plumbing through an injected run: metrics count, every negative is red" begin
    c = AnalysisOptionEffectivenessContract()
    f = Octopus._analysis_contract_fixtures(c.seed)
    probe(run; kw...) = Octopus._analysis_contract_probe(AnalysisOptionEffectivenessContract(; kw...), f, run)
    r = probe(_st4b_b_fake_run)
    @test r.passed && r.status === :passed
    m = r.metrics
    @test m[:checked] == length(c.alternatives) + 5  # four branch probes and strict on a failing fixture
    @test m[:inactive_declared] == 18 && m[:inactive_applied] == 18 && m[:stale_exemptions] == 0
    @test m[:observables_fixed] == 4           # scaling, nonsymplectic, closed_orbit, strict
    @test m[:observables_moved] == m[:checked] - m[:observables_fixed]
    @test m[:receipts_checked] == 34 + 4      # Twiss probes plus both ring arms at both horizons
    @test occursin("$(m[:checked]) probes", r.message)
    dropped_turns = Octopus._analysis_contract_probe(c, f, _st4b_b_fake_run;
        ring_run=(_, line, inputs) -> analyze(RingIntegrationAnalysis(), line, inputs))
    @test !dropped_turns.passed && occursin("turns", dropped_turns.message)
    dropped = probe((a, input) -> _st4b_b_fake_run(a, input; defect=:assignment_dropped))
    @test !dropped.passed && occursin("mode_assignment", dropped.message)
    # stale exemption: an option declared inactive that the report calls :resolved
    ina = copy(c.inactive); ina[(:matrix, :scaling)] = "stale"
    r = probe(_st4b_b_fake_run; inactive=ina)
    @test !r.passed && occursin("stale exemption", r.message) && r.metrics[:stale_exemptions] == 1
    # an inactive entry on an unknown form is never reached: stale
    ina = copy(c.inactive); ina[(:hexagonal, :scaling)] = "unreachable"
    r = probe(_st4b_b_fake_run; inactive=ina)
    @test !r.passed && occursin("never reached", r.message) && r.metrics[:stale_exemptions] == 1
    # an alternative equal to the default
    alt = copy(c.alternatives); alt[:strict] = true
    r = probe(_st4b_b_fake_run; alternatives=alt)
    @test !r.passed && occursin("alternative equals the default", r.message)
    # a missing alternative
    alt = copy(c.alternatives); delete!(alt, :map_uncertainty)
    r = probe(_st4b_b_fake_run; alternatives=alt)
    @test !r.passed && occursin("no declared alternative", r.message)
    # the receipt from another consumer is not accepted
    r = probe((a, x) -> _st4b_b_fake_run(a, x; defect=:wrong_consumer))
    @test !r.passed && occursin("longitudinal_mode", r.message) && occursin("no analysis_labels receipt", r.message)
    # a receipt echoing the option's default instead of the value read
    r = probe((a, x) -> _st4b_b_fake_run(a, x; defect=:echo_option))
    @test !r.passed && occursin("symplectic_rtol", r.message) && occursin("carries the alternative", r.message)
    # the closed-orbit receipt on a bare matrix
    r = probe((a, x) -> _st4b_b_fake_run(a, x; defect=:closed_orbit_on_matrix))
    @test !r.passed && occursin("inactive on the matrix fixture yet analysis_closed_orbit issued a receipt", r.message)
    # the report calling an inactive option :resolved
    r = probe((a, x) -> _st4b_b_fake_run(a, x; defect=:report_resolved_inactive))
    @test !r.passed && occursin("closed_orbit is declared inactive", r.message) && occursin("stale", r.message)
    # an :execution option that moves the physics
    r = probe((a, x) -> _st4b_b_fake_run(a, x; defect=:zeta_moves))
    @test !r.passed && occursin("scaling", r.message) && occursin("observable check failed", r.message)
    # a :physics option whose observable does not move
    r = probe((a, x) -> _st4b_b_fake_run(a, x; defect=:no_move))
    @test !r.passed && occursin("preferred_form", r.message) && occursin("did NOT move", r.message)
    # strict = true returning the failed result instead of throwing
    r = probe((a, x) -> _st4b_b_fake_run(a, x; defect=:strict_returns))
    @test !r.passed && occursin("did not throw", r.message) && occursin("status failed", r.message)
    # an explicit longitudinal_mode index reported as honoured (receipt and selection flags explicit, certified,
    # `selected` the request) while the result keeps the heuristic's selection: caught in the RESULT, where the
    # dispersion did not move (2026-10-18 audit, F-140; with the alternative equal to the heuristic's choice
    # this lie was indistinguishable from the truth)
    r = probe((a, x) -> _st4b_b_fake_run(a, x; defect=:index_dropped))
    @test !r.passed && occursin("longitudinal_mode", r.message) && occursin("did NOT move", r.message)
    # the emittances tuple's VALUE is observable: a run that reads the tuple, records it honestly in its receipt and
    # builds the matched covariance from a DOUBLED tuple (eigen-emittances 2 eps_j) fails the observable; the
    # presence-only test (covariance :unique against the default's :not_requested) passed it (2026-10-18 audit, F-145)
    r = probe((a, x) -> _st4b_b_fake_run(a, x; defect=:emittances_doubled))
    @test !r.passed && occursin("emittances", r.message) && occursin("eigen-emittances", r.message)
    # a run that throws where a result is expected is a FAILED probe carrying the message
    r = probe((a, x) -> error("scratch verb exploded"))
    @test !r.passed && r.status === :failed && occursin("scratch verb exploded", r.message)
    # a fixture set without the failing input
    r = Octopus._analysis_contract_probe(c, Base.structdiff(f, NamedTuple{(:failing,)}), _st4b_b_fake_run)
    @test !r.passed && occursin("no :failing input", r.message)
    # the observable table refuses an unknown option
    ok, verdict, detail = Octopus._analysis_contract_observable(:mystery, analysis_option_schema(TwissDispersionAnalysis).clusters,
        (nothing, []), (nothing, []), 1, f.matrix)
    @test !ok && verdict === :none && occursin("no observable", detail)
end
@testset "4b-B registry, description, snapshot lines, the real validate" begin
    @test Octopus.description(AnalysisOptionEffectivenessContract) isa String
    @test occursin("analysis option", Octopus.description(AnalysisOptionEffectivenessContract))
    @test AnalysisOptionEffectivenessContract <: Octopus.AbstractImplementationContract
    @test isdefined(Octopus, :AnalysisOptionEffectivenessContract) && Base.isexported(Octopus, :AnalysisOptionEffectivenessContract)
    @test !isempty(string(Base.Docs.doc(Base.Docs.Binding(Octopus, :AnalysisOptionEffectivenessContract))))
    reg = summarize_registry()
    @test :AnalysisOptionEffectivenessContract in reg.contracts
    @test :TwissDispersionAnalysis in reg.analyses && :PlaceholderAnalysis in reg.analyses
    @test Set(reg.analyses) == Set([:PlaceholderAnalysis, :TwissDispersionAnalysis, :RingIntegrationAnalysis])
    md = Octopus.registry_snapshot_markdown()
    @test occursin("AnalysisOptionEffectivenessContract", md) && occursin("TwissDispersionAnalysis", md)
    # the snapshot on disk differs from the live one at most in the Analyses and Contracts lines
    # by the package root, not by counting directories above one method's file
    # (2026-10-18 audit F-148/U28-3, U30-10: three `dirname`s encoded where
    # `validate_configuration_metadata` happens to live, and a miss was silent)
    ondisk = joinpath(pkgdir(Octopus), "docs", "registry_snapshot.md")
    if isfile(ondisk)
        live = Set(split(md, '\n')); disk = Set(split(read(ondisk, String), '\n'))
        changed = union(setdiff(live, disk), setdiff(disk, live))
        @test all(l -> occursin("TwissDispersionAnalysis", l) || occursin("AnalysisOptionEffectivenessContract", l) ||
                       occursin("PlaceholderAnalysis", l) || occursin("Analyses", l) || occursin("Contracts", l), changed)
    else
        @test_skip "registry snapshot not on disk at $(ondisk): the on-disk comparison was not run"
    end
    # the contract rejects unknown keywords and never throws for a failed probe
    c = AnalysisOptionEffectivenessContract()
    @test_throws ArgumentError validate(c; bogus=1)
    r = validate(c)
    @test r isa Octopus.ContractResult
    @test r.metrics[:inactive_declared] == 18
    # with analyze landed (stage 4b integration) the real validate PASSES; Part B's worktree
    # accepted a FAILED probe carrying the stub's message, the integrator pinned the pass
    @test r.passed
    @test r.metrics[:checked] == length(AnalysisOptionEffectivenessContract().alternatives) + 5 && r.metrics[:stale_exemptions] == 0
    @test r.metrics[:inactive_applied] == 18 && r.metrics[:receipts_checked] == 38 && r.metrics[:observables_moved] == 17
    # the strict probe's second half on the scratch verb: metrics
    m = Dict{Symbol,Any}(:checked => 0, :receipts_checked => 0, :observables_moved => 0)
    f = Octopus._analysis_contract_fixtures(c.seed)
    rs = Octopus._analysis_contract_strict_probe(c, f, _st4b_b_fake_run, m)
    @test rs.passed && m[:checked] == 1 && m[:receipts_checked] == 2 && m[:observables_moved] == 1
end
@testset "A ForwardDiff dual passes through gaussian_strong_beam_covariance and the dispersion graph (F-121)" begin
    # 2026-10-18 audit F-121 (fix batch 3, unit I): a regression of the 2026-10-18 batch, whose
    # canonical-dispersion builder converted zeta and eta to Vector{Float64} inside
    # `_dispersion_graph`, so `gaussian_strong_beam_covariance`, generic in T by its own
    # promotion rule, died with `MethodError: Float64(::Dual)` under a parameter derivative.
    # The graph is generic now; `_validated_covariance`'s PSD check is a Cholesky of the
    # Symmetric dual matrix plus its tolerance (until 2026-12-11 ForwardDiff's `eigvals`;
    # the rounding simplification batch, unit U2, kept every verdict).
    transverse = transverse_covariance(; beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4))
    longitudinal = [1.0e-4 3.0e-6; 3.0e-6 1.0e-6]
    # (a) the pure case, h = 1 exactly: cov[1, 6] = eta1 sigma_pz^2, derivative sigma_pz^2
    f_pure(eta1) = gaussian_strong_beam_covariance(transverse, longitudinal;
                                                   momentum_dispersion=(eta1, 0.0, 0.0, 0.0))[1, 6]
    @test ForwardDiff.derivative(f_pure, 0.01) ≈ longitudinal[2, 2] rtol=1.0e-12
    # (b) a conjugate pair, h = 1 - zeta' S_4 eta != 1 and depending on eta1 itself
    #     (dh/d eta1 = zeta2): cov[1, 6] = zeta1 sigma_zpz + (eta1 / h) sigma_pz^2, so
    #     d cov[1, 6] / d eta1 = sigma_pz^2 (1/h - eta1 zeta2 / h^2); the dual derivative against
    #     that closed form, and against a central difference at step 1e-6.
    zeta = (0.12, -0.03, 0.04, 0.02)
    f_conj(eta1) = gaussian_strong_beam_covariance(transverse, longitudinal; crab_dispersion=zeta,
                                                   momentum_dispersion=(eta1, 0.1, -0.2, 0.3))[1, 6]
    eta1 = 0.5
    h = 1 - (zeta[1] * 0.1 - zeta[2] * eta1 + zeta[3] * 0.3 - zeta[4] * (-0.2))
    analytic = longitudinal[2, 2] * (1 / h - eta1 * zeta[2] / h^2)
    dual = ForwardDiff.derivative(f_conj, eta1)
    central = (f_conj(eta1 + 1.0e-6) - f_conj(eta1 - 1.0e-6)) / 2.0e-6
    @test dual ≈ analytic rtol=1.0e-10
    @test dual ≈ central rtol=1.0e-6
    # (c) the graph itself takes a dual, and Float64 inputs still give a Matrix{Float64}
    #     (the `g.h === 1.0` pins of the canonical-dispersion testset below stand).
    D = ForwardDiff.Dual(0.12, 1.0)
    g = Octopus._dispersion_graph([D, 0.0, 0.0, 0.0], [0.5, 0.1, -0.2, 0.3])
    @test eltype(g.graph) <: ForwardDiff.Dual && ForwardDiff.value(g.graph[1, 1]) == 0.12
    @test ForwardDiff.partials(g.h, 1) == -0.1            # dh / d zeta1 = -eta2
    @test Octopus._dispersion_graph(zeros(4), [0.5, 0.0, 0.0, 0.0]).graph isa Matrix{Float64}
end
@testset "The dispersion graph refuses an h within its rounding floor of zero, not only an exact zero (F-179)" begin
    # 2026-10-18 audit F-179 (U22-4): `_dispersion_graph` refused only h == 0, so a pair with zeta' S_4 eta = 1 - 2.2e-16
    # returned the slope eta / h = 4.5e15 silently (h = 1e-12: 1e12). h = 1 - zeta' S_4 eta is formed by a four-term dot
    # product and one subtraction, so its rounding error is of order eps max(1, ||zeta|| ||eta||) (|S_4 eta| = |eta|);
    # the floor is the analysis's own tolerance on that quantity, the (K7) triple-consistency bound c_triple eps
    # max(1, ||zeta|| ||eta||) (`_longitudinal_factor_floor`, the one source the separation's triple check and the
    # (K7) residual row read too): an h within it of zero is consistent with h = 0 by the analysis's own test, so the
    # slope does not exist to working precision and the pair is refused as the isotropic graph is.
    z = [1.0, 0.0, 0.0, 0.0]
    pair(h) = (z, [0.0, 1.0 - h, 0.0, 0.0])                   # zeta' S_4 eta = 1 - h up to the rounding of 1 - h
    msg(f) = try f(); "" catch err; err isa ArgumentError ? sprint(showerror, err) : "not an ArgumentError: $(err)" end
    # the derived floor written out here, so the defect's assertions below run on any tree; the source's one function
    # is checked against it
    fl(zz, e) = Octopus._TRIPLE_CONSISTENCY_MULTIPLIER * eps() * max(1.0, norm(zz) * norm(e))
    @test Octopus._longitudinal_factor_floor(pair(0.0)...) == fl(pair(0.0)...)
    @test Octopus._longitudinal_factor_floor(Float32.(z), Float32.(pair(0.0)[2])) == Octopus._TRIPLE_CONSISTENCY_MULTIPLIER * eps(Float32)
    for h in (eps(), 1.0e-15, 1.0e-14)
        zz, e = pair(h)
        hf = Octopus._longitudinal_factor(zz, e)
        @test 0 < abs(hf) <= fl(zz, e)                       # nonzero and within the floor: the unfixed tree formed a slope
        m = msg(() -> Octopus._dispersion_graph(zz, e))
        @test occursin("rounding floor", m) && occursin(string(hf), m) && occursin("h = 0", m) && occursin("isotropic", m)
    end
    # above the floor the slope is formed and is eta / h (h = 1e-13 is about 7 floors up, 1e-12 about 70)
    for h in (1.0e-13, 1.0e-12)
        zz, e = pair(h)
        @test abs(Octopus._longitudinal_factor(zz, e)) > 5 * fl(zz, e)
        g = Octopus._dispersion_graph(zz, e)
        @test g.h == Octopus._longitudinal_factor(zz, e) && g.graph[:, 2] == e ./ g.h
    end
    # the floor scales with ||zeta|| ||eta||: an h of 1e-13 beside a pair of norm product 1e3 is refused (eta's third
    # component meets zeta's zero fourth one, so it adds to the norm and not to zeta' S_4 eta)
    zb, eb = 1.0e3 .* z, [0.0, (1.0 - 1.0e-13) / 1.0e3, 1.0, 0.0]
    @test norm(zb) * norm(eb) > 999 && 0 < abs(Octopus._longitudinal_factor(zb, eb)) <= fl(zb, eb)
    @test occursin("rounding floor", msg(() -> Octopus._dispersion_graph(zb, eb)))
    # exactly zero keeps its refusal, and the public door refuses by the same name, before any covariance is formed
    @test occursin("h = 0", msg(() -> Octopus._dispersion_graph(z, [0.0, 1.0, 0.0, 0.0])))
    transverse = transverse_covariance(; beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4))
    longitudinal = [1.0e-4 3.0e-6; 3.0e-6 1.0e-6]
    m = msg(() -> gaussian_strong_beam_covariance(transverse, longitudinal; crab_dispersion=Tuple(z),
                                                  momentum_dispersion=(0.0, 1.0 - eps(), 0.0, 0.0)))
    @test occursin("rounding floor", m) && occursin("isotropic", m)
    # the valid pairs sit decades above the floor: the canonical fixture of the strong-beam testset (h = 0.957) at
    # 6.7e13 floors; over the identity and benchmark-map fixtures the analysis's reported pairs reach down to 4.8e12
    # floors (dense map 50, |h| = 0.383; measured 2026-12-06, unit C's record)
    zeta = [0.12, -0.03, 0.04, 0.02]; eta = [0.5, 0.1, -0.2, 0.3]
    g = Octopus._dispersion_graph(zeta, eta)
    @test abs(g.h) / fl(zeta, eta) > 1.0e13
end
@testset "The rounding floor of h has one source: only _longitudinal_factor_floor reads c_triple (F-179)" begin
    # The bound c_triple eps max(1, ||zeta|| ||eta||) was written out twice (the separation's triple check and the
    # (K7) residual row) before F-179 added a third reader, the refusal of `_dispersion_graph`; all three now call
    # `_longitudinal_factor_floor`. Derived through the parser, not a regex: every top-level definition of src/ whose
    # expression mentions the symbol `_TRIPLE_CONSISTENCY_MULTIPLIER` (docstrings are strings, so prose is not counted).
    defined_name(x) = x isa Symbol ? x : x isa Expr && x.head in (:call, :where, :(::)) ? defined_name(x.args[1]) :
                      x isa Expr && x.head === :. ? defined_name(x.args[end]) : x isa QuoteNode ? x.value : nothing
    mentions(x, s) = x === s || (x isa Expr && any(a -> mentions(a, s), x.args))
    function readers(text, file)
        out = Symbol[]
        for ex in Meta.parseall(text; filename=file).args
            ex isa Expr || continue
            ex.head === :macrocall && length(ex.args) >= 4 && (ex = ex.args[end])     # a documented definition
            ex isa Expr || continue
            def = ex.head === :const ? ex.args[1] : ex
            name = def isa Expr && def.head in (:function, :(=)) ? defined_name(def.args[1]) : nothing
            mentions(ex, :_TRIPLE_CONSISTENCY_MULTIPLIER) && push!(out, something(name, Symbol("<", ex.head, ">")))
        end
        return out
    end
    src = joinpath(pkgdir(Octopus), "src")
    found = Symbol[]
    for (dir, _, files) in walkdir(src), f in files
        endswith(f, ".jl") && append!(found, readers(read(joinpath(dir, f), String), f))
    end
    @test sort(found) == [:_TRIPLE_CONSISTENCY_MULTIPLIER, :_longitudinal_factor_floor]
    # the instrument fires on a synthetic hand copy (the form the two old readers had)
    copy_text = "_hand_copy(z, e) = _TRIPLE_CONSISTENCY_MULTIPLIER * eps() * max(1.0, norm(z) * norm(e))"
    @test readers(copy_text, "injected.jl") == [:_hand_copy]
end
# Twiss analysis stage 1, Part B: the one-turn-matrix helper
# (src/analysis/one_turn_matrix.jl). Placed after "Lattice cells track and
# stay symplectic", the second of the two closures the helper replaced (the
# first is in "Lattice magnets"), and outside its lane gate so the fast lane
# runs it too (~20 s). Requires only `using Octopus, Test, LinearAlgebra`.
#
# Tolerances are stated as c * eps * kappa with the constant measured on the
# fixtures (the measurement lines are in the stage 1 record of
# docs/history/twiss_dispersion_analysis_history.md); bit identity is
# asserted as `==`, never a tolerance.

# A tag with no `_linearize` method anywhere: the fallback must be reached
# through the public entry, not only through `invoke`. Top level because a
# struct cannot be defined inside a testset (the suite's own helper types sit
# at top level the same way).
struct _OTMUnimplementedMethod <: Octopus.AbstractLinearizationMethod end
# A function with an Int-only method: a user map calling it with a String
# raises a MethodError whose arguments involve no complex number, the
# fixture that proves the relabelling guard reads argument TYPES.
_otm_int_only(n::Int) = n
# Float64-typed helpers fed a CONTAINER of coordinates: under a perturbation
# their MethodError argument is a Vector or Tuple whose element type is the
# perturbation number, the "involves" case of the relabelling guard.
_otm_vector_only(v::Vector{Float64}) = v[1]
_otm_pair_only(t::NTuple{2,Float64}) = t[1]
# The FODO of validation/lattice_cells.jl, rebuilt inline (that script is not
# included: it scans working points and tracks thousands of particles). Same
# lengths, same nst and integrator order. `kq` is one of the script's grid
# points; the stability of the cell at it is asserted, not assumed.
_otm_fodo(kq; nst=4, order=4) = (
    compile_runtime(QuadrupoleSpec(L=0.3, kn=(0.0, kq), nst=nst, integrator_order=order)),
    compile_runtime(DriftSpec(L=1.2)),
    compile_runtime(QuadrupoleSpec(L=0.3, kn=(0.0, -kq), nst=nst, integrator_order=order)),
    compile_runtime(DriftSpec(L=1.2)))
_otm_fodo_line(kq; nst=4, order=4) = BeamLine("FODO",
    QuadrupoleSpec(L=0.3, kn=(0.0, kq), nst=nst, integrator_order=order),
    DriftSpec(L=1.2),
    QuadrupoleSpec(L=0.3, kn=(0.0, -kq), nst=nst, integrator_order=order),
    DriftSpec(L=1.2))
_otm_track(cell, u) = foldl((c, e) -> e(c...), cell; init=u)
# The complex-step arithmetic that validation/lattice_cells.jl carried inline
# as `one_turn_jacobian` before stage 7 (the script now calls the helper),
# kept here verbatim as the helper's independent witness.
function _otm_inline_complex_step(cell, u0)
    J = zeros(6, 6)
    for j in 1:6
        u = ComplexF64[u0...]
        u[j] += 1e-30im
        J[:, j] = imag.(collect(_otm_track(cell, Tuple(u)))) ./ 1e-30
    end
    return J
end
const _OTM_S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
_otm_defect(J) = maximum(abs, J' * _OTM_S6 * J - _OTM_S6)
@testset "one_turn_matrix reproduces the inline complex step bit for bit" begin
    kq = 1.6
    fodo = _otm_fodo(kq)
    u0 = (1.0e-4, 2.0e-5, -0.8e-4, -1.5e-5, 3.0e-4, 2.0e-4)
    Jw = _otm_inline_complex_step(fodo, u0)
    @test abs(Jw[1, 1] + Jw[2, 2]) < 2 && abs(Jw[3, 3] + Jw[4, 4]) < 2   # a stable cell

    # Tuple route: the fold order and the complex-step arithmetic are the
    # closure's, so the matrices are identical bit for bit, not close.
    lm = one_turn_matrix(fodo; point=u0)
    @test lm isa LinearizedMap
    @test lm.matrix == Jw
    @test lm.matrix == one_turn_matrix(fodo; method=ComplexStepLinearization(), point=u0).matrix
    # Symplectic to roundoff: measured 2.2e-16 on this cell; 64 eps ||J||_F^2
    # is 1.5e-13 here, the margin the suite's 1e-12 pin also leaves.
    @test _otm_defect(lm.matrix) < 64 * eps(Float64) * norm(lm.matrix)^2

    # Destructuring and the copying accessor.
    M, prov = lm
    @test M === lm.matrix && prov === lm.provenance
    @test Matrix(lm) == M && Matrix(lm) !== M
    @test length(lm) == 2

    # Provenance of the exact method: no step, no declared uncertainty.
    @test prov.source_kind === :runtime_tuple
    @test occursin("4 runtime maps", prov.source) && occursin("LatticeMagnet", prov.source)
    @test prov.method isa ComplexStepLinearization
    @test prov.step == 0.0 && prov.map_uncertainty == 0.0
    @test prov.point == u0

    # Element-spec route (a BeamLine) and single-callable route (the compiled
    # line): a line's fused fold applies the same maps in the same order, so
    # these are bit-identical to the tuple route as well.
    line = _otm_fodo_line(kq)
    lm_spec = one_turn_matrix(line; point=u0)
    @test lm_spec.matrix == Jw
    @test lm_spec.provenance.source_kind === :element_spec
    @test occursin("FODO", lm_spec.provenance.source)
    compiled = compile_runtime(line)
    lm_call = one_turn_matrix(compiled; point=u0)
    @test lm_call.matrix == Jw
    @test lm_call.provenance.source_kind === :callable
    @test occursin("CompositeLine", lm_call.provenance.source)

    # A single element spec compiles and matches the compiled callable.
    qspec = QuadrupoleSpec(L=0.3, kn=(0.0, kq), nst=4, integrator_order=4)
    @test one_turn_matrix(qspec; point=u0).matrix ==
          one_turn_matrix(compile_runtime(qspec); point=u0).matrix ==
          _otm_inline_complex_step((compile_runtime(qspec),), u0)

    # The default expansion point is the origin.
    @test one_turn_matrix(fodo).provenance.point == ntuple(_ -> 0.0, 6)
    @test one_turn_matrix(fodo).matrix == _otm_inline_complex_step(fodo, ntuple(_ -> 0.0, 6))
end
@testset "one_turn_matrix: finite difference is order step^2 and declares it" begin
    # A cubic kick makes the central difference's truncation term nonzero
    # (a sextupole's quadratic kick is differenced exactly). The octupole is
    # the suite's "Lattice magnets" one.
    cell = (_otm_fodo(1.6)..., compile_runtime(OctupoleSpec(L=0.15, kn=(0.0, 0.0, 0.0, 220.0), nst=2)))
    u0 = (1.0e-4, 2.0e-5, -0.8e-4, -1.5e-5, 3.0e-4, 2.0e-4)
    Jcs = one_turn_matrix(cell; point=u0).matrix

    # The default step is the symplecticity contract's, derived not copied,
    # and it is the value the dossier pins (src/contracts/Contracts.jl).
    @test FiniteDifferenceLinearization().step == SymplecticityContract().step == 3.0e-7
    @test Octopus._DEFAULT_FD_STEP == 3.0e-7

    # Order step^2 where truncation dominates: the error against the exact
    # complex step is C * step^2 with C set by the third derivatives of the
    # map (the octupole's k3*L through the cell's own matrix), not by ||J||.
    # Measured 2026-09-11 on this cell: 3.43e-4 at step 1e-3 and 3.43e-6 at
    # 1e-4, ratio 100.0, so C = 343. The bracket [100, 1000] on C is a factor
    # 3 either side of the measurement; the ratio bracket [30, 300] the same.
    errs = Dict{Float64,Float64}()
    for step in (1.0e-3, 1.0e-4)
        lm = one_turn_matrix(cell; method=FiniteDifferenceLinearization(step), point=u0)
        errs[step] = norm(lm.matrix - Jcs)
        prov = lm.provenance
        @test prov.method isa FiniteDifferenceLinearization && prov.method.step == step
        @test prov.step == step
        # The declared uncertainty is exactly the design's formula
        # step^2 * ||J||_F. Measured here it is 65x BELOW the truncation error
        # (5.28e-6 against 3.43e-4 at 1e-3): the formula is a scale for the
        # analysis's perturbation estimate, not a bound on a nonlinear cell's
        # truncation; recorded for the design's measurement stage (stage 1
        # record of docs/history/twiss_dispersion_analysis_history.md). This
        # test pins the formula and the measured ratio's
        # order so a change to either is visible.
        @test prov.map_uncertainty == step^2 * norm(lm.matrix)
        @test 100 < errs[step] / step^2 < 1000
        @test 10 < errs[step] / prov.map_uncertainty < 1000
    end
    @test 30 < errs[1.0e-3] / errs[1.0e-4] < 300

    # At the default step 3e-7 the roundoff floor of a central difference is ~eps/(2h) = 3.7e-10 per entry when an
    # O(1) intermediate is differenced. Measured 2026-09-11: Frobenius error 1.0e-9 (2.7 floors) and symplectic
    # defect 7.3e-10; re-measured 2026-10-21 (fix batch 3 unit N): 3.1e-11 (0.08 floors), i.e. truncation-dominated
    # on this cell, where the map's values at u0 are O(3e-4). The bounds hold either way, a factor ~37 and ~50 on the
    # first measurement. The lower bound catches a finite difference that secretly became exact.
    h_default = 3.0e-7
    floor = eps(Float64) / (2 * h_default)
    lm_default = one_turn_matrix(cell; method=FiniteDifferenceLinearization(), point=u0)
    @test norm(lm_default.matrix - Jcs) < 100 * floor
    @test norm(lm_default.matrix - Jcs) > floor / 100
    @test _otm_defect(lm_default.matrix) < 100 * floor * norm(lm_default.matrix)
    # The matrix error against the DECLARED uncertainty step^2 ||J||_F at the default step: measured 65.0 on this cell
    # (3.09e-11 against 4.75e-13; the same 65 at 1e-5, 3.43e-8 against 5.28e-10, fix batch 3 unit N, 2026-10-21), the
    # ratio the cell's third derivatives set, so the declared scale sits a fixed factor below the truncation error here.
    # The bracket is a factor 3 either side. This is the harness behind the FiniteDifferenceLinearization docstring's
    # numbers (it quoted a 2.1e3 from an unrecorded 2026-09-11 fixture before: 2026-10-18 audit, U21-10 d).
    @test 20 < norm(lm_default.matrix - Jcs) / lm_default.provenance.map_uncertainty < 200
    # Which is why the design makes a finite-difference input REQUIRE an
    # explicit symplectic tolerance: at the contract's step the matrix is
    # symplectic to ~1e-9, four decades above the complex-step matrix.
    @test _otm_defect(lm_default.matrix) > 1.0e3 * _otm_defect(Jcs)

    # The relative step h = step * max(|q_j|, 1): above one the abscissae
    # move with the coordinate, below one they move by the bare step. A
    # recording map pins them exactly: the pins are the same floating sums
    # the helper forms (2.0 + 2e-3, 1e-4 + 1e-3), and 2e-3 = 1e-3 * 2.0 is an
    # exact power-of-two product. Every earlier fixture has |q_j| <= 3e-4, so
    # `h = step` passed them all (review injection of 2026-09-11).
    seen_x = Float64[]; seen_z = Float64[]
    recorder = (x, px, y, py, z, pz) -> (push!(seen_x, x); push!(seen_z, z); (x, px, y, py, z, pz))
    big = (1.0e-4, 0.0, 0.0, 0.0, 2.0, 0.0)
    one_turn_matrix(recorder; method=FiniteDifferenceLinearization(1.0e-3), point=big)
    @test sort(unique(seen_z)) == [2.0 - 2.0e-3, 2.0, 2.0 + 2.0e-3]
    @test sort(unique(seen_x)) == [1.0e-4 - 1.0e-3, 1.0e-4, 1.0e-4 + 1.0e-3]
    @test 2.0 + 2.0e-3 != 2.0 + 1.0e-3        # the pin distinguishes h = 2 step from h = step

    # Invalid steps are refused at construction, before any evaluation.
    for bad in (0.0, -1.0e-7, Inf, NaN)
        @test_throws ArgumentError FiniteDifferenceLinearization(bad)
    end
end
# The ForwardDiff route exists only where the extension (package mode) or the
# script-mode rules include supplied its `_linearize` method. The method-table
# fact must agree with the load-route facts in every mode, and then the arm
# that applies runs; the OTHER arm's error path is exercised unconditionally
# below through `invoke` and through a tag nothing implements, so the fallback
# is executed in every mode, not only where the extension is absent.
@testset "one_turn_matrix: the ForwardDiff route and the core fallback" begin
    available = Octopus._forward_diff_linearization_available()
    ext_loaded = Base.get_extension(Octopus, :OctopusForwardDiffExt) !== nothing
    @test available == (ext_loaded || Octopus._HAS_FORWARDDIFF_SCRIPT_MODE)
    println("one_turn_matrix ForwardDiff arm: ", available ? "ACTIVE" : "FALLBACK",
            " (extension ", ext_loaded ? "loaded" : "absent", ", script-mode flag ",
            Octopus._HAS_FORWARDDIFF_SCRIPT_MODE, ")")
    # The arm is ASSERTED, not only printed. With ForwardDiff loaded beside
    # Octopus (this file's header does that) the route must be live, and in
    # package mode it must be live THROUGH the extension: Julia only logs a
    # failed extension load and continues, and a scratch tree whose rules
    # file threw at load ran this block green on the FALLBACK arm before these
    # lines existed (review of 2026-09-11). Script mode has no extension, so
    # there only the route itself is asserted.
    package_mode = Base.PkgId(Octopus).uuid !== nothing
    if isdefined(@__MODULE__, :ForwardDiff)
        @test available
        if package_mode
            @test ext_loaded
        end
    end

    cell = (_otm_fodo(1.6)..., compile_runtime(OctupoleSpec(L=0.15, kn=(0.0, 0.0, 0.0, 220.0), nst=2)))
    u0 = (1.0e-4, 2.0e-5, -0.8e-4, -1.5e-5, 3.0e-4, 2.0e-4)
    Jcs = one_turn_matrix(cell; point=u0).matrix

    # A strong-beam evaluator compares a coordinate against a threshold, which
    # a complex step cannot pass (measured: MethodError isless(::ComplexF64,
    # ::Int64) from both ThinStrongBeam and GaussianStrongBeam, probe of
    # 2026-09-11). The directed error names both alternatives and carries the
    # original error's text.
    thin = GaussianStrongBeamSpec{Float64}(kbb=1.0e-4, beta=(1.0, 1.0), sigma=(106.0e-6, 9.5e-6), ns=1)
    bb_cell = (_otm_fodo(1.6)..., compile_runtime(thin))
    err = try
        one_turn_matrix(bb_cell; point=u0)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    msg = sprint(showerror, err)
    @test occursin("cannot differentiate", msg)
    @test occursin("FiniteDifferenceLinearization", msg)
    @test occursin("ForwardDiffLinearization", msg)
    @test !occursin("ComplexStepLinearization()", msg)     # the failing method is not an alternative
    @test occursin("isless", msg) && occursin("ComplexF64", msg)   # the original error travels
    # The finite difference differentiates the same line.
    lm_fd = one_turn_matrix(bb_cell; method=FiniteDifferenceLinearization(), point=u0)
    @test all(isfinite, lm_fd.matrix)

    if available
        # ForwardDiff agrees with the exact complex step to roundoff on the
        # octupole cell: measured 2e-15 in Frobenius norm on a matrix of norm
        # ~3; the bound is 64 eps ||J||_F ~ 4e-14.
        lm_ad = one_turn_matrix(cell; method=ForwardDiffLinearization(), point=u0)
        @test norm(lm_ad.matrix - Jcs) < 64 * eps(Float64) * norm(Jcs)
        @test lm_ad.provenance.method isa ForwardDiffLinearization
        @test lm_ad.provenance.step == 0.0 && lm_ad.provenance.map_uncertainty == 0.0
        # On the strong-beam line ForwardDiff is the exact reference (its
        # matrix is symplectic to 5.6e-12 against ||J||_F = 2.2e4, i.e. far
        # inside 64 eps ||J||_F^2 = 6.8e-6). The finite difference is order
        # step^2 with a large coefficient: measured 2026-09-11 ||FD - AD||_F
        # = 0.334 at 3e-7 and 3.34e-3 at 3e-8, ratio 100.0, so C = 3.7e12 and
        # the relative error at the default step is 1.5e-5. The design's
        # declared step^2 ||J||_F (2.0e-9 here) is 1.7e8 below the measured
        # error on this fixture, recorded in the history file's stage 1 record
        # for the measurement stage. Brackets are a factor 3 either side of
        # the measurements.
        lm_bb = one_turn_matrix(bb_cell; method=ForwardDiffLinearization(), point=u0)
        @test _otm_defect(lm_bb.matrix) < 64 * eps(Float64) * norm(lm_bb.matrix)^2
        e_default = norm(lm_fd.matrix - lm_bb.matrix)
        @test 1.0e12 < e_default / 3.0e-7^2 < 1.0e13
        @test 5.0e-6 < e_default / norm(lm_bb.matrix) < 5.0e-5
        lm_fd_small = one_turn_matrix(bb_cell; method=FiniteDifferenceLinearization(3.0e-8), point=u0)
        @test 30 < e_default / norm(lm_fd_small.matrix - lm_bb.matrix) < 300

        # The extension's leaf of the relabelling guard. A Float64 typeassert
        # raises TypeError with a dual in `got`; a Float64-typed helper fed
        # the coordinate vector raises MethodError on Vector{Dual}: both are
        # ForwardDiff's limit and are relabelled, naming the OTHER two tags. A
        # plain error thrown only under duals stays the map's own. Replacing
        # the leaf's body with `false` left this block green before these
        # fixtures existed (review of 2026-09-11).
        assert_ad = (x, px, y, py, z, pz) -> ((x::Float64), px, y, py, z, pz)
        e_ad = try; one_turn_matrix(assert_ad; method=ForwardDiffLinearization(), point=u0); nothing; catch e; e; end
        @test e_ad isa ArgumentError
        msg_ad = sprint(showerror, e_ad)
        @test occursin("cannot differentiate", msg_ad) && occursin("TypeError", msg_ad)
        @test occursin("under ForwardDiffLinearization", msg_ad)
        @test occursin("method=ComplexStepLinearization()", msg_ad) && occursin("method=FiniteDifferenceLinearization()", msg_ad)
        @test !occursin("method=ForwardDiffLinearization()", msg_ad)
        vec_ad = (x, px, y, py, z, pz) -> (_otm_vector_only([x, px]), px, y, py, z, pz)
        e_adv = try; one_turn_matrix(vec_ad; method=ForwardDiffLinearization(), point=u0); nothing; catch e; e; end
        @test e_adv isa ArgumentError && occursin("MethodError", sprint(showerror, e_adv))
        boom_dual = (x, px, y, py, z, pz) -> (x isa Float64 || error("boom under duals"); (x, px, y, py, z, pz))
        e_adb = try; one_turn_matrix(boom_dual; method=ForwardDiffLinearization(), point=u0); nothing; catch e; e; end
        @test e_adb isa ErrorException && e_adb.msg == "boom under duals"
    else
        # Neither activation route is live: the public call reaches the core
        # fallback, which names both routes and the two alternatives.
        err2 = try
            one_turn_matrix(cell; method=ForwardDiffLinearization(), point=u0)
            nothing
        catch e
            e
        end
        @test err2 isa ArgumentError
        msg2 = sprint(showerror, err2)
        @test occursin("using ForwardDiff", msg2) && occursin("script mode", msg2)
        @test occursin("ComplexStepLinearization", msg2) && occursin("FiniteDifferenceLinearization", msg2)
    end

    # The fallback body itself, executed in EVERY mode: `invoke` selects the
    # abstract-typed method with the ForwardDiff tag, so the directed message
    # naming both activation routes is exercised even where the extension has
    # added the specific method.
    f = _otm_fodo(1.6)
    fold = Octopus._linearizable(f)
    p = ntuple(i -> Float64(u0[i]), 6)
    err3 = try
        invoke(Octopus._linearize,
               Tuple{Octopus.AbstractLinearizationMethod,Any,NTuple{6,Float64}},
               ForwardDiffLinearization(), fold, p)
        nothing
    catch e
        e
    end
    @test err3 isa ArgumentError
    msg3 = sprint(showerror, err3)
    @test occursin("ForwardDiffLinearization", msg3)
    @test occursin("using ForwardDiff", msg3) && occursin("OctopusForwardDiffExt", msg3)
    @test occursin("script mode", msg3) && occursin("include(\"src/Octopus.jl\")", msg3)
    @test occursin("ComplexStepLinearization()", msg3) && occursin("FiniteDifferenceLinearization(step)", msg3)

    # A tag nothing implements fails loudly through the public entry, in
    # every mode: nothing falls back to another method.
    err4 = try
        one_turn_matrix(f; method=_OTMUnimplementedMethod(), point=u0)
        nothing
    catch e
        e
    end
    @test err4 isa ArgumentError
    @test occursin("_OTMUnimplementedMethod", sprint(showerror, err4))
    @test occursin("no active implementation", sprint(showerror, err4))
end
@testset "one_turn_matrix: the relabelling guard, the argument errors, the fixed point" begin
    fodo = _otm_fodo(1.6)
    u0 = (1.0e-4, 2.0e-5, -0.8e-4, -1.5e-5, 3.0e-4, 2.0e-4)

    # A map that throws in real arithmetic: its own error, unchanged.
    boom = (x, px, y, py, z, pz) -> error("boom")
    @test_throws ErrorException one_turn_matrix(boom)
    e1 = try; one_turn_matrix(boom); nothing; catch e; e; end
    @test e1 isa ErrorException && e1.msg == "boom"

    # A map that throws a PLAIN error only under the complex step: still its
    # own error. The guard relabels only errors whose argument types involve
    # the method's perturbation numbers, so an unrelated bug is never called a
    # differentiation limit.
    boom_complex = (x, px, y, py, z, pz) -> (x isa Complex && error("boom"); (x, px, y, py, z, pz))
    e2 = try; one_turn_matrix(boom_complex; point=u0); nothing; catch e; e; end
    @test e2 isa ErrorException && e2.msg == "boom"

    # A MethodError whose arguments involve NO complex number, thrown only
    # under the complex step: the error-class layer of the guard lets it
    # through to the argument-type layer, which must refuse to relabel it.
    # (The injected defect `_is_method_number(::ComplexStepLinearization, x)
    # = true` passed every other fixture here and was caught by this one.)
    boom_method = (x, px, y, py, z, pz) -> (x isa Complex && _otm_int_only("not an Int"); (x, px, y, py, z, pz))
    e2b = try; one_turn_matrix(boom_method; point=u0); nothing; catch e; e; end
    @test e2b isa MethodError
    @test e2b.f === _otm_int_only && e2b.args == ("not an Int",)

    # A map whose failure DOES involve the complex number (a threshold
    # comparison, the strong-beam class): relabelled, with the original kept.
    threshold = (x, px, y, py, z, pz) -> (x < 1 ? x : 2x, px, y, py, z, pz)
    e3 = try; one_turn_matrix(threshold; point=u0); nothing; catch e; e; end
    @test e3 isa ArgumentError
    @test occursin("cannot differentiate", sprint(showerror, e3))
    @test occursin("MethodError", sprint(showerror, e3))
    # The same map differentiates by finite differences: the identity, to the
    # roundoff of (q+h) - (q-h) over 2h, i.e. eps*|q|/(2h) ~ 4e-14 measured;
    # 64x that is the bound.
    J_thr = one_turn_matrix(threshold; method=FiniteDifferenceLinearization(), point=u0).matrix
    @test maximum(abs, J_thr - Matrix{Float64}(I, 6, 6)) <
          64 * eps(Float64) * maximum(abs, u0) / (2 * 3.0e-7)

    # An InexactError under the complex step: Float64(x) of a ComplexF64 with
    # a nonzero imaginary part. On Julia 1.12 InexactError carries (func,
    # args) with args = (target type, value); the guard reads `args`, finds
    # the perturbation number, and relabels. Before the fix the guard read a
    # `val` field InexactError does not have and threw a FieldError in place
    # of the map's error, under EVERY method (review of 2026-09-11). The field
    # pin makes a Julia change here loud instead of a FieldError in the guard.
    @test hasfield(InexactError, :args) && !hasfield(InexactError, :val)
    @test hasfield(DomainError, :val) && hasfield(TypeError, :got)
    conv = (x, px, y, py, z, pz) -> (Float64(x), px, y, py, z, pz)
    e6 = try; one_turn_matrix(conv; point=u0); nothing; catch e; e; end
    @test e6 isa ArgumentError
    @test occursin("cannot differentiate", sprint(showerror, e6)) && occursin("InexactError", sprint(showerror, e6))
    # A real-only InexactError reached only under the step (Int(1.5) has no
    # complex argument): the map's own, unchanged, under the complex step and
    # under a finite difference alike.
    real_inexact = (x, px, y, py, z, pz) -> (x isa Complex && Int(1.5); (x, px, y, py, z, pz))
    e7 = try; one_turn_matrix(real_inexact; point=u0); nothing; catch e; e; end
    @test e7 isa InexactError && 1.5 in e7.args
    fd_inexact = (x, px, y, py, z, pz) -> (x > 1.5e-4 && Int(1.5); (x, px, y, py, z, pz))
    e8 = try; one_turn_matrix(fd_inexact; method=FiniteDifferenceLinearization(1.0e-3), point=u0); nothing; catch e; e; end
    @test e8 isa InexactError && 1.5 in e8.args

    # Complex numbers INSIDE an argument: a Float64-typed helper fed the
    # coordinate vector or a pair of coordinates raises a MethodError on
    # Vector{ComplexF64} / Tuple{ComplexF64,ComplexF64}. The design's
    # "argument types involve a complex number" covers these; before the fix
    # the guard saw only a bare Complex and let the raw MethodError through
    # undirected (review of 2026-09-11).
    vec_cs = (x, px, y, py, z, pz) -> (_otm_vector_only([x, px]), px, y, py, z, pz)
    e9 = try; one_turn_matrix(vec_cs; point=u0); nothing; catch e; e; end
    @test e9 isa ArgumentError && occursin("MethodError", sprint(showerror, e9))
    @test occursin("Vector{ComplexF64}", sprint(showerror, e9))
    pair_cs = (x, px, y, py, z, pz) -> (_otm_pair_only((x, px)), px, y, py, z, pz)
    e10 = try; one_turn_matrix(pair_cs; point=u0); nothing; catch e; e; end
    @test e10 isa ArgumentError && occursin("MethodError", sprint(showerror, e10))
    # A container with the WRONG real element type is not a complex-step
    # limit: the MethodError passes through unchanged.
    int_vec = (x, px, y, py, z, pz) -> (x isa Complex && _otm_vector_only([1, 2]); (x, px, y, py, z, pz))
    e11 = try; one_turn_matrix(int_vec; point=u0); nothing; catch e; e; end
    @test e11 isa MethodError && e11.f === _otm_vector_only
    # The TypeError branch: a Float64 typeassert hit by a ComplexF64.
    assert_cs = (x, px, y, py, z, pz) -> ((x::Float64), px, y, py, z, pz)
    e12 = try; one_turn_matrix(assert_cs; point=u0); nothing; catch e; e; end
    @test e12 isa ArgumentError && occursin("TypeError", sprint(showerror, e12))
    # The predicate itself, on values, containers, and types.
    cs = ComplexStepLinearization()
    @test Octopus._involves_method_number(cs, 1.0 + 2.0im)
    @test Octopus._involves_method_number(cs, Vector{ComplexF64})
    @test Octopus._involves_method_number(cs, Tuple{Float64,ComplexF64})
    @test Octopus._involves_method_number(cs, ComplexF64[])            # empty: the eltype decides
    @test Octopus._involves_method_number(cs, (1.0, 2.0im))
    @test Octopus._involves_method_number(cs, Union{Float64,ComplexF64})
    @test !Octopus._involves_method_number(cs, Vector{Float64})
    @test !Octopus._involves_method_number(cs, (1.0, "s"))
    @test !Octopus._involves_method_number(cs, Float64)
    @test !Octopus._involves_method_number(FiniteDifferenceLinearization(), 1.0im)

    # The alternatives a directed error names are DERIVED from the tag tree:
    # every Octopus-owned concrete tag except the failing one, each as
    # `method=Name()`, and never the failing one. The suite's own
    # `_OTMUnimplementedMethod` subtypes the root but lives in Main, so the
    # derivation excludes it, as it must (a user's tag is not an alternative
    # the helper can vouch for).
    tags = Octopus._concrete_octopus_subtypes(Octopus.AbstractLinearizationMethod)
    @test length(tags) >= 3 && ComplexStepLinearization in tags
    @test Octopus._alternative_method_names(ComplexStepLinearization()) ==
          [nameof(T) for T in tags if T !== ComplexStepLinearization]
    @test Octopus._alternative_method_names(FiniteDifferenceLinearization()) ==
          [nameof(T) for T in tags if T !== FiniteDifferenceLinearization]
    @test !(:_OTMUnimplementedMethod in Octopus._alternative_method_names(ComplexStepLinearization()))
    msg_alt = sprint(showerror, e3)
    for T in tags
        T === ComplexStepLinearization && continue
        @test occursin("method=$(nameof(T))()", msg_alt)
    end
    @test !occursin("method=ComplexStepLinearization()", msg_alt)

    # Under finite differences nothing is relabelled: a real-arithmetic
    # failure at the stepped point is the map's own.
    fd_boom = (x, px, y, py, z, pz) -> (x > 1.5e-4 && error("stepped"); (x, px, y, py, z, pz))
    e4 = try
        one_turn_matrix(fd_boom; method=FiniteDifferenceLinearization(1.0e-3), point=u0)
        nothing
    catch e
        e
    end
    @test e4 isa ErrorException && e4.msg == "stepped"

    # Wrong output arity and wrong inputs are argument errors, before any
    # differentiation.
    four = (x, px, y, py, z, pz) -> (x, px, y, py)
    @test_throws ArgumentError one_turn_matrix(four)
    @test occursin("six coordinates", sprint(showerror, try; one_turn_matrix(four); catch e; e; end))
    @test_throws ArgumentError one_turn_matrix(())
    @test_throws ArgumentError one_turn_matrix((fodo[1], DriftSpec(L=1.0)))    # a spec inside a tuple
    @test_throws ArgumentError one_turn_matrix(fodo; point=(0.0, 0.0, 0.0))
    @test_throws ArgumentError one_turn_matrix(fodo; point=(0.0, NaN, 0.0, 0.0, 0.0, 0.0))
    @test_throws ArgumentError one_turn_matrix(fodo; point=(0.0, Inf, 0.0, 0.0, 0.0, 0.0))

    # The aperture. Measured 2026-09-11: a surviving particle passes through a
    # complex step (the limit comparisons act on |x|), so the Jacobian is the
    # identity with zero defect; a killed particle returns NaN coordinates in
    # real arithmetic and is refused before differentiation with a message
    # naming the aperture case.
    open = compile_runtime(ApertureSpec(x_limit=1.0e-2, y_limit=1.0e-2))
    lm_open = one_turn_matrix((fodo..., open); point=u0)
    @test lm_open.matrix == one_turn_matrix(fodo; point=u0).matrix
    @test one_turn_matrix(open; point=u0).matrix == Matrix{Float64}(I, 6, 6)
    tight = compile_runtime(ApertureSpec(x_limit=1.0e-5, y_limit=1.0e-2))
    e5 = try; one_turn_matrix((fodo..., tight); point=u0); nothing; catch e; e; end
    @test e5 isa ArgumentError
    @test occursin("finite coordinates", sprint(showerror, e5)) && occursin("aperture", sprint(showerror, e5))

    # The solenoid. The design note expected a solenoid to fail under the
    # complex step; its map was rewritten in real arithmetic (audit F17,
    # src/elements/solenoid.jl) and now complex-steps cleanly: measured defect
    # 1.1e-16 alone and 2.2e-16 in a line (probe of 2026-09-11). Pinned here
    # so the corrected expectation is a check and not a comment.
    sol_line = (compile_runtime(DriftSpec(L=0.5)), compile_runtime(SolenoidSpec(L=1.3, ks=0.35)))
    lm_sol = one_turn_matrix(sol_line; point=u0)
    @test _otm_defect(lm_sol.matrix) < 64 * eps(Float64) * norm(lm_sol.matrix)^2
    @test lm_sol.matrix == _otm_inline_complex_step(sol_line, u0)

    # The fixed-point residual is map(point) - point in raw coordinates:
    # exactly zero at the origin of a magnet cell (drifts and quadrupoles map
    # the origin to itself in exact arithmetic and in floating point), and
    # exactly the tracked difference off it, component for component.
    @test one_turn_matrix(fodo).provenance.fixed_point_residual == ntuple(_ -> 0.0, 6)
    r = one_turn_matrix(fodo; point=u0).provenance.fixed_point_residual
    @test r isa NTuple{6,Float64}
    @test maximum(abs, r) > 0
    tracked = _otm_track(fodo, u0)
    @test r == ntuple(i -> tracked[i] - u0[i], 6)
    # The residual is the map's, not the method's: identical across methods.
    @test one_turn_matrix(fodo; method=FiniteDifferenceLinearization(), point=u0).provenance.fixed_point_residual == r
end

@testset "Ring integration compares matched dipoles and separates beam loss from periodic optics" begin
    O = Octopus
    @test RingIntegrationAnalysis <: AbstractAnalysis
    @test RingIntegrationResult <: AbstractAnalysisResult
    @test analysis_option_schema(RingIntegrationAnalysis()).turns.default == RingIntegrationAnalysis().turns
    @test only(configuration_report(RingIntegrationAnalysis())).status === :unresolved
    for bad in (0, -1, true, 1.5, big(typemax(Int)) + 1)
        @test_throws "turns" RingIntegrationAnalysis(; turns=bad)
    end

    function dba(h, n, model; voltage=0.02, face=0.0)
        qd = QuadrupoleSpec(L=0.25, k1=-1.1, nst=4, integrator_order=4)
        qf = QuadrupoleSpec(L=0.35, k1=1.5, nst=4, integrator_order=4)
        d = DriftSpec(L=0.6)
        b = SBendSpec(L=1.0, angle=h, nst=n, integrator_order=2, bend_model=model, e1=face, e2=face)
        rf = ThinRFCavitySpec(400e6; strength=voltage, reference=ReferenceParticle(:proton; E0=3e9))
        BeamLine("DBA", qd, d, b, d, qf, d, b, d, qd, rf)
    end
    particles = O._contract_default_initial_rep(400)
    saved = deepcopy(particles)
    a = RingIntegrationAnalysis(turns=20)
    line = dba(0.6, 1, :drift_kick)
    r = analyze(a, line, particles)
    @test r.survival === :candidate_loss && r.candidate.first_loss == 14
    @test r.reference.first_loss === nothing && r.reference.survivors == r.particles == 400
    @test r.candidate.tune_status === :particle_loss && r.candidate.tunes === r.tune_shift === nothing
    @test r.candidate.spectrum === :all_resolved && abs(r.candidate.orbit[1]) > 0.03
    @test r.reference.tune_status === :available && length(r.reference.tunes) == 3
    @test only(configuration_report(r)).resolved == 20
    @test analyze(RingIntegrationAnalysis(turns=10), line, particles).survival === :both_survive
    lost = analyze(a, dba(1.2, 1, :drift_kick), particles)
    @test lost.candidate.first_loss == 1 && lost.candidate.linear_status === :nonfinite_orbit
    @test lost.candidate.optics === nothing && lost.tune_shift === nothing
    unstable = analyze(a, dba(0.8, 2, :drift_kick), particles)
    @test unstable.survival === :both_lose && unstable.reference.spectrum === :unstable
    @test unstable.tune_shift === nothing

    # Override both rectangular bends at placement level. Their base specs
    # still say :exact. Independently compile that reference at the same faces.
    rect = dba(0.4,1,:exact; face=0.2)
    exact = compile_runtime(rect)
    for i in find_entries(rect, SBendSpec)
        O.line_entries(rect)[i].bend_model = :drift_kick
    end
    @test length(find_entries(rect, SBendSpec)) == 2
    rect_result = analyze(a, Lattice(rect), particles)
    @test rect_result.survival === :both_survive && length(rect_result.bends) == 2
    @test all(b -> b.integrator_order == 2 && b.nst == 1 && b.reference_b0 == 0.4, rect_result.bends)
    @test rect_result.reference.optics.matrix == one_turn_matrix(exact).matrix
    @test all(isfinite, rect_result.tune_shift) && maximum(abs, rect_result.tune_shift) > 1e-3
    @test maximum(abs, rect_result.candidate.residual) <= 64eps()
    @test rect_result.candidate.optics.status === :degraded
    @test any(s -> occursin("uncertified longitudinal selection",s), rect_result.candidate.optics.degradations)

    # A gradient is split even by the exact-dipole model. The reference
    # must retain the candidate's order and count on every occurrence.
    function cell(model)
        bf = SBendSpec(L=1.0,angle=pi/4,k1=0.4,nst=4,integrator_order=4,bend_model=model)
        bd = SBendSpec(L=1.0,angle=pi/4,k1=-0.4,nst=4,integrator_order=4,bend_model=model)
        d = DriftSpec(L=0.25)
        BeamLine("CF", ntuple(i -> (bf,d,bd,d)[mod1(i,4)],16)...)
    end
    coasting = analyze(a, cell(:drift_kick), particles)
    @test coasting.survival === :both_survive && length(coasting.tune_shift) == 2
    @test length(coasting.bends) == 8 && all(b -> b.nst == b.integrator_order == 4, coasting.bends)
    @test coasting.reference.optics.matrix == one_turn_matrix(cell(:exact)).matrix[1:4,1:4]
    @test !iszero(coasting.candidate.residual[5]) && iszero(coasting.candidate.residual[6])
    # The 45 degree design roll leaves two stable modes but no x/y labels.
    dba4 = O._identity_contract_dba_line()
    for i in find_entries(dba4, SBendSpec)
        O.line_entries(dba4)[i].bend_model = :drift_kick
    end
    rolled = analyze(a, BeamLine("tie", dba4; ref_tilt=pi/4), particles)
    @test rolled.survival === :both_survive && rolled.tune_shift === nothing
    @test rolled.candidate.tune_status === rolled.reference.tune_status === :ambiguous_labels
    @test analyze(a, BeamLine("clear", dba4; ref_tilt=0.3), particles).tune_shift !== nothing
    @test_throws "Float64" analyze(a, BeamLine("wide", dba4; ref_tilt=big"0.1"), particles)
    @test_throws "Float64" analyze(a, BeamLine("wide", dba4; x_offset=big"0.0001"), particles)
    function fringed(bend_fringe, kill1, kill2)
        return compile_runtime(SBendSpec(L=1.0, angle=0.2, k1=0.3, bend_model=:drift_kick,
            bend_fringe=bend_fringe, fringe=:multipole, highest_fringe=1,
            kill_ent_fringe=kill1, kill_exi_fringe=kill2))
    end
    for (k1,k2) in ((false,false), (true,false), (false,true))
        @test_throws "multipole fringe" O._ring_twin(fringed(false,k1,k2), NamedTuple[])
    end
    for m in (fringed(true,false,false), fringed(false,true,true))
        twin = O._ring_twin(m, NamedTuple[])
        @test O._entrance(m,0.01,0.,0.,0.,0.,0.) == O._entrance(twin,0.01,0.,0.,0.,0.,0.)
    end
    partial = O._contract_default_initial_rep(2)
    partial.px[1] = 2.0
    lost_one = analyze(a, dba4, partial)
    @test all(arm -> arm.survivors == arm.first_loss == 1 && arm.tracked == a.turns &&
                     arm.tune_status === :particle_loss, (lost_one.candidate, lost_one.reference))
    @test lost_one.tune_shift === nothing
    @test coordinate_arrays(saved) == coordinate_arrays(particles)
    @test_throws "no curved magnet" analyze(a, cell(:exact), particles)
    @test_throws "Float64" analyze(a, line, O._contract_default_initial_rep(4,Float32))
    @test_throws "nonempty" analyze(a, line, Phase6DRep(ntuple(_ -> Float64[],6)...))
    @test_throws "static Float64" analyze(a, BeamLine("ap", ApertureSpec(x_limit=1.,y_limit=1.), line), particles)
    particles.x[1] = NaN
    @test_throws "finite particles" analyze(a, line, particles)
end

@testset "Ring integration refuses a changing cavity through either placement wrapper" begin
    O = Octopus
    ref = ReferenceParticle(:proton; E0=3e9)
    bend = SBendSpec(L=1.0, angle=0.2, bend_model=:drift_kick)
    a = RingIntegrationAnalysis(turns=2)
    p = O._contract_default_initial_rep(4)
    for placement in ((;), (; x_offset=1e-4), (; ref_tilt=0.3), (; x_offset=1e-4, ref_tilt=0.3))
        cavity(phase) = ThinRFCavitySpec(400e6; strength=0.02, reference=ref, phase=phase, placement...)
        dynamic = cavity(TurnValue([0.0, 0.001]; name="rf_phase"))
        @test_throws "static line" analyze(a, BeamLine("moving", bend, dynamic), p)
        op = compile_runtime(dynamic)
        @test_throws "static line" O._ring_rf(op)
        @test_throws "static line" O._ring_twin(op, NamedTuple[])
        fixed = compile_runtime(cavity(0.0))
        @test O._ring_rf(fixed)
        @test O._ring_twin(fixed, NamedTuple[]) === fixed
    end
end
