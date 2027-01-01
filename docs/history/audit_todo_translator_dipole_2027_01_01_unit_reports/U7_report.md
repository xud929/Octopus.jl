# U7 · MAD-X bend field conversion

84e9e7ce540542a28687a00217a366ac

Unix start 1798822521, end 1798822652. Read-only clone at `8b3e54fa8f3e18a625572672a3be6d5f2b0b8d22`, clean before and after. Julia 1.12.4 reported one thread. CUDA was hidden.

## Coverage

Read `src/lattice/madx_translate.jl:196–236,288–397,787–854` and `test/suite/madx_translator.jl:395–440` line by line. Checked the parameter accessor at `test/suite/madx_translator.jl:14–16` and the convention at `docs/design/madx_translation.md:102–110`. The converter selects the physical arc before forming `h` at lines 344–350. Lines 210–214 and 354 select the fallback for zero. The existing test at lines 404–432 retunes a sector bend but supplies no explicit rectangular bend dipole.

## Probe and controls

Run `JULIA_NUM_THREADS=1 CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. spec.jl` with the following recipe. For each of `sbend` and default `rbend`, use `a=±0.25` rad and `l=2` m. The independent sector curvature is `a/2`. The rectangular chord is `2R sin(|a|/2)`, so signed curvature is `Float64(sin(big(a)/2))`. Form six intended fields `h*(1+s*d)` for `s` in `(-1,1)` and `d` in `(0.00099,0.001,0.00101)`. Use their round-trip decimal strings in six `bN:FAMILY,l=2,angle=A,k1=.5,k0=VALUE;` definitions. Add three copies with omitted `k0`, `k0=0` and `k0:=dip`. Prefix `beam,energy=3; dip=0;` and end with `ring:line=(b1,b2,b3,b4,b5,b6,b7,b8,b9);`. Translate with `translate_madx(path)` and retune `dip` through `0.0`, the six values and `-0.0` with `set_knob!`. Read `getparam(resolve_knobs(t.elements[name]), key)` after each change.

All four lines had nine entries and nine definitions each. All 32 static and 32 live observations had `:drift_kick`, `kn==(0.0,0.5)` and the reference curvature within two local Float64 spacings, with zero observed difference. The magnitudes were `0.125` and `0.12467473338522769` m⁻¹ respectively. All 48 nonzero fields matched `k0` exactly and differed from `h`. All 16 fallback observations matched `h` exactly. For positive RBEND the nominal ±0.1% pair stored `0.12455005865184246` and `0.12479940811861291` m⁻¹.

The probe tested `iszero(x) ? v==g : v==x && v!=g` for requested field `x` (zero for omitted), stored field `v` and stored curvature `g`. Replacing the observation by `v=g` and separately by `v=x` in scratch copies each produced exit 1 at the field assertion. The original exited 0.

No defect lead in this region. These checks cover the source-to-spec conversion only. The rounding reader, generated Julia reload, external PTC, tracking, GPU and suite were outside this assignment.
