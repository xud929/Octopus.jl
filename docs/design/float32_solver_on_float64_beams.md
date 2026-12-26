# Float32 solver on Float64 beams

Status: approved by the owner on 2026-12-24 and implemented the same day.
The [original study](../history/float32_solver_on_float64_beams_2026_12_24.md)
and [Perlmutter A100 comparison](../history/perlmutter_a100_2026_12_26.md)
measure the same revision, before the matching-precision ordering below.

## The rule

A strong-strong collision runs in one numeric type, the solver's. The beams
keep their own.

| Beams | Solver | Result |
|---|---|---|
| Float64 | untyped, or `{Float64}` | Runs in Float64, as before. |
| Float32 | untyped, or `{Float32}` | Runs in Float32, as before. |
| Float64 | `{Float32}` | Runs in Float32 on work copies. New. |
| Float32 | `{Float64}` | Refused. A wider solver cannot restore digits. |
| one of each | any | Refused, as before. |

The request is the solver's type parameter, and it must be explicit:

```julia
solver = PICPoissonSolver{Float32}(; slicing, grid=(128, 128))
```

An untyped solver still follows the beams. This replaces the rule of
2026-12-07, by which a typed solver met only beams of its own type.

## Why the line stays in Float64 and the collision need not

A linear map rounded to Float32 has a determinant that differs from one by up
to 5e-8. The difference is the same every turn. After a million turns it
changed an emittance by 5%. In Float64 the change is 1e-10.

The error of a Float32 collision is different. It is random from turn to turn
and small beside the errors the solver has already: the sampling noise of the
macroparticles, and the mesh. For one million particles per beam and a
128 x 128 mesh, relative to the rms kick:

| Plane | Float32 | Another particle sample | Mesh 128 or 256 |
|---|---|---|---|
| px | 4e-6 | 6e-3 | 4e-3 |
| py | 5e-5 | 6e-3 | 7e-3 |
| pz | 4e-4 | 5e-3 | 7e-3 |

## The work copy

Each collision does four things:

1. Copy each beam into Float32 arrays.
2. Slice the copy. On a GPU, store the copy again with every slice contiguous
   in memory.
3. Run the ordinary Float32 collision on the copies.
4. Add the change of each coordinate to the Float64 beam.

```
w = Float32(x)          the copy at the start
collide!(solver, w, ...)
x = x + (w_end - Float32(x))
```

The beam never holds a rounded coordinate. The rounding enters only the
change, about 2e-7 of the beam size in x. Particles keep their order, their random streams and their loss records.

**pz.** No solver reads pz under the default drift. It only receives a
change. The copy therefore starts from pz = 0 and holds the change alone. A
proton's change of pz is near 1e-9 at an energy spread of 7e-4, and adding it
to the spread in Float32 would lose most of it. The soft-Gaussian solver does
read pz under its `:chromatic` and `:exact` drifts. There the copy holds pz,
and the limit below applies.

**Lost particles.** A particle with a coordinate that is not finite is copied
as such, in pz also. It takes no part in the collision and stays as it was. A
coordinate beyond the range of Float32, 3.4e38, counts as lost in the copy.

**Luminosity.** It is formed in Float32 and returned in the beams' type. A
value above 3.4e38 is infinite, and the task warns, as for Float32 beams.

## Why not Float32 arithmetic inside the kernels

BBSCL reads double coordinates in each kernel and computes in single
precision. That was tried here on the real kernels. At 10 million particles
the kick took 27.1 ms against 27.2 ms. Its time goes into fetching particles
that are scattered through memory, not into arithmetic.

| Kick of all slices, 10M particles per beam | Float64 | Float32 | Float32 arithmetic, Float64 coordinates |
|---|---|---|---|
| Particles as they are | 27.2 ms | 18.1 ms | 27.1 ms |
| Particles ordered by slice | 8.0 ms | 2.6 ms | 5.0 ms |

Order and type have to change together. A copy does both in one place, for
every solver, and leaves the solvers in one type.

## Costs

- Memory on the GPU: 24 bytes per particle for the copy and up to 16 for the
  order, beside the 48 of the beam. On the CPU 24 bytes, without the order.
- Two passes over the coordinates per collision.
- The task keeps the copies between turns, one pair for all its collisions.

## CUDA ordering at the beams' precision, 2026-12-25

The [timings and neighbour audit](../history/audit_cuda_slice_order_2026_12_25.md)
also cover a collision where both beams and the solver share a precision.
With at least one million particles and 15 slices in each beam, CUDA uses
the same slice layout for these collisions, except for the Float64
soft-Gaussian solver. That solver took longer at one million and the
timings overlapped at ten million. Shorter slice lists and smaller beams
keep the original layout.

The slicer visits the original beam so that its reductions, ties and
particle losses are unchanged. Each slice's index list gives the order
of its contiguous copy. The spectral solver still forms the Dirichlet
box from the original beams. A same-precision copy holds the full
coordinate, including pz, and the inverse permutation writes each result
back directly. Computing a difference and adding it back could round a
small result to zero.

The two index arrays take 12 bytes per particle in the task cache
(`Int32` for the original particle index and `Int` for the contiguous
index on a 64-bit host). The six coordinates take another 24 bytes per
particle in Float32 or 48 in Float64. A task that uses both solver
precisions can retain a pair of copies in each.

## Limits

- The Float32 error of py grows about four times when the mesh goes from
  128 to 256, since the field is a difference of neighbouring potentials.
  Check a finer mesh against Float64 before relying on it.
- The error of pz hardly falls with the number of particles, and the sampling
  noise does. Near 100 million particles per beam they become comparable.
- Under `virtual_drift=:chromatic` or `:exact` the change of pz loses digits
  in the sum with the energy deviation. For the proton it was wrong by 22% rms,
  or 3e-7 of the energy spread per collision, and for the electron by 0.5%. Use
  a Float64 solver if the energy kick of these drifts matters.
- A CPU run keeps the particle order, so that its result does not depend on
  the number of threads or ranks. It gains from Float32 alone.
- A single particle at a slice boundary can fall into the neighbouring slice.
  Both choices are valid. Its kick then differs by more than the table says.
