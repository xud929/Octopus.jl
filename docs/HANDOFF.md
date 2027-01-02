# Octopus · after the January 1 Claude Code campaign

**Status: awaiting approval, 2027-01-02.** The campaign approved on
January 1 ends with the delivery that carries this file. Its approval
covers the CI watch and the closing report of that delivery. It gives a
later session nothing. The next campaign needs its own interview.

## 1. Verify the transfer

Start in the owner's main checkout on acnlinj4. Compare `HEAD` with
`origin/main` and read the CI run of that commit by SHA, attempt and job,
through the join.

```sh
git status -sb
git log --oneline -12
git rev-parse HEAD origin/main
git ls-remote origin refs/heads/main
tools/agent resume
tools/agent doctor
```

The closing report with the gate, the CI result and the time by class is
a later Markdown commit. If it is missing, the session stopped before CI
finished, and the report is owed.

## 2. Done and owed

Four opening rows closed: 63, 70.1, OCT-DUAL-BEAM and
OCT-DUAL-REFERENCE-CHAIN. Two rows found on the way closed as well, and
nine are open. See the [opening](history/todo_assessment_2027_01_01.md) and
[second](history/todo_assessment_2027_01_02.md) assessments.

- [Mesh scan](history/emittance_growth_mesh_2027_01_02.md). The mesh does
  not set the late emittance growth. A fit has to start after settling.
- [Chain](history/audit_todo_dual_chain_2027_01_02.md),
  [beam](history/audit_todo_dual_beam_2027_01_02.md) and the
  [agreement rule](history/audit_todo_chain_rule_2027_01_02.md). Derivatives
  pass through cavity chains and referenced beams. Three rules failed
  review before the strict one.
- [PIC host time](history/audit_todo_pic_host_time_2027_01_02.md). A Float32
  turn is 29% faster and device memory falls by half.

The two historical Gaussian timing flags were not rerun.

## 3. Choose the objective from the prompt

**Start the TODO closure loop.** Rank the whole ledger again under the
[priority guide](guides/todo_prioritization.md). No P1 row is open. Among
the P2 rows look first at OCT-COORDINATE-RECORD, where a failed write
makes the next good record read as garbage, and at 70.2, 50.6 and 66,
which bear on numbers that users rely on. This is advice and no
preselection.

**Start the handoff** keeps the separate [OCT-LOOP plan](history/oct_loop_plan_2026_12_31.md),
OCT-LOOP-LESSONS first. This campaign did not touch it.

## 4. What the client can do

Claude Code ran three successors by itself, one after another, through
the campaign queue and `claude --bg` in auto mode.

- Launch from a trusted folder. A new clone outside one is refused with
  `--add-dir` and without. A session started in the main checkout can
  still work in the clone.
- Pass the ticket in a private file. Launch text is visible in `ps`.
- The attended session gates and pushes. Successors only commit locally.
- CI job logs need a login that this host lacks.

Price a reviewed kernel change at two to three hours and a GPU row by the
length of its queue. This campaign's first estimates were about half of
what the rows took, and P2 went past its five hours.

## 5. Reading

[AGENTS.md](../AGENTS.md), this file, the [session guide](guides/session_handoff.md),
the [ledger](todo.md) and [lessons](experiences.md) in full, the
[standing](experiences/decisions.md) and [pending](decisions.md) decisions
and the [deferred](deferred.md) triggers. For the backlog prompt add the
[campaign procedure](guides/campaign.md#running-the-todo-closure-loop).

## 6. One startup interview

Ask for the duration and reserve, a session cap, automatic launches, the
ranked scope, the P2 limit in hours, subagents, local commits, pushes and
CI access together, each with a default. OCT-AUTH remains pending.

## 7. Risks

- The last version of a rule needs the same attack as the first.
- A GPU scan and a GPU repair starve each other behind one lock. Give the
  row that blocks a delivery the next turn.
- Keep the reviewers of a patch apart from its author.

## 8. Approval
