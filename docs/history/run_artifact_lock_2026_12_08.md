# Plan step 9, first session: the run artifact's lock and its choices (2026-12-08)

Plan step 9 of the owner's plan of record (owner decisions 13, 17 and 21 of 2026-12-05,
[record](owner_decisions_2026_12_05.md), and audit F-60), its first session, carried out under the handoff the owner
approved with one change on 2026-12-08 (`../HANDOFF.md`, section 8): the addendum to
[`../design/run_artifact.md`](../design/run_artifact.md), (a) the sidecar lock and (b) the artifact choices; (c), the
machine description's items, is the next session's. Beside it: the counter RNG's BigFloat refusal and the stored-form
wording of the owner's answer 9. The numbers are in
[`plan_step9_2026_12_08_evidence/`](plan_step9_2026_12_08_evidence/).

## 1. The interview and CI run 520

The handoff's state was verified as recorded, no difference (`main` level with `origin/main` at `4fbd578`, the tree
clean, the worktrees the main checkout and `paper-cpc`, no job). CI run 520 (id 48180623958) on `4fbd578`: green, six
shards and the accounting job, 50 min 47 s. The session put every approval in one interview with a recommendation
each and asked the owner to approve all or name the items to change; the owner named one: **the rounding policy's
`AGENTS.md` invariant and routing row declined**, "AGENTS.md ... should serve as an entry point". Every other
recommendation taken (`../HANDOFF.md`, section 8): the policy note adopted with its generic bound (32 x the
in-precision envelope across backends, C_A = 64 against the exact result); the design-signal rows a batch of their
own after plan step 9 (9b), the simplification after them; the counter RNG's refusal in this session; case L and the
two Faddeeva algorithms to the simplification; the flat strength-route particle documented as the stored form only; a
bare `gamma0` silent; this session's scope the addendum, (a) and (b); the setup of the handoff; the push after a green
gate without asking again. Mid-session the owner asked which Faddeeva algorithm each backend uses and whether its
precision suffices across backends (section 2, "The owner's question").

## 2. The work

Commits `6fe2959..` (the approval; the addendum `e51989f`; `82ec2c7`; `272301e`; `d03cafa`; `ee03b91`; `470ff31`;
`9dba451`; `e451b6f`; `547371f`; the evidence and ledger `f7cf62f`), three units and two fix units in agent worktrees
with depots of their own (`result/step9_2026_12_08/bin/jl-<unit>`), at effort high; the coordinator wrote the
addendum (after probes), the stored-form wording, and one fix found by its own timing.

**The addendum** (`e51989f`, two blockquotes in `../design/run_artifact.md`, written after the probes of
`lock_probes_summary.md`): SIGTERM runs the `atexit` hooks 0.14 to 0.3 s after the signal (3.4 s inside a four-thread
`@threads` region, 0.22 s while the main task waits on a CUDA kernel) and never a `finally` block; the hook receives
128 for SIGTERM, SIGINT and SIGQUIT alike; SIGHUP runs no hook; a Julia `Timer`, or a task sleeping on another
thread, ticks 0 times in 10 s while the main task runs a turn that never yields (1, 2 and 4 threads). Hence the lock's
four layers (the line's new fields; an `atexit` release to `<path>.lock.cancelled`; a takeover of a holder dead on
this host; a heartbeat from a watcher process, a lock from another host reported as probably stale and never removed),
one verdict for writers and readers (F-60), the record in the receipt and a `/lock_events` product; and the four
artifact choices of decision 17.

**Unit RN** (`272301e`), the counter RNG's recursion: every draw entry refuses a floating-point type other than
Float32 and Float64 by name (`_refuse_counter_draw_type`, `@generated` so its message is a constant of the device IR;
a control kernel with an interpolated throw fails `InvalidIRError`), and a counter-RNG Gaussian `Beam` in such a type
is refused before its stream is taken. Red 45 pass, 180 fail, 2 error of 227 (StackOverflowError where a refusal
belongs, cause-less MethodErrors from the siblings, the stream counter moved); green 227/227; Float32 and Float64:
optimized code of the eight draw entries and the SHA-256 of a radiation task and a counter-RNG beam byte-identical
before and after.

**Unit AC** (`d03cafa`), decision 17: (i) a mid-run `save_run_artifact` flushes every producer bound to the artifact
in this `execute!` (the luminosity channels, the turn-modulation recorders, the moment and BPM probes) first; (ii)
luminosity channels stamp `s` (weak-strong) or `s_beam1`, `s_beam2` (strong-strong); (iii) line-placed probes stamp a
provenance `path` (`RING/ARC1/IP6`); (iv) weak-strong channels are labelled by element name where one exists, a
continued positional file keeping its labels. Red on `4fbd578` then green: (i) 21 pass, 11 fail, 1 error of 33 to
33/33; (ii) 4/13/1 of 18 to 18/18; (iii) 4/11 of 15 to 15/15; (iv) 5/8 of 13 to 13/13. Its deviations, each judged
sound by the review or refined by FX1, are the addendum's "as landed" note.

**Unit LK** (`470ff31`), decision 21 and F-60: the four layers and the record. Red on `4fbd578` then green: in-process
layers 21 pass, 20 fail, 13 error to 95/95; cross-process (SIGTERM in a busy turn, SIGKILL, a CUDA kernel) 6/7/4 to
22/22; SIGTERM while rank 0 waits in a collective, under the launcher, 1/3/1 to 6/6. The release came 0.2 s after
the signal during a CUDA kernel (the process exiting about 29 s later, when the kernel ended) and 0.19 to 0.21 s on
MPI rank 0. Its deviations (the takeover's guard file among them) are the lock addendum's "as landed" note.

**The stored form** (`82ec2c7`, the owner's answer 9): the strength-route cavities' `mc2` and `charge` given beside
`strength` and `gamma0` documented as the stored form only (docstrings, `ParamMeta` meanings, construction help,
`../public_api.md`); `validate_element_metadata()` passed; no behaviour change.

**The owner's question: the Faddeeva function on each backend** (`faddeeva_vs_exact.jl`). The host evaluates
`erfcx(-im z)` (SpecialFunctions, openspecfun's Faddeeva package); the device the N = 32 Weideman rational form with
a continued fraction beyond (`faddeeva_w_upper_reim`). Against an exact w(z) (its Taylor series in 1024-bit
BigFloat, 2508 points with x, y in [0, 14]): the host within 63 eps (median 0.6), the device up to 1393 eps (3.1e-13
at z = 5 on the real axis; 99th percentile 1292). On the suite's 110 by 12 um elliptic beam to 10 sigma the host's
Bassetti-Erskine kick is 10.5 / 3.5 ulps of Kx's / Ky's scale from exact, the device form's 560 / 244, host against
device 557.5 / 243.5: the algorithm class is the device approximation's own error, about 1e-13 of the kick, far below
any physical tolerance; in Float32 both are within 3 eps. Recorded in the simplification row (the owner's answer 8
keeps the class until the 256-bit route exists; this series is that route for w).

## 3. The neighbour audit

One reviewer at effort xhigh in a detached worktree, two passes, read-only, leads with reproductions
(`result/step9_2026_12_08/review/`, untracked).

**Pass 1, RN and AC** (eight leads, seven Minor and one Info), fixed by unit FX1 (`9dba451`), each red then green:
R1-1, element names spelling positional labels in swapped order crossed the channels on a continuation (measured:
`strong_beam_2` held element 1's values, then element 2's) -- a name `strong_beam_<j>` is used only on channel j;
R1-3, a channel continued by the other task kind kept a stale `s` -- a stamp deletes the other kind's position; R1-4,
a strong beam after a compiled runtime object was stamped `s = 0.0` at 2.0 m (and probes, before this batch, alike)
-- a stamped arc walk leaves every later position unknown; R1-6, the clash warning on every rank and every
`execute!`, and a non-root receipt listing labels the run did not apply -- rank 0, once per task, and `channels =
nothing` on the other ranks; R1-2, R1-5, R1-7 documentation (what a mid-run save holds; a refused draw on a line
tracked element by element comes after the first elements moved the beam, pinned; the `TaskOutput` docstring; the
design note's stale passages, `ee03b91`); R1-8, the preservation instrument's records will differ (ledgered). Red on
`d03cafa`: labels 17 pass, 5 fail, 1 error; arc positions 22/11/2; the MPI launcher block 2870 pass, 5 fail. Green:
labels 23, arc 35, mid-run save 37, counter RNG 233; MPI seam 2875/2875.

**Pass 2, LK** (one Major, five Minor, three Info), fixed by unit FX2 (`e451b6f`): **R2-1 (Major)**, a live holder in
another pid namespace on the same host (a container: same hostname, same boot id) was judged dead and taken over;
the reviewer measured the second writer running while the holder lived and the holder's file left unreadable --
"dead here" now needs the same host, boot id and pid namespace (`pidns=` on the line) and a death confirmed by
`kill(pid, 0)` (ESRCH; EPERM is alive), a boot id differing counts as a reboot only when the lock predates this
boot, and every other doubt refuses (red: 16 fail, 1 error in-process, every case taken over; 4 fail, 2 error across
namespaces; green 19/19 and 10/10). R2-3, older-format locks still misreported a missing or text file -- the open's
own error passes through, unretried; R2-4, `read(out, :lock_events)` on a file without the group returns the empty
table; R2-5, a left takeover guard blocked every later takeover -- the exit hook removes it, a dead guard is cleared;
R2-6, a watcher forked per save and from MPI rank 0 -- none for a save or under `MultiProcessExecutionPolicy` (ledgered
for a measurement on the production fabric); R2-7, a lock held by this very process named as such; R2-9, robust test
waits and cleanup. **R2-2** found a false sentence in the coordinator's own addendum (a refusal "reaches every rank by
the prepare's existing collective": there is none); corrected beside it, the pre-existing hazard ledgered.

**The coordinator's timing on the integrated tree** (`547371f`). Unit LK's watcher cost 1.005 of the turn on its own
tree; on `e451b6f`, the same harness on four pinned cores: 8.5 % at a 1 s period (8 ABBA pairs, paired 1.011 to
1.195; 3 pairs of 12000 turns 1.076 to 1.11) and 3.8 % at 30 s, where no refresh fell inside an arm -- a cost of the
child existing. An external 1 Hz loop on the same cores cost nothing; a bare `sleep` child of the Julia process 1.9 to
4.0 %, unreferenced -2.6 to 0.3 %. The watcher's libuv handle is now unreferenced: 1.008 at 30 s and 0.984 at 1 s,
inside the A/A noise of +-3 %, bits identical in every arm; pinned by `uv_has_ref == 0` (red 1 on `e451b6f`).

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The heartbeat is a watcher process, not a Julia timer (measured: a timer does not tick in a busy turn); no watcher
  for a save's lock (milliseconds) or under `MultiProcessExecutionPolicy` until the fork is measured on the
  production fabric (an owner item for the next interview).
- The record of a cancelled or taken-over lock is a new product, `/lock_events`, created only when an event occurs,
  not a ledger column: a new `/execution` column would have refused every continuation of an older file.
- The review's fixes in this batch; what it found outside the batch's blast radius ledgered (section 8): the
  prepare's rank-0-only refusals, the refused draw after the first elements (a preflight needs a derived "draws"
  property), the aperture and RF-survey arc positions after a runtime object, the strong-strong marker defects.
- (c), the machine description's items, handed on whole, its addendum first, as the owner's scope said.

## 5. Measurements

The evidence directory's `README.md` lists every file; the units' red and green logs, the review's probes and the
timing runs beside them stay in `result/step9_2026_12_08/` (untracked, regenerable from the committed tests and
harnesses).

## 6. The gate

The full gate in its parallel form, CUDA active (the RTX 4500 Ada), on `f7cf62f` (tree `55a0cff`, the batch's final
`src/` and `test/`), 03:55:43 to 04:27:56 UTC: **green**, 28 workers `ok`, 823 testset units each exactly once (0
exactly-once violations), 176,844 passes, 0 failed, 0 errored, 1 broken (the standing mark in `lattice_machine.jl`),
wall 30.8 min; no lane skip. The CUDA arm ran its 27 derived scripts with exit 0 (`validation/rounding_triage.jl`'s
quick mode 159.1 s, `tracking_backend_consistency.jl` 667.9 s). Before it, on the same tree, "Architecture
integrity" (49/49) and the two source sweeps (Core.Box 5/5, detached docstrings 11/11) ran extracted. One note new to
this batch: the driver reported that `artifact_observers.jl` "left processes in its process group" and stopped them
(no earlier gate log has the line); the verdict is `ok` by the driver's design, the processes were not identified
(likely a heartbeat watcher or a test's holder outliving its worker; a `todo.md` item). The log stays in the main
checkout (`result/step9_2026_12_08/gates/full_gate_f7cf62f.log`). The markdown-only commit carrying this record, the
ledger's closure and the next handoff ran the fast lane on its own tree before the push (the handoff names the
result).

## 7. Questions for the owner (the next handoff asks them)

1. The heartbeat under MPI: who measures the watcher's fork under the production launcher and fabric (Perlmutter),
   and is it enabled after a clean measurement? Until then an MPI run's lock has no heartbeat (refused as before
   when found on another host).
2. The prepare's refusals raised on rank 0 alone (a pre-existing hazard): fix with a broadcast of the prepare's
   outcome, in which batch?
3. Arc positions after a compiled runtime object: the aperture (`aperture_s`) and the RF cavity survey still advance
   nothing for one, which gives a cavity after a compiled drift a wrong slip-corrected kick silently: a derived length
   on the runtime objects, or a refusal of a runtime object ahead of a position-dependent spec?
4. The refused draw on a line tracked element by element: a preflight refusal from a derived "draws" property, when?
5. The strong-strong collision-marker defects (no top-level marker with an artifact crashes; a marker inside a
   kept-whole sub-line is invisible): beside (c), or the hygiene of a later batch?
6. Plan step 9's (c): its scope and setup.

## 8. Ledger

Closed into the archive: "The counter RNG recurses for BigFloat". Updated: the step-9 row (open for (c) only), the
run-artifact niceties row (open for the live text mirror and the concurrent-reader harness only), the in-memory
follow-ups row ((2) landed), the Minor pointer row (F-60 closed; five ids remain, all with the turn-modulation
redesign), the simplification row (the Faddeeva measurement). Opened: "The lock's heartbeat under MPI: measure the
watcher's fork on the production fabric" (owner item); "Prepare refusals are raised on rank 0 alone under MPI"; "A
refused draw of a beam type the counter RNG cannot draw comes after the first elements moved the beam"; "Arc
positions after a compiled runtime object: the aperture and the RF cavity survey"; "Strong-strong collision markers:
no top-level marker with an artifact crashes; a marker in a kept-whole sub-line is invisible"; "Small observations of
plan step 9". Lessons: "A live child process keeps the event loop alive, and every threaded turn pays for it", "A pid
names a process only inside its pid namespace", and second instances of "A unit's green script is a measurement of
its tree" and "A record's 'taken' is checked against the code".

## 9. Not verified

No MPI run on another fabric (Slingshot/CXI) and no second host: the cross-host layer is tested with hand-written
lines and aged modification times only. The pid-namespace test needs unprivileged user namespaces (it skips loudly
where they are refused, likely on CI's runners). A same-named machine whose holder started before this boot still
reads as a reboot. The heartbeat's turn-time cost is measured at 1 s and 30 s periods, not at the default 60 s
(which, unreferenced, has neither the continuous nor a per-tick cost at those periods). A Float16 radiation element
with excitation could not be built on this host, so the device refusal's message path through a spec is unmeasured
(a Float16 draw kernel compiles through it). The weak-strong `s` on the CUDA route matched the CPU run on the review's
case only.
