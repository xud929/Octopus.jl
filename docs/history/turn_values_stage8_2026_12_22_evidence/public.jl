# julia --startup-file=no --project=. --threads=4 public.jl
# Execute the public snippet. Exercise both caches through an attached
# replacement on only one of two apertured lines and through a failed
# rebind of the other. A changed seed requires both tables to agree.
using Octopus, Test
S(f) = f <= 0.1 ? [1. 1.; 1. 1.] : [1. 0.; 0. 1.]
v = SpectralNoise((1e-6, 2e-6), (0., 0.5), "steering" => S;
                  rng_id=15, lanes=(3, 7), turns=1024, amplitudes=:rayleigh)
line = (HKickerSpec(hkick=v[1]), VKickerSpec(vkick=v[2]))
function trial()
    p = CPUThreadsExecutionPolicy(threads=4)
    beam(i) = Beam(17,p,Float64;reference=ReferenceParticle(:proton;E0=2.5e9),
                   rng_id=81100+i,emit=(1e-8,1e-9,1e-6))
    lat(s,x) = Lattice(BeamLine(s,x,ApertureSpec(x_limit=1.,y_limit=1.)))
    l = (lat("L",line[1]),lat("R",VKickerSpec(vkick=delay(v[2],1))))
    t = StrongStrongTask(l...;policy=p)
    cache = t.turn_streams.spectra
    tables() = map(d->only(values(d)),cache.lines)
    set_global_rng!(seed=99,method=:philox)
    l[1].beam,l[2].beam = beam(1),beam(2)
    execute!(t;turns=2)
    a,b = tables()
    @test a === b && cache.syntheses == 1
    loss = map(x->x[],t.loss_records)
    l[1].beam = beam(3)
    execute!(t)
    @test tables()[1] === a && tables()[2] === b && cache.syntheses == 1
    @test t.loss_records[1][] !== loss[1] && t.loss_records[2][] === loss[2]
    set_global_rng!(seed=100,method=:philox)
    l[1].beam = beam(4)
    before = map(z->map(copy,coordinate_arrays(z.beam)),l)
    @test_throws "two seeds" execute!(t)
    @test t.next_turn[] == 3 && before == map(z->coordinate_arrays(z.beam),l)
    l[2].beam = beam(5)
    execute!(t)
    c,d = tables()
    @test c === d && c !== a && cache.syntheses == 2
    @test c.digest == spectral_turn_table("steering"=>S,(1e-6,2e-6),(0.,.5);
                         seed=100,rng_id=15,lanes=(3,7),turns=1024,amplitudes=:rayleigh).source.digest
    println("syntheses=",cache.syntheses," cursor=",t.next_turn[]," sha256=",c.digest)
    source = spectral_turn_table("steering"=>S,(1e-6,2e-6),(0.,.5);seed=100,rng_id=15,
                  lanes=(3,7),turns=1024,amplitudes=:rayleigh,name="precomputed")
    m = Machine(lat("T",VKickerSpec(vkick=delay(source[2],1))))
    store = Dict{String,Any}()
    text = machine_toml(m,store)
    restored = parse_machine(text;tables=store)
    @test machine_toml(restored) == text
    @test turn_value(first(line_entries(restored[:T])).vkick,4) ==
        c.values[4,2]
end
@testset "Paired spectrum and attached loss records" begin
    trial()
end
