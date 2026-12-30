# Testing the agent workflow on survival and loss reports

On 2026-12-30 the owner accepted a repository-wide knowledge graph
TODO and asked for a single batch of real tasks that could show the
effect of the [new workflow](../guides/agent_workflow.md). This is a
proposal for that batch. The startup interview still governs changes.

## Selection

I reviewed the 49 active entries at
[`a6cbcc27`](https://github.com/xud929/Octopus.jl/blob/a6cbcc27374bb31d9129bb94425fca54e1f86838/docs/todo.md).
The selection favors a shared code path, a small independent witness,
a way to falsify an attractive explanation and an observable decision.
Use **57.14, 57.12 and 51.5** as the main targets. Probe **57.13**
in the same pass. Its disposition depends on whether the documented
member rule actually misclassifies a line. No closure is guaranteed.

| Candidate | What the harness can expose | Disposition |
|---|---|---|
| 57.14 | A source call that bypasses the survival hook | Start here. Counting probes is cheap and independent of the numerical result. |
| 57.12 | An empty sample and a genuine precision failure can produce similar messages | Test separate causes against the same reader. |
| 51.5 | Two historical loss counts and a separate aperture control with different units | Follow an existing graph path to a recorded run and test the interpretation. |
| 57.13 | A claim, an independent non-reproduction and a documented limitation | Inspect the neighbouring walker. Refer a policy change to the owner. |
| 47 and 58.3 | A speed tradeoff and an intermittent delay | Keep for later. Neither has a demonstrated fix with repeatable acceptance on every control. |
| 71.3, 71.6–8 | Distinct assignment, dual-number, conversion and generator paths | A separate turn-value batch would need several unrelated fixtures. |
| 78 and 79 | Metadata coverage across schema families | Good follow-up for broader graph coverage. Semantic checks need a separate physics review. |

## What was measured in preparation

The following commands were run before the handoff on `a6cbcc27`.
These are single-item diagnosis queries. Apply additional routing rows
when the actual work also includes validation, contracts, CUDA or commits.

```sh
tools/agent prepare Diagnose --item 57.14 --topic rounding
tools/agent prepare Diagnose --item 57.12 --topic rounding --topic precision
tools/agent prepare Diagnose --item 51.5 --topic rounding --topic beam
tools/agent prepare Diagnose --item 57.13 --topic rounding --topic magnets
tools/agent find L2110
tools/agent find L4472
tools/agent find L4662
tools/agent graph GaussianStrongBeamSpec
tools/agent graph _ROUNDING_SURVIVAL
tools/agent find _ROUNDING_SURVIVAL
tools/agent prepare Diagnose --item 69 --topic turns
```

The last graph query produced “unknown graph subject”. Text search found
the [older review](simplification_batch_s4_2026_12_13_evidence/RV3/RV3_leads.md#d-checked-and-found-sound).
The final preparation command returned 2 for the owner decision.
Keep it as a blocked control. An awaiting handoff also blocks startup.
Run the item comparison after approval so those reasons stay distinct.

**Lesson reading per item** uses whitespace-delimited words in the
common entry plus the files named under `topics` in each preparation.
One block is about 2,000 words. General guides, source and verification
are excluded in both columns. The original rule prescribed the entire
[pre-move collection](https://github.com/xud929/Octopus.jl/blob/9276e1193ec95666096aad17feef7c8fc8433466/docs/experiences.md).

```text
Whole collection  ███████████████████████████████   61,575
57.14  Hook       ████                               8,384
57.12  Sample     ██████                            12,170
51.5   Losses     █████                              9,862
57.13  Wrapper    ██████                            11,045
All four, union   ████████                          16,309
```

The union counts shared files once. Reproduce it from the four preparation
responses with the following code at the delivered revision.

```sh
python3 -B - <<'PY'
from pathlib import Path
import subprocess, json
paths = {'docs/experiences.md'}
words = lambda ps: sum(len(Path(p).read_text().split()) for p in ps)
for item, extra in [('57.14',''), ('57.12','precision'), ('51.5','beam'), ('57.13','magnets')]:
    cmd = ['tools/agent','prepare','Diagnose','--item',item,'--topic','rounding']
    if extra:
        cmd += ['--topic',extra]
    plan = json.loads(subprocess.check_output(cmd))
    selection = {'docs/experiences.md', *plan['topics']}
    paths.update(selection)
    print(item, words(selection))
print('union', words(paths))
PY
git show 9276e119:docs/experiences.md | wc -w
```

## What the next round should demonstrate

Start with source and the archived reports. No new numerical experiment
ran during selection. This is the path the current pilot actually
returns for 51.5. The dashed steps are work to do.

```mermaid
flowchart LR
    S[GaussianStrongBeamSpec] -->|requires| C[Backend consistency contract]
    C -->|checked by| V[Tracking validation]
    V -->|has run| R[Recorded composed line]
    R -. compare .-> H[Historical 895 losses]
    H -. reproduce .-> P[First lost particle, element and turn]
    P -. verify .-> D[Close with evidence or leave open]
```

1. **57.14 — test the hook.** The [declared route](../../src/elements/lattice_magnets.jl#L2808-L2817)
   and [turn selector](../../src/contracts/rounding_reader.jl#L1098-L1104)
   read the scoped predicate. The [edge builder](../../src/contracts/rounding_reader.jl#L1308-L1321)
   calls the underlying function directly. Use a counting delegate that
   preserves the bracket. Attribute calls to edge formation separately
   from final turn selection. Prove the test fails for a bypass, then
   compare default turns and both precisions with the original tree.
2. **57.12 — distinguish diagnoses.** [Unit D](simplification_batch_s4_2026_12_13_evidence/D/report.md#L76-L81)
   reports a 3 m quadrupole at 10 mrad. [RV3](simplification_batch_s4_2026_12_13_evidence/RV3/report.md#L101)
   could not reproduce this or 57.13. Record all missing fixture settings.
   Trace the [final sample](../../src/contracts/rounding_reader.jl#L435-L468),
   the [empty nudge](../../src/contracts/rounding_reader.jl#L358) and
   [nothing judged](../../src/contracts/rounding_reader.jl#L767-L772).
   Compare no survivors, a surviving valid reference and a deliberately
   narrowed reference. Preserve the refusal to count an empty comparison.
3. **51.5 — reconcile the losses.** [U2](simplification_batch_s1_2026_12_11_evidence/reports/U2_report.md#L113-L114)
   observed 895 losses among 2,000. The [later log](cuda_device_2026_12_29_evidence/single-output#L29-L56)
   reports zero lost coordinates on the composed CPU/GPU comparison
   at 2,000 particles and two turns. Its [separate aperture](cuda_device_2026_12_29_evidence/single-output#L206-L225)
   stopped 1,370 particles. The [comparator](../../src/contracts/Contracts.jl#L3390-L3449)
   counted 8,220 matching NaN coordinates. Distinguish those units and
   fixtures. Reconstruct the actual inputs, turn count, precision and
   [line](../../src/contracts/Contracts.jl#L2269-L2415) at each revision.
   Attribute the first loss by particle, element and turn. Verify CPU
   and CUDA masks and inject a one-particle disagreement. If the earlier
   configuration cannot be recovered, keep the historical question open.
4. **57.13 — test the neighbour.** The [walker](../../src/contracts/rounding_reader.jl#L1064-L1083)
   explicitly distinguishes a wrapped magnet from members of a wrapped
   line. Compare a bare magnet, a placed magnet and a wrapped line with
   shared members. Require a control where the placement changes
   survival. Compare predicted turns with actual tracking and the
   [existing single-placement witness](../../test/suite/rounding_float64.jl#L118-L124).
   Report a limitation separately from a proven defect. Leave a new
   line-level survival criterion for an owner decision.

For each item, freeze the proposed diagnosis, evidence paths and test
selection before running the probe. Compare a manual lookup with the
harness on the same revision and task, using separate read-only reviewers
when available. Give both the same authorization rules and truth checks.
Record which path actually found each required lesson, missed a contrary
source, changed a test or decision, or repeated an error. Keep unknown
comparisons marked unknown if no independent baseline exists. Capture
a resume from another adapter while a check is live. Confirm that the
check retains its identity and no duplicate starts. Finish with one
closeout review and record any resulting proposal separately from acceptance.

Publish a small side-by-side table per item with reading volume, required
evidence found, missed guidance, action taken, failing control, verified
result and disposition. Link source, commands and outputs. Show the
loss counts per arm and the survival calls per stage. Report reading
savings separately from changes in correctness. No fixed number of
closures or claimed speedup is part of acceptance.

## Separate backlog decision

The owner approved expanding the [knowledge graph](../todo.md) across
the repository. Derive coverage from the live registry, source tree and
tracked catalogues. Start with all Core Object families, solvers and
their implementation and verification links. Cover supporting code,
guides, scientific notes and evidence as separate inventories. Identify
unresolved or inapplicable relationships with reasons, test deletion
and stale evidence, and preserve public-only export and clean rebuilds.
Curate scientific arguments by topic. A link to a file alone cannot
establish the claim or that a contract ran. Measure this round's gaps
as input to that work. Whole-repository expansion remains a separate
project.

## Delivery baseline

[CI 562](https://github.com/xud929/Octopus.jl/actions/runs/52692338811)
on `a6cbcc27374bb31d9129bb94425fca54e1f86838` passed all six CPU
shards. The [join](https://github.com/xud929/Octopus.jl/actions/runs/52692338811/job/163123830093)
confirmed 30 files and 1,102 units exactly once under one set of settings.
The [MPI job](https://github.com/xud929/Octopus.jl/actions/runs/52692338811/job/163071832716)
passed 3,085 seam assertions with five supported launches and the expected
default three-rank refusal. PIC passed at one and two ranks and at one
and three with balanced partitioning. CI skipped GPU checks. The release
commit records the separate CUDA gate and exclusions. These results apply
to the delivered harness. The local Markdown handoff rides the next
batch before delivery.
