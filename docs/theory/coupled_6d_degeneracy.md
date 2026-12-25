# Degeneracy, numerical resolution and dispersion limits

**Main result.** A transverse degeneracy can leave the unique longitudinal
plane intact. A degeneracy involving that plane admits different dispersion
limits, even along paths with a positive assignment margin. Numerical
classification requires both a map error scale and the conditioning of the
spectral subspace.

The [study record](../history/audit_coupled_6d_2026_12_25.md) links the
executable evidence. See [Twiss and dispersion, section 13](twiss_dispersion.md)
for normalization and the [joint theory](coupled_6d_joint.md) for the
shared selector of the two dispersions.

## What is determined at a repeated tune

Use $R_\mu=\exp(\mu J)$ with $J_{12}=1$, $J_{21}=-1$.
For $\mathrm{diag}(R_{0.73},R_{0.73},R_{1.41})$ the repeated transverse
group can be rotated internally. Its z row vanishes. The isolated
longitudinal plane has $h=1$ and $\eta=0$. For a transverse 45° rotation
of distinct tunes the individual eigenplanes themselves are isolated.
Only the transverse labels tie. These are different tests, D16 and D15
of the identity contract.

For a normalized complex frame $U$ of a definite repeated group,
$A=[\Re U,-\Im U]$ and $G=AA^T$. The momentum shape (N11) can be written

$$
\mathcal A_\eta=\frac{\|a_z\|^2}{4}\,
A_r\left(I-\frac{a_z^Ta_z}{\|a_z\|^2}\right)A_r^T,\quad
a_z=A_{5,:},\qquad r=1{:}4 .
$$

If $a_z=0$ the shape is zero directly from (N11). Otherwise its rank
is the rank of the first five rows of $A$ minus one. For a doublet
$A$ has rank four, and deleting the last row removes at most one rank.
The possible nonzero ranks for the full four-component $\eta$ are
therefore two and three. Rank three gives a surface and rank two gives
a filled ellipse. An interval can arise after scalar projection.
At a triple degeneracy $A$ has rank six and the first five rows have
rank five. The image of the unit sphere in five real dimensions fills
the rank-four ellipsoid.

The D17 checks take 24 random lines per group and compare the set to
bounds from the Hermitian scalar readout, to absolute tolerance $10^{-12}$.
For the identity triple $\mathcal A_\eta=I/4$. Set $u_z=t$ real and
$\Im u_r=-\sqrt{1-t^2}d$ for a unit direction $d$, with each complex
canonical pair proportional to $(1,-i)$. Then
$\eta=t\sqrt{1-t^2}d$. For any radius $0\le r_0\le1/2$ take
$t^2=(1+\sqrt{1-4r_0^2})/2$. The
[20 radial checks](../../validation/reference/coupled_6d/triple.tsv)
span the center, three interior radii and the boundary along each axis.

The indefinite control (N15) uses opposite phases $+0.73$ and $-0.73$
in x and z. The normalized eigenvector
$i\sinh t(e_x+i e_{p_x})+\cosh t(e_z-i e_{p_z})$ gives
$\eta_x=-\sinh t\cosh t$ and $h=\cosh^2t$. Varying the plane leaves
the orthogonal map fixed. D5 checks $t=0,1,2,4$ including the eigenvalue
and normalization. Unbounded growth follows from the formula. A different
failure occurs at $h=0$ on an isolated mode. D6 retains the selected mode
and reports the missing graph.

## Two paths with one endpoint

Let $W_\theta=Q_{13}(\theta)$ in the [assignment convention](coupled_6d_assignment.md).
For $\theta=\pm0.3$ take

$$
M_\theta(g)=W_\theta\,\mathrm{diag}(R_{0.73+g},R_{1.41},R_{0.73}) W_\theta^T .
$$

At $g=0$ the two equal rotations commute with $W_\theta$. The endpoint
is identical. For $g>0$ the selected z-like mode has
$h=\cos^2\theta$, $\eta_{p_x}=-\sin\theta\cos\theta$.
The z margin is $\cos(2\theta)$ and the gap to the x–z exchange is
$2\cos(2\theta)$. Both remain positive as $g$ decreases.
At $g=10^{-8}$ the [two measured paths](../../validation/reference/coupled_6d/paths.tsv)
were each $1.414214\,10^{-8}$ from the common endpoint in Frobenius norm.
Their $\eta_{p_x}$ were $\pm0.2823212383$, with global gaps 1.65067123.
The analytic limit is $\pm0.2823212367$. The numerical check budgets
$10^{-12}/g$ absolute error for the inverse-gap sensitivity. No endpoint
rule can recover both limits.

## Measuring the classification boundary

For a definite doublet with eigenvalue distance $g$ the resolution
diagnostic is $q=\min(2,2\kappa_{\rm frame}\rho_{M1}/g)$.
The default chord is $10^{-3}$. Within an unresolved group the numerical
`:exact_set` test is $g\le10\rho_{M1}$. A larger gap there gives
`:orientation_envelope`. The first test asks if the individual planes can
be separated reliably. The second decides how to interpret their set.
Numerical coincidence cannot prove a mathematical equality.

The [1,080 cases](../../validation/reference/coupled_6d/thresholds.tsv)
use $W=\mathrm{diag}(a,1/a,1,1,1,1) Q_{13}(0.3)$ with $a=1,4,16$.
Use the phases above with zero splitting and $\{1,2,5\}10^e$,
$e=-16,\ldots,-4$, three uncertainties in caller coordinates and three
scalings (none, automatic and reciprocal compensation). Each row records
the measured gap, actual $\rho_{M1}$, selected frame condition and verdict.
The table gives **first sampled** phase splittings in radians per turn.
Dashes mean the grid ended before resolution.

| Stretch | Scaling | Declared error | First envelope | First resolution |
|---:|---|---:|---:|---:|
| 1 | none | 0 | 2e−14 | 1e−11 |
| 4 | none | 0 | 2e−13 | 5e−10 |
| 16 | none | 0 | 5e−12 | 2e−7 |
| 16 | automatic | 0 | 2e−14 | 1e−11 |
| 1 | none | 1e−12 | 2e−11 | 5e−9 |
| 16 | none | 1e−12 | 2e−11 | 1e−6 |
| 16 | automatic | 1e−12 | 5e−9 | 1e−6 |
| 16 | automatic | 1e−9 | 5e−6 | — |

There were 505 numerical exact sets, 235 envelopes and 340 resolved
cases. At zero declared uncertainty the unscaled repeated frame condition
grew from 2 to 256.004. Automatic scaling reduced it to 2.0124 or less.
Scaling can also amplify declared uncertainty by
$\max_{ij} C_{ii}/C_{jj}$, which accounts for the contrasting trends.
The provisional multiplier 10 remains unchanged. These grids establish
behavior on the manufactured family only. They do not calibrate an
optimal classification policy for an arbitrary lattice.

A nearby pair can make either singleton's condition estimate unavailable
when paired with a distant spectator. A capped chord from this cause
cannot rank the spectator against the identifiable close doublet.
In such a round Octopus first merges the smallest gap among candidates
over the threshold and recomputes. The [crossing control](coupled_6d_continuation.md)
measures the spectator separately.

Reproduce with `julia --project=. validation/twiss_coupled_study.jl` and
`julia --project=. validation/twiss_dispersion_identities.jl`.

## Small longitudinal phase advances

For a stable symplectic block with entries $a,b,c,d$ in row order,
$C=(a+d)/2=\cos\mu$. The identity $ad-bc=1$ yields

$$
\sin^2\mu=1-C^2=-bc-((a-d)/2)^2 .
$$

Use the second form for the longitudinal block when it is positive
and $|bc|+((a-d)/2)^2<C^2$. This avoids subtracting two near-unit
numbers in the small-phase regime. Use the sign of $b$ for the sine
and keep the existing trace guard. For the unit rotation at
$10^{-6}$ rad the trace-only calculation gave
$\beta=0.9999555526721858$ instead of 1. The suite checks both signs
and a phase close to $\pi$ to absolute tolerance $10^{-12}$.
