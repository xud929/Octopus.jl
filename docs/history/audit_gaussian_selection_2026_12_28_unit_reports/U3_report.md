# U3. Live Gaussian and Gaussian PIC evaluator paths

The reading unit inspected the opening commit `0ca058ed` for routes that could lose the field choice or report a request as an executed method. The opening revision has no public selector. The route descriptions below are a source inventory for the implementation and its tests. The two diagnostic leads require independent confirmation. The reading unit ran source searches and wrote two standalone probes outside the checkout. It ran no Julia process, GPU kernel, MPI job or suite, keeping those resources available to the coordinator.

## Scope

All line numbers refer to the opening commit. Paths in this list are relative to `src/tasks/strongstrong/`.

- Read `gaussian.jl:1–566` and `gaussian_pic_cuda.jl:1–1312` in full. Read `gaussian_pic.jl:1–305,590–1806`, covering the solver, reference mode, deposited planes, directed update, sliced route and CUDA route definitions. The earlier source-sum and profile routines are independent of the field evaluator.
- Read `pic_cuda.jl:1–116,815–857,1279–1502,2567–2609,5374–5479,5999–6060,6216–6297,6395–6472`. The plain PIC field implementation and moment accumulation kernels are outside this review.
- Checked selected definitions in `interface.jl` for solver typing, constructors, reports, preflight, collision overrides and receipts. Traced the coupled and principal response call sites in `src/elements/strong_beam.jl` and `src/track/strong_beam_track.jl`. Checked the related tests and metadata readers by symbol. The coordinator owns the independent numerical checks, verification of the new implementation and run-artifact readback.

## Route inventory and clean checks

The opening paths preserve the existing coupling and longitudinal choices at the following sites. The listed boundaries are where an additional evaluator choice needs independent coverage.

| Path | Evidence and required discrimination |
|---|---|
| Soft Gaussian, CPU | `gaussian.jl:79–163,207–279,427–566`. Both sequential kicks and the batched chunk workers converge on `_apply_slice_kick_one!`. The runtime luminosity flag is independent of the kick. The call receives the opposite slice's moments, forward drift and per-slice strength. The longitudinal update adds the source centroid term before reversing the drift. `src/contracts/Contracts.jl:4607` and `test/suite/strong_strong.jl:4972–5038` use the existing helper arities. |
| Soft Gaussian, CUDA | `pic_cuda.jl:1361–1486,5394–5478,6216–6263,6395–6463`. The batched path supplies both directed segments with one launch. The sequential path launches twice. Both read drifted source moments per particle, including in transverse-only mode, which restores the original pz. Pair schedule and cap receipts alone cannot identify the field formula. |
| Gaussian PIC, CPU | `gaussian_pic.jl:809–840,935–955,981–1047,1235–1271`. The hybrid takes ordinary PIC for undefined references. Otherwise it interpolates two boundary fields. Coupled updates use the full covariance kick. The uncoupled updates separately use the response with longitudinal tracking and the public force without it. The field choice belongs only to those analytic terms. |
| Gaussian PIC, divided | `gaussian_pic.jl:1428–1456,1465–1541,1557–1565,1631–1683`. The owner chooses the mode from globally reduced source moments. The receiver's `_sliced_kick!` calls the same range helper as the undivided path with its own solver. A change reaching only `_gpic_interaction!` would miss this second caller. The one-rank comparison at `test/suite/mpi.jl:848–930` has round inputs and checks that the sliced exchange ran. |
| Gaussian PIC, indexed CUDA | `gaussian_pic_cuda.jl:274–297,315–331,420–458,748–995`. Each directed preparation has a separate mode and two boundaries. The tuples passed to both kernels contain `ns=0` for ordinary PIC. Both kernels bypass add-back in that case. Active branches comprise four coupled calls, two uncoupled response calls and two force-only calls. |
| Gaussian PIC, gathered and sequential CUDA | `gaussian_pic_cuda.jl:529–535,597–635,719–745,1042–1046,1103–1149,1177–1310`. Both routes require uncoupled subtraction. The gathered path passes zero effective population for a missing reference. The sequential path delegates that case to ordinary PIC. Both active paths go through `_cuda_gpic_launch_kick!`, distinct from the indexed launcher. |
| Covariance | `src/elements/strong_beam.jl:1723–1797,2181–2269`, `src/track/strong_beam_track.jl:790–849,895–975`. A change to the principal response alone would miss the coupled exact-round limit and inner series. The exact-round branch retains the full off-diagonal Hessian. The inner path uses η from the variance split before reconstructing widths. |
| Reconstruction and readback | `interface.jl:683–700,732–735,833–844,1672–1833,2712–2744,5120–5126,5519–5567,6073–6085`. Generic copying follows fields. Precision conversion follows the schema. Gaussian PIC explicitly reconstructs itself in `gaussian_pic.jl:124,136–138,293–294`, merging the embedded PIC configuration at 165–172. Snapshot encoding and decoding use the declared schema at `src/lattice/toml_hooks.jl:163–209,383–425`. The existing non-default round-trip fixtures are at `test/suite/lattice_machine.jl:3134–3182`. |

For the two-boundary interpolation, let k be the per-particle strength and N the source count. Multiplying the factor 2k by the analytic factor N/2 gives kN on each boundary. In the source convention the drift is s and the covariance helper receives S = −s. Thus its diagonal derivative 2(bxx−S qxx) equals 2(cxpx+s varpx), the quantity the uncoupled branch contracts against Hxx/4. The y derivative follows by exchanging axes. The half-centroid term uses only the weighted analytic transverse impulse. Compare `gaussian_pic.jl:615–642,935–943,1000–1037` with `gaussian_pic_cuda.jl:777–782,829–885,1265–1300`. These are algebra and call-site checks. An independent field oracle and a missing-term injection are needed to establish numerical correctness.

The generic option fixture in `src/contracts/Contracts.jl:3456–3481` uses transverse sizes 106/9.5 and 95/8.5 μm. Both nominal anisotropies exceed 0.98. An alternative restricted to near-round inputs can legitimately use the same fallback everywhere. The CPU test at 7422–7435 requires a change for numerical choices, and the device filter at 7501–7508 omits such choices. A near-round pair on both arms, an explicit flat control and a CUDA-specific consumer check distinguish application from storage. The `:solver_runtime` dump is insufficient as evidence of a particle-level decision.

## Diagnostic leads

### LEAD U3-1 [minor, confidence high] src/tasks/strongstrong/gaussian_pic_cuda.jl:590

Claim: The gathered CUDA wavefront appears to omit requested Green-cache statistics.

Mechanism: `_cuda_gpic_interaction_wavefront_batched_fft!` reads the cache at 663 and 667. The gathered collision returns after the timing report at 591. The indexed and sequential routes call `_cuda_pic_report_mesh_green_cache` at 191 and 1097. The common reporting helper in `pic_cuda.jl:843–857` guards both empty entries and the diagnostic flag declared at `interface.jl:392`.

Repro: Run `julia --project=. -t4 cache_stats.jl` on a CUDA host. For each derived hybrid route compare one turn with statistics and cache enabled against one control per disabled flag. The expected failure is a populated cache, requested statistics and zero printed reports on the non-indexed wavefront only. The expected count with both flags enabled is one.

### LEAD U3-2 [minor, confidence high] src/tasks/strongstrong/gaussian_pic.jl:278

Claim: A finite coupling threshold can be reported resolved for an unsupported CUDA route.

Mechanism: The status at 278–284 depends solely on finiteness. The CUDA algorithm receipt at `gaussian_pic_cuda.jl:116` precedes the refusal at 532 or 1045. The reason describes the supported routes, but the selected non-indexed or sequential route cannot run this request. Both refusals already name the option and remedy.

Repro: Run `julia --project=. -t4 unsupported_coupling.jl` on a CUDA host. Query `coupling_tol=0.0` on every derived route. Both unsupported combinations are expected to report `:resolved`, emit an algorithm receipt and raise `ArgumentError`. Without CUDA the probe prints the report only.
