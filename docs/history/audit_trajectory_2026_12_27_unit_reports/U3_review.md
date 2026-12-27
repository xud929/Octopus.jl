# U3 · Review of the compensated sector experiment

I read all 191 lines of the coordinator’s `sector.jl` (SHA-256
`7922bef36678b5fb9f0e418a1134cb0a722aa4d86e51facff39148a52a44ee1a`)
and the output of the first completed CPU run. I used Python to compare
the rows with the prior study and my independent substep control.
The coordinator ran Julia for these comparisons.

## Formula and implementation

- Lines 16–50 alter only the product in the momentum departure at
  `src/elements/lattice_magnets.jl:934`. Each real component uses
  `fma(p, c, p*lo)` with the low part formed at the signed substep.
  This still rounds the low product. The experiment gives no general
  guarantee of correctly rounded multiplication.
- Lines 61–107 differentiate the compiled potential via monomials with
  the X index moving fastest, consistent with the table at
  `src/elements/lattice_magnets.jl:1067–1068,1133–1160`. The four
  transports and three kicks follow lines 2019–2029 of that file.
  The independent body rotation and drift use 256-bit arithmetic.
  The ring shares its face maps and stored potential coefficients with
  the trial, so it checks a particular split map. The artificial skew
  kick is a gradient, with strength 1/256 after each cell.
- Lines 109–142 compare the 256-bit centered derivative with the
  complex step in `src/analysis/one_turn_matrix.jl:291–298`. There is
  no RF, z is cyclic and pz is constant. The transverse block at fixed
  pz and the full map each have a meaningful symplecticity test.
  Their scaling differs (`src/analysis/symplectic_linear_algebra.jl:166–179`).
  The offset is a derivative point, with no claim of a periodic orbit.

## Measured limitations

Run `python3 -B "$U/check_sector.py" "$D"` from the repository root with
`U` the directory of this report and `D` the output directory of
`sector.jl`. The 36 production substep rows matched my independent
control. At zero skew and zero offset, all six 4D ratios for each arm
matched the earlier full and widened-product replay respectively.
This checks the ratios alone. At eight steps the shipped origin
already meets the 6D criterion (0.86709), while the 4D ratio is 1.43953.

Across 24 pairs the compensated map met all 24 limits in each dimension.
Production met 17 in 4D and 20 in 6D. Maximum absolute Jacobian entry
errors fell in 17 pairs, tied in two and rose in five. In particular,
at one step with skew and zero offset (`ring.tsv` lines 6–7), the 4D
ratio fell from 0.14780 to 0.08469 while the Jacobian error increased
from 3.49e-15 to 1.08e-14. A lower symplecticity ratio alone cannot
rank the accuracy of two maps. These observations support further
measurement and leave the production tune unavailable.

The timings on lines 145–188 include the probe’s call and accumulation
overhead. They exclude design construction. I made no GPU, Float32,
parameter-derivative, full tracking throughput or tune measurement.
