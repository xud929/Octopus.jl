# U2. Ring reference and optics

The independent reviewer read the archived U7 lattice probe and output,
`examples/twiss_dispersion_dba_ring.jl` and `src/analysis/one_turn_matrix.jl`
at ae4ecf99. The second review read the proposed ring analysis, the
validation driver, additions to `test/suite/analysis_twiss.jl`, the
horizon probe and the first 32 grid rows. The independent calculation
below used the shell. All Julia runs were the coordinator's.

### LEAD U2-1 [Major, confidence high] U7/probes/lattices2.jl:38

The two transverse half-traces at zero cannot establish RF stability.
The last RF kick leaves those four coordinates unchanged for either
voltage sign. U7's rectangular 1.2 rad reference lost all particles
from turn 8 with projected half-traces 0.316 and −0.300. Compare the
two RF signs in the DBA example control in `test/suite/analysis_twiss.jl`
near the heuristic selection test. Measure the periodic orbit separately.

### LEAD U2-2 [Major, confidence high] U7/probes/lattices2.jl:66

U7 reused order 2 and one step in the reference. For gradients, the
reference still splits the body (`src/elements/lattice_magnets.jl`
2004–2032). For the eight-cell case the linear vertical map at the
design orbit uses a drift of 1/(2m), a kick of ±0.75/m times y and
another half-drift, m times, then a 0.25 m drift for each magnet.

```bash
awk 'function a(x,y,m,    s,i,k) {for(s=1;s>=-1;s-=2){k=s*.75/m; for(i=0;i<m;i++){x+=y/(2*m); y+=k*x; x+=y/(2*m)} x+=y/4} return p?y:x} BEGIN {for(m=1;m<=8;m*=2){p=0;c=a(1,0,m);p=1;c=(c+a(0,1,m))/2; printf "%d %.10f\n",m,cos(8*atan2(sqrt(1-c*c),c))}}'
```

The four half-traces are 0.0479608673, 0.9378920980, 0.6318157124 and
0.5174831611. The drift-kick value 0.929 at two steps belongs beside
0.938 for the matched comparison. Check convergence separately.

### LEAD U2-3 [Moderate, confidence high] src/elements/lattice_magnets.jl:3204

The single-magnet cutoff changed from 1 m to 0.1 m. Run the A, A′ and B
grids with a fresh logger at each compile. Against surviving references,
U7's output lines 10, 19 and 79 show silent losses, and 28, 66 and 74
show warned successes. Current warning counts need a fresh measurement.

### LEAD U2-4 [Moderate, confidence high] U7/probes/lattices2.jl:106

The optional ESR helper copies overrides, which can undo the replacement
of the bend model. Compile a base exact SBend with a drift-kick placement
override. Its compiled b0 is zero and kn[1] holds the kick. Rebuild from
effective placements. Verify independently with an exact spec and both
rectangular faces. No ESR run was attempted in this scoped review.

### LEAD U2-5 [Major, confidence high] src/analysis/ring_integration.jl:52

With multipole fringe on, bend fringe off and N greater than one,
moving kn[1] changes a live end map (`lattice_magnets.jl` 1270–1294,
1878–1880 and 1916–1918). Run `edges.jl`. The two entrance x values
should be 0.0100025 and 0.01 at x = 0.01 m. Check both ends killed
and the dipole-fringe route separately.

### LEAD U2-6 [Moderate, confidence high] src/analysis/ring_integration.jl:110

Exact equality misses a tie at a 45 degree roll. The signed area is
bilinear in normalizer columns. Compare with the roundoff control in
`test/suite/analysis_twiss.jl` near the det R = 1 fixture.
Run `edges.jl` and compare the returned margins to the scaled tie
tolerance at π/4 and 0.3. Only the latter has clear transverse labels.

### LEAD U2-7 [Moderate, confidence high] src/analysis/ring_integration.jl:47

A BigFloat placement widens the wrap even when all magnets are Float64
(`src/elements/misalignment.jl` 583–597). Run the wide roll in `edges.jl`.
A restriction on the leaves alone accepts this ring.

For ordinary Float64 placements the compiled walk retained step counts,
order and geometry. The first 32 grid rows gave 25 both-surviving and
seven candidate-loss cases. The three original one-step order-2 losses
began at turns 14, 1 and 3. Add a partial-loss test with one probe
above the momentum limit to check that tracking continues for survivors.
