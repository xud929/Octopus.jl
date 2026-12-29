# U3 — MPFR preparation and rounding decisions

Read-only review against the opening source and suite. Line numbers
refer to the candidate before subsequent fixes. I ran source inventories
and an isolated, single-threaded MPFR probe. I read the coordinator's
receipts and ran no Julia, CUDA or suite jobs. The [audit](../audit_gaussian_standard_2026_12_29.md)
records the coordinator's verification.

### LEAD U3-1 [Moderate, confidence med] src/contracts/rounding_reader.jl:575
Claim: A misaligned Gaussian may now be rejected for frame rounding
within the frame's own allowance.

Mechanism: Lines 575–576 unwrap the frame, and lines 674–679 apply a
separate absolute ceiling to the final coordinates. Previously
`src/elements/misalignment.jl:412,425–427,456–459` and
`src/track/Track.jl:810–817` merged overlapping causes by taking the
larger bound. A pitched frame allows 32,768 ulps on px and py. The new
Gaussian check separately caps these at 1,024 or 2,048.

Repro: Compare `_rounding_read` on a single 100 µm Gaussian with η = 0.005,
`ns=1`, `kbb=1e-10`, `x_pitch=.01` and its exactly round twin over three turns.
Look for an additional Gaussian violation between 1,024 and 32,768 ulps.

### LEAD U3-2 [Minor, confidence high] test/suite/elements_tracking.jl:4878
Claim: The ceiling test does not establish that either ceiling can reject
a bad reading.

Mechanism: The test checks the helper and a successful 2,000-particle run.
Removing the entire reader loop at `src/contracts/rounding_reader.jl:674–680`
would leave those assertions intact.

Repro: `rg -n 'limit\.row|_GAUSSIAN_(NEAR|WIDE)_LIMIT|_gaussian_rounding_limits' src test`
shows zero assertions on the named violation. A synthetic `cuda_series`
displacement far above the ceiling should yield a violation containing the
matching ledger identifier, independently of concurrent G and X failures.

### LEAD U3-3 [Unconfirmed, confidence med] src/policies/Policies.jl:1658
Claim: The working-precision margin cannot guarantee that workers never grow
MPFR caches for arbitrarily large arguments.

Mechanism: Argument reduction for sine also needs precision proportional
to the exponent. `src/elements/rf_cavity.jl:182` is one possible consumer.
This is an extreme-input limitation. No Octopus deadlock was reproduced.

Repro: In an isolated Python process with the Julia 1.12.4 MPFR library,
the following calls printed `4505 10278`.

```python
import ctypes as c
m = c.CDLL("/cfs/ad/dxu/packages/julias/julia-1.12.4/lib/julia/libmpfr.so")
x = c.create_string_buffer(64)
bits = lambda: c.c_long.in_dll(m, "__gmpfr_cache_const_pi").value
m.mpfr_init2(x, 4096)
m.mpfr_const_pi(x, 0)
before = bits()
m.mpfr_set_prec(x, 256)
m.mpfr_set_ui_2exp(x, 1, 10000, 0)
m.mpfr_sin(x, x, 0)
print(before, bits())
m.mpfr_clear(x)
```

## Coverage and clean checks

- `src/policies/Policies.jl:1630–1677` contains the sole production
  `Threads.@spawn` in `src/` and `ext/`. All 31 worker calls pass through it.
  Generic tracking accounts for five calls, isolated strong beams two,
  fused luminosity one, collision copy two, Gaussian two, hybrid one, PIC
  five, slicing four, spectral six and sliced spectral three. The single-worker
  and single-thread paths remain inline.
- `src/Octopus.jl:243–251`, `src/elements/lattice_magnets.jl:2218–2248,2316–2321,2453–2461`
  and `src/contracts/Contracts.jl:2765–2811` preserve the 4,096-bit minimum,
  256/128-bit designs and explicit exact-reference warm-up.
  `src/contracts/rounding_reader.jl:399,449–475,614–619` maintains the
  256/512-bit scope. The coordinator's cold receipts give minimum cache
  precisions 4,096, 4,096 and 6,144 at worker entry for 256, 512 and 1,536 bits.
  The last previously read 4,096.
- All 15 production `setprecision` sites were inventoried. The remaining sites
  cover the host-only node and coefficient builds, decoded optics, and the
  Faddeeva function's adaptive internal precision in
  `src/math/SpecialMath.jl:82–180`. Direct concurrent tests cover stored designs
  and saved optics. The two validation `@threads` loops handle placement
  and ComplexF64 tune diagnostics.
- `src/elements/strong_beam.jl:720–774,1289–1332` retains both original
  identifiers, strict η and core-radius guards, precision and evaluator
  restrictions, and effective ceilings for bare elements. The wide-core
  2,048 limit on momenta matches the former maximum over overlapping
  declarations. The candidate additionally applies ordinary G and X.
- `test/suite/common.jl:548–557,600–615,659–718` delegates printed values
  to `src/contracts/rounding_reader.jl:481–483`. The witness decision still
  compares the original ratio with one at line 1017. The bound rule still
  computes `pow2up(4*q)` on the unformatted value. The coordinator's formatting
  receipts show four failures before and eight assertions passing after,
  including both precisions.

The coordinator owns runtime confirmation of the frame lead, injected fault
tests, the CUDA gate and any edits. I did not test external cache release
during tracking, concurrent independent high-precision callers, or arbitrary
functions that raise precision inside worker tasks.
