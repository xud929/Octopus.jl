# OCTOPUS_EXTRACT_PRELUDE for unit F4's red-first runs on the base tree df4f7f0 (2026-12-12): the names the new tests
# read and the base does not define, given the values the fix states, read by nothing on the base: the turns table
# (the 14 rows below 3, as F4's tree pins them), an EMPTY stream-id table (the base fixes no id), and a survival
# ScopedValue the base's build never reads. So the tests run to their assertions on the base's behaviour.
@eval Octopus begin
    const _ROUNDING_ROW_TURNS = Dict{String,Int}(
        "class point: thin_accelerating_cavity" => 1, "example: thin_accelerating_cavity" => 1,
        "accelerating cavity thick" => 1, "accelerating cavity zero voltage, thin" => 1,
        "accelerating cavity zero voltage, thick" => 1, "the backend-consistency script's composed line" => 2,
        "drift-kick body, 0.5 rad per body step" => 1,
        "drift-kick pure dipole under Forest-Ruth, 0.6 rad per step, at the 1.2 rad per pass edge" => 2,
        "drift-kick pure dipole under Forest-Ruth, beyond the 1.2 rad per pass edge" => 2,
        "drift-kick body at order 2, just beyond the survival threshold at 3 turns" => 2,
        "added: strong long magnet dk o4 L2.5 k1 2.5 nst8" => 2, "added: strong long magnet dk o2 L2.5 k1 2.5 nst8" => 2,
        "added: strong long magnet exact twin o4 L2.5 a0.2 k1 2.5 nst8" => 2,
        "added: strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8" => 2)
    const _ROUNDING_STREAM_IDS = Dict{String,UInt64}()
    const _ROUNDING_SURVIVAL = Base.ScopedValues.ScopedValue{Function}(_lattice_survives)
end
