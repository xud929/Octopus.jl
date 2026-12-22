## U3 — Stage 6 MPI launcher fixtures

Independent read-only review at 5ba0316f with test/mpi_program_check.jl
SHA-256 d7025f75d2e2b67a2c4316b84d3dcbf4ea723a6afffdcbf832296166ec57d862.
Read all that file, test/mpi_seam_check.jl lines 1–154 and 440–641,
test/suite/mpi.jl lines 1401–1715 and test/mpi_seam_check_fixture.jl
lines 1–95. Compared docs/HANDOFF.md lines 55–81 and 129–141, the
turn-value design lines 517–648, 714–740, 819–837 and 1067–1084, MPI
policy lines 124–192 and docs/public_api.md lines 931–993, 1062–1133
and 1211–1228. Followed AGENTS.md and the audit protocol. Static probes
only. No Julia, edits, runtime-source verification or derivations.

### LEAD U3-1 [Moderate, confidence high] test/mpi_program_check.jl:164
Claim: Continued presence and output probes can reject for a window mismatch. Some immobility checks inspect the wrong object.
Mechanism: A fresh task starts at zero while peers continue at two. The output case also receives a turn-two beam. The species probe submits bad but checks b. Alternative tasks submit candidate but check t.
Repro: `grep -Ec '(presence|output) \? trial' test/mpi_program_check.jl` gave 2. `grep -Ec 'coordinate_arrays\(bad\)|candidate\.next_turn\[\]' test/mpi_program_check.jl` gave 0. Substitute fresh normal tasks and expect the window alone to suffice.

### LEAD U3-2 [Moderate, confidence high] test/mpi_program_check.jl:129
Claim: The station refusal does not isolate local energy agreement.
Mechanism: Changing the dynamic voltage also changes the digest. Successful runs inspect only the final station energies at turns 8 and 11.
Repro: `grep -nE 'station\(total-gain\)|fault === :station|links.refs' test/mpi_program_check.jl` found four sites. Use fixed 600/400 and 500/500 kV pairs with equal total and identical ordinary rows.

### LEAD U3-3 [Moderate, confidence high] test/mpi_program_check.jl:135
Claim: Generator position and steering rows after a failed fill can escape verification.
Mechanism: The failed task is discarded. The retry concerns a different task after admission refusals. Lines 145–147 check the energy, count and cursor only.
Repro: `sed -n '/for (fault,stop)/,/# Every refusal/p' test/mpi_program_check.jl | grep -c 'execute!(t,b'` returned 1. Compare the 2- and 8-turn records with clean runs and retry from the entrance with the fault disabled.

### LEAD U3-4 [Minor, confidence high] test/mpi_program_check.jl:59
Claim: Requested precision and global count have no independent check.
Mechanism: The parent compares six columns to one rank. A shared substitution of Float64 or another count can pass.
Repro: `grep -Ec 'eltype\(|isa .*\{T\}|typeof\(|length\(' test/mpi_program_check.jl` gave 0. Require six arrays with eltype T and 129 global entries.

### LEAD U3-5 [Minor, confidence high] test/mpi_program_check.jl:44
Claim: Local fills do not prove a vote per fill or execution of every refusal.
Mechanism: The previous turn-value fixture counts actual votes and refusals. The new marker is unconditional after its loops.
Repro: `grep -Ec 'multi_process_collective|refusal_checks' test/mpi_program_check.jl` gave 0. The initial design has seven first-window and five continuation refusals per multi-rank child.

Per-launch paths, rank files, extension and error type/token checks follow
the earlier launcher. The parent checks five successful launches and the
default three-rank refusal. It joins six repr columns by rank, checks
membership and compares physical and source rows. The final boundary
probe changes entrance 9 outside the nine filled rows. The CPU comparison
uses one and seventeen slots, zero turns and a changed live mask.
Execution and negative controls remain with the coordinator.
