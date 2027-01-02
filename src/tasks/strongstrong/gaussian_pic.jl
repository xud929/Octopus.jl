export GaussianPICPoissonSolver

#=
Gaussian-subtracted PIC strong-strong collision solver (a control-variate / delta-f
hybrid). It reuses the entire PICPoissonSolver machinery -- slicing, drifted
deposition, the integrated-log Green FFT and its Green cache, field
interpolation, and luminosity -- but before the Poisson solve it subtracts the
analytic deposition of a reference Gaussian (the slice's own drifted transverse
moments) from the charge grid, and after the field interpolation it adds the
exact Bassetti-Erskine field of that same Gaussian back at each field particle.
The grid therefore carries only the small residual delta_rho, so the field error
at a fixed grid falls sharply while the FFT cost is unchanged.

See docs/theory/gaussian_subtracted_pic_solver.md for the derivation (including the
node-centered erf moment integrals for CIC/TSC deposition, the domain-margin and
neutralization arguments, and the coupling switch). This is the CPU
implementation; the CUDA path lives in pic_cuda.jl.
=#

# ---------------------------------------------------------------------------
# Solver type: composition over PICPoissonSolver plus the Gaussian-subtraction
# controls. All PIC options are forwarded to the embedded solver, so the PIC
# leaf helpers are reused unchanged by passing `solver.pic`.
# ---------------------------------------------------------------------------
"""
    GaussianPICPoissonSolver(; margin_sigma=5.0, neutralize=true,
                             coupling_tol=Inf, field_evaluator=:standard, kwargs...)

$(_GAUSSIAN_FIELD_HELP)

`GaussianPICPoissonSolver(; field_evaluator=:quadrature)` selects the
analytic kick added back at both slice boundaries. Deposition, subtraction,
the residual solve and interpolation are unchanged. A plain PIC interaction
with no usable Gaussian reference has no analytic kick.

Gaussian-subtracted PIC strong-strong collision solver: a control-variate
("delta-f") hybrid of the analytic soft-Gaussian field and the grid PIC solver.
For each directed slice interaction it deposits the source slice, subtracts the
erf-integrated reference Gaussian (the slice's own drifted transverse moments)
from the charge grid, solves the *residual* with the same integrated-log Green
FFT as `PICPoissonSolver`, and adds the selected Gaussian field back per
field particle. This raises systematic field accuracy at a fixed grid; the hybrid
error is nearly grid-independent. See `docs/theory/gaussian_subtracted_pic_solver.md`.

The solver composes a `PICPoissonSolver`: every PIC keyword is accepted by the
constructor and stored on the embedded solver, so `?PICPoissonSolver` documents
them. Six of them select machinery the hybrid does not implement and are
REJECTED at collide time rather than silently ignored: `interaction_grid`,
non-`:linear` `slice_interpolation`, and `grid_extent = :sigma` on either
backend, and `cuda_async = false`, `cuda_batch_fft = false`, or
`cuda_wavefront_fft = false` on CUDA, whose hybrid route is chosen by
`batch_mode` and `cuda_indexed_wavefront` alone. The additional options are:

- `margin_sigma`: minimum adaptive-box half-width, in beam sigmas, for containing
  the subtracted Gaussian (its tails extend beyond the particle cloud). `0`
  keeps the ordinary particle-wrapping box.
- `neutralize`: rescale the subtracted Gaussian grid so its total matches the
  deposited particles, removing the spurious open-boundary monopole.
- `coupling_tol`: correlation-coefficient threshold
  `|sigma_xy/(sigma_x*sigma_y)|` above which the coupled (rotated) subtraction is
  used. The default `Inf` always takes the separable uncoupled path; a finite
  value (`0` forces coupling wherever the covariance is numerically full rank)
  subtracts a *rotated* Gaussian built from the slice's full transverse covariance,
  per Section 7 of
  `docs/theory/gaussian_subtracted_pic_solver.md`. Available on the CPU path and
  on the default CUDA route (`batch_mode=:wavefront` with
  `cuda_indexed_wavefront=true`); the other two CUDA routes raise rather than
  silently running the uncoupled subtraction. When uncoupled, the residual grid
  absorbs any transverse coupling, so this is an accuracy refinement, not a
  correctness fix.

If a requested reference Gaussian is undefined (too few particles, a zero
marginal RMS, or a numerically rank-deficient coupled covariance), the entire
directed interaction falls back to the embedded ordinary PIC algorithm. The
rank test is dimensionless and precision-derived; no physical beam-size cutoff
is imposed.

**Use `deposit_method=:TSC` with this solver.** TSC is consistently the more
accurate deposition for the hybrid at nearly every grid and aspect ratio (e.g. at
the production 11:1 beams, grid 64: 1.7e-4 median field error with TSC against
2.4e-4 with CIC; at 25:1, 1.6e-4 against 3.2e-4), while for *plain* PIC it is
never better than CIC. The reason is that the subtraction removes the sharp
Gaussian core, leaving a smooth residual that TSC's wider stencil represents well
without the extra smoothing hurting. It costs ~25% more per interaction on CPU.

CPU and CUDA are supported and agree to rounding -- measured ~1e-13 relative on
the kicks at grid 16 -- not bit for bit: the two backends deposit and reduce in
different orders, and with the default `neutralize = true` they additionally
normalise the subtracted Gaussian to slightly different quantities (the CPU to
the deposited grid total, CUDA to the slice particle count, equal to ~1e-16
whenever no deposit clips). The CUDA path defaults to the indexed wavefront
route (see `gaussian_pic_cuda.jl`).
"""
struct GaussianPICPoissonSolver{T<:Real} <: AbstractPoissonSolver
    pic::PICPoissonSolver{T}
    margin_sigma::T
    neutralize::Bool
    coupling_tol::T
    field_evaluator::Symbol
    # `:chosen` (the typed constructor), `:untyped` (the untyped one, before it
    # meets beams) or `:derived` (rebuilt in the beams' type at compile; the
    # beams' type at compile), `_resolve_solver_type`; the embedded `pic`
    # carries the same. Not an option.
    type_source::Symbol
end

function GaussianPICPoissonSolver{T}(; margin_sigma=5.0, neutralize=true,
                                     coupling_tol=T(Inf), field_evaluator=_DEFAULT_GAUSSIAN_FIELD, kwargs...) where {T<:Real}
    # Under this solver's own name before the PIC keywords are forwarded (the
    # one table, `_REMOVED_OPTION_SPELLINGS`; owner decision 19).
    _refuse_removed_option_spellings(:GaussianPICPoissonSolver, kwargs; source="GaussianPICPoissonSolver")
    # An unknown keyword under this solver's own name too, listing its own
    # keywords (the Gaussian options included), before the PIC door would answer for
    # it (plan step 5's review, lead R1-6).
    _refuse_unknown_keywords(Base.structdiff(values(kwargs), NamedTuple{keys(_PIC_SOLVER_OPTION_SCHEMA)});
                             source="GaussianPICPoissonSolver",
                             known=(keys(_PIC_SOLVER_OPTION_SCHEMA)..., keys(_GAUSSIAN_PIC_EXTRA_OPTION_SCHEMA)...))
    _require_bool("GaussianPICPoissonSolver", :neutralize, neutralize)
    _gaussian_field_tag(field_evaluator, T)
    pic = PICPoissonSolver{T}(; kwargs...)
    ms = T(margin_sigma)
    ct = T(coupling_tol)
    ms >= zero(T) || throw(ArgumentError(
        "margin_sigma must be non-negative; got $(margin_sigma)."))
    ct >= zero(T) || throw(ArgumentError(
        "coupling_tol must be non-negative; got $(coupling_tol)."))
    # A finite coupling_tol selects the coupled (rotated) subtraction of docs
    # Section 7, implemented on the CPU path and on the default CUDA route
    # (indexed wavefront); the other two CUDA routes throw rather than
    # silently running the uncoupled subtraction. (An earlier version of this
    # comment said "CPU path only", which the CUDA route contradicted --
    # audit part 7, G3.)
    return GaussianPICPoissonSolver{T}(pic, ms, neutralize, ct, field_evaluator, :chosen)
end

GaussianPICPoissonSolver(; kwargs...) = _with_type_source(GaussianPICPoissonSolver{Float64}(; kwargs...), :untyped)
_solver_numeric_type(::GaussianPICPoissonSolver{T}) where {T} = T
_solver_field_workspace_type(solver::GaussianPICPoissonSolver, backend, ::Type{T}) where {T} =
    _solver_field_workspace_type(solver.pic, backend, T)
_solver_field_workspace_reason(::Type{<:GaussianPICPoissonSolver}) =
    "the embedded PIC field mesh (the residual's deposit, Green function FFT, field) is in the collision's type " *
    "on both backends; the subtracted Gaussian is analytic in the slice moments"

# The hybrid's source is its own and its embedded PIC solver's alike.
_with_type_source(solver::GaussianPICPoissonSolver{T}, source::Symbol) where {T} =
    GaussianPICPoissonSolver{T}(_with_type_source(solver.pic, source), solver.margin_sigma,
                                solver.neutralize, solver.coupling_tol, solver.field_evaluator, source)

# The grid solvers' one precision rule (`_collide_kick_scales`, slicing.jl): the
# hybrid's scales are its PIC solver's.
_collide_raw_kick_scales(solver::GaussianPICPoissonSolver, beam1, beam2) =
    _collide_raw_kick_scales(solver.pic, beam1, beam2)

# ---------------------------------------------------------------------------
# Configuration metadata: the PIC schema plus the Gaussian options.
# ---------------------------------------------------------------------------
const _GAUSSIAN_PIC_EXTRA_OPTION_SCHEMA = (
    field_evaluator = _field_evaluator_option(" Only the analytic add-back reads this option. " *
        "A rank-deficient reference that uses plain PIC has no analytic contribution."),
    margin_sigma = SolverOptionMeta(Real, 5.0,
        "Minimum adaptive-box half-width in beam sigmas for containing the subtracted Gaussian; 0 keeps the particle-wrapping box.";
        category=:accuracy_performance, consumer=:gaussian_pic_subtraction),
    neutralize = SolverOptionMeta(Bool, true,
        "Rescale the subtracted Gaussian grid so its total matches the deposited particles, removing the spurious open-boundary monopole.";
        category=:accuracy_performance, consumer=:gaussian_pic_subtraction),
    coupling_tol = SolverOptionMeta(Real, Inf,
        "Correlation-coefficient threshold |sigma_xy/(sigma_x*sigma_y)| above which the coupled (rotated) subtraction is used; Inf always uses the separable uncoupled subtraction, and numerically rank-deficient coupled references fall back to ordinary PIC.";
        category=:physics, consumer=:gaussian_pic_subtraction),
)

solver_option_schema(::Type{<:GaussianPICPoissonSolver}) =
    merge(_PIC_SOLVER_OPTION_SCHEMA, _GAUSSIAN_PIC_EXTRA_OPTION_SCHEMA)

_solver_divides(::GaussianPICPoissonSolver) = true    # multi-process step 4f

function solver_configuration(solver::GaussianPICPoissonSolver)
    picconf = solver_configuration(solver.pic)
    return merge(picconf, (
        field_evaluator=solver.field_evaluator,
        margin_sigma=solver.margin_sigma,
        neutralize=solver.neutralize,
        coupling_tol=solver.coupling_tol,
    ))
end

"""
PIC options the hybrid neither reads nor accepts a non-default value for: ONE
table, read by the refusals and by the report.

Each row names the embedded `PICPoissonSolver` option, the only value the hybrid
runs (`required`; `nothing` for an option that is inert because the option it
depends on is forced), where the refusal lives (`backend = :any`: both backends,
through `_require_linear_slice_interpolation`; `:cuda`: the CUDA entry), the
reason the hybrid cannot honour another value, and the remedy the refusal
names. `_require_linear_slice_interpolation` (pic_cpu.jl) and the CUDA entry
(gaussian_pic_cuda.jl) iterate this table; `configuration_report` derives the
inert set `_GPIC_INERT_PIC_OPTIONS` from it, so the user-facing "what will
actually happen" surface cannot claim a setting is resolved when `collide!`
throws on it (2026-08-05_b audit, U10-1). The list used to be a hand copy of
the two rejection sites with no tripwire and no test, so a rejection added at
either site re-opened U10-1 silently and one removed left the report calling a
live option inactive (2026-10-18 audit, F-44; fix batch 4b). The suite holds
every `required` to PIC's declared default and every refusal to its row.
"""
const _GPIC_INERT_PIC_RULES = (
    slice_interpolation = (required=:linear, backend=:any,
        reason="only the CPU PICPoissonSolver path supports :quadratic",
        remedy="Select the CPU backend with PICPoissonSolver, or set slice_interpolation = :linear"),
    interaction_grid = (required=:slice_pair, backend=:any,
        reason="only the CPU PICPoissonSolver path supports :source_slice and :node",
        remedy="Select the CPU backend with PICPoissonSolver, or set interaction_grid = :slice_pair"),
    # The Gaussian-subtracted path sizes its own adaptive box from margin_sigma
    # and the reference Gaussian's moments; it never consults the mesh-extent
    # estimator, so a non-default value here was accepted and dropped. Measured
    # identical results for :extrema and :sigma at margin_sigma 5.0 and 0.0.
    grid_extent = (required=:extrema, backend=:any,
        reason="it sizes its interaction box from margin_sigma and the subtracted Gaussian's " *
               "moments and applies no extent estimator, so a non-default value would be " *
               "silently ignored",
        remedy="Use PICPoissonSolver, or set grid_extent = :extrema"),
    grid_extent_sigma = (required=nothing, backend=:any,
        reason="read only under grid_extent = :sigma, which the hybrid refuses",
        remedy=""),
    # cuda_async, cuda_batch_fft and cuda_wavefront_fft steer the plain PIC
    # CUDA routes and are never read by the hybrid's, which selects on
    # batch_mode and cuda_indexed_wavefront only, so a non-default value was
    # accepted and dropped.
    cuda_async = (required=true, backend=:cuda,
        reason="its route is chosen by batch_mode and cuda_indexed_wavefront alone, so a " *
               "non-default value would be silently ignored",
        remedy="Use PICPoissonSolver, or leave cuda_async at true"),
    cuda_batch_fft = (required=true, backend=:cuda,
        reason="its route is chosen by batch_mode and cuda_indexed_wavefront alone, so a " *
               "non-default value would be silently ignored",
        remedy="Use PICPoissonSolver, or leave cuda_batch_fft at true"),
    cuda_wavefront_fft = (required=true, backend=:cuda,
        reason="its route is chosen by batch_mode and cuda_indexed_wavefront alone, so a " *
               "non-default value would be silently ignored",
        remedy="Use PICPoissonSolver, or leave cuda_wavefront_fft at true"),
)
const _GPIC_INERT_PIC_OPTIONS = keys(_GPIC_INERT_PIC_RULES)

"""
Refuse, by name, every option of `pic` whose `_GPIC_INERT_PIC_RULES` row names
`backend` (or `:any`) and whose value is not the one the hybrid runs. `path`
names the route in the message.
"""
function _gpic_refuse_inert_options(pic::PICPoissonSolver, path::AbstractString, backend::Symbol)
    for (name, rule) in pairs(_GPIC_INERT_PIC_RULES)
        rule.required === nothing && continue
        (rule.backend === :any || rule.backend === backend) || continue
        value = getproperty(pic, name)
        value === rule.required || throw(ArgumentError(
            "$(name) = $(repr(value)) is not implemented by $(path); $(rule.reason). " *
            "$(rule.remedy)."))
    end
    return nothing
end

# The coupled (rotated) subtraction of docs Section 7 exists on the CPU
# and default indexed-wavefront paths. Throw rather than silently running
# uncoupled on either CUDA reference path, which would ignore a
# non-default request (AGENTS.md).
_unsupported_gpic_coupling(solver, route) = isfinite(solver.coupling_tol) && !route.cuda_indexed_wavefront
function _check_gpic_coupling(solver, route=_cuda_gpic_route(solver))
    _unsupported_gpic_coupling(solver, route) && throw(ArgumentError(
        "GaussianPICPoissonSolver(coupling_tol=$(solver.coupling_tol)) selects the " *
        "coupled (rotated) Gaussian subtraction. On CUDA this is implemented for " *
        "the default indexed-wavefront route only; the non-indexed wavefront and " *
        "sequential reference paths do not support it. Use the defaults " *
        "(batch_mode=:wavefront, cuda_indexed_wavefront=true), set coupling_tol=Inf, " *
        "or run on CPUThreadsBackend."))
    return nothing
end

function configuration_report(solver::GaussianPICPoissonSolver;
                              policy::Union{Nothing,AbstractExecutionPolicy}=nothing,
                              backend=nothing)
    pic_entries = configuration_report(solver.pic; policy=policy, backend=backend)
    # The embedded PIC solver's entries named by `_GPIC_INERT_PIC_RULES` are
    # NOT resolved for the hybrid, and forwarding them unmodified told the user
    # a setting was in force for values that hard-error (2026-08-05_b audit,
    # U10-1). The refusals read the same table (`_gpic_refuse_inert_options`,
    # F-44), so the set reported inactive IS the set `collide!` refuses or
    # never reads. Even at their defaults the hybrid does not read them: it
    # hardcodes the slice-pair box, sizes its extent from `margin_sigma`, and
    # picks its CUDA route from `batch_mode` and `cuda_indexed_wavefront`
    # alone. The `coupling_tol` entry below is the pattern -- report the
    # dependency, do not claim resolution. "Ignored configuration must warn,
    # throw, or be documented as inert, never vanish", applied to the report
    # rather than to the run: the throw is loud and the report contradicted it.
    pic_entries = map(pic_entries) do e
        # The hybrid's own field-workspace reason (the owner's answer 3 of 2026-12-08), the type the PIC's.
        e.name === :field_workspace_type && return ConfigurationEntry(e.name, e.requested, e.resolved,
            e.status, replace(e.reason, _solver_field_workspace_reason(solver.pic) =>
                                        _solver_field_workspace_reason(solver)), e.consumer)
        e.name in _GPIC_INERT_PIC_OPTIONS || return e
        ConfigurationEntry(e.name, e.requested, e.resolved, :inactive_dependency,
            "not read by GaussianPICPoissonSolver: " * e.reason, e.consumer)
    end
    extras = ConfigurationEntry[_gaussian_field_entry(solver)]
    push!(extras, ConfigurationEntry(:margin_sigma, solver.margin_sigma, solver.margin_sigma,
        :resolved, "adaptive-box Gaussian containment margin in sigmas", :gaussian_pic_subtraction))
    push!(extras, ConfigurationEntry(:neutralize, solver.neutralize, solver.neutralize,
        :resolved, "discrete charge neutralization of the subtracted Gaussian", :gaussian_pic_subtraction))
    selected = backend === nothing && policy !== nothing ? backend_type(policy) : backend
    if selected === CUDABackend && _unsupported_gpic_coupling(solver, _cuda_gpic_route(solver))
        push!(extras, ConfigurationEntry(:coupling_tol, solver.coupling_tol, nothing, :inactive_dependency,
            "finite coupling_tol is refused on CUDA unless the indexed wavefront route is selected",
            :gaussian_pic_subtraction))
        return (pic_entries..., Tuple(extras)...)
    end
    coupled_active = isfinite(solver.coupling_tol)
    push!(extras, ConfigurationEntry(:coupling_tol, solver.coupling_tol, solver.coupling_tol,
        coupled_active ? :resolved : :inactive_dependency,
        coupled_active ?
            "coupled (rotated) subtraction above the correlation threshold; CPU and the default CUDA indexed-wavefront route" :
            "always-uncoupled separable subtraction",
        :gaussian_pic_subtraction))
    return (pic_entries..., Tuple(extras)...)
end

# The embedded PIC solver owns backend_configurations, and gaussian_pic_cuda.jl
# reaches the same _cuda_pic_threads consumers as pic_cuda.jl, so the launch
# configuration must resolve through it.
_pic_launch_solver(solver::GaussianPICPoissonSolver) = solver.pic
_kick_solver(solver::GaussianPICPoissonSolver) = solver.pic
_with_collision_kicks(s::GaussianPICPoissonSolver,kicks) =
    typeof(s)(_with_collision_kicks(s.pic,kicks),s.margin_sigma,s.neutralize,s.coupling_tol,s.field_evaluator,s.type_source)

# Luminosity scheduling and kbb/luminosity scales all reuse the PIC logic.
_pic_compute_luminosity(solver::GaussianPICPoissonSolver, ctx) =
    _pic_compute_luminosity(solver.pic, ctx)
_strong_strong_luminosity_evaluated(solver::GaussianPICPoissonSolver, ctx::TrackingContext) =
    _pic_compute_luminosity(solver.pic, ctx)

# ---------------------------------------------------------------------------
# Node-centered erf Gaussian deposition profile (docs Section 5).
# Fills g[i] = integral of the unit Gaussian against the CIC/TSC assignment
# function centered on node x_i = x0 + (i-1)*h.
# ---------------------------------------------------------------------------
function _gpic_gaussian_profile!(g::AbstractVector{T}, x0::T, h::T, mu::T, sigma::T,
                                 method::Symbol) where {T}
    n = length(g)
    s = sigma
    invroot = inv(s * sqrt(T(2)))
    norm = inv(s * sqrt(2 * T(pi)))
    pdf(x) = norm * exp(-((x - mu) * (x - mu)) / (2 * s * s))
    m0(A, B) = T(0.5) * (erf((B - mu) * invroot) - erf((A - mu) * invroot))
    m1(A, B, xi) = (mu - xi) * m0(A, B) - s * s * (pdf(B) - pdf(A))
    m2(A, B, xi) = (s * s + (mu - xi)^2) * m0(A, B) -
                   s * s * ((B - mu) * pdf(B) - (A - mu) * pdf(A)) -
                   2 * (mu - xi) * s * s * (pdf(B) - pdf(A))
    half = h / 2
    if method === :CIC
        @inbounds for i in 1:n
            xi = x0 + (i - 1) * h
            g[i] = m0(xi - h, xi + h) + (m1(xi - h, xi, xi) - m1(xi, xi + h, xi)) / h
        end
    else # :TSC
        @inbounds for i in 1:n
            xi = x0 + (i - 1) * h
            cL = xi - half; cR = xi + half
            lL = xi - 3half; lR = xi - half   # left wing = [xi-3h/2, xi-h/2]
            rL = xi + half; rR = xi + 3half   # right wing = [xi+h/2, xi+3h/2]
            g[i] = T(0.75) * m0(cL, cR) - m2(cL, cR, xi) / (h * h) +
                   T(1.125) * (m0(lL, lR) + m0(rL, rR)) +
                   T(1.5) * (m1(lL, lR, xi) - m1(rL, rR, xi)) / h +
                   T(0.5) * (m2(lL, lR, xi) + m2(rL, rR, xi)) / (h * h)
        end
    end
    return g
end

# ---------------------------------------------------------------------------
# Coupled (rotated) shape-consistent deposition, docs Section 7.
#
# A tilted Gaussian is not separable in the axis-aligned grid coordinates, but it
# IS separable *conditionally*:
#
#   rho(x,y) = G(x; mux, sigx) * G(y; m(x), s),
#   m(x) = muy + lambda (x - mux),  lambda = sigxy / sigx^2,
#   s^2  = sigy^2 - sigxy^2 / sigx^2      (exact conditional variance)
#
# so the node integral Q_ij = Ns * int G_x W(x-x_i) g(y_j; m(x), s) dx becomes,
# after expanding g in the mean shift about muy,
#
#   Q_ij / Ns = M0_i g_j + lambda M1_i g'_j + (lambda^2/2) M2_i g''_j + O(lambda^3)
#
# with M_k the node-centred x-moments about mux and g', g'' the mean-derivatives
# of the 1D profile. Both derivatives are available in closed form from the same
# erf machinery: integrating by parts, g' = int G W' and g'' = int G W''; for the
# CIC tent W' is +-1/h on the two support cells and W'' is a difference of three
# delta functions, giving
#
#   g'_j  = [ m0(L_j) - m0(R_j) ] / h
#   g''_j = [ G(y_j-h) - 2 G(y_j) + G(y_j+h) ] / h
#
# The result is three separable outer products -- O(Nx+Ny) to build and
# O(Nx*Ny) to subtract, the same order as the uncoupled path -- and is exact
# through second order in the correlation. Any residue is simply left on the grid
# for the Poisson solve, exactly as the control-variate argument intends.
# ---------------------------------------------------------------------------
# Central moments (c_0..c_4) with c_k = int_A^B (x-mu)^k G(x) dx of the
# normalised 1D Gaussian. One integration by parts using (x-mu)G = -s^2 G' gives
#     c_k = -s^2 [ (x-mu)^{k-1} G ]_A^B + (k-1) s^2 c_{k-2},
# seeded by c_0 (erf difference) and c_1 = -s^2 (G(B) - G(A)).
@inline function _gpic_central_moments(A::T, B::T, mu::T, s::T) where {T}
    invroot = inv(s * sqrt(T(2)))
    norm = inv(s * sqrt(2 * T(pi)))
    a = A - mu; b = B - mu
    GA = norm * exp(-(a * a) / (2 * s * s))
    GB = norm * exp(-(b * b) / (2 * s * s))
    s2 = s * s
    c0 = T(0.5) * (erf(b * invroot) - erf(a * invroot))
    c1 = -s2 * (GB - GA)
    c2 = -s2 * (b * GB - a * GA) + s2 * c0
    c3 = -s2 * (b * b * GB - a * a * GA) + 2 * s2 * c1
    c4 = -s2 * (b^3 * GB - a^3 * GA) + 3 * s2 * c2
    return (c0, c1, c2, c3, c4)
end

# Node-centred moments m_k = int (x-xi)^k G over the same cell, from the central
# moments by the binomial shift with d = mu - xi (so x - xi = (x-mu) + d).
@inline function _gpic_shift_moments(c::NTuple{5,T}, d::T) where {T}
    d2 = d * d; d3 = d2 * d; d4 = d3 * d
    return (c[1],
            c[2] + d * c[1],
            c[3] + 2d * c[2] + d2 * c[1],
            c[4] + 3d * c[3] + 3d2 * c[2] + d3 * c[1],
            c[5] + 4d * c[4] + 6d2 * c[3] + 4d3 * c[2] + d4 * c[1])
end

# Assignment-weighted moments W_k = int (x-xi)^k G(x) W(x-xi) dx for k = 0,1,2.
# W_0 reproduces the uncoupled profile of Section 5; W_1 and W_2 are what the
# coupled expansion needs.
function _gpic_weighted_moments(xi::T, h::T, mu::T, s::T, method::Symbol) where {T}
    mom(A, B) = _gpic_shift_moments(_gpic_central_moments(A, B, mu, s), mu - xi)
    if method === :CIC
        L = mom(xi - h, xi); R = mom(xi, xi + h)
        return ((L[1] + L[2] / h) + (R[1] - R[2] / h),
                (L[2] + L[3] / h) + (R[2] - R[3] / h),
                (L[3] + L[4] / h) + (R[3] - R[4] / h))
    end
    half = h / 2
    C = mom(xi - half, xi + half)
    Lw = mom(xi - 3half, xi - half)
    Rw = mom(xi + half, xi + 3half)
    core(M, k) = T(0.75) * M[k + 1] - M[k + 3] / (h * h)
    wing(M, k, sgn) = T(1.125) * M[k + 1] + sgn * T(1.5) * M[k + 2] / h +
                      T(0.5) * M[k + 3] / (h * h)
    return (core(C, 0) + wing(Lw, 0, +1) + wing(Rw, 0, -1),
            core(C, 1) + wing(Lw, 1, +1) + wing(Rw, 1, -1),
            core(C, 2) + wing(Lw, 2, +1) + wing(Rw, 2, -1))
end

# Mean-derivatives of the 1D profile, g' = dg/dmu and g'' = d2g/dmu2. Since
# dG/dmu = -dG/dy, integrating by parts gives g' = int G W' and g'' = int G W''.
# CIC: W' = +-1/h on the two cells; W'' = [d(u+h) - 2d(u) + d(u-h)]/h.
# TSC: W' = -2u/h^2 on the core and -+(3/2 - |u|/h)/h on the wings;
#      W'' = -2/h^2 on the core and +1/h^2 on each wing.
function _gpic_profile_mean_derivs(yj::T, h::T, mu::T, s::T, method::Symbol) where {T}
    invroot = inv(s * sqrt(T(2)))
    norm = inv(s * sqrt(2 * T(pi)))
    pdf(y) = norm * exp(-((y - mu) * (y - mu)) / (2 * s * s))
    m0(A, B) = T(0.5) * (erf((B - mu) * invroot) - erf((A - mu) * invroot))
    if method === :CIC
        dg = (m0(yj - h, yj) - m0(yj, yj + h)) / h
        ddg = (pdf(yj - h) - 2 * pdf(yj) + pdf(yj + h)) / h
        return dg, ddg
    end
    half = h / 2
    mom(A, B) = _gpic_shift_moments(_gpic_central_moments(A, B, mu, s), mu - yj)
    C = mom(yj - half, yj + half)
    Lw = mom(yj - 3half, yj - half)
    Rw = mom(yj + half, yj + 3half)
    # dg/dmu = int G W'; W2' = -2u/h^2 on the core and -+(3/2 -+ u/h)/h on the wings
    dg = -2 * C[2] / (h * h) +
         (T(1.5) * Lw[1] + Lw[2] / h) / h +
         (-T(1.5) * Rw[1] + Rw[2] / h) / h
    ddg = (-2 * m0(yj - half, yj + half) +
           m0(yj - 3half, yj - half) + m0(yj + half, yj + 3half)) / (h * h)
    return dg, ddg
end

function _gpic_coupled_profiles!(gx, m1x, m2x, gy, dgy, ddgy,
                                 x0::T, hx::T, mux::T, sigx::T,
                                 y0::T, hy::T, muy::T, sigc::T,
                                 method::Symbol) where {T}
    @inbounds for i in eachindex(gx)
        xi = x0 + (i - 1) * hx
        W0, W1, W2 = _gpic_weighted_moments(xi, hx, mux, sigx, method)
        d = mux - xi
        gx[i] = W0
        m1x[i] = W1 - d * W0
        m2x[i] = W2 - 2 * d * W1 + d * d * W0
    end
    _gpic_gaussian_profile!(gy, y0, hy, muy, sigc, method)
    @inbounds for j in eachindex(gy)
        yj = y0 + (j - 1) * hy
        dgy[j], ddgy[j] = _gpic_profile_mean_derivs(yj, hy, muy, sigc, method)
    end
    return nothing
end

# ---------------------------------------------------------------------------
# Raw transverse moments of the source slice, needed to build the drifted
# reference Gaussian at each field-slice boundary.
# ---------------------------------------------------------------------------
function _gpic_source_moments(source, coupled::Bool=true)
    T = eltype(source.x)
    n = length(source.x)
    x0 = source.x[1]; px0 = source.px[1]
    y0 = source.y[1]; py0 = source.py[1]
    sx = zero(T); spx = zero(T); sy = zero(T); spy = zero(T)
    sxx = zero(T); spxpx = zero(T); syy = zero(T); spypy = zero(T)
    sxpx = zero(T); sypy = zero(T)
    # Cross-plane sums, needed only for the coupled (rotated) subtraction —
    # gated exactly as the CUDA twin gates its 14-vs-10 device slots
    # (2026-08-05_b audit, U10-3): under the default coupling_tol = Inf the
    # coupled branch is unreachable, so accumulating these unconditionally
    # was a measured 33% overhead on this loop the GPU never paid.
    #
    # `coupled` is a RUNTIME Bool, not a Val, and that choice is load-bearing:
    # a Val parameter compiles a second specialization of this loop and of the
    # muladd tail below, and LLVM contracted the shared accumulations into FMA
    # differently in the two — mom.varx came out 1 ulp apart from identical
    # data, which surfaced as 1-ulp kick differences on ~27% of particles
    # between the gated and ungated paths. One instance means one instruction
    # sequence for the shared sums, so gating cannot move a single bit of
    # them; the per-particle branch predicts perfectly (it never changes
    # direction within a slice) and keeps ~all of the measured saving.
    sxy = zero(T); sxpy = zero(T); sypx = zero(T); spxpy = zero(T)
    @inbounds for i in 1:n
        dx = source.x[i] - x0; dpx = source.px[i] - px0
        dy = source.y[i] - y0; dpy = source.py[i] - py0
        sx += dx; spx += dpx; sy += dy; spy += dpy
        sxx += dx * dx; spxpx += dpx * dpx
        syy += dy * dy; spypy += dpy * dpy
        sxpx += dx * dpx; sypy += dy * dpy
        if coupled
            sxy += dx * dy; sxpy += dx * dpy
            sypx += dy * dpx; spxpy += dpx * dpy
        end
    end
    return _gpic_moments_from_sums(
        x0, px0, y0, py0, n, coupled,
        sx, spx, sy, spy, sxx, spxpx, syy, spypy, sxpx, sypy, sxy, sxpy, sypx, spxpy)
end

"""
    _gpic_source_sums!(v, at, source, x0, px0, y0, py0, coupled) -> v

The fourteen shifted sums of `_gpic_source_moments`, about a GIVEN origin,
into `v[at:at+13]`. Divided (step 4f), each rank sums its part of a slice
about the slice's globally-first member and the group's partials are folded;
the shifted sums are the only form in which they can be, and a shared origin
is what makes the fold the serial sum. The loop is the one above, so the two
cannot drift.
"""
function _gpic_source_sums!(v, at::Int, source, x0, px0, y0, py0, coupled::Bool)
    T = eltype(source.x)
    n = length(source.x)
    sx = zero(T); spx = zero(T); sy = zero(T); spy = zero(T)
    sxx = zero(T); spxpx = zero(T); syy = zero(T); spypy = zero(T)
    sxpx = zero(T); sypy = zero(T)
    sxy = zero(T); sxpy = zero(T); sypx = zero(T); spxpy = zero(T)
    @inbounds for i in 1:n
        dx = source.x[i] - x0; dpx = source.px[i] - px0
        dy = source.y[i] - y0; dpy = source.py[i] - py0
        sx += dx; spx += dpx; sy += dy; spy += dpy
        sxx += dx * dx; spxpx += dpx * dpx
        syy += dy * dy; spypy += dpy * dpy
        sxpx += dx * dpx; sypy += dy * dpy
        if coupled
            sxy += dx * dy; sxpy += dx * dpy
            sypx += dy * dpx; spxpy += dpx * dpy
        end
    end
    @inbounds begin
        v[at] = sx; v[at + 1] = spx; v[at + 2] = sy; v[at + 3] = spy
        v[at + 4] = sxx; v[at + 5] = spxpx; v[at + 6] = syy; v[at + 7] = spypy
        v[at + 8] = sxpx; v[at + 9] = sypy
        v[at + 10] = sxy; v[at + 11] = sxpy; v[at + 12] = sypx; v[at + 13] = spxpy
    end
    return v
end

const _GPIC_NSUMS = 14

"""
The slice's moments from its shifted sums and the origin they were shifted
about -- the tail of `_gpic_source_moments`, and the only place it lives, so
an undivided slice and a folded group compute the same expression.
"""
function _gpic_moments_from_sums(x0, px0, y0, py0, n::Integer, coupled::Bool,
                                 sx, spx, sy, spy, sxx, spxpx, syy, spypy,
                                 sxpx, sypy, sxy, sxpy, sypx, spxpy)
    T = typeof(x0)
    invn = inv(T(n))
    dmx = sx * invn; dmpx = spx * invn; dmy = sy * invn; dmpy = spy * invn
    mx = x0 + dmx; mpx = px0 + dmpx; my = y0 + dmy; mpy = py0 + dmpy
    varx = max(_shifted_second_moment(sxx, dmx, invn), zero(T))
    vary = max(_shifted_second_moment(syy, dmy, invn), zero(T))
    cxpx = _shifted_cross_moment(sxpx, dmx, dmpx, invn)
    varpx = max(_shifted_second_moment(spxpx, dmpx, invn), zero(T))
    cypy = _shifted_cross_moment(sypy, dmy, dmpy, invn)
    varpy = max(_shifted_second_moment(spypy, dmpy, invn), zero(T))
    z = zero(T)
    cxy = coupled ? _shifted_cross_moment(sxy, dmx, dmy, invn) : z
    cxpy = coupled ? _shifted_cross_moment(sxpy, dmx, dmpy, invn) : z
    cypx = coupled ? _shifted_cross_moment(sypx, dmy, dmpx, invn) : z
    cpxpy = coupled ? _shifted_cross_moment(spxpy, dmpx, dmpy, invn) : z
    return (n=n, mx=mx, mpx=mpx, varx=varx, cxpx=cxpx, varpx=varpx,
            my=my, mpy=mpy, vary=vary, cypy=cypy, varpy=varpy,
            cxy=cxy, cxpy=cxpy, cypx=cypx, cpxpy=cpxpy)
end

"""The moments of a slice whose group's shifted sums sit in `v[at:at+13]`,
shifted about `origin` (its globally-first member) and over `n` members."""
_gpic_moments_from_record(v, at::Int, origin, n::Integer, coupled::Bool) =
    @inbounds _gpic_moments_from_sums(
        origin[1], origin[2], origin[3], origin[4], n, coupled,
        v[at], v[at + 1], v[at + 2], v[at + 3], v[at + 4], v[at + 5], v[at + 6],
        v[at + 7], v[at + 8], v[at + 9], v[at + 10], v[at + 11], v[at + 12], v[at + 13])

# Full 4x4 transverse covariance of the source slice as StrongTransverseMoments,
# so the coupled analytic add-back can reuse the validated soft-Gaussian
# `_cp_covariance_kick` (rotated Bassetti-Erskine kick plus the principal-axis
# and rotation-derivative pz terms of docs/theory Section 5).
# Tolerant of moment tuples built without the cross-plane terms (the CUDA
# non-indexed and sequential routes do not compute them, and do not support the
# coupled branch); those degrade to the uncoupled covariance rather than erroring.
@inline function _gpic_coupled_moments(mom)
    T = typeof(mom.mx)
    z = zero(T)
    cxy = hasproperty(mom, :cxy) ? T(mom.cxy) : z
    cxpy = hasproperty(mom, :cxpy) ? T(mom.cxpy) : z
    cypx = hasproperty(mom, :cypx) ? T(mom.cypx) : z
    cpxpy = hasproperty(mom, :cpxpy) ? T(mom.cpxpy) : z
    return StrongTransverseMoments{T,true}(
        mom.varx, cxy, mom.vary,
        mom.cxpx, cxpy, cypx, mom.cypy,
        mom.varpx, cpxpy, mom.varpy)
end

# Transported transverse covariance (a, b, d) = (sigma_x^2, sigma_xy, sigma_y^2)
# of the source slice drifted by +s. `_transport_transverse_moments` uses the
# field-particle convention S = -s, hence the sign.
@inline function _gpic_drifted_covariance(mom, s)
    return _transport_transverse_moments(_gpic_coupled_moments(mom), -s)
end

# Correlation coefficient of the drifted slice; the coupling switch of docs
# Section 7 branches on |r_xy|.
@inline function _gpic_correlation(a, b, d)
    (a <= 0 || d <= 0) && return zero(a)
    return (b / sqrt(a)) / sqrt(d)
end

@inline function _gpic_coupled_covariance_resolved(a, b, d)
    T = promote_type(typeof(a), typeof(b), typeof(d))
    isfinite(a) && isfinite(b) && isfinite(d) &&
        a > zero(T) && d > zero(T) || return false
    rho = T(_gpic_correlation(a, b, d))
    isfinite(rho) || return false
    relative_conditional_variance = muladd(-rho, rho, one(T))
    return relative_conditional_variance > sqrt(eps(T))
end

# Analytic Gaussian longitudinal (covariance-transport) contribution, matching
# the soft-Gaussian _cp_covariance_kick pz term. `rx`, `ry` are the drift
# derivatives d(sigma^2)/ds of the source variances at this boundary; `kbb` is
# the slice-population kick scale (kbb * n_slice).
@inline function _gpic_cov_pz(Hxx, Hyy, rx, ry)
    return (Hxx * rx + Hyy * ry) / 4
end

# Gaussian centroid and RMS of the source slice drifted by longitudinal distance s.
@inline function _gpic_drifted_gaussian(mom, s)
    T = typeof(mom.mx)
    mux = mom.mx + mom.mpx * s
    muy = mom.my + mom.mpy * s
    varx = mom.varx + 2 * s * mom.cxpx + s * s * mom.varpx
    vary = mom.vary + 2 * s * mom.cypy + s * s * mom.varpy
    sigx = sqrt(max(varx, zero(T)))
    sigy = sqrt(max(vary, zero(T)))
    return mux, muy, sigx, sigy
end

@inline function _gpic_boundary(mom, s, coupled::Bool=true)
    mux, muy, sigx, sigy = _gpic_drifted_gaussian(mom, s)
    rx = 2 * (mom.cxpx + s * mom.varpx)
    ry = 2 * (mom.cypy + s * mom.varpy)
    if !coupled
        # Under the caller's gate (coupled ⇔ isfinite(coupling_tol), U10-3)
        # none of the coupled fields are ever read:
        # `_gpic_control_variate_mode` short-circuits on isfinite before
        # touching rxy or coupled_resolved, and a/lam/sigc are consumed only
        # inside the :coupled branch that gate makes unreachable. Zeros keep
        # the tuple shape stable without paying the covariance transport.
        # A runtime Bool, not a Val, for the same reason as
        # `_gpic_source_moments`: a second specialization of this function
        # contracted the drifted-variance polynomial differently and moved
        # sigx by 1 ulp between the gated and ungated paths.
        z = zero(rx)
        return (mux=mux, muy=muy, sigx=sigx, sigy=sigy, rx=rx, ry=ry,
                a=z, b=z, d=z, rxy=z, lam=z, sigc=z,
                coupled_resolved=false)
    end
    a, b, d, _, _, _ = _gpic_drifted_covariance(mom, s)
    rxy = _gpic_correlation(a, b, d)
    resolved = _gpic_coupled_covariance_resolved(a, b, d)
    lam = resolved ? b / a : zero(b)
    relative_conditional_variance =
        resolved ? max(muladd(-rxy, rxy, one(rxy)), zero(rxy)) : zero(rxy)
    sigc = resolved ? sqrt(d * relative_conditional_variance) : zero(d)
    return (mux=mux, muy=muy, sigx=sigx, sigy=sigy, rx=rx, ry=ry,
            a=a, b=b, d=d, rxy=rxy, lam=lam, sigc=sigc,
            coupled_resolved=resolved)
end

@inline function _gpic_control_variate_mode(n::Integer, coupling_tol, bL, bR)
    marginal_resolved =
        n >= 2 &&
        isfinite(bL.sigx) && isfinite(bL.sigy) &&
        isfinite(bR.sigx) && isfinite(bR.sigy) &&
        bL.sigx > 0 && bL.sigy > 0 && bR.sigx > 0 && bR.sigy > 0
    marginal_resolved || return :pic
    coupled_requested = isfinite(coupling_tol) &&
        max(abs(bL.rxy), abs(bR.rxy)) > coupling_tol
    coupled_requested || return :uncoupled
    return bL.coupled_resolved && bR.coupled_resolved ? :coupled : :pic
end

# ---------------------------------------------------------------------------
# Drifted source field solve with Gaussian subtraction: deposit the drifted
# source, subtract the erf-integrated drifted Gaussian, then run the shared
# Green-FFT Poisson solve and finite-difference field.
# ---------------------------------------------------------------------------
function _gpic_solve_drifted_field!(field::_PICFieldWorkspace, pic::PICPoissonSolver,
                                    source, drift_s, source_grid, green_fft, workspace,
                                    mux, muy, sigx, sigy, ns, neutralize,
                                    gxbuf, gybuf)
    nx, ny = pic.grid
    # The grid-side scalar type is the workspace's, not the coordinates': the
    # caller allocates the profile buffers and `workspace.charge` in
    # `promote_type(rep1, rep2, kbb1, kbb2)`, and `_gpic_gaussian_profile!`
    # requires its buffer and scalars to agree. Deriving this from
    # `eltype(source.x)` made every non-Float64 rep a MethodError -- the plain
    # PIC path survives the same beams only because its deposit helpers are
    # generically typed (audit part 7, G1).
    T = eltype(gxbuf)
    hx = T(source_grid.width) / T(nx - 1)
    hy = T(source_grid.height) / T(ny - 1)
    charge = workspace.charge
    fill!(charge, zero(T))
    _pic_deposit_drifted!(charge, pic.deposit_method, source.x, source.px, source.y,
                          source.py, T(drift_s), T(source_grid.x0), T(source_grid.y0),
                          hx, hy, nx, ny, workspace)
    _gpic_gaussian_profile!(gxbuf, T(source_grid.x0), hx, T(mux), T(sigx), pic.deposit_method)
    _gpic_gaussian_profile!(gybuf, T(source_grid.y0), hy, T(muy), T(sigy), pic.deposit_method)
    sgx = sum(gxbuf); sgy = sum(gybuf)
    qsum = zero(T)
    @inbounds for j in 1:ny, i in 1:nx
        qsum += charge[i, j]
    end
    amp = T(ns)
    if neutralize && sgx * sgy > zero(T)
        amp = qsum / (sgx * sgy)
    end
    @inbounds for j in 1:ny
        gj = amp * gybuf[j]
        for i in 1:nx
            charge[i, j] -= gxbuf[i] * gj
        end
    end
    spectral = workspace.spectral
    spectral .= charge
    workspace.fft_plan * spectral
    spectral .*= green_fft
    workspace.ifft_plan * spectral
    phi = field.phi
    @inbounds for j in 1:ny, i in 1:nx
        phi[i, j] = real(spectral[i, j])
    end
    _pic_field!(field.Ex, field.Ey, phi, hx, hy, _pic_fourth_order(pic))
    return phi, field.Ex, field.Ey
end

# Coupled variant of the drifted field solve: subtracts the tilted reference
# Gaussian using the three separable outer products of the conditional expansion
# (see _gpic_coupled_profiles!). lambda = sigma_xy/sigma_x^2 and sigc is the
# exact conditional sigma_y.
function _gpic_solve_drifted_field_coupled!(field::_PICFieldWorkspace, pic::PICPoissonSolver,
                                            source, drift_s, source_grid, green_fft, workspace,
                                            mux, muy, sigx, sigc, lambda, ns, neutralize,
                                            gxbuf, m1xbuf, m2xbuf, gybuf, dgybuf, ddgybuf)
    nx, ny = pic.grid
    # Workspace scalar type, for the same reason as _gpic_solve_drifted_field!.
    T = eltype(gxbuf)
    hx = T(source_grid.width) / T(nx - 1)
    hy = T(source_grid.height) / T(ny - 1)
    charge = workspace.charge
    fill!(charge, zero(T))
    _pic_deposit_drifted!(charge, pic.deposit_method, source.x, source.px, source.y,
                          source.py, T(drift_s), T(source_grid.x0), T(source_grid.y0),
                          hx, hy, nx, ny, workspace)
    _gpic_coupled_profiles!(gxbuf, m1xbuf, m2xbuf, gybuf, dgybuf, ddgybuf,
                            T(source_grid.x0), hx, T(mux), T(sigx),
                            T(source_grid.y0), hy, T(muy), T(sigc), pic.deposit_method)
    qsum = zero(T)
    @inbounds for j in 1:ny, i in 1:nx
        qsum += charge[i, j]
    end
    lam = T(lambda); half_lam2 = T(0.5) * lam * lam
    # total mass of the subtracted grid, for the neutralization rescale
    sg = sum(gxbuf) * sum(gybuf) + lam * sum(m1xbuf) * sum(dgybuf) +
         half_lam2 * sum(m2xbuf) * sum(ddgybuf)
    amp = (neutralize && sg != 0) ? qsum / sg : T(ns)
    @inbounds for j in 1:ny
        gj = amp * gybuf[j]; dj = amp * lam * dgybuf[j]; ddj = amp * half_lam2 * ddgybuf[j]
        for i in 1:nx
            charge[i, j] -= gxbuf[i] * gj + m1xbuf[i] * dj + m2xbuf[i] * ddj
        end
    end
    spectral = workspace.spectral
    spectral .= charge
    workspace.fft_plan * spectral
    spectral .*= green_fft
    workspace.ifft_plan * spectral
    phi = field.phi
    @inbounds for j in 1:ny, i in 1:nx
        phi[i, j] = real(spectral[i, j])
    end
    _pic_field!(field.Ex, field.Ey, phi, hx, hy, _pic_fourth_order(pic))
    return phi, field.Ex, field.Ey
end

# ---------------------------------------------------------------------------
# One directed slice-pair interaction with Gaussian subtraction. Mirrors
# _pic_interaction! and reuses its grid, Green-cache, and interpolation helpers.
# ---------------------------------------------------------------------------
function _gpic_interaction!(gsolver::GaussianPICPoissonSolver, source, param_source,
                            field, param_field, kbb, workspace::_PICCPUWorkspace,
                            green_cache, cache_key; vslot::Int=0)
    pic = gsolver.pic
    nx, ny = pic.grid
    T = promote_type(eltype(source.x), eltype(field.x), typeof(kbb))
    nsource = length(source.x)
    nfield = length(field.x)

    sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
    sR = T(0.5) * (T(param_source.center) - T(param_field.rb))

    # The coupled branch is reachable only when coupling_tol is finite
    # (`_gpic_control_variate_mode` short-circuits on isfinite before reading
    # any cross-plane quantity), so an infinite tolerance skips the four
    # cross-plane sums and the covariance transport entirely — the same gate
    # the CUDA twin applies to its 14-vs-10 device slots (U10-3). Results are
    # bit-identical either way: the gated work was provably unread, and the
    # gate is a runtime Bool so no second specialization exists to contract
    # the shared arithmetic differently.
    coupled_gate = isfinite(T(gsolver.coupling_tol))
    mom = _gpic_source_moments(source, coupled_gate)
    bL = _gpic_boundary(mom, sL, coupled_gate)
    bR = _gpic_boundary(mom, sR, coupled_gate)
    muxL, muyL, sigxL, sigyL = bL.mux, bL.muy, bL.sigx, bL.sigy
    muxR, muyR, sigxR, sigyR = bR.mux, bR.muy, bR.sigx, bR.sigy
    mode = _gpic_control_variate_mode(
        nsource, T(gsolver.coupling_tol), bL, bR)
    mode === :pic &&
        return _pic_interaction!(pic, source, param_source, field, param_field,
                                 kbb, workspace, green_cache, cache_key; vslot=vslot)
    use_coupled = mode === :coupled

    margin = T(gsolver.margin_sigma)
    # Source extent: union of drifted particle extrema and the Gaussian margin.
    source_xl = source.x[1] + source.px[1] * sL
    source_yl = source.y[1] + source.py[1] * sL
    source_xr = source.x[1] + source.px[1] * sR
    source_yr = source.y[1] + source.py[1] * sR
    source_xmin = min(source_xl, source_xr); source_xmax = max(source_xl, source_xr)
    source_ymin = min(source_yl, source_yr); source_ymax = max(source_yl, source_yr)
    @inbounds for i in 2:nsource
        xl = source.x[i] + source.px[i] * sL
        yl = source.y[i] + source.py[i] * sL
        xr = source.x[i] + source.px[i] * sR
        yr = source.y[i] + source.py[i] * sR
        source_xmin = min(source_xmin, xl, xr); source_xmax = max(source_xmax, xl, xr)
        source_ymin = min(source_ymin, yl, yr); source_ymax = max(source_ymax, yl, yr)
    end
    if margin > 0
        gxlo = min(muxL - margin * sigxL, muxR - margin * sigxR)
        gxhi = max(muxL + margin * sigxL, muxR + margin * sigxR)
        gylo = min(muyL - margin * sigyL, muyR - margin * sigyR)
        gyhi = max(muyL + margin * sigyL, muyR + margin * sigyR)
        source_xmin = min(source_xmin, gxlo); source_xmax = max(source_xmax, gxhi)
        source_ymin = min(source_ymin, gylo); source_ymax = max(source_ymax, gyhi)
    end
    # Non-finite chokepoint (N1, docs/history/todo_ledger_archive.md); see _pic_interaction!.
    all(isfinite, (source_xmin, source_xmax, source_ymin, source_ymax)) ||
        _nonfinite_coordinate_error(:source,
            (x=source.x, px=source.px, y=source.y, py=source.py);
            context=_pic_slice_context(cache_key))

    # Field particles: drift to the collision point (identical to PIC).
    field_xmin = field_xmax = field.x[1] + T(0.5) * (field.z[1] - T(param_source.center)) * field.px[1]
    field_ymin = field_ymax = field.y[1] + T(0.5) * (field.z[1] - T(param_source.center)) * field.py[1]
    @inbounds for i in 1:nfield
        s = T(0.5) * (field.z[i] - T(param_source.center))
        field.x[i] += s * field.px[i]
        field.y[i] += s * field.py[i]
        if pic.longitudinal_kick
            field.pz[i] -= T(0.25) * (field.px[i] * field.px[i] + field.py[i] * field.py[i])
        end
        field_xmin = min(field_xmin, field.x[i]); field_xmax = max(field_xmax, field.x[i])
        field_ymin = min(field_ymin, field.y[i]); field_ymax = max(field_ymax, field.y[i])
    end
    all(isfinite, (field_xmin, field_xmax, field_ymin, field_ymax)) ||
        _nonfinite_coordinate_error(:field,
            (x=field.x, px=field.px, y=field.y, py=field.py, z=field.z);
            context=_pic_slice_context(cache_key))

    source_grid0, field_grid0 = _pic_interaction_grids(
        pic, source_xmin, source_xmax, source_ymin, source_ymax,
        field_xmin, field_xmax, field_ymin, field_ymax,
    )
    source_bounds = (xmin=source_xmin, xmax=source_xmax, ymin=source_ymin, ymax=source_ymax)
    field_bounds = (xmin=field_xmin, xmax=field_xmax, ymin=field_ymin, ymax=field_ymax)
    source_grid, field_grid, green_fft = _pic_cached_green!(
        workspace, pic, T, green_cache, cache_key, source_grid0, field_grid0,
        source_bounds, field_bounds,
    )

    gxbuf = Vector{T}(undef, nx)
    gybuf = Vector{T}(undef, ny)
    # ONE assignment site for the six field planes, from an `if` EXPRESSION
    # rather than two assignments in two branches. `if` opens no scope, so the
    # branch form makes these function-scope variables assigned twice, and the
    # kick closure below captures them -- `Core.Box`, which the permanent
    # lowered-code sweep rejects. (Before extraction there was no closure here,
    # so the branch form was harmless; adding the closure is what made it a
    # defect. Third instance of the trap in this campaign.)
    planes = if use_coupled
        m1x = Vector{T}(undef, nx); m2x = Vector{T}(undef, nx)
        dgy = Vector{T}(undef, ny); ddgy = Vector{T}(undef, ny)
        pL = _gpic_solve_drifted_field_coupled!(
            workspace.left, pic, source, sL, source_grid, green_fft, workspace,
            muxL, muyL, sqrt(bL.a), bL.sigc, bL.lam, nsource, gsolver.neutralize,
            gxbuf, m1x, m2x, gybuf, dgy, ddgy)
        pR = _gpic_solve_drifted_field_coupled!(
            workspace.right, pic, source, sR, source_grid, green_fft, workspace,
            muxR, muyR, sqrt(bR.a), bR.sigc, bR.lam, nsource, gsolver.neutralize,
            gxbuf, m1x, m2x, gybuf, dgy, ddgy)
        (pL[1], pL[2], pL[3], pR[1], pR[2], pR[3])
    else
        pL = _gpic_solve_drifted_field!(
            workspace.left, pic, source, sL, source_grid, green_fft, workspace,
            muxL, muyL, sigxL, sigyL, nsource, gsolver.neutralize, gxbuf, gybuf,
        )
        pR = _gpic_solve_drifted_field!(
            workspace.right, pic, source, sR, source_grid, green_fft, workspace,
            muxR, muyR, sigxR, sigyR, nsource, gsolver.neutralize, gxbuf, gybuf,
        )
        (pL[1], pL[2], pL[3], pR[1], pR[2], pR[3])
    end
    phiL, ExL, EyL, phiR, ExR, EyR = planes

    kick_scale = T(2) * T(kbb)
    half_ns = T(0.5) * T(nsource)
    kbb_eff = kick_scale * half_ns   # slice-population kick scale = kbb * n_slice
    mpx = mom.mpx; mpy = mom.mpy
    # Drift derivatives d(sigma^2)/ds of the source variances at each boundary,
    # matching the +s deposition convention used to build the reference Gaussian.
    rxL = 2 * (mom.cxpx + sL * mom.varpx); ryL = 2 * (mom.cypy + sL * mom.varpy)
    rxR = 2 * (mom.cxpx + sR * mom.varpx); ryR = 2 * (mom.cypy + sR * mom.varpy)
    cmom = _gpic_coupled_moments(mom)
    hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
    # Boundary quantities bundled per node so the range function's signature
    # stays readable. Concrete NamedTuples of `T`, so this costs nothing.
    bndL = (mux=muxL, muy=muyL, sigx=sigxL, sigy=sigyL, rx=rxL, ry=ryL, s=sL)
    bndR = (mux=muxR, muy=muyR, sigx=sigxR, sigy=sigyR, rx=rxR, ry=ryR, s=sR)
    _pic_map_particles(nfield) do first_i, last_i
        _gpic_apply_kick_range!(
            pic, field, field_grid, phiL, ExL, EyL, phiR, ExR, EyR,
            bndL, bndR, cmom, kick_scale, half_ns, kbb_eff, mpx, mpy,
            hzi, zbias, T(param_source.center), use_coupled, T, first_i, last_i, _solver_field_tag(gsolver),
        )
    end

    s_virtual = T(0.5) * (T(param_source.center) - T(param_field.center))
    vx, vy = _pic_virtual_buffers(workspace, vslot, nsource, T)
    _pic_map_particles(nsource) do first_i, last_i
        _pic_virtual_positions_range!(vx, vy, source, s_virtual, first_i, last_i)
    end
    return vx, vy
end

"""
Apply the Gaussian-subtracted kick and the synchro-beam drift to field
particles `first_i:last_i`.

The `_pic_apply_kick_range!` twin, extracted for the same two reasons and with
the same measured character: index-local writes, so any partition reproduces
the serial result bit for bit, and — the bigger effect — the loop compiles
badly inside `_gpic_interaction!`'s long body and well as a small function
taking its operands as arguments. `_pic_interaction!` allocated 43.8 GiB per
collide at the production point before the same change and 6.1 GiB after.

`use_coupled` stays a runtime `Bool`, deliberately. As `Val` it would compile a
second specialization of the shared arithmetic and LLVM would contract its FMAs
differently, which is how the 2026-08-07 `Val` gating moved `mom.varx` by 1 ulp
between two paths that were supposed to agree exactly.
"""
function _gpic_apply_kick_range!(pic::PICPoissonSolver, field, field_grid,
                                 phiL, ExL, EyL, phiR, ExR, EyR,
                                 bndL, bndR, cmom, kick_scale, half_ns, kbb_eff,
                                 mpx, mpy, hzi, zbias, source_center,
                                 use_coupled::Bool, ::Type{T},
                                 first_i, last_i, evaluator=Val(:standard)) where {T}
    @inbounds for i in first_i:last_i
        x = field.x[i]; y = field.y[i]
        zL = clamp(-T(field.z[i]) * hzi + zbias, zero(T), one(T))
        zR = one(T) - zL
        Kx_d, Ky_d, Kz_d = _pic_interpolate_kick(
            pic, field_grid, x, y, phiL, ExL, EyL, phiR, ExR, EyR, zL, zR,
        )
        if use_coupled
            # Rotated analytic add-back. Delegating to _cp_covariance_kick reuses
            # the soft-Gaussian principal-axis kick together with its eigenvalue
            # and rotation-derivative pz terms (docs Section 5), which is exactly
            # the coupled longitudinal physics the uncoupled branch cannot form.
            zpx = zero(T); zpy = zero(T); zpz = zero(T)
            _, pxL, _, pyL, _, pzL, _ = _cp_covariance_kick(
                cmom, kbb_eff, -bndL.s, x - bndL.mux, y - bndL.muy, x, zpx, y, zpy, T(0), zpz, evaluator)
            _, pxR, _, pyR, _, pzR, _ = _cp_covariance_kick(
                cmom, kbb_eff, -bndR.s, x - bndR.mux, y - bndR.muy, x, zpx, y, zpy, T(0), zpz, evaluator)
            dpx_a = zL * pxL + zR * pxR
            dpy_a = zL * pyL + zR * pyR
            field.px[i] += kick_scale * Kx_d + dpx_a
            field.py[i] += kick_scale * Ky_d + dpy_a
            if pic.longitudinal_kick
                field.pz[i] += kick_scale * Kz_d * hzi
                field.pz[i] += zL * pzL + zR * pzR
                field.pz[i] += T(0.5) * (dpx_a * mpx + dpy_a * mpy)
            end
        else
            if pic.longitudinal_kick
                beLx, beLy, HxxL, HyyL = _gaussian_beambeam_kick_response(
                    kbb_eff, bndL.sigx, bndL.sigy, x - bndL.mux, y - bndL.muy, evaluator)
                beRx, beRy, HxxR, HyyR = _gaussian_beambeam_kick_response(
                    kbb_eff, bndR.sigx, bndR.sigy, x - bndR.mux, y - bndR.muy, evaluator)
            else
                beLx, beLy = _gaussian_force(gaussian_beambeam_kick, evaluator,
                    bndL.sigx, bndL.sigy, x - bndL.mux, y - bndL.muy)
                beRx, beRy = _gaussian_force(gaussian_beambeam_kick, evaluator,
                    bndR.sigx, bndR.sigy, x - bndR.mux, y - bndR.muy)
            end
            Kx_a = half_ns * (zL * beLx + zR * beRx)
            Ky_a = half_ns * (zL * beLy + zR * beRy)
            dpx_a = kick_scale * Kx_a
            dpy_a = kick_scale * Ky_a
            field.px[i] += kick_scale * Kx_d + dpx_a
            field.py[i] += kick_scale * Ky_d + dpy_a
            if pic.longitudinal_kick
                covL = _gpic_cov_pz(HxxL, HyyL, bndL.rx, bndL.ry)
                covR = _gpic_cov_pz(HxxR, HyyR, bndR.rx, bndR.ry)
                field.pz[i] += kick_scale * Kz_d * hzi
                field.pz[i] += zL * covL + zR * covR
                field.pz[i] += T(0.5) * (dpx_a * mpx + dpy_a * mpy)
            end
        end
        s = T(0.5) * (source_center - field.z[i])
        field.x[i] += s * field.px[i]
        field.y[i] += s * field.py[i]
        if pic.longitudinal_kick
            field.pz[i] += T(0.25) * (field.px[i] * field.px[i] + field.py[i] * field.py[i])
        end
    end
    return nothing
end

# ---------------------------------------------------------------------------
# Collide entry points. The slice loop mirrors _pic_collide! but calls the
# Gaussian-subtracted interaction; everything else (slicing, luminosity,
# green cache, workspace) is the shared PIC infrastructure.
# ---------------------------------------------------------------------------
_gpic_collide!(gsolver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam, ctx,
               workspace::_PICCPUWorkspace, green_cache) =
    _gpic_collide!(gsolver, beam1, beam2, ctx, (workspace,), green_cache)

function _gpic_collide!(gsolver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam, ctx,
                        workspaces, green_cache;
                        sliced_scratch::Base.RefValue{Any}=Ref{Any}(nothing),
                        sliced_pool_ref::Base.RefValue{Any}=Ref{Any}(nothing),
                        sliced_migration_ref::Base.RefValue{Any}=Ref{Any}(nothing))
    pic = gsolver.pic
    _validate_pic_solver(pic)
    isempty(workspaces) && throw(ArgumentError(
        "GaussianPIC CPU collide needs at least one scratch workspace; got an empty pool."))
    _require_linear_slice_interpolation(pic, "GaussianPICPoissonSolver")
    _record_gaussian_field!(gsolver, CPUThreadsBackend)
    # Reset and report the dropped-charge counter, as the plain-PIC twin does
    # (2026-08-05_b audit, U10-2). This solver shares `_PICCPUWorkspace` and
    # calls into `_pic_interaction!`, which increments `workspace.dropped[]`,
    # but never zeroed it and never reported it -- so a stale count from a
    # previous collide could persist and a real one would go unmentioned. The
    # channel is unreachable today only because the hybrid rejects every
    # non-:extrema `grid_extent`; this is the missing guardrail, not an active
    # loss, and it costs one store.
    for ws in workspaces
        ws.dropped[] = 0
    end
    slices1 = longitudinal_slices(beam1.rep, pic.slicing1)
    slices2 = longitudinal_slices(beam2.rep, pic.slicing2)
    # Both scales in the working type, the beams' (`_collide_kick_scales`, the
    # plain PIC collide's rule; lead R2-6, the owner's answer 3).
    kbb1, kbb2 = _collide_kick_scales(pic, beam1, beam2)
    klum = _pic_luminosity_scale(pic, beam1, beam2)
    # Divided (step 4f, and MISSING until the 2026-09-06 neighbour audit): rank
    # 0's verdict on every rank, because a `PredicateSchedule` is user code and
    # its answer gates COLLECTIVES here, not just arithmetic. Under a
    # multi-process policy `sliced` below is always true, so this flag is handed
    # straight into the shared slice-aligned transport, where
    # `compute_luminosity || continue` (pic_cpu_sliced.jl) sits immediately above
    # the stage-3 `_mp_isend`/`_mp_irecv!` pair and their
    # `_mp_wait_all(reqs, :wait_lum_extents)`. A rank answering `false` while its
    # coordinator answers `true` therefore skips sends the coordinator is already
    # blocked on: a deadlock, with no error. `_pic_collide!` and both spectral
    # routes broadcast for exactly this reason; this was the fourth copy of that
    # rule and the one that was never written.
    # The broadcast lives in `_luminosity_schedule_evaluated` (interface.jl)
    # since 2026-09-07 -- one source for every solver, because this was the
    # rule that got hand-copied three times and omitted the fourth.
    compute_luminosity = _pic_compute_luminosity(pic, ctx)
    T = promote_type(eltype(beam1.rep.x), eltype(beam2.rep.x), typeof(kbb1), typeof(kbb2))
    # In the collision's one numeric type, the beams' (see pic_cpu.jl).
    LT = T

    # Same schedule, fold and receipts as `_pic_collide!`; see the reasoning
    # there. gpic is the simpler case: it REJECTS `interaction_grid` as inert
    # (`_GPIC_INERT_PIC_OPTIONS`), so the `:source_slice` union mesh that keeps
    # plain PIC sequential cannot arise here, and `_pic_batchable` is consulted
    # anyway rather than assumed.
    order = _slice_collision_order(slices1, slices2)
    npairs = length(order)
    pair_pos = Dict{Tuple{Int,Int},Int}()
    sizehint!(pair_pos, npairs)
    for (p, entry) in pairs(order)
        pair_pos[(entry[2], entry[3])] = p
    end
    lum_parts = zeros(LT, npairs)
    ran = fill(false, npairs)      # Vector{Bool}, not BitVector: see _pic_collide!

    # Gather each slice once per collide instead of once per pair; only beam 2
    # needs a scratch twin. See `_pic_slice_states` and `_pic_collide_pair!`.
    state1 = _pic_slice_states(beam1.rep, slices1.indices)
    state2 = _pic_slice_states(beam2.rep, slices2.indices)
    scratch2 = _pic_slice_states(beam2.rep, slices2.indices)

    # The pool is storage, not a worker count: it only grows, so its length is
    # the high-water mark of every policy this label has run under. See
    # `_pic_collide!`.
    pool_workers = min(length(workspaces), _pic_pool_size(pic))
    # `batch_mode` read on CPU exactly as `_pic_collide!` reads it (2026-09-04):
    # the keyword is the schedule, the pool is the width.
    requested = Symbol(pic.batch_mode)
    # Divided (step 4f): the slice-aligned transport, with gpic's own record,
    # owner mesh and leaves. gpic rejects `interaction_grid`, so there is no
    # node or source-slice mesh to keep on the per-pair path.
    divided_plan1 = _divided_slice_plan(beam1.rep, slices1, _mp_nranks() > 1)
    divided_plan2 = _divided_slice_plan(beam2.rep, slices2, _mp_nranks() > 1)
    # The sliced transport migrates the particles out of the beam and back,
    # so the resident slice states this function gathered are stale the
    # moment it returns and must NOT be scattered over the kicked beams.
    sliced = _mp_multi_process_active()
    mesh_record = _pic_begin_mesh_pairs!(pic, pair_pos)
    if sliced
        _sliced_collide!(gsolver, beam1, beam2, slices1, slices2, order, npairs, pair_pos,
                         lum_parts, ran, divided_plan1, divided_plan2, workspaces,
                         green_cache, kbb1, kbb2, klum, compute_luminosity, requested,
                         sliced_scratch, sliced_pool_ref, sliced_migration_ref, T)
    elseif _pic_batching_requested(pic) && npairs > 1
        # No nesting inside the batched pair loop, except where the pair level
        # is width 1 and there is nothing to nest under; see `_pic_collide!`
        # for the measurement that decided this.
        inner_workers = pool_workers > 1 ? 1 : _cpu_worker_count()
        batches = collision_pair_batches(slices1, slices2)
        _record_execution!(:pic_pair_schedule, CPUThreadsBackend,
                           _pic_pair_schedule_receipt(
                               batch_mode=:wavefront, requested=requested,
                               pairs=npairs, batches=length(batches),
                               widest_batch=maximum(length, batches; init=0),
                               pair_workers=pool_workers,
                               inner_workers=inner_workers,
                               ranks=_mp_nranks(), exchange=:none, schedule=:none, device=false))
        Base.ScopedValues.with(_PIC_MAP_WORKER_BUDGET => inner_workers) do
        for batch in batches
            nworkers = clamp(pool_workers, 1, length(batch))
            # `chunk_ws`, NOT `ws` -- the sequential branch below assigns `ws`
            # at function scope, and sharing the name boxes it into one
            # workspace for every worker. See `_pic_collide!`.
            _run_logical_workers(nworkers) do chunk, _
                chunk_ws = workspaces[chunk]
                lo, hi = _chunk_bounds(length(batch), nworkers, chunk)
                for pos in lo:hi
                    pr = batch[pos]
                    p = pair_pos[(pr.i, pr.j)]
                    ran[p] = _gpic_collide_pair!(
                        lum_parts, p, gsolver, beam1, beam2, slices1, slices2,
                        state1, state2, scratch2,
                        pr.i, pr.j, chunk_ws, green_cache, kbb1, kbb2, klum,
                        compute_luminosity)
                end
            end
        end
        end
    else
        _record_execution!(:pic_pair_schedule, CPUThreadsBackend,
                           _pic_pair_schedule_receipt(
                               batch_mode=:sequential, requested=requested,
                               pairs=npairs, batches=0,
                               widest_batch=0, pair_workers=1,
                               inner_workers=_cpu_worker_count(),
                               ranks=_mp_nranks(), exchange=:none, schedule=:none, device=false))
        serial_ws = first(workspaces)
        for (p, entry) in pairs(order)
            ran[p] = _gpic_collide_pair!(
                lum_parts, p, gsolver, beam1, beam2, slices1, slices2,
                state1, state2, scratch2,
                entry[2], entry[3], serial_ws, green_cache, kbb1, kbb2, klum,
                compute_luminosity)
        end
    end

    _pic_finish_mesh_pairs!(mesh_record)
    luminosity = LT(NaN)
    if compute_luminosity
        luminosity = zero(LT)
        sink = _ACTIVE_PIC_LUMINOSITY_PAIR_SINK[]
        turn = ctx === nothing ? -1 : ctx.turn
        for p in 1:npairs
            @inbounds ran[p] || continue
            @inbounds luminosity += lum_parts[p]
            sink === nothing || push!(sink, (
                turn=turn, i=Int(order[p][2]), j=Int(order[p][3]),
                luminosity=Float64(lum_parts[p]),
            ))
        end
    end
    # Scatter the resident slices back into the beams, once.
    if !sliced
        _pic_store_slice_states!(beam1.rep, slices1.indices, state1)
        _pic_store_slice_states!(beam2.rep, slices2.indices, state2)
    end

    _pic_report_green_cache(green_cache)
    _pic_report_dropped(workspaces)         # U10-2, summed over the pool
    _pic_report_lattice_aspect(pic)         # the :lattice aspect warning, rank 0 (plan step 7)
    return luminosity
end

"""
One Gaussian-subtracted slice-pair collision; the `_pic_collide_pair!` twin.

Returns whether the pair ran, and writes its luminosity into `lum_parts[p]` at
the pair's position in the COLLISION order so the fold stays independent of the
schedule.
"""
function _gpic_collide_pair!(lum_parts, p::Int, gsolver::GaussianPICPoissonSolver,
                             beam1::Beam, beam2::Beam, slices1, slices2,
                             state1, state2, scratch2,
                             i::Int, j::Int, workspace::_PICCPUWorkspace,
                             green_cache, kbb1, kbb2, klum,
                             compute_luminosity::Bool)
    idx1 = slices1.indices[i]
    idx2 = slices2.indices[j]
    (isempty(idx1) || isempty(idx2)) && return false
    param1 = (weight=slices1.weight[i], lb=slices1.boundary[i],
              center=slices1.center[i], rb=slices1.boundary[i + 1])
    param2 = (weight=slices2.weight[j], lb=slices2.boundary[j],
              center=slices2.center[j], rb=slices2.boundary[j + 1])
    # Resident slices and ONE copy per pair, the `_pic_collide_pair!` treatment.
    # Direction 1 reads slice i and writes slice j, direction 2 the reverse, so
    # slice i is kicked in place and only slice j needs a copy. Neither
    # interaction writes its source, which is what makes that safe.
    coord1 = state1[i]
    coord2 = state2[j]
    field1 = coord1                                    # kicked in place
    field2 = _pic_copy_slice!(scratch2[j], coord2)
    vx1, vy1 = _gpic_interaction!(
        gsolver, coord1, param1, field2, param2, kbb2, workspace, green_cache, (i, j, 1);
        vslot=1,
    )
    vx2, vy2 = _gpic_interaction!(
        gsolver, coord2, param2, field1, param1, kbb1, workspace, green_cache, (i, j, 2);
        vslot=2,
    )
    # Slice i is already current; slice j swaps its kicked scratch in.
    @inbounds state2[j], scratch2[j] = scratch2[j], state2[j]
    if compute_luminosity
        @inbounds lum_parts[p] = _pic_luminosity(
            gsolver.pic, vx1, vy1, vx2, vy2, klum, workspace)
    end
    return true
end

function collide!(solver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam,
                  ::Type{CPUThreadsBackend})
    return collide!(solver, beam1, beam2, CPUThreadsBackend, nothing)
end

# Split on the context type rather than leaving it untyped, as pic_cpu.jl and
# spectral.jl already do. An untyped `ctx` here was ambiguous against the
# generic `collide!(::AbstractPoissonSolver, ..., ::TrackingContext)` in
# interface.jl -- this method is more specific in the solver and backend, that
# one in the context, so neither dominates. The task path dispatches through
# `_strong_strong_collide_backend!` and never reached it, so the ambiguity sat
# unexercised until a caller used the documented five-argument form directly.
function collide!(solver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam,
                  backend::Type{CPUThreadsBackend}, ctx::Nothing)
    # An untyped solver takes the beams' type. A Float32 one collides copies of Float64
    # beams (`_collide_resolved`, the owner's rule of 2026-12-24).
    _solver_in_beams_type(solver, beam1, beam2) ||
        return _collide_resolved(solver, beam1, beam2, backend, ctx)
    return _gpic_collide_fresh!(solver, beam1, beam2, ctx)
end

function collide!(solver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam,
                  backend::Type{CPUThreadsBackend}, ctx::TrackingContext)
    # An untyped solver takes the beams' type. A Float32 one collides copies of Float64
    # beams (`_collide_resolved`, the owner's rule of 2026-12-24).
    _solver_in_beams_type(solver, beam1, beam2) ||
        return _collide_resolved(solver, beam1, beam2, backend, ctx)
    return _gpic_collide_fresh!(solver, beam1, beam2, ctx)
end

function _gpic_collide_fresh!(solver::GaussianPICPoissonSolver, beam1::Beam,
                              beam2::Beam, ctx)
    T = _collide_working_type(beam1, beam2)
    nx, ny = solver.pic.grid
    workspaces = [_pic_cpu_workspace(T, nx, ny; luminosity_grid=_pic_luminosity_grid(solver.pic),
                                     luminosity_type=_pic_luminosity_type(solver.pic, T))
                  for _ in 1:_pic_pool_size(solver.pic)]
    green_cache = _pic_green_cache(solver.pic, T)
    # Both beams' shards in scope for the whole collide, as `_pic_collide!`,
    # `_spectral_collide!` and the soft-Gaussian entry all do. gpic was the one
    # divided solver whose BARE collide did not, so each of its eight shard
    # resolutions paid a hidden collective inside a per-slice function instead
    # of one resolution at the entry (2026-09-06 neighbour audit).
    # `_with_beam_shards` skips reps already in scope, so the task path through
    # `_strong_strong_collide!` keeps paying nothing.
    return _with_beam_shards(beam1.rep, beam2.rep) do
        _gpic_collide!(solver, beam1, beam2, ctx, workspaces, green_cache)
    end
end

function _strong_strong_collide!(task::StrongStrongTask, label::Symbol,
                                 solver::GaussianPICPoissonSolver,
                                 beam1::Beam, beam2::Beam, ::Type{CPUThreadsBackend},
                                 ctx::TrackingContext)
    T = _collide_working_type(beam1, beam2)
    workspaces = _pic_cpu_workspace_pool!(task.runtime_cache, label, solver.pic, T,
                                          _pic_pool_size(solver.pic))
    green_cache = _pic_green_cache!(task.runtime_cache, label, solver.pic, T)
    # The slice-aligned collide's scratch, kept across turns like the pool.
    ref(key) = get!(() -> Ref{Any}(nothing), task.runtime_cache, (key, label))::Base.RefValue{Any}
    return _gpic_collide!(solver, beam1, beam2, ctx, workspaces, green_cache;
                          sliced_scratch=ref(:cpu_pic_sliced_scratch),
                          sliced_pool_ref=ref(:cpu_pic_sliced_pool),
                          sliced_migration_ref=ref(:cpu_pic_sliced_migration))
end

_strong_strong_collide_backend!(task::StrongStrongTask, label::Symbol,
                                solver::GaussianPICPoissonSolver,
                                beam1::Beam, beam2::Beam, ::Type{CPUThreadsBackend},
                                ctx::TrackingContext) =
    _strong_strong_collide!(task, label, solver, beam1, beam2, CPUThreadsBackend, ctx)

# The CUDA path is defined in gaussian_pic_cuda.jl (only when CUDA is available).

# ---------------------------------------------------------------------------
# Gaussian-PIC on the slice-aligned layout (multi-process step 4f)
#
# gpic is PIC with a control variate: it deposits the same charge, subtracts a
# reference Gaussian fitted to the SOURCE SLICE, solves the residual on the
# same mesh with the same Green table, and adds the Gaussian's analytic kick
# back. Everything the sliced protocol already carries -- the extents, the
# grids, the partial planes, the potentials, the luminosity -- it carries
# unchanged. Three things are new, and all three are properties of the SLICE
# rather than of one rank's part of it:
#
#  * **The moments.** The reference Gaussian is fitted to the slice, so a
#    rank cannot fit it to its own particles. Each member sends the fourteen
#    SHIFTED sums of its part, about the slice's globally-first member, and
#    the coordinator folds them in group rank order -- the only form in which
#    such sums can be folded, and the reason gpic needs the origin exchange
#    at every pair where PIC needs it only under `:sigma`.
#  * **The subtraction happens on the plane's owner**, after the fold. With
#    the default `neutralize = true` the amplitude is the DEPOSITED grid's
#    total divided by the profile sums, which does not exist until the
#    group's partials have been summed; a per-rank residual is not defined.
#    So members deposit exactly what PIC deposits, and the owner subtracts.
#  * **The control-variate mode** decides both the mesh (the Gaussian's
#    margin widens the source extent) and the kick (whether the analytic
#    add-back runs at all). It is decided once, on the owner, from the folded
#    moments, and travels in the grids message so that every member of the
#    pair uses the same one.
#
# The field members need the SOURCE slice's moments for the add-back, and a
# member of the field group is not in the source group, so the moments ride
# the owner's grids message rather than the origin exchange.

_sliced_record_len(::GaussianPICPoissonSolver) = _PIC_SLICED_RECORD + _GPIC_NSUMS
_sliced_reduced_len(::GaussianPICPoissonSolver) = _PIC_SLICED_REDUCED + 2 * _GPIC_NSUMS
# 9 PIC + mode + count + 4 origin + 14 sums + the two boundary drifts
_sliced_grids_len(::GaussianPICPoissonSolver) = _PIC_SLICED_GRIDS + 22
_sliced_needs_origin(::GaussianPICPoissonSolver) = true
_sliced_pic(g::GaussianPICPoissonSolver) = g.pic

@inline _gpic_coupled_gate(g::GaussianPICPoissonSolver, ::Type{T}) where {T} =
    isfinite(T(g.coupling_tol))
@inline _gpic_sliced_sum_at(d::Int) =
    _PIC_SLICED_REDUCED + (d == 1 ? 1 : _GPIC_NSUMS + 1)
# The grids message's gpic band.
@inline _gpic_grids_mode(g) = Int(g[_PIC_SLICED_GRIDS + 1])
@inline _gpic_grids_count(g) = Int(g[_PIC_SLICED_GRIDS + 2])
@inline _gpic_grids_origin(g) = (g[_PIC_SLICED_GRIDS + 3], g[_PIC_SLICED_GRIDS + 4],
                                 g[_PIC_SLICED_GRIDS + 5], g[_PIC_SLICED_GRIDS + 6])
@inline _gpic_grids_sums_at() = _PIC_SLICED_GRIDS + 7
# The drifts of the two boundary planes, so the owner's solve knows which
# Gaussian each plane carries without being handed the slice parameters.
@inline _gpic_grids_drift(g, m::Int) = g[_PIC_SLICED_GRIDS + 20 + m]

"""
The profile buffers of one plane, from the workspace's own scratch so a
plane's subtraction allocates nothing. `green` is 2nx x 2ny and free at this
point -- the table the solve convolves with is the cached `green_fft`, not
this scratch -- so six disjoint LINEAR ranges of it serve as the profiles the
coupled subtraction needs (three of length nx, three of length ny), the first
and fourth as the uncoupled pair's. Linear ranges, not columns: the length-ny
profiles used to be `view(g, 1:ny, k)`, a slice along the FIRST dimension
whose extent is 2nx, so any legal grid with ny > 2nx (the constructor accepts
nx, ny >= 5) threw `BoundsError` on this route alone while the undivided route
ran it (2026-10-18 audit, F-41). The scratch always holds them:
3nx + 3ny <= 4 nx ny for every accepted grid.
"""
function _gpic_profile_buffers(workspace::_PICCPUWorkspace{T}, nx::Int, ny::Int,
                               ::Type{T}) where {T}
    g = workspace.green
    3nx + 3ny <= length(g) || error(
        "Gaussian-PIC profile buffers need 3nx + 3ny = $(3nx + 3ny) scratch entries; " *
        "the workspace's green table holds $(length(g))")
    return (view(g, 1:nx), view(g, (nx + 1):(2nx)), view(g, (2nx + 1):(3nx)),
            view(g, (3nx + 1):(3nx + ny)), view(g, (3nx + ny + 1):(3nx + 2ny)),
            view(g, (3nx + 2ny + 1):(3nx + 3ny)))
end
const _GPIC_MODE_CODES = (:pic, :uncoupled, :coupled)
@inline _gpic_mode_code(mode::Symbol) = findfirst(==(mode), _GPIC_MODE_CODES)

"""A member's record: PIC's, plus its part's shifted sums about the slice's
globally-first member (the origin the stage-0 exchange delivered)."""
function _pic_sliced_record(rec::Vector{T}, g::GaussianPICPoissonSolver, part,
                            param_own, param_other, origin) where {T}
    _pic_sliced_record(rec, g.pic, part, param_own, param_other, origin)
    if origin !== nothing
        x0 = T(origin[1]); px0 = T(origin[2]); y0 = T(origin[3]); py0 = T(origin[4])
    elseif !isempty(part.x)
        x0 = part.x[1]; px0 = part.px[1]; y0 = part.y[1]; py0 = part.py[1]
    else
        x0 = zero(T); px0 = zero(T); y0 = zero(T); py0 = zero(T)
    end
    _gpic_source_sums!(rec, _PIC_SLICED_RECORD + 1, part, x0, px0, y0, py0,
                       _gpic_coupled_gate(g, T))
    return rec
end

"""The coordinator's fold: PIC's, plus each direction's source group's sums
added in group rank order."""
function _pic_sliced_reduce(red::Vector{T}, g::GaussianPICPoissonSolver,
                            recs1, recs2) where {T}
    _pic_sliced_reduce(red, g.pic, recs1, recs2)
    for (recs, at) in ((recs1, _gpic_sliced_sum_at(1)), (recs2, _gpic_sliced_sum_at(2)))
        for r in recs
            @inbounds for k in 0:(_GPIC_NSUMS - 1)
                red[at + k] += r[_PIC_SLICED_RECORD + 1 + k]
            end
        end
    end
    return red
end

"""
The owner's mesh for one direction: the slice's moments from the folded
sums, the control-variate mode they imply, the Gaussian's margin unioned
into the source extent, and the mesh PIC would then build. The message
carries the mode, the count, the origin and the sums onward, so the field
members rebuild the same moments for the analytic add-back.
"""
function _sliced_owner_grids!(gmsg, g::GaussianPICPoissonSolver, ::Type{T}, red, d::Int,
                              param1, param2, workspace::_PICCPUWorkspace,
                              green_cache, cache_key) where {T}
    pic = g.pic
    # PIC's joint verdict (`_pic_sliced_pair_bad`): both directions' extents,
    # so the two owners and every member agree (F-11).
    if _pic_sliced_pair_bad(pic, T, red, param1, param2)
        gmsg[1] = one(T)
        return nothing
    end
    param_source = d == 1 ? param1 : param2
    param_field = d == 1 ? param2 : param1
    # Through the layout's own accessors (pic_cpu_sliced.jl), not slot
    # literals copied from it (2026-10-18 audit, F-43; fix batch 4b).
    ns = _pic_sliced_reduced_source_count(red, d) ÷ 2    # PIC's record carries 2 * nsource
    origin = _pic_sliced_reduced_source_origin(red, d)
    coupled_gate = _gpic_coupled_gate(g, T)
    sumat = _gpic_sliced_sum_at(d)
    sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
    sR = T(0.5) * (T(param_source.center) - T(param_field.rb))
    mode = :pic
    margin_box = nothing
    if ns > 0
        mom = _gpic_moments_from_record(red, sumat, origin, ns, coupled_gate)
        bL = _gpic_boundary(mom, sL, coupled_gate)
        bR = _gpic_boundary(mom, sR, coupled_gate)
        mode = _gpic_control_variate_mode(ns, T(g.coupling_tol), bL, bR)
        margin = T(g.margin_sigma)
        if mode !== :pic && margin > 0
            margin_box = (min(bL.mux - margin * bL.sigx, bR.mux - margin * bR.sigx),
                          max(bL.mux + margin * bL.sigx, bR.mux + margin * bR.sigx),
                          min(bL.muy - margin * bL.sigy, bR.muy - margin * bR.sigy),
                          max(bL.muy + margin * bL.sigy, bR.muy + margin * bR.sigy))
        end
    end
    # The joint verdict judged the UN-margined extents; the margin widens the
    # source extent and can make the Green table unrepresentable in `T` on this
    # owner alone (plan step 4's review, lead R2-1). Judged here without a
    # throw: the pair is flagged bad in the message every member reads
    # (`pr.bad`, pic_cpu_sliced.jl), and the named reason goes to the refusal
    # notes the agreed throw carries, so no rank waits on a peer that threw.
    if margin_box !== nothing
        mg = _pic_sliced_grids(pic, T, red, d, param_source, param_field, margin_box; check=false)
        if mg !== nothing && !_pic_green_representable(pic, T, mg[1], mg[2])
            notes = _PIC_SLICED_REFUSAL_NOTES[]
            notes === nothing || push!(notes, sprint(showerror, _pic_green_unrepresentable_error(
                pic, T, "Gaussian-PIC slice-aligned collide, direction $(d), the source extent widened by its " *
                "$(g.margin_sigma)-sigma margin", max(mg[3].xmax - mg[3].xmin, mg[4].xmax - mg[4].xmin),
                max(mg[3].ymax - mg[3].ymin, mg[4].ymax - mg[4].ymin), mg[1])))
            gmsg[1] = one(T)
            return nothing
        end
    end
    grids = _pic_sliced_grids(pic, T, red, d, param_source, param_field, margin_box)
    # The joint verdict saw this direction's extents finite (the margin only
    # widens finite extents), and the margined table was judged representable
    # above, so `nothing` here is an invariant broken.
    grids === nothing && error(
        "Gaussian-PIC sliced collide: direction $(d) of a pair the joint verdict passed has no finite mesh")
    source_grid0, field_grid0, sbnd, fbnd = grids
    source_grid, field_grid, green_fft = _pic_cached_green!(
        workspace, pic, T, green_cache, cache_key, source_grid0, field_grid0, sbnd, fbnd)
    green_fft === workspace.green_fft && (green_fft = copy(green_fft))
    _sliced_write_grids!(gmsg, source_grid, field_grid, T)
    @inbounds begin
        gmsg[_PIC_SLICED_GRIDS + 1] = T(_gpic_mode_code(mode))
        gmsg[_PIC_SLICED_GRIDS + 2] = T(ns)
        gmsg[_PIC_SLICED_GRIDS + 3] = origin[1]; gmsg[_PIC_SLICED_GRIDS + 4] = origin[2]
        gmsg[_PIC_SLICED_GRIDS + 5] = origin[3]; gmsg[_PIC_SLICED_GRIDS + 6] = origin[4]
        for k in 0:(_GPIC_NSUMS - 1)
            gmsg[_gpic_grids_sums_at() + k] = red[sumat + k]
        end
        gmsg[_PIC_SLICED_GRIDS + 21] = sL
        gmsg[_PIC_SLICED_GRIDS + 22] = sR
    end
    return (source_grid, field_grid, green_fft)
end

"""The slice's moments as the owner and every member of the pair rebuild
them, from the grids message alone."""
function _gpic_sliced_moments(gmsg, g::GaussianPICPoissonSolver, ::Type{T}) where {T}
    ns = _gpic_grids_count(gmsg)
    return _gpic_moments_from_record(gmsg, _gpic_grids_sums_at(), _gpic_grids_origin(gmsg),
                                     ns, _gpic_coupled_gate(g, T)), ns
end

"""
One plane on its owner: the group's partials folded exactly as PIC folds
them, then the reference Gaussian subtracted from the folded charge (the
amplitude reads that total, which is why this cannot happen earlier), then
the shared Green-FFT solve.
"""
function _sliced_solve_plane!(phi, g::GaussianPICPoissonSolver, partials, green_fft,
                              workspace::_PICCPUWorkspace, nx::Int, ny::Int, m::Int,
                              grids_in, ::Type{T}) where {T}
    mode = _GPIC_MODE_CODES[_gpic_grids_mode(grids_in)]
    mode === :pic && return _pic_sliced_solve_plane!(phi, partials, green_fft,
                                                     workspace, nx, ny, T)
    pic = g.pic
    mom, ns = _gpic_sliced_moments(grids_in, g, T)
    source_grid = _pic_sliced_grid_from(grids_in, 1)
    hx = T(source_grid.width) / T(nx - 1)
    hy = T(source_grid.height) / T(ny - 1)
    charge = workspace.charge
    fill!(charge, zero(T))
    interior = view(charge, 1:nx, 1:ny)
    for partial in partials          # group rank order
        interior .+= partial
    end
    # The plane's own boundary: plane 1 sits at sL, plane 2 at sR (gpic
    # rejects the quadratic interpolation, so there is no third).
    bnd = _gpic_boundary(mom, T(_gpic_grids_drift(grids_in, m)), _gpic_coupled_gate(g, T))
    gxbuf, m1xbuf, m2xbuf, gybuf, dgybuf, ddgybuf = _gpic_profile_buffers(workspace, nx, ny, T)
    qsum = zero(T)
    @inbounds for j in 1:ny, i in 1:nx
        qsum += charge[i, j]
    end
    if mode === :coupled
        _gpic_coupled_profiles!(gxbuf, m1xbuf, m2xbuf, gybuf, dgybuf, ddgybuf,
                                T(source_grid.x0), hx, T(bnd.mux), T(sqrt(bnd.a)),
                                T(source_grid.y0), hy, T(bnd.muy), T(bnd.sigc),
                                pic.deposit_method)
        lam = T(bnd.lam); half_lam2 = T(0.5) * lam * lam
        sg = sum(gxbuf) * sum(gybuf) + lam * sum(m1xbuf) * sum(dgybuf) +
             half_lam2 * sum(m2xbuf) * sum(ddgybuf)
        amp = (g.neutralize && sg != 0) ? qsum / sg : T(ns)
        @inbounds for j in 1:ny
            gj = amp * gybuf[j]; dj = amp * lam * dgybuf[j]; ddj = amp * half_lam2 * ddgybuf[j]
            for i in 1:nx
                charge[i, j] -= gxbuf[i] * gj + m1xbuf[i] * dj + m2xbuf[i] * ddj
            end
        end
    else
        _gpic_gaussian_profile!(gxbuf, T(source_grid.x0), hx, T(bnd.mux), T(bnd.sigx),
                                pic.deposit_method)
        _gpic_gaussian_profile!(gybuf, T(source_grid.y0), hy, T(bnd.muy), T(bnd.sigy),
                                pic.deposit_method)
        sgx = sum(gxbuf); sgy = sum(gybuf)
        amp = T(ns)
        if g.neutralize && sgx * sgy > zero(T)
            amp = qsum / (sgx * sgy)
        end
        @inbounds for j in 1:ny
            gj = amp * gybuf[j]
            for i in 1:nx
                charge[i, j] -= gxbuf[i] * gj
            end
        end
    end
    spectral = workspace.spectral
    spectral .= charge
    workspace.fft_plan * spectral
    spectral .*= green_fft
    workspace.ifft_plan * spectral
    @inbounds for j in 1:ny, i in 1:nx
        phi[i, j] = real(spectral[i, j])
    end
    return phi
end

"""
One direction's field work on a field part: the gradients and the drift as
PIC does them, then the kick with the reference Gaussian's analytic
contribution added back -- from the SOURCE slice's moments, which the owner's
grids message carried here.
"""
function _sliced_kick!(fields, g::GaussianPICPoissonSolver, field, potentials,
                       source_grid, field_grid, param_source, param_field, kbb,
                       workspace::_PICCPUWorkspace, grids_in, ::Type{T}) where {T}
    mode = _GPIC_MODE_CODES[_gpic_grids_mode(grids_in)]
    pic = g.pic
    mode === :pic && return _pic_sliced_kick!(fields, pic, field, potentials,
                                              source_grid, field_grid, param_source,
                                              param_field, kbb, workspace, T)
    nx, ny = pic.grid
    hx = T(source_grid.width) / T(nx - 1)
    hy = T(source_grid.height) / T(ny - 1)
    fourth = _pic_fourth_order(pic)
    for m in eachindex(fields)
        fw = fields[m]
        _pic_field!(fw.Ex, fw.Ey, potentials[m], hx, hy, fourth)
    end
    nfield = length(field.x)
    center = T(param_source.center)
    for k in 1:nfield
        @inbounds begin
            s = T(0.5) * (field.z[k] - center)
            field.x[k] += s * field.px[k]
            field.y[k] += s * field.py[k]
            if pic.longitudinal_kick
                field.pz[k] -= T(0.25) * (field.px[k] * field.px[k] + field.py[k] * field.py[k])
            end
        end
    end
    mom, ns = _gpic_sliced_moments(grids_in, g, T)
    coupled_gate = _gpic_coupled_gate(g, T)
    sL = T(_gpic_grids_drift(grids_in, 1))
    sR = T(_gpic_grids_drift(grids_in, 2))
    bL = _gpic_boundary(mom, sL, coupled_gate)
    bR = _gpic_boundary(mom, sR, coupled_gate)
    kick_scale = T(2) * T(kbb)
    half_ns = T(0.5) * T(ns)
    kbb_eff = kick_scale * half_ns
    rxL = 2 * (mom.cxpx + sL * mom.varpx); ryL = 2 * (mom.cypy + sL * mom.varpy)
    rxR = 2 * (mom.cxpx + sR * mom.varpx); ryR = 2 * (mom.cypy + sR * mom.varpy)
    cmom = _gpic_coupled_moments(mom)
    hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
    bndL = (mux=bL.mux, muy=bL.muy, sigx=bL.sigx, sigy=bL.sigy, rx=rxL, ry=ryL, s=sL)
    bndR = (mux=bR.mux, muy=bR.muy, sigx=bR.sigx, sigy=bR.sigy, rx=rxR, ry=ryR, s=sR)
    phiL = potentials[1]; phiR = potentials[2]
    L = fields[1]; R = fields[2]
    _pic_map_particles(nfield) do first_i, last_i
        _gpic_apply_kick_range!(
            pic, field, field_grid, phiL, L.Ex, L.Ey, phiR, R.Ex, R.Ey,
            bndL, bndR, cmom, kick_scale, half_ns, kbb_eff, mom.mpx, mom.mpy,
            hzi, zbias, center, mode === :coupled, T, first_i, last_i, _solver_field_tag(g))
    end
    return nothing
end

# ---------------------------------------------------------------------------
# The CUDA interaction routes of every solver: ONE source (plan step 4, owner
# decision 18 of 2026-12-05; the 2026-10-18 audit's lead U37-10). Here, after the
# last solver type is defined and outside the CUDA block, so a CPU-only machine
# sees the rule and the suite's tripwires read it.
# ---------------------------------------------------------------------------

"""
    _cuda_route(solver) -> NamedTuple

The CUDA interaction route `solver` runs, in the keys its receipts carry: for
`PICPoissonSolver` the effective flags of the `:cuda_pic_algorithm` receipt
(`_cuda_pic_route`), for `GaussianPICPoissonSolver` its schedule and whether the
wavefront is the indexed one (`_cuda_gpic_route`), for the soft-Gaussian and the
spectral solver the schedule its pair-schedule receipt records. The PIC,
Gaussian-PIC, soft-Gaussian and spectral CUDA collides branch on this function,
and the suite holds every route's receipt to it on the device. A route here is
a combination of the options that select a CUDA code path (flags and
schedules, `_cuda_route_selectors`), not every launch shape a route makes.
No method for `AbstractPoissonSolver`: a new solver without a route fails the
suite's coverage tripwire by name rather than inheriting one.
"""
function _cuda_route end

"""
    _cuda_pic_route(solver::PICPoissonSolver; detailed_timing=false) -> NamedTuple

The CUDA PIC route a flag set selects: `cuda_async` turns on the async routes
(detailed PIC timing turns it off at run time), `cuda_batch_fft` needs async,
`cuda_wavefront_fft` needs the wavefront schedule and the batched FFT, and
`cuda_indexed_wavefront` needs the wavefront FFT. `_cuda_pic_collide_on_route!` and
`_cuda_pic_collide_wavefront!` take their flags from here and record the result
as the `:cuda_pic_algorithm` receipt; until plan step 4 each spelled the chain
by hand.
"""
function _cuda_pic_route(solver::PICPoissonSolver; detailed_timing::Bool=false)
    wavefront = Symbol(solver.batch_mode) === :wavefront
    async = solver.cuda_async && !detailed_timing
    batch_fft = async && solver.cuda_batch_fft
    wavefront_fft = wavefront && batch_fft && solver.cuda_wavefront_fft
    indexed = wavefront_fft && solver.cuda_indexed_wavefront
    return (batch_mode=wavefront ? :wavefront : :sequential, cuda_async=async,
            cuda_batch_fft=batch_fft, cuda_wavefront_fft=wavefront_fft,
            cuda_indexed_wavefront=indexed)
end

"""
    _cuda_gpic_route(solver::GaussianPICPoissonSolver) -> NamedTuple

The Gaussian-PIC CUDA route: it selects on `batch_mode` and
`cuda_indexed_wavefront` only (the other three CUDA flags steer the plain PIC
routes and are refused here when not at their defaults, the `:cuda` rows of
`_GPIC_INERT_PIC_RULES`).
"""
function _cuda_gpic_route(solver::GaussianPICPoissonSolver)
    wavefront = Symbol(solver.pic.batch_mode) === :wavefront
    return (batch_mode=wavefront ? :wavefront : :sequential,
            cuda_indexed_wavefront=wavefront && solver.pic.cuda_indexed_wavefront)
end

_cuda_route(solver::PICPoissonSolver) = _cuda_pic_route(solver)
_cuda_route(solver::GaussianPICPoissonSolver) = _cuda_gpic_route(solver)
_cuda_route(solver::GaussianPoissonSolver) =
    (batch_mode=solver.batch_mode === :wavefront ? :wavefront : :sequential,)
# One schedule on the device: the 6D route walks the collision order, the
# transverse-only map is order-free (`spectral_cuda.jl`); `batch_mode` is inert.
_cuda_route(solver::SpectralPoissonSolver) =
    (batch_mode=solver.longitudinal_kick ? :sequential : :order_free,)

"""
    _cuda_route_selectors(S) -> NamedTuple

The solver options whose values choose `S`'s CUDA route, each with the values
it takes (the default first). `_cuda_interaction_routes` enumerates their
cross-product; the suite checks the list against the solver's option schema.
"""
function _cuda_route_selectors end
_cuda_route_selectors(::Type{<:PICPoissonSolver}) =
    (batch_mode=(:wavefront, :sequential), cuda_async=(true, false),
     cuda_batch_fft=(true, false), cuda_wavefront_fft=(true, false),
     cuda_indexed_wavefront=(true, false))
_cuda_route_selectors(::Type{<:GaussianPICPoissonSolver}) =
    (batch_mode=(:wavefront, :sequential), cuda_indexed_wavefront=(true, false))
_cuda_route_selectors(::Type{<:GaussianPoissonSolver}) = (batch_mode=(:wavefront, :sequential),)
_cuda_route_selectors(::Type{<:SpectralPoissonSolver}) =
    (batch_mode=(:wavefront, :sequential), longitudinal_kick=(true, false))

"""
    _cuda_interaction_routes(S) -> Tuple of (route, options)
    _cuda_interaction_routes() -> Tuple of (solver, route, options)

Every distinct CUDA interaction route of solver type `S`, each once, with the
smallest keyword set (deviations from the constructor defaults) that selects
it, the default route first. Derived by running `_cuda_route` over the
cross-product of `_cuda_route_selectors(S)`, so the routes are the ones the
CUDA collides take, not a list someone remembered. The zero-argument form walks
every solver `_solver_contract_types()` names. The suite's CUDA route testsets
read their routes here, each keeping a subset by a stated filter, where six
testsets used to re-list the subset their author remembered (U37-10); routes at
`detailed_timing = false`, the run-time diagnostic being no solver option.
"""
function _cuda_interaction_routes(::Type{S}) where {S<:AbstractPoissonSolver}
    selectors = _cuda_route_selectors(S)
    names = keys(selectors)
    defaults = map(first, values(selectors))
    best = Dict{Any,NamedTuple}()
    order = Any[]
    for combo in Iterators.product(values(selectors)...)
        options = (; (n => v for (n, v, d) in zip(names, combo, defaults) if v != d)...)
        route = _cuda_route(S(; options...))
        if !haskey(best, route)
            push!(order, route)
            best[route] = options
        elseif length(options) < length(best[route])
            best[route] = options
        end
    end
    sort!(order; by=r -> length(best[r]))    # stable: enumeration order breaks ties
    return Tuple((route=r, options=best[r]) for r in order)
end
_cuda_interaction_routes() =
    Tuple((solver=S, r...) for S in _solver_contract_types() for r in _cuda_interaction_routes(S))
