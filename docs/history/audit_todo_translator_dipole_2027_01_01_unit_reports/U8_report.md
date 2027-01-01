# U8 · Native dipoles and the rounding reader

5163bba05b7a4baeafc1fcb9ec11fe68

Unix start 1798822550, end 1798822810. Checked with `date +%s`, `git rev-parse HEAD` and `git status -sb`. Clean detached `8b3e54fa8f3e18a625572672a3be6d5f2b0b8d22` at both ends. Julia 1.12.4, one CPU thread.

Read `src/elements/lattice_magnets.jl:2620–2725,2829–2905` and `src/contracts/rounding_reader.jl:1475–1495` line by line. Traced the reader at lines 1–16, 103–168, 565–793, 813–823 and 869–978. Checked `docs/history/designs_at_compile_2026_12_10.md:113–127`, its `review/R2_leads.md:707–723` and `docs/design/rounding_simplification.md:402–413`. Inspected the old source with `git show 283465aa:src/elements/lattice_magnets.jl`. Only the current native implementation ran here. The coordinator owns the historical and translated replays.

### LEAD U8-1 [minor, confidence high] docs/todo.md:169
Claim: The requested `UNMEASURED` boundary belongs to a retired classifier.
Mechanism: At `283465aa`, `src/elements/lattice_magnets.jl:2690,2928,2947–2964` compared the relative mismatch with `0.001`. Commit `f431b288` removed that classification. Today the historical witness remains at `src/contracts/rounding_reader.jl:1482–1483`. The live magnet declarations check survival, rotation without kicks, extra kick content and step count.
Repro: Run the native probe below. All 24 three-step instances lack a declaration, including both outside neighbours. The reader verifies and judges all eight order-4 neighbouring cases.

## Native checks

Run the following with `julia --startup-file=no --project=. probe.jl`. The two original scratch commands ran the native and synthetic blocks separately.

```julia
using Octopus
const O = Octopus
function probe(T, o, sign, d, nst)
    h = T(125/1024)
    edge = h + T(sign/8192)
    k = d == 0 ? edge : d*sign < 0 ? prevfloat(edge) : nextfloat(edge)
    s = SBendSpec{T}(L=1., h=h, b0=k, k1=1., nst=nst,
                     integrator_order=o, bend_model=:drift_kick)
    op = only(O._rounding_compiled_ops(s))
    @assert op.h === h && iszero(op.b0) && op.kn[1] === k && op.kn[2] === one(T)
    @assert typeof(op).parameters[9] === :drift_kick
    m = abs(op.h-op.kn[1])/abs(op.h)
    dec = O._rounding_declared_of([op], T; turns=3)
    @assert isempty(dec.members)
    @assert nst == 3 ? dec.declared === nothing :
        occursin("many steps", only(dec.declared.todo_rows))
    println((T,o,sign,d,nst,k,Float64(m),m<=0.001))
    if o == 4 && (d != 0 || nst != 3)
        r = O._rounding_read("native",s,T; turns=3,n=400,arms=:cpu)
        @assert O._rounding_verdict(r).green && r.verified
        @assert all(==(400),values(r.alive)) && r.judged_turns == [1,2,3]
        @assert length(r.rows) == 18 && occursin("CPU against CUDA NOT RUN",only(r.named))
        @assert (r.declared === nothing) == (nst == 3)
        println(maximum(x->x.d_cpu,r.rows))
    end
end
for T in (Float64,Float32)
    for o in (2,4), sign in (-1,1), d in (-1,0,1)
        probe(T,o,sign,d,3)
    end
    probe(T,4,1,0,T === Float32 ? 20 : 32)
end
```

The exact discrepancy at either edge is `(1/8192)/(125/1024) = 1/1000`. The Float64 inward, equal and outward ratios were `0.0009999999999998864`, `0.001`, `0.0010000000000001136`. In Float32 they were `0.0009999389294534922`, `0.0010000000474974513`, `0.0010000610491260886` when widened for printing. The old comparison performed on these stored coefficients includes equality in Float64 and excludes it in Float32.

All ten CPU reads verified the 256-bit reference. Each judged three turns and retained 400 particles on every turn. The largest three-step distances were 13.09982203452239 and 12.74399556083354 ulps of scale in Float64 and Float32. The upper equality controls at 32 and 20 steps triggered the many-steps declaration and reached 46.54896026596553 and 83.84871205207234 ulps respectively.

## Contrary control

```julia
using Octopus
h = 125/1024
for k in (prevfloat(h+1/8192), nextfloat(h+1/8192)), shift in (0, 2^-36)
    s = SBendSpec(L=1.,h=h,b0=k,k1=1.,nst=3,integrator_order=4,bend_model=:drift_kick)
    perturb = snapshots -> begin
        c = map(copy,coordinate_arrays(snapshots[1]))
        c[2][1] += shift
        Dict(1=>Phase6DRep(c...))
    end
    r = Octopus._rounding_read("synthetic",s,Float64;turns=1,n=400,cuda_series=perturb)
    @assert r.verified && r.alive[1] == 400 && isempty(r.named) && r.declared === nothing
    @assert Octopus._rounding_verdict(r).green == iszero(shift)
    println(r.violations)
end
```

Both unchanged copies passed. Adding `2^-36` to the first particle's `px` on the synthetic arm triggered both checks on each side of the upper edge. The reader reported `1.07e9` ulps against 128 for G and 89.2 for X. These are CPU-generated controls. No GPU, MPI, suite, external code or real lattice ran in this assigned review. No live classifier defect found in the tested cases.
