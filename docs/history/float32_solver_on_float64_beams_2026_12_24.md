# Float32 solver on Float64 beams, 2026-12-24

The owner proposed to follow BBSCL and solve the beam-beam field in Float32
while the beams stay in Float64, so that more macroparticles fit in a given
time. The target is about 10 million per beam. The
[design](../design/float32_solver_on_float64_beams.md) states the new rule.
This is the record of how it was reached and what it does. The
[evidence](float32_solver_on_float64_beams_2026_12_24_evidence/README.md)
holds the scripts and their output.

## Result

Milliseconds per turn on an RTX 4500 Ada, the median of five new tasks. Each
beam has the stated number of particles in Float64, with 15 slices and, for
PIC, a 128 x 128 mesh.

| Solver | Particles | Float64 solver | Float32 solver | Gain |
|---|---|---|---|---|
| PIC | 1 million | 214 | 81 | 2.6 |
| PIC | 10 million | 998 | 439 | 2.3 |
| Soft-Gaussian | 1 million | 133 | 20 | 6.6 |
| Soft-Gaussian | 10 million | 1287 | 178 | 7.2 |

A single task can differ. The Float32 PIC turn at one million particles took
107 and 177 ms in two runs of another script, since much of that turn is spent
between kernels, on the host.

Error of one collision's kick, rms, relative to the rms kick at 10 million
particles. The larger of the two beams is given.

| Solver | px | py | pz |
|---|---|---|---|
| PIC | 2.5e-6 | 2.9e-5 | 2.1e-4 |
| Soft-Gaussian | 1.4e-6 | 1.7e-6 | 3.4e-5 |

Emittance growth per turn over 2000 turns, 1 million particles per beam, mean
of three seeds, from `validation/float32_solver_emittance_growth.jl`:

| Solver | Plane | Float64 solver | Difference with Float32 | Spread between seeds |
|---|---|---|---|---|
| PIC | electron x | 1.42e-6 | 3.3e-8 | 1.9e-7 |
| PIC | electron y | 4.56e-6 | 1.0e-7 | 2.0e-7 |
| PIC | proton x | 3.8e-8 | 2.5e-10 | 2.0e-8 |
| PIC | proton y | 1.24e-6 | 4.4e-9 | 7.2e-8 |
| Soft-Gaussian | electron x | 1.00e-7 | -1.4e-9 | 3.5e-8 |
| Soft-Gaussian | electron y | 1.06e-6 | 4.3e-9 | 2.5e-8 |
| Soft-Gaussian | proton x | -6.1e-8 | -2.4e-11 | 6.2e-9 |
| Soft-Gaussian | proton y | 6.35e-7 | -2.0e-12 | 5.4e-8 |

The type of the solver matters less than the draw of the particles in every
plane. With PIC two differences exceed two standard errors over these three
seeds: the electron grows about 2% faster in y in Float32 (2.1), and the proton
0.4% faster in y (4). Small effects are possible there. The mean
luminosities differ by 2e-5 with PIC and 2e-6 with the soft Gaussian.

## How the design was reached

**The premise.** Two measurements support it. The Float32 error of a PIC kick
is ten to a thousand times below the sampling noise and the mesh error. The
line needs Float64: a Float32 linear map changed an emittance by 5% in a
million turns, a Float64 one by 1e-10.

**What BBSCL does was tried first.** Its kernels read double coordinates and
compute in single precision. On the real PIC kernels at 10 million particles
that gained nothing for the kick, 27.1 ms against 27.2 ms. The arithmetic was
never the limit. The particles of a slice lie scattered in memory, and the
time goes into fetching them.

**Order matters more than type.** With each slice contiguous the same kernel
took 8.0 ms in Float64, 5.0 ms mixed and 2.6 ms in Float32.

**So the collision runs on a copy.** The copy is ordered by slice and in the
solver's type, and the unchanged solver runs on it. The beam receives the
change. The first prototype had two faults, both found by measuring it. It
sorted all particles by z. Using the slicer's own index lists instead cut the
time of ordering and copying from 535 to 220 ms at 10 million particles, and
the implementation slices only once. And the proton's pz was wrong by 23% of its kick, since a
change near 1e-9 was added to a Float32 energy deviation. The copy now holds
the change of pz alone.

## What changed

- `src/tasks/strongstrong/collision_copy.jl` is new. Every `collide!` method
  and the task go through it.
- `_resolve_solver_type` accepts a typed Float32 solver on Float64 beams. A
  Float64 solver on Float32 beams is refused as before.
- The CUDA slicer returns the slices already found for a copy.
- The `:strong_strong_collision` receipt has `beam_type` beside
  `numeric_type`.
- A machine snapshot writes `numeric_type = "Float32"` for such a solver.
- The soft-Gaussian, PIC, spectral and Gaussian-subtracted PIC solvers all
  take part, on the CPU, on CUDA and, on the CPU, under MPI.

## Checks

- CPU, every `collide!` method: each coordinate equals its old value plus the
  change of the Float32 collision of the converted beams, bit for bit.
- CUDA, every method: the CPU's answer particle by particle.
- The CPU result is the same at one, three and four threads.
- A lost particle keeps its coordinates. A refusal names the beam's particle
  and leaves both beams unmoved.
- MPI at two ranks: the shards are the undivided run within 1e-4 of the
  motion plus 1e-6 of the beam size. The first bound had only the first term
  and failed at 8e-4, on a fixture whose x moves by 6e-4 of its size, where
  the rounding of x in the copy shows.

A fresh reviewer then read the change and ran 107 solver variants. The copy
held under every default option. What the review changed:

- Under the soft-Gaussian solver's `:chromatic` and `:exact` drifts the
  proton's change of pz is wrong by 22%, the fault described above, since these
  drifts read pz. It is now a stated limit.
- A coordinate that was infinite came back as NaN, and a finite one beyond the
  range of Float32 was destroyed. Both now stay.
- When only the copy left the range, the refusal blamed healthy particles. It
  now says so.
- The receipt gave the kick scales in Float64, and a task reused on another GPU
  would have kept its copies on the first.
- Four tests still held the old rule.

The first full gate was red. The copy launched its two kernels at the thread
count the user asks for, without the cap at what a kernel's registers allow
(`_cuda_launch_capped!`), and the pin on every CUDA launch named the site. Both
now go through the cap. The pins on capped and raw launches had read a fixed
list of three files. They now read the whole directory, and a test runs the
copy at 32 and at 1024 threads.

It also found two older defects, now rows of the [ledger](../todo.md): the
`:source_slice` mesh refuses healthy beams under MPI when a rank holds none of
their particles, and the `:lattice` Green function refuses a Float32 mesh.

## Limits

- The gain was measured on one card, whose Float64 arithmetic runs at 1/64 of
  its Float32 rate. An A100 has 1/2. The part of the gain that comes from
  order carries over, and the rest may be smaller. It has not been measured.
- The error of py grows about four times when the mesh doubles from 128 to
  256. Finer meshes were not measured.
- Beams and solvers of one type do not use the slice order. An all-Float32
  run would gain from it too.
