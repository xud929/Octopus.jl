# U3. Spectral synthesis and counter keys

Independent review of all of src/knobs/turn_noise.jl at 1b326b20
and the [review patch](../turn_values_stage8_2026_12_22_evidence/review.patch.gz).
I read the spectral note, D12–D15 and the changed spectral tests.
I checked relevant sections of turn_values.jl, both task compilers,
plan and record, BPM, artifact, TOML, counter RNG, crab example and
harness. I used static reading and independent Python and NumPy
arithmetic. The coordinator ran Julia, MPI and device checks.

### LEAD U3-1 [Minor, confidence high] src/knobs/turn_noise.jl:320

Claim: The baseline emits a small-band warning before refusing a failed offline conversion.

Mechanism: Planning warns before the constructor validates the converted table.

Repro: With N=64 take the flat band (0.49,0.5), sigma 1e40 and Float32 storage. Expect one unexpected warning.

### LEAD U3-2 [Moderate, confidence high] src/knobs/turn_noise.jl:272

Claim: A valid hertz band can give a nonfinite frequency.

Mechanism: Multiplication by k precedes division by N.

Repro: `python3 -c 'print(2*1e308/8,(2/8)*1e308)'` printed inf and 2.5e307.

### LEAD U3-3 [Moderate, confidence high] src/knobs/turn_noise.jl:320

Claim: A subnormal scale can distort a representable table by 82%.

Mechanism: The intermediate guard rejects a zero scale for positive rms. At sigma 6e−186 it rounds to the smallest positive Float64 and passes.

Repro: `python3 -c 'import math; s=6e-186; c=s*64/math.sqrt(2e280); print(c,c*1e140*math.sqrt(2)/64/s)'` gives 5e−324 and 1.8195685860711284. Use a single interior bin and constant density 1e280.

### LEAD U3-4 [Minor, confidence high] test/examples/crab_cavity_noise.jl:1337

Claim: The harness’s positive-only count misses finite DC.

Mechanism: Gaussian DC power has variance twice its squared expectation. A DC-only example has no positive frequencies.

Repro: The flat band (0,.001) at 256 turns has zero positive bins. The approved convention admits one bin.

### LEAD U3-5 [Minor, confidence high] src/knobs/turn_noise.jl:513

Claim: The new live-source documentation drops a pinned PSD warning.

Mechanism: The suite requires both docstrings to contain brown and sqrt.

Repro: Run “Spectral turn table: exact spectrum, rms, phases and refusals” on the intermediate patch. The live-source docstring contains neither word.

### LEAD U3-6 [Major, confidence high] src/knobs/turn_noise.jl:307

Claim: Clipping eigenvalues relative to the largest channel can admit impossible coherence and synthesize a full signal on a zero-power channel.

Mechanism: NumPy gives a smallest eigenvalue near −1e−16 against the tolerance −7.105e−15 for the matrix below. Projection creates power around 1e−16 on channel two. Normalization amplifies it to the requested rms.

Repro: Use `[1. 1e-8;1e-8 q]` at all frequencies for two channels of unit rms. Try q=0 and q=1e−20. Both should refuse. For the projection compute the eigendecomposition, replace negative eigenvalues with zero and reconstruct the diagonal.

## Other checks

Parseval counts DC and Nyquist once. The phase uses uniform 1,
the modulus pair 2 and Gaussian DC pair 1. Signed Rayleigh Nyquist
preserves the scalar convention. For independent inputs of unit power,
the cross-power of Fz is FF*. In a band of m independent interior bins
the normalized complex cross-power has standard deviation at most
1/√m under either input law. The four-band test checks the complex
sign, common mode, independence and negative coherence. It excludes
both real bins, which need separate checks.
