using Octopus, Test
const O=Octopus
@testset "overlay and rejected file" begin
    id=O._unheld_rng_id(O.next_rng_id!()+1000000)
    m=Machine(Lattice(BeamLine("R",KickerSpec(name="K"))))
    s="{ expr = { source = \"WhiteNoise\", source_id = 1, name = \"x\", rng_id = $(Int(id)), lane = 1, sigma = 0.1 } }"
    t="overlay=1\nname=\"test\"\n[[overrides]]\nkind=\"kicker\"\nset={ hkick = $s, vkick = $s }\n"
    e=only(line_entries(apply_overlay(m,parse_overlay(t))[:R]))
    @test e.hkick.source === e.vkick.source
    @test O._rng_id_held_by(id,:turn_rule)
    id=O._unheld_rng_id(id+1)
    t="format=3\n[machine]\nname=\"R\"\nlattices=[\"R\"]\n[knobs.u1]\na={expr={source=\"WhiteNoise\", source_id=1, name=\"a\",rng_id=$(Int(id)),lane=1,sigma=1.0}}\n"
    try parse_machine(t) catch err; @show err; end
    @test !(Symbol("u1.a") in list_knobs())
    @test !O._rng_id_held_by(id,:turn_rule)
end
