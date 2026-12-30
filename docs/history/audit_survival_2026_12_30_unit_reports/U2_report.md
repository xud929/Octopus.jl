# Harness-assisted lookup at a8ee39e6

Read-only review before Julia work. The writer checked the leads separately.
I read the common entry and checks, decisions, rounding, precision, beam
and magnets in full. Other partial reads included workflow L1123, RNG
L1739/L1752 and CUDA L2134/L2299/L3782. I made no edits and ran no Julia checks.
The assignment and field trial plan were visible to both reviewers.

I used all four diagnosis queries in the plan and followed the graph from
GaussianStrongBeamSpec through the backend contract and validation script
to the recorded run. The survival hook had no graph subject. Text search
recovered RV3 and F4. I used the following additional queries and searched
the raw files with ripgrep and earlier commits with git log and git show.

```sh
for subject in L2110 L4472 L4662 L4524 L2287 'wrapped line' 'nothing verified' '895 of 2000' '1105/2000'
do
    tools/agent find "$subject"
done
git show 65d772b:src/contracts/Contracts.jl | sed -n '/^function _cross_backend_composed_line/,/^end$/p;/^function _contract_default_initial_rep/,/^end$/p'
tools/agent prepare Diagnose --item 69 --topic turns
```

| Key | Lesson IDs | Lead and expected control |
|---|---|---|
| 57.14 | L0014 L0129 L1695 L1974 L2110 L4662 | The builder bypasses the hook, while declaration and selector use it. Forward to the real predicate to keep the bracket. Expect zero then 62 search calls, two selector calls on both trees. |
| 57.12 | L0193 L1235 L2110 L4374 L4472 L4524 L4662 L5356 | The RV3 excerpts show the zero-sample failure in both precisions. D's script recovers k1 0.5, nst 8 and both pitches. Compare forced three turns with the derived count. Check the rendered 512-bit gap, no response, genuine narrowing and all dead. |
| 51.5 | L0014 L0218 L2110 L2287 L4421 L4472 L5356 | U0 shows the 895 deaths on turn three. The late aperture alone cannot explain an earlier nonfinite value. Inspect earlier maps including the boost radicand, retain particle IDs, compare the two cavity modulation forms and use an explicit typed beam. Separate the one-turn tight ellipse. |
| 57.13 | L0218 L2110 L4327 L4652 L4662 L4688 | No original line fixture in D. Use the F7 magnet, identical placement and a bare control. Check for an actual lost beam before changing the selector, and preserve unrelated girder and declaration tests. |

The Markdown index alone missed the raw pitch logs and fixture settings.
The search for 1,105 located U0's report after the raw counts had already
surfaced via ripgrep. I did not identify the U3 split in this pass.
The pending control exited 2 even after handoff approval.

## Neighbour review of the first candidate

I read the changed hook and verification code, new tests, caller excerpts
and loss trace script, and the available partial logs. The writer ran the
probes. Line numbers refer to the [draft](../survival_2026_12_30_evidence/draft.patch).

### LEAD ASSISTED-1 [Moderate, confidence high] src/contracts/rounding_reader.jl:472

Claim: A missing sample can hide an independent narrow leaf in the verdict.

Mechanism: The first candidate retained both problems in the check
sentence and passed only the empty reason to the verdict.

Repro: Run [empty.jl](../survival_2026_12_30_evidence/empty.jl) on the
draft. A Float64 aperture at 1 nm substitutes for the exact reference.
Look for both problems in the reasons as well as in the check sentence.

### LEAD ASSISTED-2 [Moderate, confidence high] src/contracts/rounding_reader.jl:405

Claim: A 512-bit rebuild losing every sample particle can verify.

Mechanism: The original gap starts at zero and every nonfinite pair is
skipped. A zero maximum alone therefore cannot show agreement.

Repro: The same script changes the horizontal limit only at 512 bits.
A 1 nm limit should remove the entire sample and a 60 μm limit part of it.
Keep the 1 m control at both precisions.

### LEAD ASSISTED-3 [Minor, confidence high] test/suite/common.jl:1290

Claim: F7 alone cannot prove that a declared inner cause is gated.

Mechanism: Its normal straight gradient has no declaration of its own.

Repro: Count the subjects passed to the hook or use a separately declared
member. Check positive and negative placement and member outcomes.

The observer trace independently evaluates the momentum domain and the
ellipse. My original boost hypothesis did not explain the first
nonfinite exit in the available trace. Zeroing finite coordinates in
the comparator isolates the loss test. It provides no evidence about
the accuracy of surviving coordinates.
