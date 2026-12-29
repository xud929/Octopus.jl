# U1 — Gaussian potential and field paths

Read-only unit, reporting leads on the first candidate. The coordinator
verifies each lead in the [audit](../audit_gaussian_standard_2026_12_29.md).
Source numbers refer to the candidate before the subsequent fixes.

Read `src/elements/gaussian_quadrature.jl:1–245`,
`src/elements/strong_beam.jl:1660–2284,3054–3071` and
`src/track/strong_beam_track.jl:754–992` line by line. Compared the changes
with the opening archive, theory sections 2, 12 and 13, and
`gaussian_ref.jl:18–45`. The candidate quadrature file had SHA-256
`74c312522326e6005425d1011e9fc538f44513f93698b5dbcebcc3e343467ebe`.

### LEAD U1-1 [Minor, confidence high] src/elements/gaussian_quadrature.jl:194
Claim: The scaled tail can return a zero force for finite inputs at extreme coordinate scales.

Mechanism: The two squares in `q` are divided by `v` separately. At
`s1=1.01e153`, `s2=1e153`, `x=y=1e154`, this gives `q=99.005` and
`η=0.00995`. The unscaled sum in the complex reciprocal overflows for both
poles. A binary64 Python replay gave both reciprocals zero. The independent
log-coordinate sum gave `(9.99899469714487e-155, 1.0001004696840347e-154)`.
This is outside the measured machine regimes.

Repro: In the candidate project run
`julia --project=. -e 'using Octopus; f(s)=gaussian_beambeam_kick(1.01s,s,10s,10s); @show f(1e153) f(1.) ./ 1e153'`.
Expect the first pair to vanish and the second to retain the nonzero field.

## Checks with no lead

The odd moment in lines 174–188 reproduces the force difference and rotation
sign. In lines 191–214 the scaled remainder follows from
`z=a*z2+D*x/s1²`, with `imag(r)` giving the rotation and the trace fixing
the second response. The two chain corrections in lines 236–244 include
the radial `-q*c` term in both responses. Lines 95–135 retain nonintersecting
child overlaps and both weight derivatives. CPU and CUDA coupled and
uncoupled paths select the same formulas, including the equal-width
rotation limit.

The unit also replayed arithmetic in Python using rounded Legendre nodes
and a 2,801-point log sum. The production checks, device IR, AD, launch
costs, runtime receipts and gate remained with the coordinator.
