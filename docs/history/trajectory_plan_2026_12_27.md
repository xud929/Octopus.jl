# CUDA trajectories and sector momentum study plan, 2026-12-27

The owner approved two isolated experiments on 0e66dad0. Keep the
production solvers, element maps, thresholds, user interface and
historical captures intact. Preserve the paper checkout. The batch
may fast-forward main after both CPU CI 554 and a fresh four-thread
CUDA gate on the final tree pass.

## Scope of the targeted neighbour audit

Octopus tracks sliced colliding beams and computes optics from the
derivative of a tracking map. In both cases the order of floating-point
operations can affect a later measurement. Use the
[previous audit](audit_diagnostics_2026_12_27.md) as the baseline.

1. Check the 6D spectral grid path in `spectral_cuda.jl`, from indexed
   and gathered cloud-in-cell deposition through the field solve to
   successive collisions. Compare atomic, sorted and cheaper deposits,
   including clipping, zero sources and precision. Trace coordinates
   and moments at each turn through the API preservation fixture.
   Measure costs as well as repeatability. Review unit U1 covers
   charge accounting, U2 covers the trajectory measurement.
2. Check the exact sector in `lattice_magnets.jl` against the sector
   Hamiltonian and the eight-cell gradient reference. Compare a
   compensated momentum product with the shipped expression using
   the existing symplecticity rule. Include nonzero offsets, coupling,
   different substeps and high-precision controls. Unit U3 reviews
   the sector measurement.
3. The coordinator owns the probes, independent reference comparisons,
   checks across these boundaries, review of the evidence, backend
   scripts and integrated verification. Reproduce any failure on its
   own revision before proposing a fix.

This is a targeted numerical study. It excludes changes to a production
kernel, a public option or a physics criterion, a new reference tune,
Gaussian accuracy, mesh convergence, restart, general optimisation
and cluster or multi-GPU work. Keep other MPI rank counts outside
the repeatability claim.
