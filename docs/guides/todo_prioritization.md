# Choosing work for the TODO closure loop

Apply this guide on **Start the TODO closure loop** and carry it into
every successor. Improve scientific correctness, numerical reliability,
performance, usable capabilities and maintainability. Treat the number
of rows closed as a secondary measure. **Start the handoff** follows
the recorded plan and its order.

The coordinator makes and records these judgments. The
[campaign harness](campaign.md#selecting-work-within-a-shared-deadline) schedules
a frozen set of tasks using the supplied priorities, dependencies,
estimates and limits. It does not classify impact or enforce the
time shares below.

## Rank the whole ledger

1. Verify the [handoff](session_handoff.md#how-the-next-session-starts)
   and reconcile actual work, claims, gates and CI. Read the entire
   [ledger](../todo.md) and [lessons](../experiences.md). Identify the
   opening commit and its task IDs. Keep this baseline across batches.
2. Account for every row. Separate [owner decisions](../decisions.md),
   [deferred triggers](../deferred.md), [standing exclusions](../experiences/decisions.md),
   protected declarations, unmet dependencies and work outside the
   approved scope. Give a reason and reopening condition for each hold.
   A blocked major problem keeps its significance.
3. Classify every eligible row using the strongest evidence available.
   State the scientific consequence, practical frequency, affected
   users or workflows, other work blocked and confidence in the
   evidence. Cite a source or reproduction. Distinguish a measured
   failure from a hypothesis or an old observation needing replay.
4. Rank by consequence and reach. Within a class prefer work that
   unblocks important objectives, has stronger evidence or has waited
   longer. State the tie-break used. Cost affects feasibility. Keep the
   impact rating independent of cost, familiarity, recency and ease of
   closure.

| Priority | Consequence | Example |
|---|---|---|
| P0 Critical | Credible immediate risk to scientific results, data integrity or the validity of a release | A current production comparison silently certifies lost particles |
| P1 Major | Material numerical error, performance regression or loss of an important capability | A representative production lattice cannot run on a supported backend |
| P2 Moderate | A restricted workflow fails or maintenance costs recur with a bounded impact | A supported input combination requires a workaround |
| P3 Minor | Local inconvenience or low-exposure tooling or diagnostic issue | A message omits useful context while the operation fails correctly |

These are examples. A rare case can have severe consequences. When
impact is uncertain, propose a bounded measurement that can change
the ranking. For example, a comparison that accepts empty arrays
for a populated beam can invalidate a physics claim. Reproducing
that on the release path could justify an immediate interruption. A correct refusal with an incomplete hint
can wait unless the missing advice has comparable consequences. Never relax a scientific acceptance test to make work fit.

## Propose the campaign once

In the [startup interview](campaign.md#running-the-todo-closure-loop)
show the ranked shortlist and the reason each higher-ranked item that
was passed over must wait. Explain why the proposed objective outranks
its strongest alternative. Give the first milestone, independent
completion test, contrary control, dependencies, cost including
compilation and transfers, and the verification reserve. Summarize
the rest by class and exclusion. Keep the full assessment available
for review. Remain read-only until approved.

Ask the owner how long to run, whether to cap coordinator sessions
and which automatic launches to allow. Use the first limit reached.
Keep one absolute expiry across plans. A session count alone needs
an agreed wall-time ceiling for the scheduler. Reserve verification,
delivery, CI, recovery and closeout before pricing engineering work.

Propose these adjustable shares of **engineering time** over the
whole campaign. Count investigation, implementation, targeted checks,
reviews and transfer work once. Count parallel work by elapsed time.
Keep release gates, delivery and the CI watch separate. Charge
engineering done during CI to its objective.

| Priority | Target |
|---|---:|
| P0 and P1 together | 80% |
| P2 | 15% |
| P3 | 5% |

Use spare lower-priority time for higher priorities. Do not fill time
reserved for a major objective with small tasks just because they fit.
Agree on permitted exceptions at startup. When nothing significant
can advance within the remaining scope and budget, record the reason
and stop. Protect the reserve.

## Select and persist

At startup and every batch boundary, compare the whole live ledger
again. After each round reconcile new evidence and remaining budgets.
Resume a significant unfinished objective when it remains the best
choice. If selecting a lower priority, name the stronger alternative,
the constraint and the evidence that would allow it to resume.
For a scheduled plan translate the approved order into the existing
numeric priorities, with larger numbers earlier. Check dependencies,
the forecast and the actual selection returned at release. Never
change a frozen plan to make a different task win.

A difficult objective may span sessions. Before freezing work, define
meaningful independently verifiable milestones. For example, first
reproduce a production failure and identify its onset on a matched
control, then test a repair against the same cases. Pass on the
hypothesis, established facts, uncertainties, exact reproductions,
failed approaches, evidence, next milestone and remaining authority.
Keep the parent open until its complete acceptance test passes.

The chat harness requires a completed ledger item for each release.
Use separate already approved ledger items for independent milestones,
or use the [ordinary handoff](session_handoff.md) for unfinished work
outside that queue. Never call `finish` on a partial result, transfer
a live claim to a different writer, or split work to earn a delivery.
Resume an interrupted owner under the [recovery rules](campaign.md#selecting-work-within-a-shared-deadline).

## Handle discoveries

Continue the required neighbour audit. Record each confirmed finding
immediately with a stable ID, evidence, origin and completion test.
Keep discoveries distinct from the opening ledger even in later plans.

- For a P0, pause affected work and hold delivery. Resolve the risk
  within the owner's authority or record the blocker and escalate.
- An in-scope regression, invalidated verification or direct blocker
  of the current objective can require immediate repair. Record why
  the selected work cannot stand without it and recheck the fix.
- At the next batch boundary a new P1 can compete on the same evidence
  as every other candidate. Other discoveries normally wait for the
  next campaign. A minor finding from a follow-up gets no preference.

These rules grant no extra authority. Keep the original scope, controls
and frozen inputs. Review any independent new task for a later plan.

## Keep the choice auditable

After approval commit a dated assessment under [history](../README.md)
with the opening revision, objective, approved limits and split.
Link it from the handoff and index. Use one row per ID. For example,
a hypothetical pair might read as follows.

| ID and origin | Impact and confidence | Priority | Dependency or hold | Next outcome and estimate | Rank and decision |
|---|---|---|---|---|---|
| A, opening | A production line fails on GPU, reproduced twice | P1 | Idle GPU available | Isolate the failing segment and verify a control, 2 h | 1, select |
| B, discovery | One help message omits an optional hint, reproduced | P3 | None | Check the suggested value, 20 min | 2, record for later |

Keep private inputs out of public records. Write each reassessment
as a new dated record with reasons for changes. For each completed
round use the recorded claim and release times, or document which
boundaries were available. Count interrupted attempts and identify
waits. Never reset the class totals at the next batch. Leave ledger titles,
completion tests and ordering alone when only priority changes.

At each transfer carry the objective, assessment reference, actual
and remaining time per class, assumptions and exceptions, remaining
sessions and launches, deadline, reserve and outstanding jobs. At
closeout report significant outcomes and unfinished milestones first,
then engineering time by class against target, original closures,
discoveries resolved and still open, remaining risks and checks skipped.
Reconcile each count with the ledger and actual releases. A deferred
item is neither a closure nor a failed check.
