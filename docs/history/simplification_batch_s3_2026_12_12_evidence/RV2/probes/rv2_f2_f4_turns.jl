# rv2_f2_f4_turns.jl (reviewer RV2, 2026-12-12): unit F4's pinned turns (`_ROUNDING_ROW_TURNS`, on main since fbcf4e4) against
# unit F2's instance set (2818aee, its new and replaced rows), before the coordinator integrates F2: run on F2's exported
# tree, every row of the set in both precisions whose derived turns are not 3, beside F4's table (copied below from main
# fbcf4e4), and every table label F2's set does not hold. After integration a row off its pin, or a pinned label the set
# lacks, makes `_rounding_instances` throw at its build (both rounding files red at their first testset).
# Usage: julia --project=<F2's tree> rv2_f2_f4_turns.jl
using Octopus, Logging
const O = Octopus
const F4_TURNS = Dict{String,Int}(
    "class point: thin_accelerating_cavity" => 1, "example: thin_accelerating_cavity" => 1, "accelerating cavity thick" => 1,
    "accelerating cavity zero voltage, thin" => 1, "accelerating cavity zero voltage, thick" => 1,
    "the backend-consistency script's composed line" => 2,
    "drift-kick body, 0.5 rad per body step" => 1,
    "drift-kick pure dipole under Forest-Ruth, 0.6 rad per step, at the 1.2 rad per pass edge" => 2,
    "drift-kick pure dipole under Forest-Ruth, beyond the 1.2 rad per pass edge" => 2,
    "drift-kick body at order 2, just beyond the survival threshold at 3 turns" => 2,
    "added: strong long magnet dk o4 L2.5 k1 2.5 nst8" => 2, "added: strong long magnet dk o2 L2.5 k1 2.5 nst8" => 2,
    "added: strong long magnet exact twin o4 L2.5 a0.2 k1 2.5 nst8" => 2,
    "added: strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8" => 2)
const F4_IDS = ("rf modulated", "crab modulated", "radiation exciting", "radiation exciting in maps", "radiation damping in maps",
                "radiation neither")
for T in (Float64, Float32)
    rows = with_logger(() -> O._rounding_instances(T), NullLogger())
    labels = Set(r.label for r in rows)
    println("# ", T, ": ", length(rows), " rows on F2's tree")
    for r in rows
        pinned = get(F4_TURNS, r.label, 3)
        r.turns == pinned || println("  OFF PIN  ", r.label, ": derived ", r.turns, ", F4 pins ", pinned)
    end
    for l in sort!(collect(keys(F4_TURNS)))
        l in labels || println("  TURNS LABEL MISSING  ", l)
    end
    for l in F4_IDS
        l in labels || println("  STREAM-ID LABEL MISSING  ", l)
    end
    println("# ", T, ": rows below 3 turns: ", count(r -> r.turns < 3, rows))
end
