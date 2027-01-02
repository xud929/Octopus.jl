# Session Handoff

Route here from the `AGENTS.md` task table when a session starts and
`docs/HANDOFF.md` is awaiting approval, or when a session of a multi-session
plan should end and hand its work to the next one. The rules were adopted by
the owner on 2026-12-05 ([record](../history/owner_decisions_2026_12_05.md),
section 4).

The optional [terminal workflow](agent_workflow.md) shows pending
reviews and checks with `tools/agent resume`. Verify the actual checkout
and the owner's approval even when this command reports a known session.
For a session opened with `prepare --begin`, use `tools/agent closeout`
before leaving. Record any accepted correction in the project under the
usual authorization and verification rules.

## Where a handoff lives

- [`../HANDOFF.md`](../HANDOFF.md) is tracked and holds only the **latest**
  handoff. Its first line after the title is a status line: `awaiting
  approval`, `approved` (with the owner's changes, if any), or `consumed`.
- A superseded handoff is copied, before `docs/HANDOFF.md` is overwritten, to
  the untracked `result/handoff/<date>_<slug>.md`. Git's history of the one
  tracked file keeps earlier versions; no archive is kept in the tree.
- The session's memory notes carry a pointer to a handoff awaiting approval,
  so the next session finds it at once.
- **A handoff never holds the only copy of a decision or a measurement.**
  Decisions go into `docs/todo.md` rows and a dated record under
  `docs/history/`, lessons into `docs/experiences.md`, before the handoff is
  written; the handoff points to them.

## When a session hands off

The session proposes a handoff, and the owner agrees, when:

- a batch or a stage reaches a clean boundary: committed, its gate run or
  stated as owed;
- the next work wants another model or effort (a design note at max, a
  mechanical batch at high);
- the context has grown large enough that summarization could drop detail;
- a long wait begins (a multi-hour gate, a GPU job) whose result a later
  session judges;
- the owner asks.

A handoff is written at a clean point. Work in progress is committed, or
listed with its worktree path and what remains; anything still running is
named with its log path and the command that reads its result.

## What a handoff contains

The template, in this order:

1. **State, with the commands that verify it.** Branch, `HEAD` and
   `origin/main`, clean or dirty, worktrees, running jobs and their logs.
2. **Done in the session.** Commits, gates (lane, result, log), and what is
   owed: a gate, a push, a CI run to record.
3. **The next task.** The ledger rows and decision items it carries out, what
   is in and out of scope, the `AGENTS.md` routing rows that apply, the change
   class and the gate it owes, what "done" means for it.
4. **Recommended setup.** Model; effort for the coordinator and for each kind
   of subagent; whether to fan out and how (units, worktrees); machine needs
   (GPU, a quiet machine); estimated duration. Advice for the owner, who
   decides.
5. **Reading list.** The minimum files and sections, in order.
6. **Binding decisions and open questions.** Pointers into the decision
   records, quoted where short; the questions the owner should answer at
   approval.
7. **Risks.** The `experiences.md` lessons that apply.
8. **Approval.** Left empty; the next session records the owner's answer.

## How the next session starts

**“Start the handoff”** selects the latest tracked plan.
**“Start the TODO closure loop”** selects a
[backlog campaign](campaign.md#running-the-todo-closure-loop).
For that route read the [priority guide](todo_prioritization.md)
before proposing the first objective and at every transfer. Preserve
the dated assessment, baseline, milestone and remaining limits in
sections 3, 4 and 8. Distinguish new findings from original work.
The ordinary handoff keeps its recorded order.
Both start with the transfer checks below. State the selected objective
in the proposal and carry it into the next handoff. Include the
[successor and delivery permissions](campaign.md#start-from-a-coding-session),
duration, optional session cap and explicit launch allowance in the
same interview. A successor already covered by a valid approval
verifies the transfer and continues within the recorded limits.

1. Read `AGENTS.md` and `docs/HANDOFF.md`.
2. Verify the state it records with its commands and report every difference.
   A handoff is a claim to check, not a fact.
3. Present a short summary to the owner: the task, the setup, the open
   questions, and **every approval the session's plan will need**, asked
   together in one interview: the handoff's questions, the push after the
   gate, worktrees, any irreversible step the plan can foresee, any text the
   owner approves word for word (`AGENTS.md`).
4. **Change nothing until the owner approves.** Record the answer (approved,
   or approved with changes) in the approval section and set the status line.
5. Then work, **to the end of the session, without stopping to ask** (owner
   rule, 2026-12-05). A question that arises later and needs the owner -- a
   physics decision, an approval the interview did not cover -- is recorded
   in a `docs/todo.md` row or the next handoff's open questions and asked at
   the next session's start; the work it blocks waits, the work it does not
   block goes on. A step the interview did not authorize is not taken: an
   unauthorized push stays owed in the handoff, and an irreversible step
   (`AGENTS.md`, "Change Authorization") waits for the next interview. A red
   gate is recorded and reported, never pushed. The approval edit is
   committed with the session's first commit.

## Closing a handoff

When its task is done, or a newer handoff supersedes it, the handoff's status
becomes `consumed`; the next handoff overwrites `docs/HANDOFF.md` after the
old text is copied to `result/handoff/`, and the memory pointer moves with it.
A handoff commit is markdown-only: its gate is the one owed before the push
that carries it.
