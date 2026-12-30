# Manual lookup at a8ee39e6

Read-only review before Julia work. The writer checked the leads separately.
I read the common entry and checks, decisions, rounding, precision, beam
and magnets in full. Supplemental reads covered workflow L0316/L1123/L1926,
CUDA L1712/L4591 and parts of the contracts guide. I searched the turn and
artifact lessons by keyword. I used no harness command or numerical execution.
The assignment and the field trial plan were visible to both reviewers.

I opened the inherited lines and searched the reports, then the raw files.

```sh
git show 157e1383:docs/todo.md | nl -ba | sed -n '51p;57p;69p'
rg -n '_ROUNDING_SURVIVAL|_lattice_survives|nothing verified' src test/suite validation docs/experiences
rg -n 'nothing verified|895|1105|aperture_1|unattributed' docs/history/simplification_batch_s*_evidence
git log --all --oneline --grep='lost particle'
git show db5533a8:src/contracts/Contracts.jl | sed -n '/^function _cross_backend_composed_line/,/^end$/p'
```

| Key | Lesson IDs | Lead and expected control |
|---|---|---|
| 57.14 | L0014 L0129 L1695 L1974 L2110 L4662 | The override in the existing pin tests misses the lazy edge at rounding_reader.jl 1311–1320. Distinguish both endpoints and 60 midpoints from the final calls. Break the bracket and compare a non-edge row. |
| 57.12 | L0193 L1235 L2110 L4374 L4472 L4524 | Both D and RV3 base logs show the empty nudge despite RV3's summary. Replay both pitches at 0.01 and force the old three turns separately from current selection. Check earlier survivors, a total kill, a narrow leaf and the code-path narrowing test. |
| 51.5 | L0218 L2110 L2287 L4472 L5356 | The verified U0 supplement gives 1,105 live only at turn three. S2 U3's final output 103–172 reports 636 aperture stops and 259 unattributed losses. The printed zero counts are disagreements. Trace every exit before the aperture. Use explicit T inputs and flip all six coordinates of one particle. |
| 57.13 | L0218 L2110 L4327 L4652 L4662 L4688 | The single-quadrupole placement comparison in elements_tracking.jl 9835–9857 and the forwarding tripwire in turn_modulation.jl 340–345 constrain a repair. Compare F7 bare, directly placed, wrapped and with an identity neighbour, checking full masks and the actual five probes. |

I initially followed the aperture explanation. Searching for both logged
and unassigned losses changed the expected test. The later U3 final log
supersedes the first muladd variant I found. The old pitch selection was
derived, so forcing three passes today needs a separate selection control.
Decision 69 remains pending in the owner ledger.

## Neighbour review of the first candidate

I read the changed placement methods and their two consumer walks. The
writer judged and ran the controls independently. These leads describe
the intermediate reader in the [draft](../survival_2026_12_30_evidence/draft.patch).

### LEAD MAN-1 [Major, confidence high] src/contracts/rounding_reader.jl:1081

Claim: Whole-placement survival can hide a failed member.

Mechanism: With two opposite straight kicks the first exceeds 0.25 but
the exit momentum vanishes. The first candidate stopped descending into
members as soon as the assembly qualified. Its declaration walk also
passed the entire assembly as each child's test.

Repro: Run [guard.jl](../survival_2026_12_30_evidence/guard.jl) on the
draft. Compare the member's 0.375 with zero at the exit, and the reverse
case of two positive 0.1875 kicks.

### LEAD MAN-2 [Moderate, confidence high] src/contracts/rounding_reader.jl:140

Claim: Every active child can reprobe the entire placement.

Mechanism: The frame and each field-bearing child pass the same placed
object to the hook. Each evaluation applies all the members.

Repro: The same guard counts five and nine calls for four and eight
identical quadrupoles. This is a count prediction, not a timing result.

### LEAD MAN-3 [Minor, confidence high] test/suite/common.jl:557

Claim: The suite inventory can see a different declaration set.

Mechanism: The helper reads each child in isolation while the candidate
gates it through the whole assembly.

Repro: Compare the two translations in the opposing-kicks reader case
with the isolated translation guard. Test the adding pair too.

The mixed aperture, single curved anchor, forwarding roll and nominal
turn wrapper were inspected at source level. No claim about arbitrary
dynamic nesting or GPU behavior follows from this review.
