# Near-Round Bassetti-Erskine Evaluation and Switch Estimate

This note derives an accuracy-based transition between the elliptical
Bassetti-Erskine field and its round-beam limit. It applies to the analytic
Gaussian field used by weak-strong tracking, the soft-Gaussian strong-strong
solver, and the analytic add-back in the Gaussian-subtracted PIC solver.

The note distinguishes three questions that a single hard-coded number cannot
answer by itself:

1. How much physical ellipticity is discarded by using the round formula?
2. How ill-conditioned is the elliptical formula near equal beam sizes?
3. What continuity is required of the transverse force, Hessian, and
   longitudinal kick?

The procedure derived here is implemented in
`src/elements/strong_beam.jl` and its CUDA counterpart in
`src/track/strong_beam_track.jl`. Section 13 gives the current Float64 standard method. Float32 and the BigFloat reference retain the following ingredients. [Section 12](#12-optional-quadrature-with-smooth-panel-refinement) derives the optional quadrature rule.

- the invariant variance anisotropy $\eta$;
- a third-order near-round potential expansion;
- a precision-scaled overlap interval;
- a quintic potential-level blend with the longitudinal chain term; and
- a separate error-balanced near-axis expansion for the elliptical evaluator.

The former fixed `ROUND_BEAM_THRESHOLD = 1e-10` comparison has been removed.
Section 10 records the reproducible numerical validation performed after the
implementation.

Related notes:

- [Synchro-Beam Longitudinal Kick](beam_beam_longitudinal_kick.md) derives the
  covariance-dependent longitudinal kick and explains why the Hessian must be
  consistent with the transverse field.
- [Gaussian-Subtracted PIC Poisson Solver](gaussian_subtracted_pic_solver.md)
  states the Bassetti-Erskine convention used throughout the code.

## 1. Covariance and anisotropy conventions

Work in the principal axes of the transverse source covariance. Let its
eigenvalues be

$$
    \lambda_1=\sigma_1^2,
    \qquad
    \lambda_2=\sigma_2^2,
    \qquad
    \lambda_1\geq\lambda_2>0.
$$

Define the mean variance and invariant variance anisotropy

$$
    s^2=\frac{\lambda_1+\lambda_2}{2},
    \qquad
    \eta
      =\frac{\lambda_1-\lambda_2}{\lambda_1+\lambda_2}.
$$

Thus

$$
    \lambda_1=s^2(1+\eta),
    \qquad
    \lambda_2=s^2(1-\eta),
    \qquad
    0\leq\eta<1.
$$

The size-based quantity used by the former uncoupled implementation was

$$
    \delta_\sigma
      =\frac{\sigma_1-\sigma_2}{\sigma_1+\sigma_2}.
$$

The two measures are related exactly:

$$
    \eta=\frac{2\delta_\sigma}{1+\delta_\sigma^2},
    \qquad
    \delta_\sigma
      =\frac{\eta}{1+\sqrt{1-\eta^2}}.
$$

Near a round beam,

$$
    \eta=2\delta_\sigma+O(\delta_\sigma^3).
$$

The covariance definition $\eta$ is preferable because it is invariant under a
rotation of the transverse coordinates and applies unchanged to a coupled
covariance. For

$$
    A=
    \begin{pmatrix}a&b\\b&d\end{pmatrix},
$$

it is

$$
    \eta
      =
      \frac{\sqrt{(a-d)^2+4b^2}}{a+d}.
$$

The former code used $\delta_\sigma$ in the uncoupled field evaluator but
$\eta$ in the coupled-covariance branch. The implementation now uses $\eta$ in
both paths, so rotation and coupling do not change the transition criterion.

## 2. Exact integral on a fixed interval

Let $(x,y)$ denote coordinates in the covariance principal frame and define

$$
    X=\frac{x}{s},
    \qquad
    Y=\frac{y}{s},
    \qquad
    q=\frac{X^2+Y^2}{2},
    \qquad
    d_r=\frac{X^2-Y^2}{2}.
$$

The subscript on $d_r$ distinguishes this radial-angular variable from a
covariance entry.

Starting from the Gaussian-potential integral in
[Synchro-Beam Longitudinal Kick](beam_beam_longitudinal_kick.md), substitute

$$
    z=\frac{s^2}{s^2+t}.
$$

The semi-infinite interval $t\in[0,\infty)$ becomes $z\in[0,1]$. The two force
components are

$$
\begin{aligned}
    K_x
      ={}&\frac{x}{s^2}
      \int_0^1
      \frac{
        \exp\!\left[
          -\frac z2
          \left(
            \frac{X^2}{1+\eta z}
            +
            \frac{Y^2}{1-\eta z}
          \right)
        \right]
      }{
        (1+\eta z)^{3/2}(1-\eta z)^{1/2}
      }
      \,dz,\\
    K_y
      ={}&\frac{y}{s^2}
      \int_0^1
      \frac{
        \exp\!\left[
          -\frac z2
          \left(
            \frac{X^2}{1+\eta z}
            +
            \frac{Y^2}{1-\eta z}
          \right)
        \right]
      }{
        (1+\eta z)^{1/2}(1-\eta z)^{3/2}
      }
      \,dz.
\end{aligned}
$$

This representation is smooth at $\eta=0$ and is suitable for a high-precision
reference calculation. At $\eta=0$,

$$
    K_x=\frac{x}{s^2}M_0(q),
    \qquad
    K_y=\frac{y}{s^2}M_0(q),
$$

where

$$
    M_n(q)
      =\int_0^1 z^n e^{-qz}\,dz,
    \qquad
    M_0(q)=\frac{1-e^{-q}}{q}.
$$

This is the round field

$$
    \mathbf K_{\mathrm{round}}
      =
      \frac{2(1-e^{-r^2/(2s^2)})}{r^2}
      \begin{pmatrix}x\\y\end{pmatrix}.
$$

For numerical reference work, the moments can be evaluated from their
small-$q$ series

$$
    M_n(q)
      =
      \sum_{k=0}^{\infty}
      \frac{(-q)^k}{k!(n+k+1)}
$$

or, away from zero, by

$$
    M_n(q)
      =
      \frac{nM_{n-1}(q)-e^{-q}}{q}.
$$

The recurrence should not be used at small $q$ because its numerator then
subtracts nearly equal quantities.

## 3. Near-round expansion

Introduce

$$
    s_x=-1,
    \qquad
    s_y=+1.
$$

Expanding the logarithm of each force integrand through third order gives

$$
    I_j(z;\eta)
      =
      e^{-qz}
      \left[
        1+\eta A_{1,j}(z)
        +\eta^2 A_{2,j}(z)
        +\eta^3 A_{3,j}(z)
        +O(\eta^4)
      \right].
$$

After collecting powers of $z$, write

$$
    K_j
      =
      \frac{r_j}{s^2}
      \left[
        C_0+\eta C_{1,j}+\eta^2 C_{2,j}
        +\eta^3 C_{3,j}+O(\eta^4)
      \right],
$$

where $r_x=x$, $r_y=y$, and

$$
    C_0=M_0,
$$

$$
    C_{1,j}
      =
      d_rM_2+s_jM_1,
$$

$$
    C_{2,j}
      =
      \frac32M_2
      +(s_jd_r-q)M_3
      +\frac{d_r^2}{2}M_4,
$$

and

$$
\begin{aligned}
    C_{3,j}
      ={}&
      \frac{3s_j}{2}M_3
      +\left(\frac{5d_r}{2}-s_jq\right)M_4\\
      &+\left(-d_rq+\frac{s_jd_r^2}{2}\right)M_5
      +\frac{d_r^3}{6}M_6.
\end{aligned}
$$

These coefficients follow directly from the fixed-interval integral; no
Faddeeva subtraction appears. They can be evaluated with real arithmetic and
are regular on the axis.

At $q=0$, where $M_n(0)=1/(n+1)$ and $d_r=0$,

$$
\begin{aligned}
    C_{1,x}&=-\frac12,
    &C_{1,y}&=+\frac12,\\
    C_{2,x}&=\frac12,
    &C_{2,y}&=\frac12,\\
    C_{3,x}&=-\frac38,
    &C_{3,y}&=+\frac38.
\end{aligned}
$$

The same result follows from the exact linear field at the origin:

$$
    \lim_{x\to0}\frac{K_x}{x}
      =
      \frac{2}{\sigma_1(\sigma_1+\sigma_2)},
    \qquad
    \lim_{y\to0}\frac{K_y}{y}
      =
      \frac{2}{\sigma_2(\sigma_1+\sigma_2)}.
$$

The origin is consequently an important validation point. A scan of the
analytic coefficients over $0\leq q\leq100$ and
$0\leq\theta\leq\pi/2$, with
$X=\sqrt{2q}\cos\theta$ and $Y=\sqrt{2q}\sin\theta$, gives maximum
relative force-vector coefficients. Specifically, define

$$
    R_n(q,\theta)
      =
      \frac{
        \sqrt{
          X^2C_{n,x}^2+Y^2C_{n,y}^2
        }
      }{
        \sqrt{X^2+Y^2}\,C_0
      }.
$$

The scan gives

$$
    \max R_1=\frac12,
    \qquad
    \max R_2=\frac12,
    \qquad
    \max R_3=\frac38,
$$

all attained in the $q\to0$ limit. The first bound can also be shown directly.
The identity

$$
    qM_2=2M_1-e^{-q}
$$

reduces the angular maximization to $M_1/M_0$, and the decreasing weight
$e^{-qz}$ implies $M_1/M_0\leq1/2$.

The second- and third-order maxima above are numerical calibration of the
analytic coefficients, not yet formal interval bounds. A conservative
implementation can replace $3/8$ by one until an interval proof or validated
high-precision sweep is part of the test suite.

### 3.1 Potential expansion and covariance response

The six-dimensional map requires more than the transverse force. It requires
the derivative of the same approximate potential with respect to the
transported covariance. Let $v=s^2$. With a covariance-independent gauge, the
near-round potential can be written

$$
    U_{\mathrm{series}}
      =
      U_0+\eta U_1+\eta^2U_2+\eta^3U_3,
$$

where

$$
    U_0=-\operatorname{Ein}(q)-\log v+C,
    \qquad
    \operatorname{Ein}(q)
      =
      \int_0^q\frac{1-e^{-t}}{t}\,dt,
$$

and

$$
\begin{aligned}
    U_1={}&d_rM_1,\\
    U_2={}&\frac12M_1-qM_2+\frac{d_r^2}{2}M_3,\\
    U_3={}&\frac{3d_r}{2}M_3-d_rqM_4+\frac{d_r^3}{6}M_5.
\end{aligned}
$$

Taking $-\nabla U_{\mathrm{series}}$ gives the force coefficients
$C_0$ through $C_3$ above. For the covariance derivative, define

$$
    V_n=v\frac{\partial U_n}{\partial v}
$$

at fixed $(x,y,\eta)$. The implemented coefficients are

$$
\begin{aligned}
    V_1={}&d_r(qM_2-M_1),\\
    V_2={}&
      \frac{3q}{2}M_2-(q^2+d_r^2)M_3
      +\frac{qd_r^2}{2}M_4,\\
    V_3={}&
      -\frac{3d_r}{2}M_3+\frac{7d_rq}{2}M_4\\
      &-\left(d_rq^2+\frac{d_r^3}{2}\right)M_5
      +\frac{d_r^3q}{6}M_6.
\end{aligned}
$$

Thus

$$
    vU_v
      =
      -e^{-q}+\eta V_1+\eta^2V_2+\eta^3V_3,
$$

$$
    U_\eta=U_1+2\eta U_2+3\eta^2U_3.
$$

Because

$$
    \frac{\partial\eta}{\partial\lambda_1}
      =
      \frac{1-\eta}{2v},
    \qquad
    \frac{\partial\eta}{\partial\lambda_2}
      =
      -\frac{1+\eta}{2v},
$$

the two principal covariance responses used by the longitudinal kick are

$$
\boxed{
\begin{aligned}
    \mathcal H_1
      &=2\frac{\partial U_{\mathrm{series}}}{\partial\lambda_1}
       =U_v+\frac{1-\eta}{v}U_\eta,\\
    \mathcal H_2
      &=2\frac{\partial U_{\mathrm{series}}}{\partial\lambda_2}
       =U_v-\frac{1+\eta}{v}U_\eta.
\end{aligned}
}
$$

For the exact Gaussian potential, $\mathcal H_i$ equals the corresponding
spatial potential Hessian component by the Gaussian heat identity. For the
truncated potential, it is important to evaluate the displayed covariance
derivative directly. Substituting an independently truncated spatial Hessian
would not, in general, be the derivative of the same approximate potential.

This is why the implementation retains $U_3$ even though the original switch
estimate was described as a second-order force expansion. Differentiating with
respect to covariance lowers the usable series order by one: retaining only
$U_0,U_1,U_2$ leaves a general $O(\eta^2)$ covariance-response error.
Retaining $U_3$ makes the first omitted response term $O(\eta^3)$ and preserves
the potential basis of the six-dimensional map.

## 4. Error of the former round replacement

The former uncoupled round branch used

$$
    \bar\sigma=\frac{\sigma_1+\sigma_2}{2}.
$$

At the origin its linear gradient is $1/\bar\sigma^2$. Comparing it with the
exact elliptical gradients gives

$$
    \frac{K_{x,\mathrm{round}}/x}{K_{x,\mathrm{exact}}/x}
      =1+\delta_\sigma,
    \qquad
    \frac{K_{y,\mathrm{round}}/y}{K_{y,\mathrm{exact}}/y}
      =1-\delta_\sigma.
$$

Therefore the round replacement has an exact relative core-gradient error

$$
    E_{\mathrm{round,core}}=\delta_\sigma.
$$

The same statement applies to the on-axis transverse Hessian because the
Hessian there is the linear force gradient. Thus a hard switch at
$\delta_\sigma=\tau$ has an exact-arithmetic mismatch of order $\tau$ in the
most sensitive core quantity.

For the former value $\tau=10^{-10}$, the model-side force mismatch was only
about $10^{-10}$. The branch itself therefore does not create a large
value discontinuity in exact arithmetic. It does, however, discard the
first derivative with respect to beam anisotropy on the round side, so it is
not a continuously differentiable representation of a changing covariance.

## 5. Conditioning of the elliptical formula

The Bassetti-Erskine representation contains

$$
    \Delta_\lambda
      =
      \lambda_1-\lambda_2
      =
      2s^2\eta
$$

inside both a square root and the Faddeeva arguments. Forming the difference of
two nearly equal variances introduces the first-order condition estimate

$$
    \frac{|\delta\Delta_\lambda|}{|\Delta_\lambda|}
      \sim
      C_\Delta\frac{\varepsilon_T}{|\eta|},
$$

where $\varepsilon_T$ is machine epsilon for the arithmetic type and
$C_\Delta$ includes the preceding covariance/eigenvalue operations. The
resulting field/Hessian error has the model

$$
    E_{\mathrm{BE},\eta}
      \sim
      C_{\mathrm{BE}}\frac{\varepsilon_T}{|\eta|}
      \simeq
      C_{\mathrm{BE}}
      \frac{\varepsilon_T}{2\delta_\sigma}.
$$

$C_{\mathrm{BE}}$ is not a universal mathematical constant. It depends on:

- how the covariance eigenvalues are formed;
- the Faddeeva implementation;
- Float32 versus Float64 arithmetic;
- CPU versus CUDA evaluation; and
- whether force, Hessian, or longitudinal-kick error is measured.

It must be calibrated against the fixed-interval reference of Section 2.

### 5.1 Separate near-axis cancellation

There is a second conditioning variable. At fixed nonzero $\eta$, the two
Faddeeva terms both approach one as the field point approaches the origin,
while their difference is proportional to the radius. A local estimate is

$$
    E_{\mathrm{BE},r}
      \sim
      C_r
      \frac{\varepsilon_T}{R\sqrt{|\eta|}},
    \qquad
    R=\frac{\sqrt{x^2+y^2}}{s},
$$

for pointwise relative force error. No threshold depending only on $\eta$ can
provide uniform pointwise relative accuracy as $R\to0$, because the exact
force itself vanishes there.

This does not mean the absolute error diverges. In units of the natural field
scale $1/s$, the corresponding estimate is

$$
    s\,|\delta\mathbf K|
      \sim
      C_r\frac{\varepsilon_T}{\sqrt{|\eta|}}.
$$

Nevertheless, accurate core focusing and Hessians require a separate
near-axis series or a unified near-round expansion. Adjusting only the
aspect-ratio threshold cannot cure every cancellation in the raw
Bassetti-Erskine expression.

### 5.2 Implemented near-axis evaluator

The production elliptical evaluator now uses a fifth-degree radial expansion
when the Faddeeva subtraction is less accurate. Define

$$
    G_x
      =
      \int_0^\infty
      \frac{dt}{
        (\lambda_1+t)^{3/2}(\lambda_2+t)^{1/2}
      }
      =
      \frac{2}{\sigma_1(\sigma_1+\sigma_2)}
$$

and

$$
    J^{(x)}_{mn}
      =
      \int_0^\infty
      \frac{dt}{
        (\lambda_1+t)^{3/2+m}
        (\lambda_2+t)^{1/2+n}
      }.
$$

All required coefficients are rational functions of $\sigma_1,\sigma_2$ and
are generated by

$$
    J^{(x)}_{mn}
      =
      \frac{
        (-1)^{m+n}
        \partial_{\lambda_1}^m
        \partial_{\lambda_2}^nG_x
      }{
        (3/2)_m(1/2)_n
      }.
$$

Expanding the Gaussian factor gives

$$
\begin{aligned}
    K_x
      =x\bigg[
        &G_x-\frac{x^2}{2}J^{(x)}_{10}
             -\frac{y^2}{2}J^{(x)}_{01}\\
        &+\frac{x^4}{8}J^{(x)}_{20}
             +\frac{x^2y^2}{4}J^{(x)}_{11}
             +\frac{y^4}{8}J^{(x)}_{02}
      \bigg]
      +O(\rho^7/s),
\end{aligned}
$$

where

$$
    \rho^2
      =
      \frac{x^2}{\sigma_1^2}
      +
      \frac{y^2}{\sigma_2^2}.
$$

$K_y$ follows by exchanging
$(x,\sigma_1)\leftrightarrow(y,\sigma_2)$. The principal response components
are differentiated from this same polynomial.

The force has $O(\rho^6)$ relative truncation error, while the raw Faddeeva
difference has the estimate
$O(\varepsilon_T/(\rho\sqrt{\eta}))$. Balancing them gives the implemented
test

$$
\boxed{
    \rho^7
      \leq
      \frac{\varepsilon_T}{\sqrt{\eta}}.
}
$$

This is a separate representation switch, independent of the near-round
blend. It restores the exact flat-beam core gradients in Section 3 and avoids
the several-parts-per-million core-gradient loss observed from raw Faddeeva
subtraction near the Float64 anisotropy boundary.

### 5.3 The residual between the two representations

The switch balances the series' truncation against the difference's
cancellation at one radius; it does not make the difference accurate above
that radius. Measured on 2026-12-13 (unit W of the rounding simplification
batch's fourth session; `docs/history/simplification_batch_s4_2026_12_13_evidence/W/out/wide_beam_digits.out`,
`v = 1`, 24 angles per radius, the Float64 kick against the 256-bit
Bassetti-Erskine kick on the same inputs): the difference's first term
$|A\,w(z_1)|$ exceeds the kick by about $2/(R\sqrt{\eta})$ (4709 at
$R=0.004$, $\eta=0.01$; 19.5 at $R=0.12$, $\eta=0.8$), and that factor
multiplies the Float64 $w$'s own error and the rounding of $A$, $B$ and the
arguments. $K_y$, built from $\operatorname{Re}w$ whose $O(1)$ part cancels in
the difference, is the worse component. In Float64 the radial series takes
over only at $\rho\lesssim(\varepsilon/\sqrt{\eta})^{1/7}\approx0.006$ to
$0.008$; in Float32 at $\rho\lesssim0.1$, which is why a Float32 kick reads
within its rounding on the beams below.

Until 2026-12-13 the Float64 $w$ evaluated Weideman's form near the origin,
4 to 6 eps of $|w|$ there, and most of the error the reader saw was that
error amplified. The reader's default beam (100 by 80 um) on a strong beam of
1 mm ($R\le0.13$), kick parameter $10^{-4}$ (the kick sets the momenta's
scale), read 3.0 to 31.9 times the exact bound $C_A\max(\mathrm{env}_X,1)$
from $\eta=0.8$ to $0.01$ (2382 ulps of $p_y$'s scale at $\eta=0.01$), and
with $w$ correctly rounded 0.49 to 4.1 (the third review pass of the
batch's fourth session, lead RV3-1; pointwise, a correctly rounded $w$
divides the kick's error by 3 to 10). Since then the Float64 $w$ evaluates
its Maclaurin series at $|z|<1$, within its rounding near the origin
(`faddeeva_w_upper_reim`), and the same beam reads as with $w$ correctly
rounded (`W/out/read_series_wide_Float64_n2000.out`, both arms, 2000
particles, 3 turns): 0.49 / 0.67 / 0.96 / 0.90 at $\eta=$ 0.8 / 0.5 / 0.3 /
0.2, within the bound; 1.06 / 1.29 / 1.86 on $p_y$ at 0.15 / 0.1 / 0.05,
inside the near-round declaration's range and far under its bound; and at
$\eta=0.01$ 398 ulps of $p_y$ (5.34 of the bound) with $x$, $y$ and $p_z$
beyond it too (1.40 / 1.94 / 1.22, through the virtual drift and the
longitudinal response). That residue is the difference's amplification of
$w$'s rounding itself: no evaluator of $w$ removes it. The rounding reader
declares it as a cause of its own (`_declared_class` of the Gaussian strong
beam): a nearly round beam whose reader's particles stay inside the strong
beam's sigma (their largest radius over $\sqrt{v}$ below 1, the op's quantity
that sets the amplification, measured from 0.3 to 1.3 by $\eta$ 0.001 to 0.02:
$x$, $y$ or $p_z$ beyond the bound from 0.64 down, within it at 0.91 and 1.27;
`W/out/read_core_Float64_n2000.out`), on $x$, $p_x$, $y$, $p_y$ and $p_z$, its
bound 2048 by the census's rule on this beam at $\eta=0.01$, a row of the set;
the near-round cause keeps $p_x$ and $p_y$ at 1024, so an $x$, $y$ or $p_z$
defect on an ordinary nearly round beam stays the reader's to see (the third
review pass, lead RV3-15). The 1 mm beam at $\eta=0.5$ is a row too, A (0.67),
and red if $w$ near the origin loses its accuracy (4.36 with Weideman's form).
Deeper in the core the reading grows as
$1/(R_{\max}\sqrt{\eta})$ without a useful bound (a 2 mm beam at
$\eta=0.005$: 1200 ulps of $p_y$; `W/out/w_r0_rows.out`): beyond the set's
measured reach, documented here. Its remedy is a representation without the
difference near the axis (a fixed-interval quadrature of Section 2's integral
measured within 3.5 to 8.2 eps of each component's scale from $R=0.003$ to 3
at 16 to 24 nodes, at the host cost of the Faddeeva difference,
`W/out/near_axis_quadrature.out`; a proposal of the same session, not
implemented).

## 6. Historical round-only switch estimate

First ignore the separate radial term by assuming that the elliptical core is
evaluated stably or that the acceptance metric is scale-aware. The leading
errors at a switch expressed in $\delta_\sigma$ are

$$
    E_{\mathrm{round}}
      \simeq\delta_\sigma,
    \qquad
    E_{\mathrm{BE}}
      \simeq
      C_{\mathrm{BE}}
      \frac{\varepsilon_T}{2\delta_\sigma}.
$$

Balancing them gives

$$
\boxed{
    \delta_{\sigma,*}^{(0)}
      =
      \sqrt{\frac{C_{\mathrm{BE}}\varepsilon_T}{2}}.
}
$$

For the central estimate $C_{\mathrm{BE}}=1$:

| arithmetic | $\varepsilon_T$ | $\delta_{\sigma,*}^{(0)}$ | balanced relative error |
|---|---:|---:|---:|
| Float64 | $2.2204\times10^{-16}$ | $1.05\times10^{-8}$ | $1.05\times10^{-8}$ |
| Float32 | $1.1921\times10^{-7}$ | $2.44\times10^{-4}$ | $2.44\times10^{-4}$ |

These are estimates, not replacement constants. They show the scaling:

- A fixed $10^{-10}$ threshold is much smaller than the error-balanced
  Float64 estimate.
- In Float32, $10^{-10}$ is below the resolution at which two order-one beam
  sizes can normally be distinguished. It effectively selects the round
  branch only after the sizes have already rounded to equality.
- A round-only evaluator cannot simultaneously make its model error and the
  near-round elliptical conditioning error close to machine epsilon. Its best
  balanced error scales as $\sqrt{\varepsilon_T}$.

For a requested relative tolerance $\tau$, an overlap exists only if

$$
    \frac{C_{\mathrm{BE}}\varepsilon_T}{2\tau}
      \leq\delta_\sigma
      \leq\tau.
$$

If this interval is empty, changing the hard threshold cannot meet the
tolerance; a higher-order expansion or a better-conditioned exact evaluation
is required.

## 7. Implemented third-order potential transition

The original estimate retained force terms through $\eta^2$, so the first
omitted force coefficient was $C_3$ and its calibrated core magnitude was
$3/8$. Section 3.1 shows why the six-dimensional implementation must instead
retain the potential and force through $\eta^3$: the first omitted covariance
response is still $O(\eta^3)$ because a covariance derivative lowers the
potential order by one. Its core coefficient is again $3/8$.

The dense fixed-interval calibration gives
$C_{\mathrm{BE}}=8$ for Float64 (64 until 2026-12-13, see below) and
$C_{\mathrm{BE}}=8$ for Float32 over the declared field domain. Balance

$$
    E_{\mathrm{series,response}}
      \simeq
      \frac38|\eta|^3
$$

against

$$
    E_{\mathrm{BE},\eta}
      \simeq
      C_{\mathrm{BE}}\frac{\varepsilon_T}{|\eta|}.
$$

The implemented outer boundary is therefore

$$
\boxed{
    \eta_*
      =
      \left(
        \frac{8C_{\mathrm{BE}}\varepsilon_T}{3}
      \right)^{1/4}.
}
$$

In the size-based convention this is

$$
    \delta_{\sigma,*}
      =
      \frac{\eta_*}{1+\sqrt{1-\eta_*^2}}
      \simeq
      \left(\frac{C_{\mathrm{BE}}\varepsilon_T}{6}\right)^{1/4}.
$$

The smooth overlap begins at $\eta_0=\eta_*/2$ and ends at
$\eta_1=\eta_*$. The values are computed from `eps(T)` and the measured
conditioning factor rather than stored as decimal thresholds:

| arithmetic | $\eta_0$ | $\eta_1$ | $\delta_{\sigma,0}$ | $\delta_{\sigma,1}$ | estimated response error at $\eta_1$ |
|---|---:|---:|---:|---:|---:|
| Float64 | $1.3117\times10^{-4}$ | $2.6235\times10^{-4}$ | $6.5587\times10^{-5}$ | $1.3117\times10^{-4}$ | $6.7710\times10^{-12}$ |
| Float32 | $1.9967\times10^{-2}$ | $3.9934\times10^{-2}$ | $9.9845\times10^{-3}$ | $1.9975\times10^{-2}$ | $2.3881\times10^{-5}$ |

Until 2026-12-13 the Float64 row read $[2.2061, 4.4121]\times10^{-4}$, the
$\delta_\sigma$ endpoints $1.1030$ and $2.2061\times10^{-4}$ and the estimate
$3.2209\times10^{-11}$, from the factor 64.

The factors are rounded calibration values: the effective conditioning factor
the sweep measures, rounded up to a power of two (64 over the 61.937 and 8 over
the 4.948 the sweep read when the switch was built), so the calibration sits at
or above the measurement and the switch on the conservative side: it trusts
the Faddeeva difference no closer to the axis of roundness than its measured
conditioning allows. The effective conditioning factor is what the dense
validation sweep (`validation/near_round_gaussian_transition.jl`, Section
10.1) measures at the resulting outer boundary: the elliptical side's largest
covariance-response error there in natural scale, times
$\eta_1/\varepsilon_T$, over the script's field grid. It is measured through
the arithmetic type's own Faddeeva evaluator, so it calibrates that evaluator
carried through the difference: a calibration measured through an approximate
$w(z)$ calibrates the approximation.

Float64 (2026-12-13, unit W of the rounding simplification batch's fourth
session; `docs/history/simplification_batch_s4_2026_12_13_evidence/W/out/near_round_factor_*.out`).
The Float64 $w(z)$ evaluates Johnson's continued fraction at $20\le|z|<160$,
the zone the elliptical side reaches at the outer edge (about 24 to 34 per
sigma of the particle's radius). With the term count of Johnson's fit the
fraction was one level short there (up to 23.5 eps from the exact $w$), and the
sweep's Float64 factor read $40.53$ (2026-12-11) after $61.937$: the
fraction's truncation carried through the difference, not the difference's
conditioning (review lead RV2-1 of the batch's third session). With one level
more (at most 1.95 eps on the fraction's whole region) the sweep reads $3.84$
at the factor 64's edge, and at the edges of the factors 8, 4 and 2
($2.62$, $2.21$ and $1.86\times10^{-4}$) $3.32$, $4.64$ and $4.21$: the
difference's conditioning on an accurate $w$ is about 3.3 to 4.6, and rounded
up to a power of two, 8. At that edge the elliptical side's outer response
error is $2.81\times10^{-12}$ and the series side's $9.58\times10^{-12}$; the
largest response natural-scale error over the sweep is $5.32\times10^{-12}$,
against $1.21\times10^{-11}$ at the factor 64 on the same $w$ and
$2.22\times10^{-11}$ before it. The factor 4 balances the two sides more
closely ($5.69$ against $4.67\times10^{-12}$, the largest response error
$4.89\times10^{-12}$) but sits below its own measurement, 4.64, so it is not
the convention's value; the factor 2 reads $4.21$, twice its nominal. The
measured factor is still read through the Float64 $w$: with $w$ correctly
rounded the sweep reads $2.50$ at the factor 8's edge, and its force relative
error falls from $8.07\times10^{-12}$ to $1.14\times10^{-12}$ (the third
review pass of the same session, lead RV3-8): a quarter of the 3.32 is $w$'s
error, and 8 sits above both readings. The Maclaurin series the Float64 $w$
evaluates at $|z|<1$ since the same day does not reach the edge's arguments
($|z|$ 5.5 to 124 there).

Float32 (unchanged since 2026-12-12). With its own $w(z)$ in Float32 arithmetic
the sweep reads $2.945$ (the elliptical side's outer response error
$8.79\times10^{-6}$, the series side's $3.39\times10^{-5}$). In Float32 the
balance would put the edge at $0.78$ of its place, and halving the factor to 4
measured worse (Section 10's remeasurement of 2026-12-11), so 8 places the
switch where it measures best.

The table's last column is the derivation's estimate
$(3/8)\eta_1^3=C_{\mathrm{BE}}\varepsilon_T/\eta_1$, not a measurement.
BigFloat, the 256-bit reference's type, takes Float64's factor: its outer edge
is $1.39\times10^{-19}$ at 256 bits ($2.33\times10^{-19}$ with 64), far below
the roundness of two Float64 sizes one ulp apart (about $10^{-16}$), so the
reference is the exact Faddeeva difference on every instance of the rounding
reader's set whichever of the two it takes.

This calibration must use a dense field grid. An earlier sparse set of
conventional radii measured factors $9.216$ and $1.291$, but a follow-up sweep
over 513 values of $q$ and 65 angles found narrow Faddeeva-error peaks that the
sparse grid missed. Those preliminary factors are not used by the
implementation.

The larger boundary compared with a round-only replacement is desirable. The
stable expansion covers the ill-conditioned region while retaining elliptic
physics, and the exact formula is not used until its conditioning and the
series response error are comparable.

### 7.1 Potential residual used by the blend

The blend chain term needs
$\Delta U=U_{\mathrm{BE}}-U_{\mathrm{series}}$ in a common gauge. Directly
subtracting two order-one potentials would lose the small residual. The
implementation evaluates its analytic expansion through $\eta^6$:

$$
    \Delta U
      =
      \eta^4\left(U_4+\eta U_5+\eta^2U_6\right)
      +O(\eta^7),
$$

with

$$
\begin{aligned}
    U_4={}&
      \frac38M_3-\frac{3q}{2}M_4
      +\frac{5d_r^2+2q^2}{4}M_5
      -\frac{d_r^2q}{2}M_6
      +\frac{d_r^4}{24}M_7,\\
    U_5={}&
      \frac{15d_r}{8}M_5-\frac{5d_rq}{2}M_6
      +\frac{d_r(7d_r^2+6q^2)}{12}M_7\\
      &-\frac{d_r^3q}{6}M_8
      +\frac{d_r^5}{120}M_9,\\
    U_6={}&
      \frac5{16}M_5-\frac{15q}{8}M_6
      +\frac{5(7d_r^2+4q^2)}{16}M_7\\
      &-\frac{q(21d_r^2+2q^2)}{12}M_8
      +\frac{d_r^2(3d_r^2+4q^2)}{16}M_9\\
      &-\frac{d_r^4q}{24}M_{10}
      +\frac{d_r^6}{720}M_{11}.
\end{aligned}
$$

At the implemented boundaries, the omitted contribution to the blend chain
term is below the balanced response error for both Float32 and Float64.

For a general response expansion with leading error
$C_s|\eta|^p$, balancing against
$C_{\mathrm{BE}}\varepsilon_T/|\eta|$ gives

$$
\boxed{
    |\eta_*|
      =
      \left(
        \frac{C_{\mathrm{BE}}\varepsilon_T}{C_s}
      \right)^{1/(p+1)}.
}
$$

This is the standard error-balance rule for a removable singularity: switch
where truncation error and conditioning-amplified roundoff are comparable.

## 8. Hard switching versus smooth blending

A hard algorithmic switch is not inherently a physical discontinuity. Standard
mathematical libraries use hard switches among power series, rational
approximations, and asymptotic expansions. The relevant requirement is

$$
    |\mathbf K_{\mathrm{left}}-\mathbf K_{\mathrm{right}}|
      \leq \text{accepted error}
$$

throughout an overlap interval. At an error-balanced switch, the jump is bounded
approximately by the sum of the two representation errors.

A smooth blend can be used when continuity with respect to changing covariance
is itself required. Let $\eta_0<\eta_1$, define

$$
    t
      =
      \operatorname{clamp}
      \left(
        \frac{|\eta|-\eta_0}{\eta_1-\eta_0},
        0,1
      \right),
$$

and use the quintic smoothstep

$$
    w(t)=6t^5-15t^4+10t^3.
$$

The blend must be made at the potential level:

$$
    U=(1-w)U_{\mathrm{series}}+wU_{\mathrm{BE}}.
$$

Both potentials must use the same covariance-independent gauge. Otherwise
$U_{\mathrm{BE}}-U_{\mathrm{series}}$ contains an arbitrary offset and the
longitudinal chain term below is not physically defined.

For the six-dimensional map, $\eta$ changes with collision position through
the transported covariance. Its longitudinal derivative therefore contains
the chain-rule term

$$
\begin{aligned}
    U_u
      ={}&
      (1-w)U_{\mathrm{series},u}
      +wU_{\mathrm{BE},u}\\
      &+
      w_\eta\eta_u
      (U_{\mathrm{BE}}-U_{\mathrm{series}}).
\end{aligned}
$$

This is the implemented construction with
$\eta_0=\eta_*/2$ and $\eta_1=\eta_*$. In the principal covariance frame, the
transverse force is

$$
    \mathbf K
      =
      (1-w)\mathbf K_{\mathrm{series}}
      +w\mathbf K_{\mathrm{BE}}.
$$

The two covariance responses are

$$
\boxed{
\begin{aligned}
    \mathcal H_1={}&
      (1-w)\mathcal H_{1,\mathrm{series}}
      +w\mathcal H_{1,\mathrm{BE}}
      +\frac{1-\eta}{v}w_\eta\Delta U,\\
    \mathcal H_2={}&
      (1-w)\mathcal H_{2,\mathrm{series}}
      +w\mathcal H_{2,\mathrm{BE}}
      -\frac{1+\eta}{v}w_\eta\Delta U.
\end{aligned}
}
$$

The quintic has $w'=w''=0$ at both endpoints. The exact-arithmetic potential
is consequently $C^2$ across each representation boundary, and its force and
first covariance derivative are continuous. The numerical endpoint experiment
in Section 10 measures the finite-precision residual.

Blending transverse forces or Hessians independently while omitting this term
generally breaks the potential/Hessian relationship used by the symplectic
longitudinal kick.

For a coupled covariance, the implementation also avoids separately forming
the singular product $\theta_u(K_x y-K_y x)$. It evaluates

$$
    \frac{(a-d)b_u-b(a_u-d_u)}{D}
    \frac{K_x y-K_y x}{D},
$$

whose two factors have finite round limits. In the series region the second
factor is evaluated in a cancellation-free form. At $D=0$ the invariant
laboratory-frame round response is used.

Blending does not repair an inaccurate component formula; it only spreads its
error over an interval. That is why the separate near-axis evaluator in
Section 5.2 remains necessary.

## 9. Implemented Octopus decision procedure

For Float32 and BigFloat, the CPU and CUDA paths where supported apply
the sequence below. This was also the Float64 rule before the change
in Section 13. The Float64 calibration in Section 10 still probes the
underlying elliptical field separately.

1. Compute
   $v=(\lambda_1+\lambda_2)/2$ and
   $\eta=(\lambda_1-\lambda_2)/(\lambda_1+\lambda_2)$.
2. At exact roundness, use the stable round formula based on `expm1`.
3. Compute
   $\eta_1=(8C_{\mathrm{BE}}(T)\operatorname{eps}(T)/3)^{1/4}$ and
   $\eta_0=\eta_1/2$.
   The calibrated factors are $C_{\mathrm{BE}}(\mathrm{Float64})=8$ (64
   until 2026-12-13, Section 7) and $C_{\mathrm{BE}}(\mathrm{Float32})=8$;
   BigFloat, the 256-bit reference's type, takes Float64's.
4. For $\eta\leq\eta_0$, use the third-order potential expansion.
5. For $\eta_0<\eta<\eta_1$, blend the series and Bassetti-Erskine potentials
   with the quintic weight and include the $\Delta U\,w_\eta$ covariance chain
   term.
6. For $\eta\geq\eta_1$, use Bassetti-Erskine.
7. Within every elliptical Bassetti-Erskine evaluation, replace the Faddeeva
   difference by the fifth-degree radial expansion when
   $\rho^7\leq\varepsilon_T/\sqrt{\eta}$.
8. For a coupled covariance, rotate the force through the principal frame but
   contract the longitudinal response in the stable invariant form described
   in Section 8.

The moment integrals use their power series for $q\leq2$, with 17 terms for
`Float32` and 25 terms for `Float64`, and the upward recurrence for $q>2$. At
$q=2$, the 17-term series is already at the `Float32` rounding floor. This
avoids cancellation near the origin without evaluating terms that the working
precision cannot retain. All constants are converted to the input arithmetic
type, so Float32 does not silently promote to Float64 in either the CPU or CUDA
elliptical path.

The shared procedure is consumed by weak-strong tracking, the soft-Gaussian
strong-strong solver, and the analytic Gaussian add-back in both CPU and CUDA
GaussianPIC kernels. The GaussianPIC longitudinal path requests force and
covariance response from one call so its two components cannot select
different transition branches. Other `AbstractFloat` types raise an
`ArgumentError` at the transition calibration boundary until their exact
elliptical evaluator, series order, and conditioning factor have been
implemented and validated.

## 10. Validation and numerical experiment

The validation domain for this production change includes:

- selected $\eta$ values from exact roundness through $0.5$, with explicit
  samples below, inside, and above both blend endpoints;
- $q=R^2/2$ from the linear core through $8$;
- polar angle over one quadrant;
- Float32 and Float64;
- CPU and CUDA evaluators; and
- force, principal covariance response, core gradients, and the complete
  six-dimensional map.

The experiment checks:

1. error against independent 96-point quadrature of Section 2;
2. extrapolated value and first-derivative gaps at both endpoints;
3. the covariance response through the switch;
4. exact flat-beam core gradients;
5. finite-difference six-dimensional symplecticity; and
6. CPU/CUDA parity.

The validation report should state its normalization. Pointwise relative force
error is singular at the origin because the exact force vanishes. Core-gradient
error, natural-scale absolute error, and Hessian error remain meaningful there.

### 10.1 Reproducible transition sweep

The experiment is implemented in
`validation/near_round_gaussian_transition.jl` and can be repeated with

```bash
julia --project=. validation/near_round_gaussian_transition.jl
```

The reference is the fixed-interval integral of Section 2 evaluated with
96-point Gauss-Legendre quadrature. The sweep uses

- $\eta=0$, points below, inside, and above the transition, then
  $10^{-3},10^{-2},10^{-1},0.5$;
- three core values of $q$ down to $5\times10^{-13}$ plus 513 uniformly
  spaced values from $1/64$ through $8$;
- 65 angles from $0$ through $\pi/2$;
- Float32 and Float64; and
- the CPU evaluator plus CUDA parity when a CUDA device is available.

With $s=1$, the natural force and response scales are also one. The run on
2026-07-30 produced:

| metric | Float32 | Float64 |
|---|---:|---:|
| transition interval $[\eta_0,\eta_1]$ | $[1.9967\times10^{-2},\,3.9934\times10^{-2}]$ | $[2.2061\times10^{-4},\,4.4121\times10^{-4}]$ |
| maximum transition force relative error | $4.7557\times10^{-6}$ | $6.1096\times10^{-12}$ |
| maximum transition force natural-scale error | $8.4271\times10^{-7}$ | $6.3707\times10^{-14}$ |
| maximum transition response natural-scale error | $1.4771\times10^{-5}$ | $3.1170\times10^{-11}$ |
| maximum core-gradient relative error | $1.1921\times10^{-7}$ | $2.2204\times10^{-16}$ |
| finite-difference 6D symplectic residual | not evaluated | $1.6001\times10^{-10}$ |
| maximum CPU/CUDA natural-scale difference | $1.0541\times10^{-5}$ | $1.9150\times10^{-11}$ |

The response relative-error maxima were
$1.7781\times10^{-3}$ for Float32 and
$1.2449\times10^{-8}$ for Float64. Both occur where the response
norm is small, so the natural-scale errors in the table are the appropriate
conditioning metric.

The table is the 2026-07-30 snapshot, quoted without the host or libm identity.
Re-run unmodified on 2026-10-18 (comprehensive audit, Sapphire Rapids host, CUDA
active; unit report U46, lead U46-1), the committed harness reproduced every
structural number to the printed digits (both $\eta$ intervals, the Float64
force relative error, both core gradients, the 6D residual, the Section 10.2
endpoint figures and the Float32 CPU/CUDA parity) but printed larger
roundoff-floor maxima: Float32 force relative $5.4797\times10^{-6}$, force
natural-scale $1.1852\times10^{-6}$, response natural-scale
$1.7500\times10^{-5}$, response relative $3.0642\times10^{-3}$; Float64 force
natural-scale $9.8139\times10^{-14}$, response natural-scale
$3.9900\times10^{-11}$. Roundoff-floor maxima over a dense grid move with the
host's libm and FMA contraction; refreshing the table needs a run that records
both, not done as of 2026-10-22.

### 10.2 Endpoint continuity experiment

At each endpoint, the script samples at
$\eta_b-2h,\eta_b-h,\eta_b,\eta_b+h,\eta_b+2h$ with
$h=0.01\eta_b$. Linear extrapolation from each side estimates a possible value
gap. Second-order one-sided differences estimate the first-derivative mismatch.
These are finite-precision upper bounds, not symbolic jumps; the construction
in Section 8 has zero exact-arithmetic value and first-derivative jump.

The largest natural-scale estimates over the radius-angle grid were:

| arithmetic | endpoint | force value gap | response value gap | $\eta_b$-scaled force derivative gap | $\eta_b$-scaled response derivative gap |
|---|---|---:|---:|---:|---:|
| Float32 | inner | $7.7843\times10^{-7}$ | $6.9510\times10^{-7}$ | $7.9523\times10^{-5}$ | $7.8000\times10^{-5}$ |
| Float32 | outer | $2.9019\times10^{-6}$ | $2.2866\times10^{-5}$ | $3.7581\times10^{-4}$ | $4.5829\times10^{-3}$ |
| Float64 | inner | $1.5779\times10^{-15}$ | $1.2439\times10^{-14}$ | $1.5682\times10^{-13}$ | $2.2658\times10^{-13}$ |
| Float64 | outer | $1.6606\times10^{-13}$ | $4.6786\times10^{-11}$ | $1.6423\times10^{-11}$ | $4.6862\times10^{-9}$ |

The outer response is the least smooth quantity in finite precision because it
contains the conditioned Bassetti-Erskine covariance response. Its Float32
value-gap estimate remains $2.3\times10^{-5}$ in natural units, while the
transverse force, which drives tracking directly, remains below
$3.0\times10^{-6}$. The exact core-gradient checks demonstrate that these
numbers are not hiding a near-axis failure.

## 11. Conclusion

The former $10^{-10}$ comparison created only an order-$10^{-10}$ ideal
round-model mismatch, but it was not derived from floating-point conditioning
and could not serve Float32 and Float64 equally.

For a round-only branch, the central error-balance estimate is

$$
    \delta_{\sigma,*}^{(0)}
      \sim
      \sqrt{\frac{C_{\mathrm{BE}}\varepsilon_T}{2}}.
$$

For the implemented third-order potential expansion, the covariance-response
balance is

$$
    \delta_{\sigma,*}
      \sim
      \left(
        \frac{C_{\mathrm{BE}}\varepsilon_T}{6}
      \right)^{1/4}.
$$

The code evaluates the equivalent invariant boundary directly as
$\eta_*=(8C_{\mathrm{BE}}\varepsilon_T/3)^{1/4}$ and blends from
$\eta_*/2$ to $\eta_*$.
It preserves elliptic physics through third order, keeps the transverse force
continuous across the overlap, includes the covariance chain term required by
the six-dimensional map, and uses a separate radial series where Faddeeva
subtraction is inaccurate.

The validation shows transition-force errors of
$6.2\times10^{-12}$ or less in Float64 and
$6\times10^{-6}$ or less in Float32 over the declared scan (the 2026-07-30
snapshot read $4.8\times10^{-6}$, the 2026-10-18 audit re-run $5.5\times10^{-6}$;
Section 10.1), with finite core
gradients and CPU/CUDA agreement at the arithmetic-appropriate scale. The
Float32 outer covariance response remains the limiting continuity quantity and
should be remeasured if the CUDA Faddeeva approximation, expansion order, or
declared scientific tolerance changes.

Remeasured 2026-12-11, when the Faddeeva approximation changed (the rounding
simplification batch, unit U3: both backends evaluate one Float64-accurate
$w(z)$, the $N=40$ Weideman form inside Johnson's continued fraction, a Float32
argument evaluated in Float64; before, the host's `erfcx` and the device's
$N=32$ Weideman form). The same harness on the same host, the base tree
against the new one: the observed outer conditioning factor fell from 4.95 to
2.95 in Float32 and from 61.94 to 40.53 in Float64 (the calibration, 8 and 64,
now sits on the conservative side; halving the Float32 factor to 4 was measured
and not taken, the Float32 force relative error rising from $5.5\times10^{-6}$ to
$6.0\times10^{-6}$ and the outer response gap from $4.0\times10^{-3}$ to
$6.9\times10^{-3}$, so the script's ratio floor moved from 0.4 to 0.25); the
Float64 maximum force relative error moved from $6.11\times10^{-12}$ to
$8.16\times10^{-12}$ (gate $2\times10^{-11}$), the Float32 one stayed
$5.48\times10^{-6}$, the Float32 outer response gap $4.0\times10^{-3}$; the
CPU/CUDA natural-scale difference fell from $1.05\times10^{-5}$ to
$2.79\times10^{-6}$ in Float32 and from $1.85\times10^{-11}$ to
$1.15\times10^{-12}$ in Float64
(`docs/history/simplification_batch_s2_2026_12_11_evidence/U3/out/`).

Remeasured 2026-12-12, when the Float32 Faddeeva evaluation changed again (the
batch's third session, unit F6: Float32 evaluates its own $w(z)$ in Float32
arithmetic, Weideman's $N=22$ form and the asymptotic series in double-word
Float32, at most 0.50 eps of Float32 from the 256-bit $w$, as the Float64
evaluation rounded): every Float32 number of the harness read the same to the
last printed digit (the observed outer conditioning factor 2.945, the force
relative error $5.48\times10^{-6}$, the CPU/CUDA natural-scale difference
$2.79\times10^{-6}$), and the Float64 path is untouched
(`docs/history/simplification_batch_s3_2026_12_12_evidence/F6/out/near_round_gaussian_transition.out`).
The amplification this section's switch is sized against is the Faddeeva
difference's: evaluated in plain Float32 (3.4 to 4.7 eps), $w$'s own rounding
alone read 0.84 to 1.22 times the exact bound at $\eta$ 0.03 to 0.15 over 3
turns on 2000 particles, everything else in the Float32 kick at most 0.29 (the
arguments' rounding 0.05 to 0.09 of it; `F6/out/step1/`).

Remeasured and re-calibrated 2026-12-13, when the Float64 Faddeeva evaluation
changed (the batch's fourth session, unit W: one level more of Johnson's
continued fraction, at most 1.95 eps where it was 23.5, and the Maclaurin
series at $|z|<1$, within its rounding near the origin where Weideman's form
read 4 to 6 eps): the Float64 factor went from 64 to 8 (Section 7 holds the
measurement and the convention), the Float64 blend from
$[2.21, 4.41]\times10^{-4}$ to $[1.31, 2.62]\times10^{-4}$; the harness's
Float64 numbers at the new edge: the observed factor 3.32, the largest
response natural-scale error $5.32\times10^{-12}$, force relative error
$1.41\times10^{-12}$ ($8.07\times10^{-12}$ before the series), CPU/CUDA
natural-scale difference $8.7\times10^{-13}$, the 6D residual
$3.1\times10^{-10}$; every Float32 number as on 2026-12-12
(`docs/history/simplification_batch_s4_2026_12_13_evidence/W/out/near_round_gaussian_transition.out`).
The near-axis residual between the radial series and the near-round switch is
Section 5.3's.

## 12. Optional quadrature with smooth panel refinement

The alternative
`field_evaluator=:quadrature` uses the integral of Section 2 for all aspect
ratios. It differentiates a finite sum, including the weights that select
its panels. There is no interface between a quadrature and a Faddeeva
potential in a working-precision kick.

For $v=s^2$, $b=1-\eta=\lambda_2/v$, put $A=1+\eta t$,
$B=1-\eta t$ and
$\rho=\exp[-t(X^2/A+Y^2/B)/2]/\sqrt{AB}$. Subtracting a
covariance-independent reference before changing variables gives the
finite potential, up to an additive constant,

$$
U = -\log v + \int_0^1 (\rho-1)\,dt/t .
$$

On any fixed partition let $Q$ be the sum of Gauss–Legendre rules on its
panels. The force integrals are $I_x=Q[\rho/A]$ and $I_y=Q[\rho/B]$.
Differentiating the same sum at fixed $v,x,y$ gives

$$
D=U_\eta=\tfrac12 Q\left[t\rho\left(
  2\eta/(AB)+X^2/A^2-Y^2/B^2\right)\right].
$$

At fixed $\eta,x,y$, $V=v U_v=(X^2 I_x+Y^2 I_y)/2-1$. The
$-1$ is the derivative of the logarithm. Thus the normalized kick is
$(x I_x,y I_y)/v$ and twice the principal covariance derivatives, scaled
by the strength $k$, are $k(V+bD)/v$ and $k(V-(1+\eta)D)/v$.
Subtracting the two integrands analytically gives
$(K_x y-K_y x)/(\lambda_1-\lambda_2)=-xy Q[t\rho/(AB)]/v^2$,
including its limit at equal widths. The existing rotated response contracts
these derivatives with the transported covariance. At exact degeneracy the
off-diagonal term is minus $k$ times that limit.

### 12.1 Panel selection and the chain rule

A single 16-node panel covers $q\le7$ and $\eta\le1/3$. At large
$q$, the force integral concentrates near $t=0$. At small $b$, the steep
end is $t=1$, where the implementation evaluates $B=b+\eta(1-t)$
using the node distance from that end. Computing $b$ directly from the
smaller variance retains its digits on flat beams.

For an interval of length $h$ touching the left or right endpoint,
respectively, define

$$
r=S((hq-7)/3),\qquad a=S(2h\eta/b-1),
$$

where $S$ is the clamped quintic of Section 8. At the root $h=1$, use
$w=r+a-ra$. On subsequent left panels use $w=r$, and on right panels
use $w=a$. A zero weight takes the coarse panel. A unit weight uses
its two halves. Continue splitting only the half adjacent to the relevant
endpoint. Halving the largest active $hq$ gives $5<7$. Halving the largest
active $h\eta/b$ gives $1/2$, where its weight vanishes. Thus a partial
weight never needs another refinement inside the same overlap. Refinement costs grow
logarithmically with the two scale ratios. Once the root has split, the
two ends can refine independently.

Write $\Delta=U_{\rm fine}-U_{\rm coarse}$ on the interval being split.
Combine its contributions with weights $(1-w,w)$. The extra contributions
to $(I_x,I_y,D)$ are

$$
(-w_q\Delta,\ -w_q\Delta,\ w_\eta\Delta).
$$

Indeed $\partial_x q=x/v$, $\partial_y q=y/v$ and
$v\partial_v q=-q$. Using the corrected $I_x,I_y$ in $V$ includes
the last contribution exactly once. For the root,
$w_q=(1-a)r_q$, $w_\eta=(1-r)a_\eta$. The inner derivatives are
$h/3$ and $2h/b^2$. Rotation preserves both $q$ and $\eta$,
so it adds no weight derivative. Together these give the longitudinal
chain term in the same convention as Section 8. The value and first two
derivatives of the partition match at both ends. The potential is
therefore twice continuously differentiable in exact arithmetic.

These revised breakpoints allow a wider single panel. The original
selection experiment used $4.5$ to $8$ in $hq$ and $1/4$ to $1/2$
in $h\eta/b$. Both use the same potential and chain rule.

These breakpoints specify the numerical rule. They are independent of the
rounding reader's guards. The [measurements](../history/audit_gaussian_selection_2026_12_28.md)
cover both orders, endpoint traces, differentiated maps and a two-node
fault control. Finite-precision subtraction in $\Delta$ can matter,
especially for the Float32 covariance derivative. BigFloat references use
the standard precision-scaled evaluator so the reference does not inherit
the finite node table.

## 13. Float64 standard field

The compact part of the integral in Section 12 can be evaluated without
either a small difference of complex numbers or a small denominator in
the response. For $0<\eta\leq0.2$ and $q\leq6$ use one fixed 14-node
Gauss–Legendre panel. For $q\geq8$ or $\eta\geq0.3$, use the elliptical
field, with the scaled tail evaluation below. Exact roundness retains
the closed form. The thresholds refer to each particle's transported
covariance, independent of the rounding reader's classification of an
entire lens.

### 13.1 Core and overlap

Write $d=(X^2-Y^2)/2$, $a=\eta t$, $h=(1-a^2)^{-1}$. Then
$\rho=\sqrt h\exp[-t(q-ad)h]$. With $p=w_i\rho h$ at each node of
weight $w_i$, the two moments $m=\sum p$, $l=\sum tp$ give

$$
I_x=m-\eta l,\qquad I_y=m+\eta l,\qquad
U_\eta=\sum tp\{\eta+[(1+a^2)d-2aq]h\}.
$$

These follow by multiplying $1/(1\pm a)$ by $(1\mp a)/(1\mp a)$
and differentiating $\log\rho$ at fixed $v$. The rotation integral
is $l$. Section 12 gives the remaining derivatives directly. The
coefficient of each force component stays finite on both axes.

Use $r=S((q-6)/2)$, $a_s=S(10(\eta-0.2))$ and
$w=1-(1-r)(1-a_s)$ with the clamped quintic of Section 8. Differentiate
$(1-w)U_{14}+wU_{\rm elliptic}$ in the same gauge as Section 12.
Only in the overlap, estimate $\Delta=U_{\rm elliptic}-U_{14}$ by
evaluating the value integral at orders 16 and 14. This is an
approximation to the value difference, with error from quadrature and
subtraction. It does not require evaluating a potential in the tails.
After interpolating the two responses, put $c=w_q\Delta$ and
$f=w_\eta\Delta$. The corrections to $(K_x,K_y,H_1,H_2)$ are

$$
\left(-xc/v,-yc/v,\ k[(1-\eta)f-qc]/v,\
-k[(1+\eta)f+qc]/v\right).
$$

Here $v q_v=-q$. Rotation does not change the weight. Both derivatives
of the weight vanish at its endpoints. Testing with two nodes in the
core makes the two chain terms individually measurable.

### 13.2 Scaled Bassetti–Erskine tail

For $q\geq6$ and $0<\eta\leq0.025$, the two arguments are large.
The force itself is well conditioned there. The usual covariance
and rotation identities can still subtract two numbers of order one
before dividing by $D=s_1^2-s_2^2$. Factor out $D$ first.

Let $z=x+iy$, $b_s=s_2/s_1$, $z'=b_s x+iy/b_s$ and
$B=\exp[-(x^2/s_1^2+y^2/s_2^2)/2]$. For either complex coordinate $Z$
the large-argument series of the Faddeeva function at $Z/\sqrt{2D}$
gives the normalized contributions

$$
R(Z)=Z^{-2}\sum_{j=0}^{15}(2j+1)!!(D/Z^2)^j,\qquad
f(Z)=(1+D R(Z))/Z,\qquad K_x-iK_y=2[f(z)-Bf(z')].
$$

The series follows by inserting inverse powers in
$w'(u)+2uw(u)=2i/\sqrt\pi$. Reflection of the real coordinates
restores parity, so the inverse powers work in all quadrants.
The expansion parameter satisfies $|D/z^2|=\eta/q$ and
$|D/{z'}^2|\leq\eta(1+\eta)/(q(1-\eta))<0.0044$.
The first omitted term relative to $Z^{-2}$ is at most
$33!!(0.0044)^{16}$. This is a truncation estimate, not an error bound
on floating-point evaluation.

Since $z=b_s z'+Dx/s_1^2$, substituting the force in
$[z(K_x-iK_y)-2(1-Bb_s)]/D$ gives

$$
C=2\big[R(z)-B\{b_s R(z')+x f(z')/s_1^2\}\big].
$$

Thus $H_1=k\Re C$, $H_2=-2k B/(s_1s_2)-H_1$ by the trace identity,
and $L/D=\Im C$. The evaluation at $\eta=0.025$ changes the numerical
representation of the elliptical field, with no change of potential.
The [accuracy study](../history/audit_gaussian_standard_2026_12_29.md)
compares both sides to an independent log-coordinate integral and
differentiates the finite maps.
