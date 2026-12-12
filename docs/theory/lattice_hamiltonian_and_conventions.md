# Lattice Hamiltonian, Multipole Strengths, and Longitudinal Conventions

Reference note for lattice-magnet tracking: the curvilinear Hamiltonian, the
four longitudinal coordinate conventions used by the codes we benchmark
against, the exact conversions between them, and the multipole strength
definitions that must be pinned before any of it is implemented.

This note exists because three independent factor-of-$n$ traps live in this
territory — the $n!$ in the field expansion, the index offset between
$K_n$ and $b_n$, and the $\beta_0$ scalings between longitudinal pairs — and
each of them produces a result that looks plausible and is wrong.

Scope: single-particle magnet optics. The beam-beam element has its own
conventions, derived in [Synchro-Beam Longitudinal Kick](beam_beam_longitudinal_kick.md)
and [Weak–Strong Six-Dimensional Source Model](weak_strong_6d_model.md).

## 1. The curvilinear Hamiltonian

With $s$ as independent variable, potentials normalized by the reference
momentum $P_0$,

$$
    \hat\phi=\frac{q\phi}{P_0},\qquad
    \hat a_i=\frac{q}{P_0}\,\mathbf A\cdot\mathbf e_i,\quad i\in\{x,y,s\},
$$

the Hamiltonian in a frame of horizontal curvature $h=1/\rho_{\rm ref}$ is

$$
    H=-\left(1+hx\right)\left[\hat a_s+
      \sqrt{\left(p_t+\tfrac{1}{\beta_0}-\hat\phi\right)^2
            -\tfrac{1}{\beta_0^2\gamma_0^2}
            -\left(p_x-\hat a_x\right)^2-\left(p_y-\hat a_y\right)^2}\right],
$$

with the longitudinal pair $\left(q_t=-ct,\ p_t=\Delta E/(P_0c)\right)$. The
factor $(1+hx)$ multiplies $\hat a_s$ as well as the square root, because the
canonical momentum conjugate to $s$ carries the metric factor of the curvilinear
frame.

**$h$ is a property of the frame, not of the magnet.** It says where the
reference trajectory curves. The field strength is separate — see Section 4 —
and the two need not agree.

## 2. Longitudinal conventions

Four canonical pairs are in use. All four are related to $(q_t,p_t)$ by
generating functions, so all four are exactly symplectic; they differ in what
is convenient, not in what is correct.

| # | coordinate | momentum | new Hamiltonian |
|---|---|---|---|
| 1 | $z_1=\dfrac{s}{\beta_0}+q_t=-c\,\Delta t$ | $p_{z,1}=p_t=\dfrac{\Delta E}{P_0c}$ | $H+\dfrac{p_{z,1}}{\beta_0}$ |
| 2 | $z_2=s+\beta_0 q_t=-\beta_0c\,\Delta t$ | $p_{z,2}=\dfrac{p_t}{\beta_0}=\dfrac{\Delta E}{\beta_0P_0c}$ | $H+p_{z,2}$ |
| 3 | $z_3=s+\beta q_t=s-\ell$ | $p_{z,3}=\delta=\dfrac{\Delta P}{P_0}$ | $H+p_{z,3}$ |
| 4 | $z_4=\dfrac{s\beta}{\beta_0}+\beta q_t=-\beta c\,\Delta t$ | $p_{z,4}=\delta$ | $H+\dfrac{p_t}{\beta_0}$ |

with $\ell=\beta ct$ the path length actually travelled and
$\Delta t=t-s/(\beta_0c)$ the arrival-time offset from the reference particle.

The generating functions are $F_1=-(z-s/\beta_0)p_t$, $F_2=-(z-s)p_t/\beta_0$,
$F_3=-(z-s)\delta$, and $F_4=-z\delta+sp_t/\beta_0$. Symplecticity of #3 and #4
rests on

$$
    \delta=-1+\sqrt{\left(\tfrac{1}{\beta_0}+p_t\right)^2-\tfrac{1}{\beta_0^2\gamma_0^2}},
    \qquad
    \frac{\mathrm d\delta}{\mathrm dp_t}=\frac{1}{\beta},
$$

which makes each longitudinal Jacobian $\beta\cdot\beta^{-1}=1$.

### 2.1 Which code uses which

| convention | code | names |
|---|---|---|
| **#1** | MAD-X, PTC `TIME=TRUE` | `T`, `PT` |
| **#1** | Xsuite | $\tau$, $p_\tau$ |
| **#2** | SixTrack | $\sigma$, $p_\sigma$ |
| **#2** | Xsuite (default state) | `zeta`, $p_\zeta$ |
| **#3** | PTC `TIME=FALSE` | $-$pathlength, $\delta_p$ |
| **#4** | Bmad | $z$, $p_z$ |
| **#4** | Xsuite | $\xi$, `delta` |

Two traps follow directly.

> **Xsuite's `zeta` and `delta` are not a canonical pair.** `zeta` is convention
> #2, whose conjugate is $p_\zeta$; `delta` is the conjugate of $\xi$
> (convention #4). The Xsuite physics manual is explicit that treating
> $(\zeta,\delta)$ as conjugate is the small-$\delta$ approximation
> $\delta\simeq p_\zeta$. Any benchmark that reads `zeta` and `delta` out of
> Xsuite and feeds them to a canonical map is mixing two conventions.

> **PTC's `TIME=FALSE` variable is $-\ell$, not $s-\ell$.** Same dynamics —
> they differ by the parameter $s$ — but different printed numbers. The offset
> has to be pinned when comparing element-by-element output. It also carries an
> **orientation**: PTC's maps are symplectic with respect to $S_{56}=-1$, so a
> port to $z=s-\ell$ with the usual $S_{56}=+1$ must flip the sign of every
> longitudinal update. Measured in Section 6.4.

### 2.2 Conversions

Everything routes through $p_t$:

$$
    p_t=\frac{\Delta E}{P_0c},\qquad
    \frac{E}{P_0c}=\frac{1}{\beta_0}+p_t,\qquad
    1+\delta=\sqrt{\left(\tfrac{1}{\beta_0}+p_t\right)^2-\tfrac{1}{\beta_0^2\gamma_0^2}},
$$

$$
    \beta=\frac{Pc}{E}=\frac{1+\delta}{\tfrac{1}{\beta_0}+p_t},
    \qquad
    p_t=-\frac{1}{\beta_0}+\sqrt{(1+\delta)^2+\frac{1}{\beta_0^2\gamma_0^2}} .
$$

Coordinates then follow from the table: $z_2=\beta_0z_1$,
$z_3=z_1\beta - s(\beta/\beta_0-1)$, $z_4=\beta z_1$, and momenta from
$p_{z,2}=p_{z,1}/\beta_0$, $p_{z,3}=p_{z,4}=\delta(p_t)$.

Each conversion costs one square root. Applied once per cavity rather than once
per magnet, that is free.

## 3. Which convention to track in

**Magnets in #3, cavities in #1.** The reasoning is worth writing down because
it is not a matter of taste:

- In a magnet nothing accelerates, so $\delta$ is a **constant of motion**. The
  exact drift and bend integrals close in elementary functions precisely
  because $p_z$ and $p_y$ drop out as constants (Section 5). Rigidity enters as
  $B\rho\propto P$, so multipole kicks scale by $1/(1+\delta)$ directly — no
  conversion inside the kernel.
- In a cavity the energy changes, and the natural pair is
  (arrival time, energy). In convention #1 the cavity map is a one-line update
  of $p_t$ at fixed $z_1$. Expressed in $\delta$ it acquires the square root at
  every kick.

This is exactly PTC's `TIME` switch, and the conversion between them is an
exact canonical transformation — nothing is lost at the boundary. **Convert at
the cavity, not per element.**

## 4. Multipole strength definitions

### 4.1 The MAD-X / PTC / Xsuite convention (with $n!$)

$$
    B_y+iB_x=\sum_{n\ge0}\frac{B_n+iA_n}{n!}(x+iy)^n,
    \qquad
    B_n=\left.\frac{\partial^nB_y}{\partial x^n}\right|_0,\quad
    A_n=\left.\frac{\partial^nB_x}{\partial x^n}\right|_0 ,
$$

normalized by the reference rigidity $(B\rho)_0=P_0/q$:

$$
    K_n=\frac{B_n}{(B\rho)_0},\qquad \hat K_n=\frac{A_n}{(B\rho)_0},
$$

giving the normalized longitudinal potential

$$
    \boxed{\;\hat a_s(x,y)=-\,\Re\sum_{n\ge0}\frac{K_n+i\hat K_n}{(n+1)!}(x+iy)^{n+1}\;}
$$

**Index: $n=0$ dipole, $n=1$ quadrupole, $n=2$ sextupole, $n=3$ octupole.**
MAD-X exposes `K0,K1,K2,K3` (normal) and `K0S,K1S,…` (skew); `KNL`/`KSL` are
the same quantities integrated over the length.

### 4.2 The magnet-measurement convention (relative $b_n$, $a_n$)

$$
    B_y+iB_x=B_{\rm main}\sum_{m\ge1}(b_m+ia_m)\left(\frac{x+iy}{R_{\rm ref}}\right)^{m-1},
$$

dimensionless, quoted at a reference radius $R_{\rm ref}$, usually in units of
$10^{-4}$. **Index: $m=1$ dipole, $m=2$ quadrupole** — offset by one from
$K_n$, and with no factorial.

Matching term by term at $n=m-1$:

$$
    \boxed{\;K_n=\frac{n!\;B_{\rm main}}{(B\rho)_0}\cdot\frac{b_{n+1}}{R_{\rm ref}^{\,n}}\;}
$$

Both the $n!$ and the index shift are in that one line. It is the single most
error-prone conversion in the note; it belongs in code with a test, not in a
comment.

### 4.3 Two checks against the source derivation

**The sextupole $\lambda$.** Writing the sextupole potential as
$\hat a_s=-\frac{\lambda}{3}\left(x^3-3xy^2\right)$ and comparing with the boxed
expression at $n=2$, $-\Re\frac{K_2}{3!}(x+iy)^3=-\frac{K_2}{6}(x^3-3xy^2)$:

$$
    \lambda=\frac{K_2}{2}.
$$

The $\lambda$ parameterization is **half** the MAD-X $K_2$. Fix one convention
in the element spec and convert at the boundary.

**A sign correction.** From $H=1+p_z-\hat a_s-\sqrt{\cdots}$ we have
$\partial H/\partial x=-\partial\hat a_s/\partial x$, hence

$$
    \frac{\mathrm dp_x}{\mathrm ds}=-\frac{\partial H}{\partial x}
    =+\frac{\partial\hat a_s}{\partial x}=-\lambda\left(x^2-y^2\right),
    \qquad
    \frac{\mathrm dp_y}{\mathrm ds}=+2\lambda xy .
$$

The source derivation carries these with the opposite sign. The signs above are
the ones consistent with the Lorentz force — a particle moving along $+\mathbf
e_s$ through $B_y>0$ feels $\mathbf F\propto\mathbf e_s\times\mathbf
e_y=-\mathbf e_x$ — and with the standard MAD-X thin-sextupole kick
$\Delta p_x=-\frac{K_2L}{2}(x^2-y^2)$, $\Delta p_y=K_2Lxy$.

### 4.4 Multipoles in a curved frame

The expansion of Section 4.1 solves Laplace's equation in a *straight* frame.
It is not a solution when $h\neq0$, so it cannot be used for a combined-function
bend — or for any element that carries curvature, which in this design includes
drifts and quadrupoles.

**The governing equation.** With scale factors $(1,1,1+hx)$, $\mathbf A=A_s\mathbf
e_s$ and $\partial_s=0$, the curl in curvilinear coordinates gives

$$
    \hat B_x=\frac{\partial_y\Psi}{1+hx},\qquad
    \hat B_y=-\frac{\partial_x\Psi}{1+hx},\qquad
    \hat B_s=0,
    \qquad\text{where}\quad \Psi\equiv(1+hx)\,\hat a_s .
$$

$\Psi$ is exactly the combination the Hamiltonian carries — the potential term
in Section 1 is $-(1+hx)\hat a_s=-\Psi$ — so it is the natural unknown.
Imposing $\nabla\times\mathbf B=0$ yields

$$
    \boxed{\;\partial_x^2\Psi+\partial_y^2\Psi-\frac{h}{1+hx}\,\partial_x\Psi=0\;}
$$

which reduces to Laplace's equation at $h=0$.

**Fixing what $K_n$ means.** The decomposition into multipole orders is not
unique once $h\neq0$; solutions differing by a harmonic function are equally
valid and codes disagree here. Pin it by the **midplane field**, the direct
generalization of Section 4.1:

$$
    \hat B_y(x,0)=\sum_{n\ge0}\frac{K_n}{n!}x^n .
$$

Since $\partial_x\Psi(x,0)=-(1+hx)\hat B_y(x,0)$, this integrates in closed form:

$$
    \boxed{\;\Psi(x,0)=-\sum_{n\ge0}\frac{K_n}{n!}
      \left[\frac{x^{n+1}}{n+1}+\frac{h\,x^{n+2}}{n+2}\right]\;}
$$

**Extending off the midplane.** Writing $\Psi=\sum_k\frac{y^k}{k!}\Psi_k(x)$ and
substituting into the PDE gives an **exact recursion — no expansion in $h$**:

$$
    \boxed{\;\Psi_{k+2}(x)=-\Psi_k''(x)+\frac{h}{1+hx}\,\Psi_k'(x)\;}
$$

seeded by $\Psi_0(x)=\Psi(x,0)$ above (even $k$: normal multipoles; odd $k$ is
the same recursion seeded from $\hat B_x(x,0)$ for skew).

The first correction has a compact closed form,

$$
    \Psi_2=(1+hx)\sum_{n\ge1}\frac{K_n}{(n-1)!}x^{n-1}=(1+hx)\,\hat B_y'(x,0),
$$

which shows immediately why the **dipole terminates**: that sum starts at
$n\ge1$ and is empty for pure $K_0$, so every $\Psi_k$ with $k\ge2$ vanishes and

$$
    \Psi=-K_0\left(x+\frac{hx^2}{2}\right)
$$

*exactly* — reproducing the bend potential of Section 5 with no truncation. For
$n\ge1$ the series does not terminate. The curved quadrupole, for example:

$$
    \Psi_0=-K_1\!\left(\frac{x^2}{2}+\frac{hx^3}{3}\right),\quad
    \Psi_2=K_1(1+hx),\quad
    \Psi_4=\frac{K_1h^2}{1+hx},
$$
$$
    \Psi_6=\frac{-3K_1h^4}{(1+hx)^3},\qquad
    \Psi_8=\frac{45K_1h^6}{(1+hx)^5}.
$$

**Three consequences for the implementation.**

1. **$\Psi$ is polynomial only for the dipole.** From $\Psi_4$ onward the terms
   carry $(1+hx)^{-m}$, inherited from the recursion's $h/(1+hx)$. Any
   implementation that assumes a polynomial potential is a straight-frame
   implementation.
2. **The $y$-truncation order is a convergence parameter**, like the step count
   `ns` — not a fixed choice. It should be exposed, defaulted from a measured
   error at the working aperture, and swept in the same convergence study.
3. **Curvature is free when there is no field.** All $K_n=0$ gives $\Psi\equiv0$,
   so a curved drift costs nothing beyond the exact drift map of Section 5. This
   is what makes $h$ safe to carry on every element rather than only on bends.

> **Implementation note: tabulate $\Psi$, not the field.** The kick needs
> $\partial_x\Psi$ and $\partial_y\Psi$, and it is tempting to tabulate
> $\hat B_x,\hat B_y$ instead, since the same recursion runs on the field. Do
> not. Truncating the *field* breaks the cross-derivative symmetry that makes
> the kick a gradient, and the map stops being symplectic at the truncation
> level — measured $1.5\times10^{-4}$ for a gradient dipole. Differentiating one
> truncated *potential* keeps the kick an exact gradient at any order, so
> truncation costs accuracy but never symplecticity ($7\times10^{-15}$).
>
> Relatedly, the straight closed form of Section 4.5 carrying a $(1+hx)$ factor
> is valid **only for a pure dipole** when $h\neq0$: for any other field
> $\partial_y\!\left[-(1+hx)\hat B_y\right]$ and
> $\partial_x\!\left[(1+hx)\hat B_x\right]$ differ by $h\hat B_x$, so it is not
> a gradient either.

**Verification.** The dipole solution reproduces Section 5's $\hat a_s$ to
$0$ ulp; the quadrupole PDE residual falls as $y^{k_{\max}}$ with truncation
order ($y^2$ and $y^4$ scaling confirmed, higher orders reaching the
finite-difference floor); the midplane field matches its definition to
$4\times10^{-13}$ for $h$ up to $0.9$; and $h\to0$ recovers
$-\Re\!\left[K_1w^2/2\right]$ to $5\times10^{-14}$.

**A polygon benchmark (2026-08-16).** An independent check by construction
rather than by limit algebra: $N$ *straight* quadrupole slices along the
chords of the arc, joined by half-angle yaw patches, must converge to the
curved magnet. Measured (testset "Curved magnets against straight magnets and
coordinate changes", $h=0.21$, $K_1=1.7$, $L=0.7$): with free-space patches
alone the polygon stalls at $1.3\times10^{-4}$ — the aggregate of field-free
wedges every joint leaves, since a straight magnet's map is
perpendicular-bounded — while rotating each slice's pole faces instead
($e_1=e_2=-\varphi/2$, the RBend face conversion at quadrupole order) makes it
converge like $1/N$ down to a floor of $1.1\times10^{-5}$ that is *pure
y-plane*, proportional to $y$, and quadratic in $h$
($1.12\times10^{-5}\to3.10\times10^{-6}\to9.29\times10^{-7}$ for
$h\to h/2\to h/4$): exactly the off-midplane correction
$\Psi_2=K_1(1+hx)$ that no straight quadrupole carries, isolated
experimentally. The zero-field control matches the curved drift to $2\times
10^{-16}$ at every $N$, and the $N{=}1$ drift case is the exact statement
that a curved drift is a coordinate change, with $z$ differing by exactly the
arc-minus-chord reference length.

### 4.5 The thin multipole kick

Splitting $H=H_{\rm drift}+H_{\rm kick}$ with $H_{\rm kick}=-\Psi$, a kick of
length $L$ is

$$
    \Delta p_x=L\,\partial_x\Psi=-L\,(1+hx)\,\hat B_y,
    \qquad
    \Delta p_y=L\,\partial_y\Psi=+L\,(1+hx)\,\hat B_x ,
$$

which for $h=0$ collapses to the complex form

$$
    \boxed{\;\Delta p_x-i\,\Delta p_y=-L\sum_{n\ge0}\frac{K_n+i\hat K_n}{n!}(x+iy)^n\;}
$$

The $hp_s$ term of Section 5 belongs to the **drift**, not the kick — it is the
frame rotation, present even at zero field.

> **There is no $1/(1+\delta)$ on the kick.** In the exact Hamiltonian the
> chromatic dependence enters only through the drift's
> $p_s=\sqrt{(1+\delta)^2-p_x^2-p_y^2}$. The familiar $K_1x/(1+\delta)$ form
> belongs to the *expanded* Hamiltonian; using it together with an exact drift
> double-counts chromaticity. (The fringe maps of Section 6 *do* carry
> $1/(1+\delta)$ explicitly, because they come from integrating across the edge
> where $p_s$ appears.)

## 5. Exact drift and exact sector bend

Both are integrable and share one interface: $h$ sets the frame curvature,
$b_0=qB_0/P_0$ sets the dipole strength, and **$h\neq b_0$ is allowed**. A drift
is $b_0=0$ with $h$ free; a sector bend on its design orbit is $h=b_0$; a
straight-frame bend is $h=0$, $b_0\neq0$.

The bend vector potential and Hamiltonian are

$$
    \hat a_s=-b_0\left[x-\frac{hx^2}{2(1+hx)}\right],
    \qquad
    H=1+p_z+b_0\left(x+\frac{hx^2}{2}\right)-(1+hx)\,p_s,
$$

with $p_s=\sqrt{(1+p_z)^2-p_x^2-p_y^2}$. Setting $b_0=0$ gives the drift.

Both maps share the same structure: $p_y$ and $p_z$ are constants, $(p_x,p_s)$
rotate through $hs$, and $y$ and $z$ follow from a single shared quantity
$\Delta$ with

$$
    y=y_0+p_y\,\Delta,\qquad z=z_0+s-(1+p_z)\,\Delta,
$$

the second following from the first by $p_y\to-(1+p_z)$. For the bend,

$$
    \Delta=\frac{hs}{b_0}-\frac{1}{b_0}\left[\arcsin\frac{p_x}{w}-\arcsin\frac{p_{x,0}}{w}\right],
    \qquad w=\sqrt{(1+p_z)^2-p_y^2},
$$

and for the drift $\Delta=\dfrac{(1+hx)p_x-(1+hx_0)p_{x,0}}{h\left[(1+p_z)^2-p_y^2\right]}$.

### 5.1 Verification

The closed forms were checked numerically:

| case | $\max\lvert J^{T}SJ-S\rvert$ | vs RK4 (4·10⁵ steps) |
|---|---|---|
| drift, $h=0$ | 2.6e-23 | — |
| drift, $h=0.35$ | 3.3e-16 | 4.2e-15 |
| bend, $h=b_0=0.3$ | 1.1e-16 | 3.2e-16 |
| bend, $h\neq b_0$ | 1.1e-16 | 3.5e-15 |
| bend, $h=0$ | 3.9e-16 | 1.9e-12 |

Symplectic to machine precision, and consistent with direct integration of the
canonical equations. The $1.9\times10^{-12}$ entry is RK4 truncation, not map
error.

### 5.2 Removable singularities — an implementation requirement

Both $h\to0$ and $b_0\to0$ are removable singularities of the closed forms, and
both are numerically unusable near the limit:

- the drift's $x=\dfrac{(1+hx_0)p_{s,0}-p_s}{hp_s}$ is $0/0$ as $h\to0$;
- the bend's $x=-\dfrac1h+\dfrac{p_s}{b_0}-\dfrac{1}{b_0h}\dfrac{\mathrm dp_x}{\mathrm ds}$
  diverges term-by-term as either goes to zero.

Measured: evaluating at $h=10^{-9}$ or $b_0=10^{-9}$ reproduces the limit to
only $\sim10^{-7}$ — five to eight digits lost to cancellation. Each element
therefore needs an explicit small-parameter branch (or a $\Delta$-form rewrite
that never forms $1/h$), with the crossover chosen from the measured error, not
guessed. This is a correctness requirement, not an optimization: a lattice with
one nearly-straight bend will otherwise produce silent garbage.

**Resolved, both halves (2026-08-02).** The $1/h$ half was done first, through
`_curv_sin` and `_curv_vers`. The $1/b_0$ half was not, and the prediction above
was exact: measured against the curved-drift limit, the error was
$1.0\times10^{-7}$ at $b_0=10^{-9}$, growing as $\approx1.5\times10^{-16}/b_0$
until at $b_0=10^{-15}$ the map returned $x=-0.0507$ where the answer is
$+0.1124$. Only $b_0$ *exactly* zero was safe, because `_body_step` sends it to
the drift; a weak thick dipole exceeded this note's own $10^{-12}$ working
tolerance below $b_0\approx1.5\times10^{-4}$, and nothing in the reference suite
could see it because every PTC case runs $b_0=0.18$.

`_lattice_bend` is now written as a departure from the $b_0=0$ state — the frame
turns by $hL$ and the momentum turns with it — which makes the factor of $b_0$
explicit instead of implicit in a $0/0$:

$$p_{x,r}=p_x\cos hL+p_{s,0}\sin hL,\qquad p_{s,r}=p_{s,0}\cos hL-p_x\sin hL,$$
$$p_{x,n}=p_{x,r}-b_0(1+hx)C_1,\qquad R=\frac{p_{x,n}+p_{x,r}}{p_{s,n}+p_{s,r}},$$
$$x'=x+(1+hx)\left(C_1R-C_2\right),\qquad \Delta=G\,\frac{\arctan b_0G}{b_0G},$$

with $G=(1+hx)C_1(p_{x,r}R+p_{s,r})/D$. The first follows from rationalising
$p_{s,n}-p_{s,r}$ through $p_{s,n}^2-p_{s,r}^2=p_{x,r}^2-p_{x,n}^2=b_0(1+hx)C_1(p_{x,r}+p_{x,n})$;
the second because the angle the dipole turns the momentum through is
$\arctan b_0G$, so $\arctan(u)/u$ finishes the job that $\sin(hL)/h$ started.
Error now falls linearly in $b_0$ with no floor, to $10^{-15}$ and the limit of
double precision. PTC agreement is unchanged at $5.0\times10^{-13}$.

**Resolved, the longitudinal half (2026-10-17).** Both rewrites above left the
path length on its direct form, $z'=z+L-(1+\delta)\Delta$, which subtracts two
numbers near $L$ to leave an excess of order $L(p_x^2+p_y^2)/2$. Measured
against the same kernels evaluated in `BigFloat` over a sweep of 100 particles
at $|x|,|p|\lesssim10^{-3}$, in ulps of $\max(|z|,|E|)$ with $E$ the excess
(the output $z$ itself can cross zero), $z$ carried 2835 ulp in the curved
drift ($h=10^{-3}$, $L=0.5$), 5190 in the bend ($h=b_0=0.3$, $L=2$), 4855 in
the solenoid ($k_s=1.7$, $L=1.3$) and 768 in the curved solenoid. Each kernel
now forms $E=(1+\delta)\Delta-L$ from the quantities that make it small and
applies $z'=z-E$:

- the curved drift, with $N=w^2\Delta$, $C_1=L+S_1$ and $S_1=(\sin hL-hL)/h$
  (a series for $|hL|<1$):
  $(1+\delta)N-Lw^2=L\,\dfrac{p_y^2p_{s,0}-(1+\delta)p_x^2}{(1+\delta)+p_{s,0}}+(1+\delta)\big[p_{s,0}S_1-p_xC_2+(x'p_x'-xp_x)\big]$;
- the bend, whose exit momentum is now $p_x'=\kappa C_1+\mathrm dp$ with
  $\kappa=h-b_0$ — the design orbit's exit momentum plus the particle's
  departure from it, so that a sector bend on its axis exits with $p_x'=0$
  exactly — and whose excess splits into the design orbit's own,
  $-\big(\kappa S_1+(\arcsin\kappa C_1-\kappa C_1)\big)/b_0$, the particle's
  departure $-\delta\varphi/b_0$ with $\delta\varphi$ the angle of
  $(p_s'+ip_x')(p_{s,d}-ip_{x,d})(p_{s,0}-ip_x)$ formed from $\mathrm dp$ so
  that no near-equal products meet, and $\delta\,\Delta$. Where
  $|b_0|\le|h|/2$ the two design terms tend to the same $u^3/6$ with opposite
  signs and the kernel kept the direct form (until plan step 9b, below). For the same reason the bracket
  of $x'=x+(1+hx)(C_1R-C_2)$ is formed as $C_1\big(R-\tan\tfrac{hL}2\big)$
  expanded in $p_x'+p_x$;
- the solenoid, $z'=z-L\,(P_x^2+P_y^2)/\big(p_s((1+\delta)+p_s)\big)$ in the
  kinetic momenta, and the curved solenoid's integrand
  $-\big((P_x^2+P_y^2)/((1+\delta)+p_s)+hx(1+\delta)\big)/p_s$.

Measured after: 4.7 ulp for the curved drift (the sweep's worst case, at
$h=0.35$; the $h=10^{-3}$ case quoted above reads 0.5), 15.6 for the bend, 0.5
for the solenoid and 2.1 for the curved solenoid — each bounded by its own pin
in the suite's "Cancellation-free longitudinal updates" testset and re-measured
at the suite's seed by the 2026-10-18 audit (U48); the bend's floor was
the deviation angle's rounding over $b_0$, 52.6 ulp at $b_0=0.05$ (removed by
plan step 9b, below). The bend's
$x'$ went from 5863 to 2.1 ulp and $p_x'$ from 1225 to 1.6 ($L=0.5$). The
price is two more roundings at the $hC_1$ scale in $p_x'$ as $b_0\to0$: 2.8
ulp of $p_x'$ against the drift at $b_0=10^{-15}$ where it was 0.4, which the
suite's pin carries as an explicit eight-ulp floor. The PTC reference cases
pass unchanged.

**Resolved, the weak bend (plan step 9b, unit WB, 2026-12-09).** The departure
term above, $-\delta\varphi/b_0$, divides the rounding of $\delta\varphi$, an
absolute $O(\epsilon\,p_x)$ (it is the angle of products of $p$-sized numbers),
by $b_0$, and $p_z\Delta$ cancels $p_z$'s share of it at $\epsilon\,p_zL$: a
weak bend's $z$ lost digits as $1/b_0$, CPU and CUDA alike, so no backend
comparison saw it. The rounding triage of 2026-12-08 measured
`SBendSpec(L=0.5, angle=a)` (2000 particles, 3 turns, $z$ from its 256-bit
result in ulps of $z$'s scale) at 282 / 149 (Float64 / Float32) for
$a=10^{-5}$, 45817 / 14595 for $10^{-7}$ and $2.69\times10^6$ /
$8.06\times10^5$ for $10^{-9}$; the curved-drift regime's direct
$(1+\delta)\Delta-L$ rounded at $\epsilon L$ (166 ulps at $h=2\times10^{-5}$,
$b_0=0.9\times10^{-5}$, one body step). The excess is now formed from the
in-plane chord, which carries no $1/b_0$. The in-plane motion is an arc of
radius $w/b_0$ through $\theta=b_0\Delta=\arctan b_0G$, of length $w\Delta$;
its chord $c_p$ joins the entry point $(x,0)$ to the exit point
$(x'\cos u-C_2,\;C_1+x'\sin u)$ in the entry frame's Cartesian coordinates;
and an arc is its chord times $F(\theta)=\dfrac{\theta/2}{\sin(\theta/2)}$, so
$b_0$ enters only through $\theta$, which vanishes with it ($F(0)=1$: the arc
is the chord). With the design orbit's chord $c_d$ and turn
$\theta_d=\theta+\delta\varphi$ ($x=p_x=p_y=\delta=0$, $w=1$, exit position
$x_d$, zero on a sector bend), and $(1+\delta)-w=p_y^2/((1+\delta)+w)$:

$$E=E_d+(c_p-c_d)\,F(\theta)+c_d\,\big(F(\theta)-F(\theta_d)\big)+\frac{p_y^2\,\Delta}{(1+\delta)+w},$$

$$c_p-c_d=\frac{(\delta x'\cos u-x)(D_X+D_{X,d})+\delta x'\sin u\,(D_S+D_{S,d})}{c_p+c_d},\qquad
F(\theta)-F(\theta_d)=\frac{\delta\varphi}{2}\,\frac{\mathrm{sinc}[\theta/2,\theta_d/2]}{\mathrm{sinc}\frac\theta2\,\mathrm{sinc}\frac{\theta_d}2},$$

with $\delta x'=x'-x_d$ formed from the departures ($\mathrm dp$, $p_{s,0}-1$,
$p_{s,n}-p_{s,d}$, $p_{s,r}-\cos u$; the plain difference would carry $x'$'s
own rounding, a few ulps of $|x_d|$, onto $z$) and
$\mathrm{sinc}[a,b]=(\mathrm{sinc}\,a-\mathrm{sinc}\,b)/(a-b)$ the divided
difference of $\sin a/a$, the series
$(a+b)\sum_{k\ge1}(-1)^kQ_k/(2k+1)!$, $Q_k=(a^{2k}-b^{2k})/(a^2-b^2)$
(`_sin_over_divdiff`). $\delta\varphi$'s rounding is now multiplied by about
$L(\theta+\theta_d)/24$ instead of divided by $b_0$. In the curved-drift
regime the same construction is taken against the frame's own arc (chord
$c_r=\sqrt{C_1^2+C_2^2}$, angle $u$, $c_rF(u)=L$ exactly):
$E=(c_p-c_r)F(u)+c_p\big(F(\theta)-F(u)\big)+p_y^2\Delta/((1+\delta)+w)$,
which at $b_0=0$ is the curved drift's excess. It cannot serve the departure
regime: near $b_0=2h$ its two terms are each of order $Lu^2/8$ with opposite
signs (F-161 again). Beyond the cancellation-free branch (a quarter turn per
step, or a particle whose `den` or `D` is not positive) $\theta$ may pass
$\pi/2$ and $x'$ is the direct form, so the excess keeps its former forms
there. The map is the same map: the two forms agree at 256 bits to
$4\times10^{-19}$ of $z$'s scale with the kernels' series as shipped (at
$h=0.3$, $b_0=-0.14$, $L=-0.4$, $|hL|=0.12$: the chord form evaluates
`_curv_vers`'s series, truncated at $u^{10}$ below $|hL|=0.125$, in $C_2$,
$\delta x'$ and $c_r$, where the old excess did not; $10^{-27}$ with that
series alone in closed form), and to $10^{-65}$ with every Float64-grade
series replaced by its closed form (review lead R1-4 of
plan step 9b: 8.4e-66 on the review's instances, 8.9e-75 on fix unit FXR's);
$x'$, $p_x'$, $y'$ are bitwise unchanged on the CPU. Measured, one body step on
the class point's 2000 particles against the 256-bit kernel, $z$ in ulps of its
scale, Float64 (Float32): a sector bend of $10^{-5}$, $10^{-7}$, $10^{-9}$,
$10^{-12}$ rad at $L=0.5$ from 238 (49.5), $2.08\times10^4$ (4860),
$1.61\times10^6$ ($2.69\times10^5$), $4.87\times10^8$ ($2.69\times10^5$) to
at most 0.5 (0.5); straight-frame and weak curved frames on both sides of the
switch from 161 to $1.73\times10^6$ to at most 0.5; the curved-drift regime at
$h=0.3$, $L=2$ from 112 / 29.4 to 13 / 9.1 ($b_0=0.14$ / $10^{-12}$; the
remainder is $x'$'s own rounding, 4.6 to 6.6 ulps of $x$'s scale, carried by
$\partial c_p/\partial x'$); strong bends unchanged within a fraction of an
ulp (sector 0.1 to 1.2 rad 0.50 to 0.57 against 0.53 to 0.88; straight-frame
$b_0L=0.2$, $0.6$ 1.27 / 2.82 against 1.13 / 2.53; $h=0.3$, $b_0=0.16$, $-0.3$
1.76 / 6.64 against 1.53 / 6.42, the design term's own rounding the larger
part). The seam with the drift `_body_step` takes at $b_0=0$: $z$'s jump at
$b_0=10^{-12}$ minus the exact jump went from $3.3\times10^9$ ($h=0$), 171
($h=2\times10^{-5}$) and 267 ($h=0.18$, $L=1.1$) ulps of $z$'s scale to 0.95,
0.97 and 7.7 (Float64). The suite holds the rewrite near exact ("A weak
bend's z is near its 256-bit result", and the weak-angle rows of the rounding
reader's instance set `_rounding_instances`, judged against their 256-bit
results by X); unit WB's report and the batch record carry
the element-level and CPU-against-CUDA numbers.

**The design orbit is formed at compile** (plan step 9d, unit SD). Every
quantity above that depends on $(h,b_0,L)$ alone, the design orbit of one body
step — $C_1$, $C_2$, $\cos u$, $\sin u$, $1+\cos u$, the design's exit momentum
$p_{x,d}=\kappa C_1$ and $p_{s,d}$, its excess $E_d$, its exit $x_d$ (with $K_d$
and $p_{s,d}+\cos u$), its chord's components and signed chord $c_d$, the
frame's own chord $c_r$ and $\mathrm{sinc}(u/2)$ — is formed once per body-step
length when the magnet is compiled (`_bend_step_design`, `_bend_body_design`:
one for a body taken in one step or at integrator order 2, two at order 4, the
Forest-Ruth drifts $D_1$ and the backward $D_2$ of the step, each at the length
the kernel forms in the element's type; the coefficients are one set consistent
in that type, `_forest_ruth_coefficients`: $d_1$ and $k_1$ rounded once,
$d_2 = 1/2 - d_1$ and $k_2 = 1 - 2k_1$ formed exactly, so $2d_1 + 2d_2$ and
$2k_1 + k_2$ are 1 in every precision; the simplification batch's second
session, unit U5) and stored on the runtime
(`LatticeMagnet`'s `design`), where the kernel had formed it per particle,
element and turn. For a Float32 or Float64 element each number is formed in
256-bit BigFloat from the element's stored parameters, with the helpers'
Float64-grade series replaced by series summed to the working precision (each
stopping at the first term the sum absorbs both ways, which returns the full
count's sum to the bit) or by closed forms where those do not cancel
(`_ExactForms`), and rounded once (`_formed_design`). The formation is memoized
on the element's type and the exact values it reads (`_DESIGN_MEMO`, fix unit
FX2: bounded at 4096 designs, first in, first out, about 300 bytes each), so a
ring's identical bends form once and a recompile that leaves a bend alone (a
knob moving a quadrupole, a `ReferenceRamp`'s recompile route) reads the stored
design back, bit for bit what a formation returns. A ForwardDiff dual's design
takes its value from its primal's memoized design (so the dual's value is the
Float64 element's to the bit) and its partials from `_ExactForms` in the dual
type itself (`_design_partials`: within $10^{-16}$ of the largest partial of the
256-bit dual's, second derivatives within $10^{-15}$); a complex step of either
is formed in the complex of BigFloat; every other number type (a 256-bit
reference) forms it in its own type with the kernel's helpers, the values its
kernel formed before, and `_lattice_bend(h, b0, L, x...)` without a design forms
it so on the fly (bitwise the former map on the CPU; the suite's accuracy pins
of this section hold the COMPILED bend, whose design is the 256-bit one). The map is the same map; a
bend's coordinates move by the design's former rounding, a few ulps of scale
(the fingerprint, against 53aa7dc: every magnet without a bend body
(`BEND = false`) bitwise on both backends, the bends' arrays by at most 20 ulps of scale
alone and 32.5 in the fused line, Float32 on CUDA). The excess's regime test
$|b_0|>|h|/2$ is read on the primal values (`_bend_departs`): read in a
ForwardDiff dual it took the tie $|b_0|>0$ at $h=0$, $b_0=0$ on the partials and
sent a partial of $+1$ to the $1/b_0$ departure form, $z$'s derivative NaN. The
compile's own `b0 == 0` test (below) is deliberately not read on the
primal: a $b_0$ perturbed at value 0 (a dual of nonzero partials, a complex
step) compiles to the bend, whose map carries the derivative in $b_0$ that the
drift, which does not read $b_0$, cannot (on the drift's route $\partial
p_x/\partial b_0$ of a quadrupole reads 0 against $-0.494$); the two values
differ by $7\times10^{-18}$, and by at most $1.1\times10^{-17}$ with a kick
dipole $k_{n,1}$ and pole faces or the dipole fringe, since the faces and the dipole fringe read the
magnet's whole dipole $b_0+k_{n,1}$ on both routes (Section 6.3, "Which dipole
the faces see"; until the simplification batch's unit UF they read $b_0$ alone
once $b_0\ne0$, and the two routes differed there by a face kick,
$4.8\times10^{-6}$ in $x$ at $e=0.05$).

Beyond $|hL|>\pi/2$ in one step the $b_0=0$ state runs *backwards* through the
rotated frame, so $p_{s,n}+p_{s,r}$ can vanish and the $\arctan$ difference
wraps. There is also nothing to protect there — no small-$b_0$ limit exists,
because such an element is unphysical without a field — so the direct forms are
kept for that case and are well conditioned in it.

**The `b0 == 0` test stays, and is purely a fast path, decided at compile.**
It had been read as a division-by-zero guard; it is not, and it never was only
that. Every quadrupole, sextupole, octupole, multipole and drift carries
$b_0=0$, as does every bend under `bend_model = :drift_kick` — which is what a
PTC comparison requires — so it is the common path, and it is what keeps their
integrable step at a few flops rather than the bend's trigonometry and two
square roots. With the rewrite the two paths agree at $b_0=0$ instead of one
being undefined there, so removing the test would now be correct, and slow.
Until plan step 7 (a) the test sat in `_body_step`, read per particle inside the
`nst` loops, so a straight magnet's kernel still compiled the untaken bend map
(on the RTX 4500 Ada a quadrupole at `nst = 1` cost 2.37 ns per
particle-element against 0.41 for a drift, thin quadrupole, drift;
`docs/history/bbscl_comparison_2026_11_22.md`, section 9.3). The compile now
makes it once, on the stored $b_0$, as the `BEND` type parameter of
`LatticeMagnet` (as `CURVED` decides the frame), and `_body_step` dispatches on
it: a magnet without a dipole in its exact map takes the drift with no bend map
compiled, and every particle takes the arm it took before. The branch had one
side effect on the device that is now spelled out: it kept CUDA from
contracting the straight drift's $x + (p_x/p_s)\,L$ and $y + (p_y/p_s)\,L$ into
one fma, so the device rounded them as the CPU does. The straight body's drift
(`_straight_body_drift`) forms those two products with `_mul_rn`, a product no
backend fuses (`mul.rn` on CUDA). A magnet WITH a dipole in its exact map keeps
the runtime test (its taken arm is always the bend, so it never paid
for the untaken one): its device kernel was the recorded one by construction
(until plan step 8 changed the maps it calls on purpose: the dead-particle
guard of the bend's and the wedge's direct branches and the composed face
momentum above, each move recorded with the fingerprint), because without the test the device's whole-kernel fma contraction moved a few
bend cases by tens of ulps in places no list of spelled products could be shown
to close. What is bitwise and what is not, against the tree before the change,
is the fingerprint `validation/lattice_magnet_fingerprint.jl` records: every
fingerprinted case on both backends (each route alone and a fused 20-element
line), the CPU everywhere; a larger fused CUDA kernel of straight magnets
(the 81-element BBSCL case L line) still moves in the last digits of its
moments, because only the runtime test itself reproduces the old kernel there.

### 5.3 Pole-face geometry: `ROT_XZ` and `WEDGE`

These two maps are what give a bend its pole-face angles, and therefore what
distinguishes a rectangular bend from a sector bend. They are **geometry, not
imperfections** — the angles are chosen by the magnet designer. They share
machinery with misalignments (both are Euclidean transformations), which is why
they live in PTC's `Sc_euclidean.f90`, but the role is different.

Without them: only a sector bend with faces perpendicular to the trajectory.
An RBEND *is* a sector body plus wedges at $e_1=e_2=\alpha/2$.

#### `ROT_XZ` — the field-free rotation

A rotation of the reference frame by $A$ about $\mathbf e_y$. Taking

$$
    \mathbf e_x'=\cos A\,\mathbf e_x+\sin A\,\mathbf e_s,
    \qquad
    \mathbf e_s'=-\sin A\,\mathbf e_x+\cos A\,\mathbf e_s,
$$

the momentum rotates as a vector, $p_x'=p_x\cos A+p_s\sin A$. The coordinates
are harder, because the new reference plane $s'=0$ is a *different plane in
space*: the particle must be drifted onto it. Along a field-free trajectory
$\mathbf r(s)=\bigl(x+\tfrac{p_x}{p_s}s,\;y+\tfrac{p_y}{p_s}s,\;s\bigr)$, the
condition $s'=\mathbf r\cdot\mathbf e_s'=0$ gives the crossing point

$$
    s^\ast=\frac{x\tan A}{P_T},
    \qquad
    P_T\equiv1-\frac{p_x\tan A}{p_s} .
$$

Evaluating there and projecting onto the new axes,

$$
    \boxed{\;x'=\frac{x}{\cos A\;P_T},\qquad
           p_x'=p_x\cos A+p_s\sin A,\qquad
           y'=y+\frac{p_y}{p_s}s^\ast,\qquad
           \Delta z=-\frac{(1+\delta)}{p_s}s^\ast\;}
$$

the last being minus the extra path length, since $z=s-\ell$ and the reference
does not advance during a rotation at a point.

*Verified:* reproduces PTC's `ROT_XZ` on $(x,p_x,y,p_y)$ to $2\times10^{-19}$,
and the longitudinal term to the same precision **with the opposite sign** —
the fourth independent sighting of PTC's longitudinal orientation
(Sections 2.1 and 6.4).

A useful consistency check: the curved drift of Section 5 has
$p_x=p_{x,0}\cos(hs)+p_{s,0}\sin(hs)$, which is this same rotation at $A=hs$. A
curved drift *is* a continuous sequence of frame rotations.

#### `WEDGE` — the rotation with the field on

Tilting a pole face adds or removes a wedge of dipole field. Two derivations,
which agree.

**From the vector potential.** Under the frame rotation the potential
$\hat{\mathbf a}=\hat a_s\mathbf e_s$ acquires a transverse component in the new
frame, $\hat a_{x'}=\hat a_s(\mathbf e_s\cdot\mathbf e_x')=\hat a_s\sin A$. With
the straight-frame dipole $\hat a_s=-b_1x$ (Section 4.4 at $h=0$), the *kinetic*
momentum rotates as a vector while the *canonical* one picks up the gauge term:

$$
    p_x'=\underbrace{p_x\cos A+p_s\sin A}_{\text{kinetic rotation}}
        \;\underbrace{-\,b_1x\sin A}_{\hat a_{x'}}
    =p_x\cos A+\left(p_s-b_1x\right)\sin A .
$$

So the *only* change from `ROT_XZ` in the momentum line is $p_s\to p_s-b_1x$,
which is exactly what the implementation shows.

**As a limit of the exact bend.** More powerfully, the whole map is the exact
sector bend of Section 5 in the limit

$$
    L\to0,\qquad h\to\infty,\qquad A=hL\ \text{fixed},
$$

an infinitesimally thin sliver subtending a finite angle — which is what a wedge
*is*. Every term follows. The bend's
$p_x=p_{x,0}\cos(hL)+\frac{\sin(hL)}{h}\left[-b_0(1+hx_0)+hp_{s,0}\right]$ tends
to $p_{x,0}\cos A+\sin A\,(p_{s,0}-b_0x_0)$ as $b_0/h\to0$; and the bend's
shared quantity becomes

$$
    \Delta=\frac{A+\arcsin\!\frac{p_{x,0}}{w}-\arcsin\!\frac{p_x}{w}}{b_1},
    \qquad w=\sqrt{(1+\delta)^2-p_y^2},
$$

feeding the same $y=y_0+p_y\Delta$ and $z=z_0-(1+\delta)\Delta$ as the bend.

*Verified:* the wedge map matches the exact bend at $L=A/h$ with error falling
as $1/h$ — $4.6\times10^{-5}$, $10^{-6}$, $10^{-7}$, $10^{-8}$ at
$h=10^3\ldots10^6$ — confirming the limit rather than an approximation to it.
And $b_1\to0$ recovers `ROT_XZ` with error $\propto b_1$
($1.9\times10^{-8}$ at $b_1=10^{-4}$), which the implementation also short-circuits
explicitly.

**The transverse position uses a cancellation-free form.** The bend's
$x=-\tfrac1h+\tfrac{p_s}{b_0}-\tfrac{1}{b_0h}\tfrac{\mathrm dp_x}{\mathrm ds}$
is $\infty-\infty$ in this limit, so it is rearranged to

$$
    x'=x\cos A+\frac{x\,p_x\sin2A+\sin^2\!A\left(2xp_s-b_1x^2\right)}
                    {p_s'+p_s\cos A-p_x\sin A},
    \qquad p_s'=\sqrt{(1+\delta)^2-p_x'^2-p_y^2},
$$

which is finite term by term. This is the same discipline Section 5.2 requires
of the bend itself, and it is worth copying rather than re-deriving.

**The momentum across a face is formed from the face's two maps together**
(plan step 8). `ROT_XZ(e)` turns $p_x$ by the face angle, so between it and
`WEDGE(-e)` the momentum carries an $O(\sin e)$ share of $p_s$, and the
wedge's $p_x\cos A+p_s\sin A$ cancelled two $O(\sin e)$ terms onto the
$O(p_x)$ result: thousands of ulps of $p_x$'s scale from the map's own 256-bit
evaluation at $e = 0.1$ (3585 on a bend, 5711 on a quadrupole's face without a
dipole, 8277 with every fringe and a quadrupole). Composed, with nothing acting
between the two maps, the rotation and the wedge give exactly

$$
    p_x' = p_x + b_1\,x_1\sin e,
$$

every $O(\sin e)$ term cancelling analytically. With maps between them
(the face curvature, the fringes, the wedge quadrupole: increments
$\delta p_x$, $\delta p_y$ at one $\delta$), the second rotation's momentum
is the composed value plus their effect,

$$
    p_x\cos A+p_s\sin A = p_{x,\mathrm{ref}} + \delta p_x\cos A
      + \sin A\,\frac{-\delta p_x\,(p_x+p_{x,a})-\delta p_y\,(p_y+p_{y,a})}{p_s+p_{s,a}},
$$

with $(p_{x,a},p_{y,a},p_{s,a})$ the state the first map left and
$p_{x,\mathrm{ref}}$ its exact rotation back (the face's input $p_x$ at the
entrance; at the exit $p_x + w\,[\cos A + \sin A\,(p_x'+p_{x,r})/(p_s'+p_{s,r})]$,
$w=-b_1x\sin A$, $(p_{x,r},p_{s,r})$ the field-free rotation of the wedge's
input), so the difference of the two square roots is a product of the maps'
own increments (`_composed_px`). The additive increments (the face curvature,
the wedge quadrupole, and the multipole fringe written as $p_x + \delta p_x$
between the two maps) carry their addition's rounding error, exact by
Fast2Sum, into the same sum. Measured after (one pass, the point's 400
particles, Float64): 3.0, 11.2 and 33.1 ulps of the same scale. Fix unit
FX-KR then wrote the soft-edge quadrupole fringe's multiplicative update as an
increment between the two maps as well (`dpx = c\,p_{x,r}\,\mathrm{expm1}(-f_1)
- s\,p_{y,r}\,\mathrm{expm1}(f_1)`, its rounding error carried likewise) and
used the restored increment in both terms of the sum above: every faced case
measured, the soft fringe running included, is within 7.1 ulps of its 256-bit
result since (a quadrupole with faces of 0.1 rad and va = 0.03 was 7772, a skew
quadrupole at 0.3 rad 23450). These increment forms are selected by the
pole-face bit, which `bend_fringe` sets without a face angle, so a bend with the
dipole fringe on and no face angle runs them too, at the same distance from
the exact result. In exact arithmetic the map is unchanged, so it stays symplectic.
Where the pair is the identity in exact arithmetic -- no dipole the faces see
($b_1 = 0$) and at most one multipole order, so every map between the two
rotations returns unchanged -- the compile leaves the pole-face maps out
(`_face_pair_is_identity`): a drift with faces tracks as the drift it is, where
the two rotations' rounding had left 8349 ulps of $p_x$'s scale at 0.1 rad.

Both maps are exactly symplectic — $1.4\times10^{-17}$ and $1.1\times10^{-16}$
under PTC's orientation, against $0.22$ under the other one.

**One more flag to pin, in newer PTC only:** `n_wedge`. MAD-X 5.03.06's PTC —
the generator of the committed reference,
`validation/reference/ptc_madx_5.03.06.tsv` — has no such switch and uses the
closed form above; the FOREST/Bmad PTC declares `n_wedge = 5` by default and
*integrates* the wedge in `|n_wedge|` steps of its own Yoshida composition
(`wyosh`, `wyoshik`, `wyoshid`), which gives different numbers at finite step
count, so a reference regenerated with a newer MAD-X must set `n_wedge = 0`
to agree with `_wedge`'s closed form at the `PTCConsistencyContract`
tolerance (`default_atol = 1e-11`). Same class of switch as `MODEL` and
`METHOD` (2026-10-18 audit, U48;
`docs/history/comprehensive_audit_2026_10_18_unit_reports/U48_report.md`).

### 5.4 The drift-kick body: the drift's turn composed with the kick in the step's design

Under `bend_model = :drift_kick` (PTC's `MODEL=1`) the dipole sits in the kick:
the compile moves $b_0$ into $K_0 = $ `kn[1]` and the body steps are the curved
drift of length $d$ (rotation $\alpha = hd$, $p_x' = p_x\cos\alpha + p_s\sin\alpha$)
and the kick of length $k$ ($p_x' = p_x - k(1+hx)K_0$). On a sector bend
($h = K_0$) the drift turns $p_x$ by about $\sin\alpha$ and the kick takes it
back, so every body step rounded $p_x$ at $\epsilon\sin\alpha$ and $x$ at
$\epsilon\,C_2$ (the design's excursion $C_2 \approx hd^2/2$) against a beam a
hundred times smaller. The rounding triage of 2026-12-08 measured it against
the 256-bit evaluation of the same map (one pass, 2000 particles of the
measurement point's beam, Float64): $p_x$ 2440 ulps of its scale and $x$ 556 at
$L = 1$, angle 0.1, `nst = 4`; 1450 and 739 at `nst = 1`; 6530 and 1520 at
integrator order 4, `nst = 3`; CPU and CUDA equally far, so no backend
comparison saw it ([`../history/rounding_triage_2026_12_08.md`](../history/rounding_triage_2026_12_08.md),
design signal 2). The splitting itself is physics (what a PTC comparison at finite
`nst` requires); only its rounding was at fault.

Plan step 9b (unit DK) carries the body step's $x$ and $p_x$ as their departures
from the step's **design**, an on-momentum particle that enters the step on the
axis with $p_x = 0$; since plan step 9d (units SD and O4) $z$ too, and the
design takes the kicks in full. Its momentum angle $\theta$ ($p_x = \sin\theta$,
$p_s = \cos\theta$) advances by $\alpha$ in a drift exactly, its $x$ follows
from the invariant $(1 + hX)\cos\theta$, which a drift conserves, and its $z$
loses the drift's path over the frame's arc. With $x = X + \xi$,
$p_x = \sin\theta + u$, $z = Z + \zeta$, the drift's departures are exact
identities in small quantities,

$$
u' = u\,c + \delta_s\, s,\qquad
\delta_s = p_s - \cos\theta = \frac{p_z(2+p_z) - (2\sin\theta + u)\,u - p_y^2}{p_s + \cos\theta},
$$
$$
\xi' = \xi\,\frac{p_s}{p_{s,n}} + (1 + hX)\,C_1\,\frac{u\cos\theta - \delta_s\sin\theta}{p_{s,n}\cos(\theta+\alpha)},
$$
$$
\zeta' = \zeta - C_1\,\frac{p_z(1+hX)\cos(\theta+\alpha) + (1+p_z)\,h\xi\cos(\theta+\alpha) - (1+hX)\,\delta_n}{p_{s,n}\cos(\theta+\alpha)},
\qquad \delta_n = p_{s,n} - \cos(\theta+\alpha) = -u\,s + \delta_s\,c,
$$

and $y' = y + p_y (1 + hx) C_1/p_{s,n}$ ($c, s = \cos\alpha, \sin\alpha$,
$C_1 = s/h$, $p_{s,n}$ the particle's exit $p_s$; the second from $(1+hx')p_{s,n}
= (1+hx)p_s$ for the particle and the design alike; the third from the drift's
path $\ell = (1+p_z)(1+hx)C_1/p_{s,n}$, the horizontal chord
$(1+hx)C_1/\cos(\varphi+\alpha)$ over the horizontal fraction of the momentum, and
the design's $(1+hX)C_1/\cos(\theta+\alpha)$; $z$ loses $\ell - d$). The kick of
the design is the body's FULL kick at its station, $\sin\theta' = \sin\theta -
kF(X, 0)$ with $F$ the kick's $x$-force (the pure normal dipole's $(1+hX)K_0$,
or the curved potential's $-\partial_x\Psi(X, 0)$, Section 4.4), so the
departure's kick is $u' = u - k\,(F(X + \xi, y) - F(X, 0))$, formed without a
term of the design's size: the pure normal dipole's is $-k\,h\xi K_0$ exactly
(on this route a curved frame sends every other content to the curved potential,
`_needs_curved_potential`; the compile asserts it), the potential's
$\xi\,Q(x) + \sum_{k\ge1} y^k R_{x,k}(x)$ with $Q$ the synthetic division of
the $y^0$ row's $x$-force at $X$ ($R_{x,0}(x) - R_{x,0}(X) = (x - X)Q(x)$, one
descending loop), the $y$ rows unchanged (normal content kicks $p_y$ by nothing
at $y = 0$; a skew content's $p_y$ kick at $y = 0$ is not taken into the design,
which is planar, and stays in the departure as before).

The design is the integrator's own trajectory of the on-axis particle through
one body step, so it has no closed form: it is formed by running the step's own
maps on that particle (`_dk_design`: the curved drift's formulas at $p_y = p_z =
0$, the body's kick at $y = 0$), and it is the same in every step and depends on
the element's parameters alone, so it is formed once per element, at compile
(`_dk_body_design`), and stored on the runtime (`LatticeMagnet`'s `design`, a
field of type `Nothing` on every magnet without a design): the stations
$(\sin\theta_k, \cos\theta_k, X_k, 1 + hX_k)$ after each kick, the base points of
the next maps, and the step's end $(P_{\rm end}, X_{\rm end}, Z_{\rm end})$; the
kernel ends the step at $p_x = P_{\rm end} + u$, $x = X_{\rm end} + \xi$, $z =
Z_{\rm end} + \zeta$. For a Float32 or Float64 element it is
formed in 256-bit BigFloat from the element's stored parameters (the step
`hstep` as the kernel forms it in the element's type; the curved potential's table
re-formed in that precision from the stored `kn`, `ks` and $h$, since the stored
table's own rounding would enter the design's kicks first-order), the kernel's
Float64-grade series replaced by series summed to the working precision or by
closed forms where those do not cancel (`_ExactForms`), and each number rounded
once, memoized as the exact bend's is (section 5.2); a complex step of either in
the complex of BigFloat (the design's end is a small difference of large terms,
and a complex step formed in its own type read $10^{-13}$ of the largest
derivative from the dual's); a ForwardDiff dual's value is its primal's memoized
design and its partials are formed in the dual of 128-bit BigFloat (fix unit FX2:
in the dual of Float64 an angle's partial reads $1.4\times10^{-13}$ of the
largest, the drift's turn and the kick's design term moving together, while at
128 bits, and even at 80, every tracked derivative the suite checks is the
256-bit dual's to the bit); for a 256-bit reference it is formed in that type
with the kernel's own helpers. It is the exact design of the
step's exact lengths, each drift turning by its exact $hd$: the kernel's drift
turns the departure by $hd$ rounded in the element's type, an error carried only
on the departure's small size, and the design restores the exact turn at every
step; a design run through the kernel's rounded turns instead was itself the
rounded map, its error coherent over steps and turns (three turns, $p_x$ 6.9 to
157 ulps of scale on a sector body at `nst = 3`, 8.2 to 2580 at order 4; plan
step 9d unit SD). A rounded station costs only a second-order error (the
departures' maps are exact differences of the step's maps at whatever base point
they are handed, so a station enters as the point a difference is taken at); the
end values enter first-order, each rounded once.

Plan step 9b's design took only the kicks' constant $-kK_0$ and was formed in
closed form from small terms ($\theta_{\rm end} = (h - K_0)D + K_0(D - K) +
\sum_k\rho_k$, $\rho_k$ each kick's nonlinearity in angle, and $X_{\rm end}$ from the
product of the kicks' scalings of $(1+hX)\cos\theta$;
[`../history/design_signals_2026_12_10.md`](../history/design_signals_2026_12_10.md)).
The kicks' $x$-linear terms at its stations, the gradient's $k_1X_k$ and the
dipole's own $hX_kK_0$, stayed in the departure $u$. At order 2 the one kick's
term does not cancel; under the Forest-Ruth integrator the three kicks ($1.35$,
$-1.70$, $1.35$ of the step) make them of order $q = |g|\,|h|\,\mathrm{hstep}^3$
each ($g = k_1 + hK_0$ the kick's $x$-gradient on the design) while their net is
Forest-Ruth's quadrature of the integrator's own design excursion, thousands of
times smaller ($1.15\times10^{-3}$, $-2.31\times10^{-3}$, $1.15\times10^{-3}$, net
$-4.1\times10^{-7}$ at angle 0.1, $k_1 = 1$, `nst = 3`), so $u$ rounded at their
$\epsilon$: category B, three turns on the point's 400 particles 474 / 413 ulps of
$p_x$'s scale from the 256-bit result there (Float64 / Float32), 3760 / 3590 at
angle 1.2, `nst = 6`, $k_1 = 3$, and CPU against CUDA up to 4980.5 / 5411.5 (plan
step 9b fix unit FXR, the review's lead R1-2). The net has no closed form from
small quantities (evaluated in the precision from the stations it is itself 89 /
160 ulps of a $p_x$ of $4.25\times10^{-5}$ per step from its exact value), which
is why the full-kick design is formed numerically in extended precision rather
than composed in the kernel.

The map is the old one in exact arithmetic: in 256 bits the composed body and
the plain body (the same fields through `_body_step` and `_step_kick`) agree to
the series they evaluate differently, at most $3.7\times10^{-20}$ of a
coordinate's scale over three turns (a pure dipole at 0.6 rad per step; below
$4\times10^{-22}$ wherever the drift turns less than 0.1 rad), and the
phase-1 probe of plan step 9d unit O4 holds the full-kick body equal to the
constant-only one to $10^{-71}$ .. $1.6\times10^{-27}$ of scale with `_curv_vers`
and `_curv_sin` in closed form for BigFloat (17 instances: $L < 0$, both orders,
the window's edges $K_0 = h/2$ and $3h/2$, a curved quadrupole, a curved multipole
through the potential, $k_2 = 20$, a skew gradient, faces with FINT, a pure dipole
at 0.6 rad per step; suite: "The drift-kick body is the plain body's map in exact
arithmetic, at both integrator orders").

Measured (unit O4, the class point's 400 particles, CPU, each coordinate in ulps
of its scale from the 256-bit result): one pass, fix unit FXR's grid of 118
order-4 instances (angle 0.03 to 1.2 per pass, `nst` 1 to 6, $k_1$ $-3$ to 3 and
$k_2$ 5 to 20, $q \le 0.25$, $|g|\,\mathrm{hstep}^2 \le 1$) every instance within
67 in both precisions where the constant-only design read up to 853; the review's
instance $p_x$ 6.3 / 7.2 (112 / 192 before); unit DK's order-2 cases unchanged
(within 10). Over three turns the grid's worst (angle 1.2, `nst` 6, $k_1 = 3$) is
770 / 1161 (3763 / 3590 before), the review's instance 56 / 55 (474 / 413), a pure
dipole at 0.6 rad per step $z$ 92 / 140 (120 / 342). What three turns leave above
64 is not a design term: the point's beam collapses in scale at its third turn
(at the grid's worst $p_x$'s scale falls from $1.7\times10^{-3}$ to
$4.4\times10^{-5}$ while the absolute error stays $5\times10^{-18}$), and no kernel
that holds the state in its precision between body steps can do better there: the
256-bit body with the state rounded to the precision after every step is itself
132 / 135 ulps from exact at the grid's worst, 263 / 302 on an order-2 twin (unit
O4's floor probe; the composed body is 2.4 to 4 times above the floor of rounding
only its six departures after every sub-map). The envelope of the exact map
under one-ulp perturbations of the state at every turn boundary (not only the
input's) reads 13.5 to 58.5 on exactly those instances, and every grid instance
is within 64 times it.

The route is decided at compile (`_dk_route`, the `BEND = :drift_kick` type
parameter of `LatticeMagnet`): a curved frame, no dipole in the exact map, a
normal dipole in the kick with $|h - K_0| \le |h|/2$, and a design that exists:
the full-kick design's particle, which is the on-axis particle, survives the step
(every $|p_x| < 1$ after a kick, every drift's exit forward; since plan step 9d
read on the full kick, so a pure dipole of 1.6 rad in one step, whose constant-only
design existed while its on-axis particle died, keeps the plain body). Outside
the $K_0$ window the plain body's $p_x$ is of the size of $(h - K_0)L$ and it is
accurate (5.8 ulps at $h = 0.1$, $K_0 = 0.0499$); plan step 9b set the window
where its closed-form design's $1/h$ grew (10200 ulps of $x$'s scale at $h =
10^{-6}$, $K_0 = 0.1$); the formed design has no $1/h$, but the window is kept as
measured. A straight frame turns nothing; a curved drift or a curved quadrupole
without $K_0$ turns $p_x$ by $\sin\alpha$ for real. Those keep their kernels bit
for bit (`validation/lattice_magnet_fingerprint.jl`: every case but the
drift-kick bends and the fused line that holds one).

The cross-backend class was a regime of its own at each integrator order
until the rounding simplification batch (its own bound under the Forest-Ruth
integrator, and at order 2 since plan step 9d fix unit FX1; as judged since,
below), measured where the kick is the dipole
and a normal gradient, $q \le 0.25$ rad per step, $|g|\,\mathrm{hstep}^2 \le 1$
and the frame turns at most 1.2 rad per pass under Forest-Ruth and 1 rad at
order 2, UNMEASURED beyond; above $q \approx 0.25$ the point's beam dies within
three turns (at 0.8 rad in one step, a pure dipole, on the first pass), where
the `:exact` model keeps it. The compile's warning (`_warn_dk_large_step`,
under Forest-Ruth since plan step 9d and at order 2 too since the rounding
simplification batch's second session, unit U7) does not read that edge: since
the batch's unit U6 it judges survival against the magnet's `:exact`
twin (its kick's dipole moved into the exact map, $b_0 + K_0$), warning where a
probe $10^{-4}$ off the axis in $x$ and $y$ is lost within 30 passes of the
magnet repeated alone while the twin keeps it at least twice as long ("lost":
beyond 0.1 m in $x$ or $y$, or not finite, for both models, a chamber-like
amplitude since the batch's third session, unit F5; 1 m before), and naming
the smallest `nst` at the magnet's own order at which that no longer holds (on
1.2 rad in one step under Forest-Ruth, 3;
the design term $q$ missed losses at $q = 0$ and $q = 0.216$ and fired on
magnets whose beam lives; measured on fix unit FX1's grids,
`docs/history/simplification_batch_s1_2026_12_11_evidence/U6/`). At order 2 the
same criterion, measured before it was widened
(`docs/history/simplification_batch_s2_2026_12_11_evidence/U7/`), leaves 5 of
the 103 magnets of FX1's order-2 grids that lose where the twin keeps everything
silent and warns on none of the 1082 whose drift-kick model keeps everything; on
an independent order-2 grid ($K_0$ off $h$ by $10^{-3}$ to $10^{-1}$, $L$ 0.5 and
2, `nst` 1 to 16) 1 of 95 and none of 2114. What it does not judge at order 2: a
rectangular dipole repeated alone (faces $e_1 = e_2 = \alpha/2$) is a drift in
$x$ ($\cos\mu_x = 1$ under `:exact`), so the drift-kick design's per-pass
residual (its on-axis particle leaves with $p_x \approx -2.6\times10^{-3}$ after
one 0.25 rad step) grows pass after pass and loses the probe or the beam where
the twin keeps both, a loss of the repeated element's marginal optics that the
30 passes leave silent when it comes later (22 of the 46 losses of the
independent grid's rectangular bends: the probe lost at pass 31 to 100, or the
beam alone); and
on magnets whose kick dipole is off $h$ the twin often "kept" the probe only on
an orbit 0.1 to 1 m off the axis under the 1 m loss rule U6 and U7 measured with
(212 of the 2436 warnings on their grids, at both orders), which the 0.1 m rule
counts lost: none remain, and against a truth read at 0.1 m it leaves silent 14
of the 662 losses the twin does not share, where the 1 m rule left 431
(`docs/history/simplification_batch_s3_2026_12_12_evidence/F5/`). The check
judges one magnet repeated alone, so a coarse step that moves a ring's optics
while each magnet survives is not its to see (three silent ring losses and three
false alarms at order 2, U7); a ring-level comparison against the `:exact` ring
is a later analysis (`docs/todo.md`, "A single-magnet survival check cannot see
the drift-kick step moving a ring's optics"). A
magnet in the window whose full-kick design does not
exist compiles to the plain body, which kills the design's own particle, the
on-axis one, too, and is UNMEASURED as well at either order (`_dk_design_dies`).
Two edges come first at both orders (fix unit FX1, the second review pass's
leads R2-1 and R2-4). The drift-kick model's own on-axis particle leaves the axis
by the design's exit in every step and by $(h - K_0)L$ per pass, and a
defocusing gradient or a large turn per step carries it off, with the point's
beam, a small cloud around it: on FX1's grids ($K_0/h$ from 0.5 to 1.5, angle
0.01 to 1.4 per pass, `nst` 1 to 8, $k_1$ from $-3$ to 3, 7722 instances per
order) 921 order-2 and 1130 order-4 drift-kick instances lost their beam within
three turns, 921 and 667 of them under a measured class, and every one had lost
that particle or carried it to $\max(|p_x|, |hx|) \ge 0.53$, while every living
instance kept it finite; the classes were UNMEASURED once it passed 0.4
(an edge read by tracking that particle through the magnet for the class's
turns; since the rounding simplification batch the survival check
`_lattice_survives`, below). And a kick dipole off the
frame's curvature with a gradient moves the beam's centre through the gradient:
CPU against CUDA up to 38432 / 35840 ulps of scale at $K_0 = h/2$ under
Forest-Ruth on living beams, 27520 / 29952 at order 2, so the regimes held
$|h - K_0| \le 0.001\,|h|$ (an edge of those classes), within which they
read as at $K_0 = h$. (The `:exact` twins off the curvature read 2048 to 6720 and
the plain body just outside the window up to 4665 with beams that die: the curved
body's 128 is no measurement there either, a finding for that class.) With the
full-kick design (plan step 9d unit O4) CPU against CUDA, at 400, 1024, 2000 and
10000 particles and every turn count up to 3, every instance alive, reads under
Forest-Ruth at most 1216 ulps of scale in Float64 and 1280 in Float32 over FX1's
grid (unit O4's: 1216 / 960; 4980.5 / 5411.5 under the constant-only design),
the review's instance 67 / 88.5 (390 / 452), so the bound is 8192 in both
(32768 before O4, 8192 / 4096 from O4 to FX1); at order 2 at most 1472 / 1952
(angle 0.3, `nst` 4, $k_1 = 1$, $K_0$ at the mismatch edge; 1344 / 1536 at $K_0 =
h$), 8192 in both, where until FX1 it read the curved body's 128 that the
backends violated on living beams (lead R2-1: 680 / 944 at angle 0.3, `nst` 6,
$k_1 = 1$, each backend as far from its 256-bit result). The curved body's 128 is
not reached there, for the floor reason above (263 / 302 on an order-2 twin).
Beyond the order-2 regime's edges the grid read up to 2944 / 2816
($|g|\,\mathrm{hstep}^2 = 3$) and 4864 / 4608 (1.2 rad per pass). A skew
gradient, a skew dipole or a sextupole and beyond stay UNMEASURED at both orders
(fix unit FXR, lead R2-1; at order 2 since FX1): the full-kick design carries a
normal sextupole's design terms (unit O4's grid held 114 instances inside the range
and 4 with $k_2$ 5 and 20 outside it, those reading at most 31 CPU against CUDA,
one between them, $k_1 = 1$, $k_2 = -10$, 137 in Float32: lead R2-9), but a skew
content's $p_y$ kick at the station stays in the departure (the design is planar;
$y$ 112 / 187 ulps of scale from exact on the skew row over three turns), and no
$k_2$ grid with its survival has been run. The dipole alone keeps the curved
body's 128 up to 0.07 rad per body step under Forest-Ruth ($|h|$ times
$D_1\,\mathrm{hstep}$) and 0.05 at order 2 ($|h|\,\mathrm{hstep}/2$), at any
$K_0$ in the window: every such pure dipole within 35 / 60 and 22 / 51 ulps of
scale CPU against CUDA (the tiny-turn Float32 ones highest, where the `:exact`
sector bend reads 2: within 128, not within its four-fold margin); above it
the pure dipoles read up to 166 / 178 under Forest-Ruth (angle 1, `nst` 8; at
1.2 rad per pass 58 / 54 and 88 / 106 in $z$) and 272 at order 2 (angle 1,
`nst` 2), so they keep the regime's bound, and a normal gradient takes it at any
strength.

*As judged since the rounding simplification batch* (2026-12-12;
`../design/rounding_simplification.md`, sections 4 and 6). The classes, bounds
and edges of the two paragraphs above are plan step 9d's record: the batch
removed them with every per-kind cross-backend class. A drift-kick body is
judged as any instance by the rounding reader (`_rounding_read`): G, CPU against
CUDA within $32\max(\mathrm{env}_T, 1)$, and X, each arm within
$C_A(P)\max(\mathrm{env}_X, 1)$ of its 256-bit result,
$C_A(P) = \max(64, 16\sqrt{P})$ for $P$ element passes, every distance in ulps
of the element-boundary scale; each row of the instance set runs for the turns
its lattice magnets survive (`_lattice_survives`: five probes, the on-axis
particle and four at the beam's amplitudes, through the magnet for the turns,
their largest $|p_x|$, $|p_y|$, $|hx|$, $|hy|$ at most 0.25 and none lost, a
field-free curved frame exempt), which replaced the design-departure edge. Two causes stay declared B's
(`DeclaredClass` beside the kernel, `src/elements/lattice_magnets.jl`, each with
its open `docs/todo.md` row): a kick carrying more than the dipole and a normal
gradient (a skew gradient, a sextupole) at either integrator order, 2048 / 1024
ulps from exact (Float64 / Float32), and a curved body with kicks of 32 or more
body steps (20 or more in Float32), 4096 / 8192 from exact and 4096 CPU against
CUDA in Float32, each bound the worst on the tree that states it times four,
rounded up to a power of two
(`../history/simplification_batch_s3_2026_12_12_evidence/F2/`). Neither B is
monotonic in its guard's quantity: a skew body reads B from k1s 0.01 under
Forest-Ruth and a 1 m body at some step counts between 48 and 64 but not at
others, so each guard sits where no B lies beyond it on a dense scan, not at a
B's first reading on one body
(`../history/simplification_batch_s3_2026_12_12_evidence/F7/`).

## 6. Fringe fields, as PTC implements them

Decoded from the PTC source shipped inside MAD-X
(`libs/ptc/src/Sh_def_kind.f90`): `MULTIPOLE_FRINGER:4492`,
`FRINGE_dipoleR:4838`, `FACER:4799`, `FRINGE2QUADR:5070`, `EDGER:5285`,
`fringe_TEAPOTr:12641`. Line numbers are for the `master` branch at the time of
writing and are given so the claims here can be re-checked, not relied on.

### 6.1 Three independent mechanisms

PTC applies up to three unrelated fringe maps at each magnet face, gated
separately:

| routine | what it models | gate |
|---|---|---|
| `EDGE` | dipole pole face: rotation, face curvature, `FINT`/`HGAP`, wedge | always, unless killed |
| `MULTIPOLE_FRINGE` | hard-edge multipole fringe (Forest–Milutinović), **all orders** | `k%FRINGE` or `permfringe∈{1,3}` |
| `FRINGE2QUAD` | soft-edge quadrupole fringe (`VA`, `VS`) | `permfringe∈{2,3}` |

They are applied in that order at the entrance and in **exactly the reversed
order** at the exit, with the charge sign flipped ($\sigma=+q$ entering,
$-q$ leaving). That is the conjugation-sandwich structure independently arrived
at for our element compilation, so PTC's layout maps onto ours without
rearrangement.

`KILL_ENT_FRINGE` / `KILL_EXI_FRINGE` disable a face entirely; `DIR` handles
reverse propagation by swapping which face is which.

### 6.2 Generic multipole hard-edge fringe

**Why a hard edge must have a fringe at all.** The hard-edge ansatz — a
two-dimensional potential $\hat a_s(x,y)$ multiplied by a step $g(s)$ — is *not*
a solution of Maxwell's equations. Writing $\hat B_y+i\hat B_x=g(s)F(w)$ with
$F$ analytic, the transverse divergence vanishes identically, but

$$
    (\nabla\times\mathbf B)_x=\partial_y\hat B_s-\partial_s\hat B_y=-g'(s)\,\Re F\neq0 .
$$

Curl-freedom therefore *forces* a longitudinal field

$$
    \hat B_s=g'(s)\,\Im\!\left[G(w)\right],\qquad G'(w)=F(w),
$$

the harmonic conjugate of the two-dimensional potential. As $g'\to\delta(s)$ the
field diverges while its integral stays finite: **the fringe is the residue of
that delta function.** It is not a refinement that can be switched off — a
magnet with no fringe violates Maxwell.

**The generator.** A nonzero $\hat B_s$ requires transverse vector-potential
components. Expanding the Hamiltonian to first order in them,

$$
    H=-\hat a_s-\sqrt{(1+\delta)^2-(p_x-\hat a_x)^2-(p_y-\hat a_y)^2}
     \;\simeq\;-\hat a_s-p_s-\frac{p_x\hat a_x+p_y\hat a_y}{p_s},
$$

and integrating across a vanishing edge, $\int\hat a_s\,\mathrm ds\to0$ and
$\int p_s\,\mathrm ds\to0$ (bounded integrands over zero length) while
$\mathcal A_{x,y}\equiv\int\hat a_{x,y}\,\mathrm ds$ survives. The fringe map is
therefore generated by

$$
    \boxed{\;f=-\frac{p_x\mathcal A_x+p_y\mathcal A_y}{p_s},\qquad p_s\to1+\delta\;}
$$

**This is what "exact in $(1+\delta)$" means** in the Forest–Milutinović title:
first order in the transverse vector potential, all orders in $(1+\delta)$.

Because $f$ is **linear in the momenta**, its flow is a *point transformation* —
the coordinates shift by functions of the coordinates alone and the momenta
follow by the inverse-transpose Jacobian. That is exactly the structure of the
implementation below, and it is why the map is exactly symplectic rather than
symplectic to some order.

**The integrated potential in closed form.** Comparing $:f:x=\partial
f/\partial p_x$ with PTC's coordinate update identifies $F_x=\mathcal A_x$ and
$F_y=\mathcal A_y$, and the loop below sums to

$$
    \boxed{\;\mathcal A_x+i\mathcal A_y=\sum_n\frac{-\sigma\,w}{4n(n+1)}
      \Big[(n+1)\,\overline{c_nw^{\,n}}-c_nw^{\,n}\Big],
      \qquad c_n=b_n+ia_n,\quad w=x+iy\;}
$$

with $\sigma=+q$ entering the magnet and $-q$ leaving.

*Verified:* the closed form agrees with PTC's loop to $9\times10^{-19}$; it
satisfies the Maxwell constraint

$$
    \partial_x\mathcal A_y-\partial_y\mathcal A_x=\frac{\sigma}{n}\,\Im\!\left[c_nw^{\,n}\right]
$$

— the integrated $\hat B_s$ — to the finite-difference floor for $n=1\ldots4$;
it reduces at $n=2$ to Forest–Milutinović; and the assembled map is symplectic
to $10^{-11}$ (also a finite-difference floor). The residual freedom
$\mathcal A\to\mathcal A+\nabla\chi$ is a gauge choice, and the form above is
PTC's.

**PTC's `BN`/`AN` arrays are 1-indexed**: `BN(1)` is the dipole, `BN(2)` the
quadrupole. This is the $b_n$ indexing of Section 4.2, *not* the 0-indexed
$K_n$ of Section 4.1 — a third convention in the same code path.

For each order $n$ up to $\min(\texttt{NMUL},\texttt{HIGHEST\_FRINGE})$,

$$
    U_n+iV_n=\frac{-\sigma}{4(n+1)}\,(b_n+ia_n)\,(x+iy)^n ,
$$

$$
    F_x=\sum_n\left[U_nx+\frac{n+2}{n}V_ny\right],
    \qquad
    F_y=\sum_n\left[U_ny-\frac{n+2}{n}V_nx\right].
$$

With $d=1/(1+\delta)$ the map is a **canonical point transformation**, exact,
not a truncated Lie exponential:

$$
    x\to x-F_xd,\qquad y\to y-F_yd,
$$
$$
    \begin{pmatrix}p_x\\p_y\end{pmatrix}\to J^{-T}\begin{pmatrix}p_x\\p_y\end{pmatrix},
    \qquad
    J=\begin{pmatrix}1-d\,\partial_xF_x & -d\,\partial_yF_x\\[2pt]
                     -d\,\partial_xF_y & 1-d\,\partial_yF_y\end{pmatrix},
$$
$$
    z\to z-\left(p_x^{\rm new}F_x+p_y^{\rm new}F_y\right)d^2 .
$$

Symplecticity is exact because $J$ is formed analytically inside the same loop
and inverted in closed form; the longitudinal term uses the **updated**
momenta. Under `TIME=TRUE` the only change is that $d$ is computed as
$1/\sqrt{1+2p_t/\beta_0+p_t^2}$ — the same number by a different route — and the
longitudinal update carries an extra $(1/\beta_0+p_t)$ factor.

**Quadrupole specialization.** Setting $b_2$ alone and expanding the sum gives

$$
    F_x=-\frac{b_2}{12}\left(x^3+3xy^2\right),
    \qquad
    F_y=+\frac{b_2}{12}\left(y^3+3x^2y\right),
$$

which is the Forest–Milutinović generator
$f_q=\frac{K_1}{12(1+\delta)}\left[-(x^3+3xy^2)p_x+(y^3+3yx^2)p_y\right]$.
The general-$n$ formula above therefore covers quadrupole through octupole and
beyond with one implementation — the same conclusion the general-multipole Core
design reached from the field side.

> **Do not double-count the dipole.** When `BEND_FRINGE` is set, the $n=1$
> **normal** component $b_1$ is excluded from this sum — only the skew $a_1$
> contributes — because `FRINGE_dipole` already handles it.

### 6.3 The dipole face has seven components, not one

At the entrance of a sector bend (`fringe_TEAPOTr`, `DIR=1`, `EDGE(1)≠0`), in
order:

1. **`ROT_XZ(e)`** — an exact coordinate rotation through the pole-face
   angle (Section 5.3).
2. **`FACE(H)`** — pole-face curvature $H$ ( `H1`/`H2` ):
   $$\Delta p_x=\frac{\sigma b_1H}{2}\left(x^2-\frac{y^2}{\cos^3e}\right),
     \qquad \Delta p_y=-\frac{\sigma b_1H}{\cos^3e}\,xy .$$
3. **`FRINGE_dipole`** — the `FINT`/`HGAP` map, Section 6.3.1.
4. **`MULTIPOLE_FRINGE`** — Section 6.2.
5. **`FRINGE2QUAD`** — Section 6.4.
6. **Combined-function wedge** — the quadrupole component seen through a
   tilted face:
   $$\Delta p_x=e\,b_2\left(w_1x^2-\tfrac{w_2}{2}y^2\right),\qquad
     \Delta p_y=-e\,b_2\,w_2\,xy$$
   with `wedge_coeff` $=(w_1,w_2)$, **or**, if fringes are off and
   `MAD8_WEDGE` is set, the MAD8 form $\Delta p_x=e\,b_2(x^2-y^2)$,
   $\Delta p_y=-2e\,b_2xy$.
7. **`WEDGE(-e)`** — the exact geometric wedge (Section 5.3).

The exit repeats all seven in reverse. Steps 1, 2, 6 and 7 have no analogue in
a straight magnet; a "dipole edge" implemented as pole-face focusing alone
reproduces none of them.

**Which dipole the faces see.** The $b_1$ of steps 2, 3 and 7 (and of SAD's
hard and soft edges, Section 6.3.3) is the magnet's whole normal dipole,
$b_1=b_0+k_{n,1}$: the integrable map's $b_0$ plus the kick's $k_{n,1}$
(`_bend_strength`; $b_0$ where the magnet has no $k_n$). `bend_model` decides
only which side of the splitting carries the dipole (`:drift_kick` folds $b_0$
into $k_{n,1}$ at compile), so the `:exact` and `:drift_kick` forms of one
magnet see the same faces and differ by their integration alone (the
simplification batch's unit UF, the owner's answer 2 of 2026-12-11; the suite's
testset "The pole faces and the hard-edge dipole fringe read b0 + kn[1]": the
twins within $2\times10^{-12}$ at $n_{st}=64$, order 4, where they differed by
a face kick, $2.0\times10^{-6}$ in $p_x$ at $e=0.05$, while the faces read
$b_0$ alone once $b_0\ne0$). This is PTC's convention, read in the source on
this host (MAD-X 5.03.06 `libs/ptc/src/`, and Bmad's `forest/code/`, line
numbers in that order): the SBEND's dipole is the frame's curvature plus the
given dipole, `POTTILT%K(1)=POTTILT%B0+POTTILT%K(1)` (`Sn_mad_like.f90:1626`;
`:1716`), stored as `BN(1)` (`S2%BN(I)=flip*S1%K(I)/FAC(I)`,
`Sn_mad_like.f90:2744`); the exact sector bend's faces (`fringe_TEAPOTr`,
`Sh_def_kind.f90:11267`; `:14019`) call `FACE(EL%P,EL%BN,EL%H1,X,k)`, which
resolves to `NEWFACER` (`:3650`; `:5358`; the generic `FACE` at `:444`; `:776`),
`FRINGE_dipole(EL%P,EL%BN,...)` (`FRINGE_dipoleR`, `B=EL%CHARGE*BN(1)` at
`:3800`; `:5511`) and `WEDGE(...,EL2=EL)` (`wedger`,
`B1=EL2%P%DIR*EL2%P%CHARGE*EL2%BN(1)` at `:13020`; `:16256`), all reading
`BN(1)` whichever body the step takes (`SSECH1R` `:10467`; `:12890`: `Sprot`,
the drift-kick body, under `EL%DRIFTKICK`, `SSEC`, the exact sector map,
otherwise); the straight-frame kinds' `EDGER` (`:4207`; `:5929`) passes the
same `BN` to `FACE` and `FRINGE_dipole`; and `MULTIPOLE_FRINGER` keeps only
`AN(1)` at $J=1$ under `BEND_FRINGE` (`:3471`; `:5180`), as `drop1` does
(Section 6.2), so $k_{n,1}$ reaches the edge once. At a total of zero the
faces see no dipole: the pole-face pair is the identity and is left out
(`_face_pair_is_identity`), as PTC's `ROT_XZ` ... `WEDGE` with `BN(1)=0` is the
field-free rotation and its inverse. (Two neighbours this convention does not
settle, recorded as observations of unit UF rather than changed: PTC's exact
bend reaches `NEWFACER` for the face curvature, where step 2's formula is
`FACER`'s, and the multipole fringe without `BEND_FRINGE` sums $k_{n,1}$
without $b_0$, where PTC's $J=1$ term reads `BN(1)`.)

#### 6.3.1 The exact `FINT`/`HGAP` map

Working in slopes $x'=p_x/p_z$, $y'=p_y/p_z$ with
$p_z=\sqrt{(1+\delta)^2-p_x^2-p_y^2}$, PTC forms a **generalized entrance
angle** that folds the fringe-field integral into the geometry,

$$
    \Phi_0=\arctan\!\left(\frac{x'}{1+y'^2}\right)
           -2b\,F G\left(1+x'^2(2+y'^2)\right)p_z ,
    \qquad F\equiv\texttt{FINT},\ G\equiv\texttt{HGAP},
$$

and then applies

$$
    y\to\frac{2y}{1+\sqrt{1-2By}},\qquad
    p_y\to p_y-b\tan(\Phi_0)\,y,\qquad
    x\to x+\tfrac12B_1y^2,\qquad
    z\to z-\tfrac12B_3y^2 ,
$$

where $B$, $B_1$, $B_3$ are contractions of $\partial\Phi_0/\partial(x',y')$
with the slope-to-momentum Jacobian.

**Why this one is implicit.** The multipole generator above is linear in the
momenta, so its flow is an explicit point transformation. The dipole fringe
instead retains the slope dependence exactly, giving a generator of the form
$f\simeq-\tfrac12\,b\tan\Phi_0(p_x,p_y,\delta)\,y^2$ — quadratic in $y$ with a
momentum-dependent coefficient. A map of that shape is naturally expressed by a
**mixed-variable generating function**, which relates old and new variables
implicitly rather than explicitly; the relation
$y_{\rm new}=y+\tfrac{B}{2}y_{\rm new}^2$ is that implicit statement. Taking its
exact root — rather than iterating or truncating — is what makes the map
symplectic to machine precision.

> **Not gated by the pole-face angle.** PTC applies this map at both faces of an
> exact bend whenever `EXACT` and `BEND_FRINGE` are set — *including when
> $e_1=e_2=0$ and $\mathrm{FINT}=\mathrm{HGAP}=0$*, because $\Phi_0$ then reduces
> to $\arctan\!\big(x'/(1+y'^2)\big)$, nonzero for any non-parallel trajectory.
> It is the dipole's share of the Maxwell-required hard-edge fringe of Section
> 6.2, not an edge-angle effect. Omitting it leaves a bend exact on axis at any
> momentum but wrong at transverse amplitude: measured $5.7\times10^{-7}$
> against PTC, falling to $4.8\times10^{-13}$ once included.

Two details worth copying verbatim:

- The $y$ update is the **exact** solution of the implicit relation
  $y_{\rm new}=y+\tfrac{B}{2}y_{\rm new}^2$, written in rationalized form. The
  naive root $\left(1-\sqrt{1-2By}\right)/B$ is the same number and loses
  precision as $B\to0$ — the same removable-singularity trap as Section 5.2.
- There is a **cubic term with no counterpart in most codes**, present in both
  the exact and expanded branches:
  $$\Delta p_y=-\frac{b^2y^3}{18\,FG\,(1+\delta)},\qquad
    \Delta z=-\frac{b^2y^4}{72\,FG\,(1+\delta)^2} ,$$
  the exact kick of the potential $V=\dfrac{b^2y^4}{72\,FG\,(1+\delta)}$
  (with $b$ the dipole strength of this section — `b = σ b1` in
  `_fringe_dipole_exact` — not the frame curvature $h$, which this note wrote
  in the three formulas until 2026-10-22 against its own parenthesis and the
  kernel's `c3 = b * b / (72 * fg) / p`; 2026-10-18 audit, F-241/U48-5)
  ($\Delta p_y=-\partial V/\partial y$, $\Delta z=+\partial V/\partial\delta$ in
  the $z=s-l$ convention, whose longitudinal sign is the negative of PTC's), as
  the code forms it (`c3 = b^2/(72 fg)/p`, `py -= 4 c3 y^3`, `z -= c3 y^4/p`).
  It is inherited from SAD (the source comments it as such). Omitting it means
  never matching PTC on a bend with a finite gap. The $1/(1+\delta)$ factors
  are PTC's too: measured against MAD-X 5.03.06 PTC at $\delta=0.09$,
  $y=2\times10^{-2}$ the code agrees to $4\times10^{-12}$ where the factor-free
  form this note used to print would part by $8\times10^{-8}$ per face; the
  committed pin runs $|\delta|\le3\times10^{-3}$, where the two forms differ by
  at most $8\times10^{-12}$ against its $10^{-11}$ tolerance, and barely
  resolved them (2026-10-18 comprehensive audit, F-164).

#### 6.3.2 The expanded branch is a different map

With `EXACT=FALSE` PTC replaces steps 1–3 with the familiar thin forms

$$
    \Delta p_x=+\tan(e)\,\sigma b_1x,
    \qquad
    \Delta p_y=-\tan\!\left(e-\psi\right)\sigma b_1y,
    \qquad
    \psi=2\sigma FG\,b_1\frac{1+\sin^2e}{\cos e},
$$

plus the same SAD cubic. This is **not a truncation of the exact branch** — it
is a structurally different map. Benchmarks must state which one they target.

#### 6.3.3 SAD's hard-edge map (`bend_fringe_model = :sad`)

An opt-in alternative to the map of 6.3.1 at both faces (owner decision 16 of
2026-12-05, plan step 7 (c)): the hard-edge dipole fringe of K. Oide's SAD, as
BBSCL applies it inline in its bend core (`MAP_bend.cu`, `mbcore_KO`, step 3
at the entrance and step 5 at the exit; BBSCL commit 24b5eaffb9e0). Wanted for
its cost: one square root and three divisions per face against the exact
map's `atan`, `cos^2`, `tan`, two square roots and about eight divisions.
Selected by `bend_fringe_model = :sad` beside `bend_fringe = true`
(`:exact` stays the default; with `bend_fringe = false` the option is inert).
A face carrying `FINT`·`HGAP` also takes SAD's soft edge (BBSCL steps 2 and 6)
with $F_B=12\,FG$ (plan step 8; "`FINT`/`HGAP`" below); a gap-free face's map
is the hard edge alone, bit for bit the map of plan step 7 (c).

**Source dictionary.** BBSCL's bend works in momenta over the particle's own
momentum (`bend_map` divides on entry and multiplies on exit); translated:

| BBSCL (`mbcore_KO`) | here |
|---|---|
| `*g` | $\delta$, with $p\equiv1+\delta$ (`pr`) |
| `px2`, `py2` (step 3) | $p_x/p$, $p_y/p$ |
| `px4` (step 5) | $-p_x/p$: the body frame's, opposite in sign to the exit face's physical $p_x$ (measured: fed the physical $p_x$ the exit face is off by the fringe's own size) |
| `rhob` $=L_s/(\texttt{ANGLE}+\texttt{K0})$ | $1/b_1$, the field's bending radius (`K0` is SAD's integrated field error) |
| `rhoe` $=$ `rhob pr` | $p/b_1$ |
| `pv1sqi` $=1/\max(10^{-4},1-\texttt{px2}^2)$ | $p^2/r^2$, $\;r\equiv\sqrt{p^2-p_x^2}$ |
| `fa`, `f`, `ff` | $f_a$, $f$, $f_f$ below |
| `z` | $z$ of convention #3 once the body's velocity term is off (`gg0` $\to\infty$, `FSHIFT` $=0$) |

**The map.** With $b=\sigma b_1$ ($\sigma=+1$ entering, $-1$ leaving, as in
6.3.1),

$$
    f_a=\frac{b\,y}{r},\qquad
    f=\Big(1-\frac{b_1^2y^2}{6}\Big)f_a,\qquad
    f_f=\frac{(f+f_a)\,y\,p^2}{4r^2},
$$
$$
    x\to x+f_f,\qquad p_y\to p_y-p_x f,\qquad z\to z-\frac{p_x f_f}{p},
$$

with $y$, $p_x$ and $\delta$ unchanged (`_fringe_dipole_sad`). The exit's
sign is carried by $b$ alone: BBSCL's step 5 writes `x - ff`, `py - px f`,
`z - px ff` in its body-frame $p_x$, which is this map at $\sigma=-1$.

**Exactly symplectic.** The map is the time-one flow of

$$
    F(y,p_x,\delta)=Y(y)\,\frac{p_x}{r},\qquad
    Y(y)=\frac{b\,y^2}{2}-\frac{b\,b_1^2\,y^4}{24}:
$$

$F$ contains neither $x$, $p_y$ nor $z$, so $y$, $p_x$, $\delta$ are constants
of its flow and the flow is the explicit shear
$x\mathrel{+}=\partial F/\partial p_x=Y p^2/r^3$,
$p_y\mathrel{-}=\partial F/\partial y=p_xY'/r$,
$z\mathrel{+}=\partial F/\partial\delta=-Y p_x p/r^3$; with
$Y'=b\,y\,(1-b_1^2y^2/6)$ these are $f_f$, $p_xf$ and $-p_xf_f/p$ term by
term. The flow of a Hamiltonian is symplectic, so the map is symplectic to
machine precision, not to an order (measured: $\max|J^TSJ-S|\le1.7\times10^{-18}$
per face over 288 points, `validation/sad_fringe_bbscl_comparison.jl`).
BBSCL clamps $1-p_x^2/p^2$ at $10^{-4}$ (`smin`), which breaks the property
for $|p_x/p|>0.99995$; Octopus does not copy the clamp: a particle with
$p^2-p_x^2<0$ is dead through `_ps_or_dead`, as in every other map.

**Against the exact map.** At $FG=0$ the map of 6.3.1 is the canonical
transformation of the mixed-variable generating function
$S=\mathbf q_{\rm new}\cdot\mathbf p_{\rm old}+G$ with
$q_{\rm new}=q-\partial G/\partial p$, $p_{\rm new}=p+\partial G/\partial q_{\rm new}$ and

$$
    G_{\rm PTC}=-\frac{b}{2}\,y_{\rm new}^2\tan\Phi_0,\qquad
    \tan\Phi_0=\frac{x'}{1+y'^2}=\frac{p_x\,p_s}{r^2},\qquad
    p_s=\sqrt{p^2-p_x^2-p_y^2}
$$

(its $B$, $B_1$, $B_3$ are $\partial(b\tan\Phi_0)/\partial(p_y,p_x,\delta)$, and
$y_{\rm new}=y+\tfrac B2y_{\rm new}^2$ is the $y$ row of that relation); the
SAD map is the same construction with $G_{\rm SAD}=-Y(y)\,p_x/r$, whose
mixed and explicit forms coincide because it does not depend on $p_y$. Since
$p_s/r=\sqrt{1-p_y^2/r^2}$, the two differ in two places and nowhere else:

1. **$p_y$ is dropped from the entrance angle.** SAD's $p_x/r$ is PTC's
   $\tan\Phi_0$ at $p_y=0$, so SAD keeps $y$ fixed where PTC moves it, and
   loses PTC's $p_y^2$ corrections. Both are exact in $\delta$ (every
   $1/(1+\delta)$ kept) and, at $p_y=0$, in $p_x$.
2. **SAD adds a $b\,b_1^2y^4$ term**, the $(1-(y/\rho)^2/6)$ of `f`, which
   PTC's map does not have. Its origin is OPEN: SAD's, not derived here,
   kept as BBSCL applies it by the owner's answer 10 (ii) of 2026-12-08
   (Section 8); it enters at the same order as item 1.

$$
    G_{\rm PTC}-G_{\rm SAD}=\frac{b}{4}\,\frac{p_x\,p_y^2\,y^2}{p^3}
      -\frac{b\,b_1^2}{24}\,\frac{p_x\,y^4}{p}+O(6),
$$

fifth order in the transverse coordinates against the leading third-order
$-\tfrac b2\,p_xy^2/p$ both share. The maps therefore agree to third order and
differ at fourth (PTC's $y_{\rm new}\ne y$ enters $p_y$ only at fifth):

| coordinate | exact minus SAD, leading order | order |
|---|---|---|
| $x$ | $-\dfrac b4\,\dfrac{y^2p_y^2}{p^3}+\dfrac{b\,b_1^2}{24}\,\dfrac{y^4}{p}$ | 4 |
| $y$ | $-\dfrac b2\,\dfrac{p_x\,p_y\,y^2}{p^3}$ | 4 |
| $p_y$ | $\dfrac b2\,\dfrac{p_x\,p_y^2\,y}{p^3}-\dfrac{b\,b_1^2}{6}\,\dfrac{p_x\,y^3}{p}$ | 4 |
| $z$ | $\dfrac{3b}4\,\dfrac{p_x\,p_y^2\,y^2}{p^4}-\dfrac{b\,b_1^2}{24}\,\dfrac{p_x\,y^4}{p^2}$ | 5 |
| $p_x$, $\delta$ | 0 | |

Measured per face on an amplitude scan (`validation/sad_fringe_bbscl_comparison.jl`,
section 3): log-log slopes 4.00 and 5.00, and measured over predicted within
$5.1\times10^{-4}$ of 1 at $\delta=0,\pm0.05$, entrance and exit, with and
without $p_y$ (the $b_1^2$ terms alone). For a sense of size: at
$|y|\le2\,$mm and $|p_x|,|p_y|\le2\times10^{-4}$ on the 3 m, 22.5° bend of the
BBSCL comparison the two models' whole bends part by at most $3\times10^{-14}$
in $y$ ($1.1\times10^{-15}$ in $x$); at 2 cm and $5\times10^{-3}$, by
$2.7\times10^{-9}$.

**`FINT`/`HGAP`: SAD's soft edge with $F_B=12\,FG$.** The exact map folds
$FG$ into $\Phi_0$ and adds the cubic of 6.3.1; SAD's hard-edge map has
neither. SAD carries a finite fringe in a separate soft-edge map, its linear
ramp of extent $F_B$ (`F1`+`FB1` at the entrance, `F1`+`FB2` at the exit),
BBSCL steps 2 and 6. Under `:sad` a face whose fringe runs with $FG\ne0$
carries that map with $F_B=12\,FG$ beside the hard edge (the owner's answer 10
of 2026-12-08; until then the compile refused the face). The identification
is the ramp's: a field rising linearly over $F_B$ has
$\int b(1-b)\,ds=F_B/6$, and MAD's $\mathrm{FINT}=\int b(1-b)\,ds/(2\,\mathrm{HGAP})$,
so $\mathrm{FINT}\cdot\mathrm{HGAP}=F_B/12$ (`_sad_soft_edge_extent`, the one
rule the kernel and the compile read).

*The map* (`_fringe_dipole_sad_soft`). With BBSCL's coefficients (its
prologue, measured by running it: `rhob` the field's radius $1/b_1$),

$$
    d_x=\frac{F_B^2\,b_1}{24},\qquad d_y=\frac{F_B\,b_1^2}{6},\qquad
    d_{ya}=\frac{4d_y}{F_B^2}=\frac{2b_1^2}{3F_B},
$$

in canonical momenta at the face frame, $\sigma=\pm1$ as above and $e$ the
face's angle,

$$
    x\to x+\sigma d_x\frac{\delta}{p},\qquad
    p_y\to p_y+\frac{(d_y-d_{ya}y^2)\,y}{p},\qquad
    z\to z+\frac1p\Big(\sigma d_x\frac{p_x}{p}+\big(\tfrac{d_y}2-\tfrac{d_{ya}}4y^2\big)\frac{y^2}{p}\Big)-d_x\sin e ,
$$

$y$, $p_x$, $\delta$ unchanged. It is the time-one flow of

$$
    F_{\rm soft}(y,p_x,\delta)=\sigma d_x\frac{p_x\,\delta}{p}
      -\frac1p\Big(\frac{d_y}{2}y^2-\frac{d_{ya}}{4}y^4\Big)-d_x\,\delta\sin e
$$

($x\mathrel{+}=\partial F/\partial p_x$, $p_y\mathrel{-}=\partial F/\partial y$,
$z\mathrel{+}=\partial F/\partial\delta$, term by term), so it is symplectic
exactly, as the hard edge is (measured $\le2.2\times10^{-19}$ per face over 288
points). It depends on the same three coordinates as the hard edge's $F$ and
writes the same three, so the two commute: a face is the flow of
$F+F_{\rm soft}$; the code keeps SAD's order anyway (soft then hard at the
entrance, hard then soft at the exit). Three conventions were measured against
BBSCL's lines, not read: step 6's $p_x$ is the body frame's, as step 5's (fed
the physical $p_x$ the exit is off by up to $1.9\times10^{-5}$); the $z$ term
carries $p_x/p^2$ (a first transcription with $p_x/p$ parted from BBSCL by
$10^{-8}$); and the constant $-d_x\sin e$ is no path-length change of the
reference: it cancels $\sigma d_xp_x/p^2$ at the face frame's reference momentum
$p_x=\sigma\sin e$, so the reference particle leaves the bend unmoved (BBSCL's
whole bend and Octopus's alike, exactly zero on the bends without a field
error).

*Against the exact map at $FG\ne0$.* On the vertical axis ($x=p_x=p_y=0$) both
faces are closed forms, and with $\Phi=2bFG\,p$ (PTC's angle there is
$-\Phi$) the exact face minus SAD's soft and hard edge is

$$
    \Delta x=\frac{b\,y^2\tan^2\Phi}{2p}+\frac{b\,b_1^2y^4}{24\,p}-\sigma d_x\frac{\delta}{p},\qquad
    \Delta p_y=y\Big(b\tan\Phi-\frac{2b_1^2FG}{p}\Big),\qquad
    \Delta z=-b^2FG\,y^2\Big(\frac1{\cos^2\Phi}+\frac1{p^2}\Big),
$$

checked against the kernels to $10^{-9}$ relative (`validation/sad_fringe_bbscl_comparison.jl`,
section 5). So: the cubics are the same term and cancel, $b^2y^3/(18FG\,p)$
in $p_y$ and $b^2y^4/(72FG\,p^2)$ in $z$ (the identification behind
"inherited from SAD" in 6.3.1); the linear vertical focusing is PTC's at
$\delta=0$ to $O\big((bFG)^3\big)$ but scales as $1/p$ where PTC's
$b\tan(2bFG\,p_s)$ grows with $p_s$, so the two part at first order in
$\delta$ ($4b^2FG\,\delta\,y$), and the $z$ partner of each has the sign of
its own chromatic scaling (PTC's $-b^2FG\,y^2$, SAD's $+b^2FG\,y^2/p^2$);
and SAD's horizontal terms, $\sigma d_x\delta/p$ in $x$ and its $z$ partner,
of order $F_B^2b_1$, PTC has none of (for $\mathrm{FINT}=0.5$,
$\mathrm{HGAP}=0.03$, $b_1=0.18\,\mathrm{m}^{-1}$: $d_x=2.4\times10^{-4}$ m,
an $x$ step of $2.4\times10^{-7}$ m at $\delta=10^{-3}$). On the BBSCL
comparison's soft-edged bends the exact model with the same integrals parts
from SAD's by up to $1.1\times10^{-6}$ in $x$ at beam amplitudes.

*SAD's body length, not carried.* BBSCL's `bend_map` hands its core a body
SHORTER than the element when $F_B\ne0$,
$L_s=L-\theta^2(F_{B1}^2+F_{B2}^2)\,\sin\!\big(\tfrac{\theta-\psi_1-\psi_2}{2}\big)\big/\big(48L\sin\tfrac\theta2\big)$
(bend.cu, `BendParamSet`; zero for a rectangular bend), with the field
$b_1=(\theta+K_0)/L_s$ raised to keep the angle. Octopus keeps the element's
body ($L$, $h$, $b_0$ as given): the soft edge is a face map, and a body change
would move the frame geometry and every strength the lattice declares.
Measured on the comparison's bends, the whole bend through `bend_map` parts
from the core with $L_s=L$ by up to $3.7\times10^{-8}$ at beam amplitudes and
$4.0\times10^{-6}$ at 5 cm (the reference particle unmoved either way). Whether
`:sad` should also shorten the body is an owner question (Section 8).

**Agreement with BBSCL** (`validation/sad_fringe_bbscl_comparison.jl`,
BBSCL's own code compiled into a host harness, 288 particles over four bends
and three amplitude classes up to $|x|,|p_x|=5\times10^{-2}$, $|\delta|=0.1$):
each face against BBSCL's verbatim step-3/step-5 lines to 1.0 ulp of each
coordinate's scale; the whole `:sad` bend against `mbcore_KO` to 5 ulps
without pole faces; BBSCL's bend against Octopus's `:sad` bend evaluated at
256 bits to 38.7 ulps. With pole faces Octopus's Float64 bend sits up to 507
ulps of $p_x$'s scale from its own 256-bit value at beam amplitudes (BBSCL
1.5): the angled-face composition of Section 5.3, which the exact model
shares, not the fringe. The soft edge (plan step 8; a second host harness
running BBSCL's step-2 and step-6 lines beside steps 3 and 5, 288 more
particles over the same bends with integrals on their faces, one face
gap-free): each soft face, and each face's soft and hard edge chained, to 2.0
ulps of scale (tolerance 8); the whole soft-edged bend against `mbcore_KO`
with the element's length to 9.0 without pole faces (64) and 173.0 with them
(1024; Octopus's own face rounding, 173.0 from its 256-bit value too); BBSCL
against Octopus's soft-edged bend at 256 bits to 48.2 (256).

**Cost** (measured 2026-12-07, RTX 4500 Ada, the BBSCL comparison's per-kind
bend arm: 16 sector bends of 3 m, 22.5° after a one-turn map, 1,048,576
particles, the four arms interleaved in one process): 2.83 ns per bend and
particle without the fringe, 4.75 with the exact one, 3.28 with SAD's, so the
two faces cost 1.92 ns exact and 0.45 ns SAD (BBSCL's whole bend: 2.49 ns,
`docs/history/bbscl_comparison_2026_11_22.md` section 9.2).

**Numerics.** The $y$ polynomial's literals are integers, so a Float32 magnet
computes in Float32 (no Float64 promotion on the device). The face is
judged as the lattice magnets are (the rounding reader's G and X on its rows of
the instance set `_rounding_instances`; the lattice magnets' declared classes
read the body and the face angles, not the fringe model). The soft edge's
literals are integers too (with `sin` of the face angle in the face's own
type). Its rows sat in the same per-kind classes until the rounding simplification
batch, measured CPU against CUDA at the measurement point in both precisions
(2026-12-08, RTX 4500 Ada): worst ulps of
scale 6.0 on a bend, 11132.5 on a bend with 0.1 rad faces and every fringe, 4.0
on a quadrupole with a dipole in Float64 (6.0, 7725.0, 4.0 in Float32), each
within a factor 1.3 of its `:exact` twin with the same integrals. Its cubic
grows as $1/F_B$, so the class was claimed only for extents from
$1.2\times10^{-9}$ m to 1.2 m ($FG$ from $10^{-10}$ to 0.1), two edges with a
row on each side; the batch removed the edges, and the rows below the smallest
and beyond the largest extent stay in the instance set, judged by G and X. Below the range the point's beam takes vertical kicks of
0.07 at $FG=10^{-11}$ and leaves the physical region at $10^{-12}$, in PTC's
exact map alike (its cubic is the same term).

### 6.4 Soft-edge quadrupole fringe (`FRINGE2QUAD`)

Independent of everything above and gated only by `permfringe∈{2,3}`. Where
Section 6.2 models a *hard* edge — the residue of a delta function that Maxwell
forces — this one models a **soft** edge: a gradient that ramps over a finite
length rather than stepping.

**Derivation.** Write the true profile as a hard edge plus a localized
deviation, $k(s)=k_0\theta(s)+\Delta k(s)$, and perturb the transfer map about
the hard-edge solution. Near the edge $M_{\rm hard}\simeq\bigl(\begin{smallmatrix}1&s\\0&1\end{smallmatrix}\bigr)$,
so with $\delta A=\bigl(\begin{smallmatrix}0&0\\-\Delta k&0\end{smallmatrix}\bigr)$,

$$
    M_{\rm hard}^{-1}\,\delta A\,M_{\rm hard}
    =\begin{pmatrix}s\,\Delta k& s^2\Delta k\\-\Delta k&-s\,\Delta k\end{pmatrix}
    \;\Longrightarrow\;
    \int\!\mathrm ds=\begin{pmatrix}J_1&J_2\\-J_0&-J_1\end{pmatrix},
$$

with the moments $J_m=\int s^m\,\Delta k(s)\,\mathrm ds$. Defining the effective
length so that $J_0=0$ — which is what "effective length" *means* — this
exponentiates to

$$
    \boxed{\;\begin{pmatrix}x\\x'\end{pmatrix}\to
      \begin{pmatrix}e^{J_1}&J_2\\0&e^{-J_1}\end{pmatrix}
      \begin{pmatrix}x\\x'\end{pmatrix}\;}
$$

and in $y$ the gradient reverses, so $J_1\to-J_1$, $J_2\to-J_2$. That is exactly
the implemented map, and it identifies the two parameters:

$$
    f_1=J_1=\int s\,\Delta k\,\mathrm ds
    \qquad\text{(first moment, dimensionless)},
$$
$$
    f_2=J_2=\int s^2\,\Delta k\,\mathrm ds
    \qquad\text{(second moment, a length)} .
$$

**Where the $1/24$ comes from.** For a linear ramp of length $L$ centred on the
effective edge, direct integration gives $J_0=0$ and

$$
    J_1=-\frac{k_0L^2}{24},\qquad J_2=0 .
$$

Comparing with $f_1=-\sigma\,\mathcal F\lvert\mathcal F\rvert\,b/(24(1+\delta))$ and
$k_0=b/(1+\delta)$ identifies

$$
    \boxed{\;\mathcal F=\texttt{VA}=\text{the equivalent linear-ramp length}\;}
$$

The **signed square** $\mathcal F\lvert\mathcal F\rvert$ now makes sense: $J_1$ is
a first moment and may take either sign depending on which way the profile
leans, while a length squared cannot — so the sign is carried by $\mathcal F$
itself. Squaring it instead of signed-squaring it would silently lose that.

And because $J_2$ **vanishes** for a symmetric ramp, $\mathcal G=\texttt{VS}$ is
genuinely independent: it carries profile asymmetry, not the same information at
higher order. The two parameters are not redundant.

**The skew rotation.** An order-$n$ multipole rotates at $n$ times the geometric
angle, so a quadrupole $b_2+ia_2$ is a normal quadrupole in a frame turned by
$\tfrac12\arg(b_2+ia_2)$. Hence $\alpha=-\tfrac12\arctan(a_2,b_2)$ and
$b=\lvert b_2+ia_2\rvert$: rotate to principal axes, apply the normal-quadrupole
fringe, rotate back.

**The longitudinal update is the symplectic completion.** The transverse map
depends on $\delta$ through $1+\delta$, so $z$ must move. Expressing the map by the
mixed-variable generating function

$$
    \tilde F=\left(e^{f_1}-1\right)xP_x+e^{f_1}\frac{f_2}{2(1+\delta)}P_x^2
            +\left(e^{-f_1}-1\right)yP_y-e^{-f_1}\frac{f_2}{2(1+\delta)}P_y^2
$$

(with $P_x,P_y$ the **new** momenta, held fixed under $\partial/\partial\delta$)
reproduces the implemented $z$ update exactly — verified to $8\times10^{-9}$,
the differencing floor. Under `TIME=TRUE` the extra `time_fac` factor is nothing
but $\mathrm d\delta/\mathrm dp_t=1/\beta$, the chain rule for the convention
change of Section 2.2.

> **Port-critical sign.** The implemented map is exactly symplectic — but with
> respect to $S_{56}=-1$, i.e. with $(z_{\rm PTC},\delta)$ conjugate in the
> *opposite* orientation to $(x,p_x)$. Measured: $1.5\times10^{-18}$ with
> $S_{56}=-1$ against $1.3\times10^{-5}$ with $S_{56}=+1$. The same holds for
> `MULTIPOLE_FRINGE` ($4\times10^{-16}$ versus $2\times10^{-7}$), so this is
> PTC's global longitudinal orientation, not a quirk of one routine.
> **An implementation using $z=s-\ell$ with the usual $S_{56}=+1$ must flip the
> sign of every longitudinal fringe update taken from this source.** Flipping it
> restores exact symplecticity under the standard $S$ (verified to the same
> $1.5\times10^{-18}$).

The implemented map, for reference:

$$
    \alpha=-\tfrac12\arctan\!\left(a_2,b_2\right),
    \qquad
    b=\sqrt{b_2^2+a_2^2},
$$
$$
    f_1=\frac{-\sigma\,\mathcal F\lvert\mathcal F\rvert\,b}{24\,(1+\delta)},
    \qquad
    f_2=\frac{\mathcal G\,b}{1+\delta},
$$
$$
    x\to xe^{f_1}+\frac{f_2}{1+\delta}p_x,\quad p_x\to p_xe^{-f_1},
    \qquad
    y\to ye^{-f_1}-\frac{f_2}{1+\delta}p_y,\quad p_y\to p_ye^{f_1} .
$$

The divisor is $1+\delta$ throughout this section: PTC's `PZ` in
`FRINGE2QUADR` is `1 + X(5)` under `TIME=FALSE`, not the kinetic root $p_z$ of
Section 6.3.1, and the code follows PTC (`p = 1 + pz` in `_soft_quad_fringe`);
the two differ at $O(p_x^2)$ (2026-10-18 audit, U48-6). The $e^{\pm f_1}$
pairing preserves $xp_x$ and $yp_y$, so the map is symplectic by inspection.

Two traps: $\mathcal F$ and $\mathcal G$ are the element's **`VA` and `VS`**,
*not* the dipole's `FINT`/`HGAP`, despite the subroutine's argument names; and
$\mathcal F\lvert\mathcal F\rvert$ is a **signed square**, so the sign of `VA`
matters and squaring it would be wrong.

### 6.5 What a benchmark must pin

Beyond the flags in Section 7, fringe comparisons additionally require:

| symbol | why |
|---|---|
| `permfringe` (0/1/2/3) | selects which of the three mechanisms run |
| `BEND_FRINGE` | gates the dipole fringe *and* removes $b_1$ from the multipole sum |
| `HIGHEST_FRINGE` | truncates the multipole fringe sum |
| `KILL_ENT_FRINGE`, `KILL_EXI_FRINGE` | disable a face |
| `MAD8_WEDGE` | switches the combined-function wedge form; defaults `.TRUE.` |
| `wedge_coeff(1:2)` | **has no default assignment** — confirmed in `Sh_def_kind.f90:124` of 5.03.06, where the declaration carries no initializer while its neighbours (`phase0`, `MAD8_WEDGE`) do. It is exposed as the settable pointer `c_%wedge_coeff`. |
| `VA`, `VS` | soft-edge quadrupole fringe parameters |
| `FINT`, `HGAP` | per-face arrays `FINT(1:2)`, `HGAP(1:2)` — entrance and exit may differ |
| `bend_fringe_model` (Octopus) | `:exact` (the default) for any PTC comparison; `:sad` is SAD's hard-edge map (Section 6.3.3), which is not PTC's, and carries `FINT`·`HGAP` through SAD's soft edge ($F_B=12\,FG$), whose linear term is not PTC's either |

**Resolved (2026-08-01).** The missing default does not mean the term is absent,
because `wedge_coeff` is only *reachable* on the fringes-on branch. With fringes
off — PTC's default — control falls to `ELSEIF(MAD8_WEDGE)`, which hardcodes

$$\Delta p_x = e\,b_2\,(x^2-y^2),\qquad \Delta p_y = -e\,b_2\,(2xy),$$

identical to the `wedge_coeff` form at $(w_1,w_2)=(1,2)$. So the effective
default is $(1,2)$, and the uninitialized global only bites when fringes are
enabled on a combined-function magnet with an angled face. Octopus implements
the MAD8 form with `wedge_coeff` defaulting to `(1,2)`; set `(0,0)` to reproduce
the other branch. Validated by the `cfbend_edge` reference case, which agrees
with PTC to 4.9e-13 and is the only case where the term is active — it needs a
nonzero edge angle *and* a quadrupole component.

## 7. Benchmarking against PTC

PTC is the right reference: it is Forest's code, it uses convention #3 natively
under `TIME=FALSE`, and it is distributed inside MAD-X. To make agreement
meaningful the flag set must be pinned, because PTC's defaults do not match the
model above:

| flag | required | meaning |
|---|---|---|
| `TIME` | `FALSE` | convention #3, $\delta=\Delta P/P_0$ |
| `EXACT` | `TRUE` | exact Hamiltonian, **not** the expanded default |
| `MODEL` | `1` | drift-kick-drift (`2` = matrix-kick-matrix, `3` = SixTrack) |
| `METHOD` | 2 / 4 / 6 | integrator order — see the coefficients below |
| `NST` | explicit | integration steps per thick element |

`EXACT=FALSE` is the PTC default and silently selects the expanded Hamiltonian;
benchmarking against it would validate the wrong model.

**The integrator coefficients must match, not merely the order.** Per step of
`NST`, PTC composes:

| `METHOD` | structure | drifts / kicks |
|---|---|---|
| 2 | $D(\tfrac{L}{2N})\,K(\tfrac{L}{N})\,D(\tfrac{L}{2N})$ | 2 / 1 |
| 4 | $D_1K_1D_2K_2D_2K_1D_1$ | 4 / 3 |
| 6 | `YOSD(1:4)`, `YOSK(1:4)` | 8 / 7 |

with, for `METHOD=4` and $a=1-2^{1/3}$,

$$
    \text{FD1}=\frac{1}{2(1+a)}=0.675604,\quad
    \text{FD2}=a\,\text{FD1}=-0.175604,
$$
$$
    \text{FK1}=\frac{1}{1+a}=1.351207,\quad
    \text{FK2}=(a-1)\text{FK1}=-1.702414 ,
$$

i.e. Forest–Ruth/Yoshida-4. Different fourth-order compositions
(Blanes–Moan, Suzuki) agree with these only as $\texttt{NST}\to\infty$; at
finite `NST` they give different numbers, so machine-precision agreement
requires *these* coefficients. Note also that `METHOD=4` emits **4 drifts, not
6** — the merged form with shared endpoints — and that FD2 and FK2 are negative,
as any order-$>2$ splitting in $T$ and $V$ alone must be.

Two practical points for the contract:

- **Store a reference dataset, do not call MAD-X at test time.** Generate input
  coordinates plus PTC output once, commit the table, and compare against it.
  The contract then runs anywhere.
- **"Machine precision" means $\sim10^{-14}$ relative, not bitwise.** PTC and
  Octopus will order operations differently even for identical formulas. The
  exact bend's $\arcsin$ difference is the worst-conditioned step and deserves
  its own, looser, documented tolerance.

## 8. Open items

- `VA` and `VS` now have physical meaning (Section 6.4) but no measurement
  recipe: extracting them from a measured or simulated gradient profile
  $k(s)$ means evaluating $J_1$ and $J_2$ numerically, which is a small utility
  worth providing alongside the element. **Recorded, not planned
  (2026-10-22): no `docs/todo.md` row; the 2026-10-18 audit's fix batch 4a
  recorded the item here rather than opening one (U48-14).**
- Whether $b_1$ in the multipole array may represent a bend, or whether bending
  lives only in the dipole element with an explicit $h$. Section 4.4 makes this
  concrete: $h$ and $K_0$ are independent inputs to the same potential, so a
  "bend" is $K_0\neq0$ and a curved frame is $h\neq0$, and neither implies the
  other.
- The $y$-truncation order of the curved-multipole series (Section 4.4) needs a
  measured default at the working aperture. **Recorded, not planned
  (2026-10-22): `curved_order` ships with default 8 (`ParamMeta` in
  `src/elements/lattice_magnets.jl`); the item sits as item 8 of a closed
  record in `docs/history/todo_ledger_archive.md` and has no `docs/todo.md`
  row.**
- OPEN: SAD's hard-edge dipole fringe (Section 6.3.3, `bend_fringe_model =
  :sad`) carries a factor $(1-b_1^2y^2/6)$ in its kick, a $b\,b_1^2y^4$ term of
  its generator that PTC's map does not have; its physical origin (a
  hard-edge limit of the field's $y^3$ expansion, presumably) is SAD's and is
  not derived here. Implemented as BBSCL applies it and measured against
  BBSCL (2026-12-07), not derived; kept by the owner's answer 10 (ii) of
  2026-12-08, its origin recorded as open.
- Resolved (owner's answer 10 (i) of 2026-12-08, plan step 8): `:sad` carries
  SAD's soft-edge fringe (BBSCL steps 2 and 6) with
  $F_B=12\,\mathrm{FINT}\cdot\mathrm{HGAP}$ instead of refusing $FG\ne0$
  (Section 6.3.3, "`FINT`/`HGAP`"). Open beside it: SAD's `bend_map` also
  shortens the body when $F_B\ne0$ (`Lpr`, bend.cu; zero for a rectangular
  bend, $4\times10^{-6}$ at 5 cm on the comparison's bends), which Octopus does
  not; whether `:sad` should is an owner question.
- The angled-face composition of Section 5.3 (`ROT_XZ(e)` then `WEDGE(-e)`)
  rounded an $O(\sin e)$ share of $p_s$ onto $p_x$: measured 2026-12-07 at
  beam amplitudes (1.1 m bend, $e_1=0.0495$, $e_2=0.0792$), the Float64 bend was
  507 ulps of $p_x$'s scale from its own 256-bit evaluation, where BBSCL's SAD
  body, which folds the faces into one closed form, holds 1.5. Closed by plan
  step 8's composed face momentum (Section 5.3) and its fix unit FX-KR (the
  soft-edge quadrupole fringe's increment form, the restored increment in both
  terms): every faced case measured is within 7.1 ulps of its 256-bit result,
  at 0.5 rad and with every fringe running included (47420 ulps on a
  combined-function bend with every fringe at 0.5 rad before plan step 8).
- Resolved (plan step 9b, unit DK; the owner's answer 6 of 2026-12-08): the
  drift-kick body (`bend_model = :drift_kick`) rounded the curved drift's turn
  $\sin hd$ against the kick's $kK_0$, 2440 ulps of $p_x$'s scale and 556 of
  $x$'s from its 256-bit result at the rounding triage's point, 6530 at order 4.
  Section 5.4 composes the two in the step's design angle; every case unit DK
  measured is within 9.5 ulps of scale since (integrator order 2, and order 4
  without a gradient at 0.033 rad per step), the map unchanged in exact
  arithmetic. Not under the Forest-Ruth integrator with a gradient or a large
  turn per step until plan step 9d: the item below.
- Resolved (plan step 9d unit O4; plan step 9b fix unit FXR, the review's lead
  R1-2; Section 5.4): the drift-kick body under the Forest-Ruth integrator kept
  the kicks' design terms in its departure, category B (474 ulps of $p_x$'s
  scale from exact at angle 0.1, $k_1=1$, `nst = 3`; 3760 at angle 1.2, $k_1=3$,
  `nst = 6`; CPU against CUDA up to 5411.5, a regime bound of 32768). Its design
  now takes the full kick at its stations, formed at compile in 256 bits, and the
  departure's kicks are divided differences: one pass, every instance of the
  grid within 67 ulps of scale of exact; three turns 56 and 770 at the two
  instances above, where the point's beam collapses in scale at its third turn and
  a kernel holding its state in the precision has a floor of 132; the regime's
  bound 8192 / 4096. Skew content (its $p_y$ kick at the station, outside the
  planar design) and sextupoles and beyond stay UNMEASURED.
- Resolved (plan step 9b, unit WB, 2026-12-09; Section 5.2, "Resolved, the
  weak bend": the excess is formed from the in-plane chord, with no $1/b_0$).
  A weak sector bend's path-length excess lost digits as $1/b_0$ (measured
  for plan step 8 by fix unit FX-KR after the review's lead R1-1):
  the body's $E = \ldots - \delta\phi/b_0$ divides the rounding of the
  particle's departure angle, an $O(\epsilon\,p_x)$ absolute error, by $b_0$.
  `SBendSpec(L=0.5, angle=a, bend_fringe=false)`, one pass on the point's 400
  particles against the same magnet at 256 bits, $z$'s distance in ulps of its
  scale (absolute): $a = 10^{-3}$ 8.9 (3.1e-17 m) in Float64, 6.0 (1.1e-8 m) in
  Float32; $a = 10^{-5}$ 1130 (3.9e-15 m) and 327 (6.1e-7 m); $a = 10^{-7}$
  78500 (2.7e-13 m) and 38600 (7.2e-5 m); $a = 10^{-9}$ 6.2e6 (2.1e-11 m) and
  8.8e5 (1.6e-3 m); the transverse coordinates within 2.5 ulps everywhere. In
  Float32 a trim bend of $10^{-5}$ to $10^{-6}$ rad carries micrometres of $z$
  error per pass. Removed without a series or a splice: the chord form holds
  across the whole cancellation-free branch, one formula on each side of the
  existing switch $|b_0|=|h|/2$.
- Reference-energy change (ramping) makes conventions #3/#4 explicitly
  $s$-dependent through $\beta_0$; out of scope here, but it is where the
  conversion in Section 2.2 stops being a constant-coefficient map.

## References

1. E. Forest, *Beam Dynamics: A New Attitude and Framework*, Harwood Academic
   (1998); PTC as distributed with MAD-X.

2. MAD-X User's Guide, `ptc_create_layout` — `TIME`, `EXACT`, `MODEL`,
   `METHOD`, `NST`.
   <https://madx.web.cern.ch/madX/doc/usrguide/ptc_general/ptc_general.html>

3. Xsuite Physics Manual, Sections 1.5–1.6 (field expansion, conjugate
   variable table) and 1.10 (polar drift, curved exact bend).
   <https://xsuite.github.io/xsuite/docs/physics_manual/physics_man.pdf>

4. SixTrack Physics Manual — the three longitudinal translations.

5. D. Sagan, *Bmad Manual*, Section 26 — convention #4.

6. S. Y. Lee, *Accelerator Physics* — curvilinear Hamiltonian.
