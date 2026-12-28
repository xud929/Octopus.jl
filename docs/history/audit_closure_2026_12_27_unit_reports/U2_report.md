# U2. Independent check of constant-scale deposition

I read the complete `constant.jl` and `trajectory.jl` in
`docs/history/closure_2026_12_27_evidence`, the previous
`trajectory_2026_12_27_evidence/route.jl`, and the two CUDA scatters
in `src/tasks/strongstrong/spectral_cuda.jl` 524–584. I checked the
clipping helper there at 49–53, floor rejection in `spectral.jl` 18–19
and the CPU tensor weights at 725–736. The previous trajectory study's
U1 report and `charge.jl` supply the two historical witnesses.

I ran the companion Python 3.11 check on CPU. It compares a separate
emulation of the arithmetic with exact rational hat functions on all
49 interior nodes. To reproduce in this directory, run

```bash
python3 -B charge_check.py | diff charge_check.txt -
```

## Results and limits

Of 996 normalized coordinate pairs per precision, including NaN, infinity,
rejected indices and wall crossings, every completely rejected stencil
deposited zero and lost one. Every fully retained stencil summed to one
in integer units and reported zero clipping. The largest absolute bin
errors before decoding were 0 in Float32 and 1.388e−17 or less in Float64.
The floating clipping calculation retained the original weights. Its
largest absolute errors were 1.491e−7 and 1.496e−16 or less respectively.

The 511 to 512 control reproduced the previous Float64 jump to zero.
The new scale kept the charge at (2,2) unchanged at 1.4183099139586375e−14.
A representable Float32 neighbour gave 1.4523493518936448e−11 at both
counts. The 170,667-source interior witness conserved the integer total.
The exact sum of the decoded bins differed from 170,667 by +0.0025634765625
in Float32 and +1.054e−11 or less in Float64. Float32 had already lost
the tiny x offset when forming the normalized coordinate.

Let S = 2⁶². The two smaller fractions a, b are exact for the supplied
binary coordinates, and a b ≤ 1/4. Its Float64 product rounds by at
most 2⁻⁵⁶ in absolute charge. Rounding each of a, b and their product
to units of 1/S adds at most 1/(2S) each. Thus each corner differs from
its exact hat by at most 2⁻⁵⁶ + 3/(2S) before decoding. Monotonicity
places the rounded intersection below or equal to both rounded
marginals. Their sum cannot exceed S, so each subtraction is safe.
Each source contributes to a node at most once, each limb at most 2³¹.
At the Int32 limit each accumulated limb is below 2⁶². I checked the
limb split and decoding at 90 population sizes per precision.

The checks start from normalized coordinates. They exclude drift,
device arithmetic, atomic execution, reductions across particles,
transforms, timing and trajectories. I reviewed the four slot assignments
and workspace dispatch in source only. The coordinator runs the GPU probes.

### LEAD U2-1 [Minor, confidence high] docs/history/closure_2026_12_27_evidence/constant.jl:22
Claim: A small positive corner can disappear despite exact integer mass.
Mechanism: At Float64 X = 1 + 2⁻³¹ and Y = 1 + 2⁻³² the intersection 2⁻⁶³ is exactly half an integer unit. Nearest-even rounding gives zero. Removing the unit offsets places this corner alone inside the wall.
Repro: Run `python3 -B charge_check.py`. For 170,667 particles each example yields zero at the affected node against 1.850375321715836e−14 from exact hats, before normalization.

### LEAD U2-2 [Minor, confidence high] docs/history/closure_2026_12_27_evidence/constant.jl:75
Claim: A single Float64 rounding bound on decoded bins would fail for some large populations.
Mechanism: Through 2²² contributors each limb converts exactly. Beyond that count the conversions and the final addition can both round. Use a relative bound (1 + u)² − 1 with u = 2⁻⁵³ before any Float32 cast.
Repro: Run `python3 -B charge_check.py`. At 2³¹ − 1 repeated particles the calculated relative decode error is 1.4169761661451645 u. This uses arithmetic only and allocates no such array.
