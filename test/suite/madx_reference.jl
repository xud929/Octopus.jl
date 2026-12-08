# Source-language BEAM normalization; no external MAD-X process is required.
# Oracle: MAD-X 5.09.03 src/mad_beam.c:update_beam and src/mad_dict.c:beam.

function _madxref_case(action, source; drift_length="1")
    mktempdir() do dir
        input=joinpath(dir,"beam.madx")
        write(input,source*" d:drift,l:="*drift_length*"; ring:line=(d); use,sequence=ring;")
        result=translate_madx(input)
        try
            action(result)
        finally
            for path in reverse(collect(values(result.variables)))
                Octopus._forget_knob!(path)
            end
        end
    end
end

@testset "MAD-X reference: defaults and current energy spelling" begin
    _madxref_case("beam;") do t
        @test t.reference.charge==1
        @test t.reference.mc2==EMASS_EV
        @test t.reference.E0==1e9
    end
    _madxref_case("beam,energy=3;") do t
        @test t.reference.mc2==EMASS_EV
        @test t.reference.E0==3e9
    end
    _madxref_case("beam,energy=3; beam,pc=2;") do t
        @test t.reference.energy_key==:p0c
        @test t.reference.p0c==2e9
        @test t.reference.E0≈sqrt(2e9^2+EMASS_EV^2) rtol=2e-16      # the rest energies are src/constants' (FX-CV, R1-3)
    end
    _madxref_case("beam,energy=3; beam,gamma=4;") do t
        @test t.reference.energy_key==:gamma0
        @test t.reference.gamma0==4
        @test t.reference.E0==4*EMASS_EV
    end
    _madxref_case("beam,energy=3,pc=2,gamma=4,beta=.8,brho=10;") do t
        @test t.reference.energy_key==:E0
        @test t.reference.E0==3e9
        @test count(d->d.code==:ignored_beam_attribute,t.diagnostics)==4
    end
end

@testset "MAD-X reference: source species and signed charge" begin
    _madxref_case("beam,particle=proton,mass=2,charge=2,pc=3;") do t
        @test t.reference.mc2==PMASS_EV          # the Octopus constant (plan step 8, FX-CV, R1-3)
        @test t.reference.charge==1
        @test count(d->d.code==:ignored_beam_attribute,t.diagnostics)==2
    end
    _madxref_case("beam,particle=proton,pc=3; beam,particle=electron;") do t
        @test t.reference.mc2==EMASS_EV
        @test t.reference.charge==-1
        @test t.reference.E0≈sqrt(3e9^2+PMASS_EV^2) rtol=2e-16      # the proton's pc = 3 GeV energy, kept
    end
    _madxref_case("beam,mass=2,charge=-2,brho=10;") do t
        @test t.reference.mc2==2e9
        @test t.reference.charge==-2
        @test t.reference.brho==10
        @test t.reference.p0c≈5.99584916e9 rtol=2e-16
    end
    _madxref_case("beam,particle=electron,beta=.8;") do t
        @test t.reference.beta0≈.8 rtol=2e-16
        @test t.reference.p0c≈EMASS_EV*.8/.6 rtol=4e-16
    end
    _madxref_case("beam,particle=electron,energy=3; beam,charge=2;") do t
        @test t.reference.charge==-1
        @test any(d->d.code==:ignored_beam_attribute,t.diagnostics)
    end
    _madxref_case("beam,particle=negmuon,energy=3;") do t
        @test t.reference.mc2==0.1056583755e9
        @test t.reference.charge==-1
    end
    _madxref_case("beam,particle=posmuon,energy=3;") do t
        @test t.reference.mc2==0.1056583755e9
        @test t.reference.charge==1
    end
    _madxref_case("beam,particle=ion,mass=2,charge=-2,pc=3;") do t
        @test t.reference.mc2==2e9
        @test t.reference.charge==-2
        @test t.reference.brho≈5.00346142797228 rtol=2e-16
    end
    _madxref_case("beam,particle=custom,mass=2,charge=-2,pc=3;") do t
        @test t.reference.mc2==2e9
        @test t.reference.charge==-2
    end
    _madxref_case("beam,particle=proton,pc=3; beam,mass=2,charge=-2;") do t
        @test t.reference.mc2==2e9
        @test t.reference.charge==-2
        @test t.reference.E0≈sqrt(3e9^2+PMASS_EV^2) rtol=2e-16      # src/constants' proton (FX-CV, R1-3)
    end
end

@testset "MAD-X reference: source snapshots, native output and refusals" begin
    _madxref_case("energy_value=3; beam,particle=electron,energy:=energy_value; energy_value=4;") do t
        @test t.reference.E0==3e9
        @test any(d->d.code==:frozen_beam_reference,t.diagnostics)
        restored=Base.include_string(Module(gensym(:MADXReference)),t.julia)
        @test restored.data[:design_references][Symbol(t.lattice.name)]==t.reference
    end
    _madxref_case("beam,pc=2; oldpc=beam->pc; oldenergy=beam->energy; beam,energy=3;";drift_length="oldpc+oldenergy") do t
        @test knob_value(t.variables["oldpc"])==2
        @test knob_value(t.variables["oldenergy"])≈sqrt(4+(EMASS_EV/1e9)^2) rtol=2e-16   # src/constants' electron
    end
    _madxref_case("beam,particle=electron,pc=3; rigidity:=beam->brho;";drift_length="rigidity") do t
        @test knob_value(t.variables["rigidity"])≈10.00692285594456 rtol=2e-16
        @test any(d->d.code==:frozen_beam_reference && d.command=="beam->brho",t.diagnostics)
    end
    _madxref_case("beam,particle=electron,energy=3,ex=1e-9,npart=1e10;") do t
        @test count(d->d.code==:untranslated_beam_attribute,t.diagnostics)==1
        @test occursin("ex, npart",only(filter(d->d.code==:untranslated_beam_attribute,t.diagnostics)).message)
    end
    mktempdir() do dir
        for (i,beam) in enumerate((
            "beam,particle=electron,energy=2,sequence=ring;",
            "beam,particle=electron,energy=2,bv=-1;",
            "beam,particle=electron,energy=2,radiate=true;",
            "beam,particle=unknown,energy=2;",
            "beam,energy=2,unknown_reference_field=3;",
            "beam,beta=0;"))
            path=joinpath(dir,"refusal$(i).madx")
            write(path,beam*" d:drift,l=1; ring:line=(d);")
            @test_throws MADXTranslationError translate_madx(path)
        end
    end
end

@testset "MAD-X reference: the BEAM reference is the translation's `reference` and the machine's saved design reference, never the lattice's" begin
    # API migration stage 4C (design ruling 16, D4-13): a lattice carries no reference. The BEAM snapshot is
    # the explicit export result `t.reference`, saved as `t.machine.data[:design_references][:NAME]`, so a
    # written snapshot keeps the physics context; the emitted Julia spells the same three objects.
    _madxref_case("beam,particle=electron,pc=3;") do t
        name = Symbol(t.lattice.name)
        @test t.reference isa ReferenceParticle{Float64} && t.reference.energy_key === :p0c && t.reference.p0c == 3e9
        # BEAM's `pc` and the `energy` it implies are one physics under two typed keys (ruling 17, `_same_reference`
        # in common.jl): two records to `==`, one reference to the comparison of resolved values.
        by_energy = ReferenceParticle(; charge=t.reference.charge, mc2=t.reference.mc2, E0=t.reference.E0)
        @test _same_reference(t.reference, by_energy) && t.reference != by_energy
        @test t.machine.data[:design_references] isa Dict{Symbol,Any}
        @test t.machine.data[:design_references] == Dict{Symbol,Any}(name => t.reference)
        @test t.machine[name] == t.lattice
        @test occursin("\nreference = ReferenceParticle(", t.julia)
        @test occursin("\nlattice = Lattice(line; knob_root=", t.julia) && !occursin("reference=reference", t.julia)
        @test occursin("\nmachine = Machine(lattice; data=Dict(:design_references => Dict{Symbol,Any}($(repr(name)) => reference)))\n", t.julia)
        restored = Base.include_string(Module(gensym(:MADXDesignReference)), t.julia)
        @test isempty(machine_diff(t.machine, restored)) && restored.data[:design_references][name] == t.reference
        mktempdir() do dir
            path = joinpath(dir, "madx_design.toml")
            write_machine(path, t.machine)
            back = read_machine(path)
            @test isempty(machine_diff(t.machine, back)) && back.data[:design_references][name] == t.reference
        end
    end
end

# Plan step 8, fix unit FX-CV (reviewer lead R1-3): the translator's species are the reference presets' (src/constants,
# CODATA 2022), so a translated cavity and an Octopus `ReferenceParticle(:proton; E0)` beam of its energy are one
# particle and the beam-versus-cavity check accepts them (until then the translator's CODATA-2018 proton, 1.35e-9
# away, was refused at every translated rfcavity).
@testset "MAD-X reference: a translated cavity tracks an Octopus :proton beam of its energy, the species from src/constants (FX-CV, R1-3)" begin
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    mk(ref) = (set_global_rng!(seed=1, method=:philox);
               Beam(8, cpu, Float64; reference=ref, npart=1.0e10, emit=(1e-8, 1e-8, 1e-3) .^ 2, rng_id=5))
    for (particle, preset, energy) in (("proton", :proton, 275.0), ("electron", :electron, 10.0))
        _madxref_case("beam,particle=$(particle),energy=$(energy); rf:rfcavity,l=0.6,volt=12,freq=197,lag=0.0; " *
                      "cc:crabcavity,l=0.6,volt=1,freq=197,lag=0.0;"; drift_length="1") do t
            @test t.reference.mc2 == ReferenceParticle(preset; E0=energy * 1e9).mc2
            @test t.reference.charge == ReferenceParticle(preset; E0=energy * 1e9).charge
        end
        mktempdir() do dir
            path = joinpath(dir, "ring.madx")
            write(path, "beam, particle=$(particle), energy=$(energy);\nd: drift, l=1.0;\n" *
                        "rf: rfcavity, l=0.6, volt=12, freq=197, lag=0.0;\nring: line=(d, rf, d);\nuse, sequence=ring;\n")
            t = translate_madx(path)
            try
                @test msg(() -> execute!(TrackingTask(t.lattice; policy=cpu, loss_report=false),
                                         mk(ReferenceParticle(preset; E0=energy * 1e9)); turns=1)) == "ACCEPTED"
                @test msg(() -> execute!(TrackingTask(t.lattice; policy=cpu, loss_report=false), mk(t.reference); turns=1)) == "ACCEPTED"
            finally
                foreach(Octopus._forget_knob!, reverse(collect(values(t.variables))))
            end
        end
    end
    # the antiparticles and the muons/ion from their one source each
    S = Octopus._MADX_SPECIES
    @test S["antiproton"] == (charge=-S["proton"].charge, mass=S["proton"].mass) &&
          S["positron"] == (charge=-S["electron"].charge, mass=S["electron"].mass)
    @test S["negmuon"].mass == S["posmuon"].mass == Octopus._MADX_CONSTANTS["mumass"] * 1e9
    @test S["ion"].mass == Octopus._MADX_CONSTANTS["nmass"] * 1e9
end

# The one-source tripwire (FX-CV, R1-3): no numeric literal in src/ or ext/ spells a particle constant (a rest
# energy, the classical radius) outside the one place it is written, in any of eV, MeV, GeV, or in an older CODATA
# vintage; every literal of the parsed sources is enumerated through the parser and compared with each constant to
# 1e-7 relative. The allowed sites are named with their reason. A synthetic omission (a copied literal) is shown
# flagged by the same scanner.
function _madxref_constant_literals(text::AbstractString, file::AbstractString)
    found = Tuple{String,Float64}[]
    walk(x) = x isa Expr ? foreach(walk, x.args) : (x isa Float64 && push!(found, (file, x)))
    walk(Meta.parseall(text; filename=file))
    return found
end
@testset "Particle constants have one source: no copy of a rest energy or the classical radius in src/ or ext/ (FX-CV, R1-3)" begin
    # the values a copy would carry: the constants, CODATA 2018's (MAD-X 5.09.03) and the MAD-X-only masses
    targets = Dict("proton rest energy" => (Octopus.PMASS_EV, 938.27208816e6), "electron rest energy" => (Octopus.EMASS_EV, 0.51099895e6),
                   "classical electron radius" => (Octopus.RE, 2.8179403262e-15), "muon rest energy" => (0.1056583755e9,),
                   "neutron rest energy" => (0.93956542052e9,), "atomic mass unit" => (0.93149410242e9,))
    scales = (1.0, 1e-6, 1e-9)
    hit(v) = unique([name for (name, vals) in targets for t in vals for s in scales
                     if !iszero(v) && abs(v - t * s) <= 1.0e-7 * abs(t * s)])
    # (file, constant name) pairs allowed, each with its reason
    allowed = Dict(("Constants.jl", "proton rest energy") => "the definition",
                   ("Constants.jl", "electron rest energy") => "the definition",
                   ("Constants.jl", "classical electron radius") => "the definition",
                   ("madx_parser.jl", "muon rest energy") => "MAD-X's mumass, no Octopus constant: written once, the species table reads it",
                   ("madx_parser.jl", "neutron rest energy") => "MAD-X's nmass (its default ion), written once",
                   ("madx_parser.jl", "atomic mass unit") => "MAD-X's umass, written once",
                   ("twiss_external_reference.jl", "proton rest energy") =>
                       "PTC's INTERNAL proton mass (decision D19), the reference code's value the contract reproduces PTC's numbers with")
    root = pkgdir(Octopus)
    files = String[]
    for dir in ("src", "ext"), (d, _, fs) in walkdir(joinpath(root, dir)), f in fs
        endswith(f, ".jl") && push!(files, joinpath(d, f))
    end
    @test length(files) > 50
    offences = String[]
    seen = Set{Tuple{String,String}}()
    for path in files, (file, v) in _madxref_constant_literals(read(path, String), path), name in hit(v)
        key = (basename(file), name)
        push!(seen, key)
        haskey(allowed, key) || push!(offences, "$(relpath(file, root)): $(v) is the $(name)")
    end
    @test isempty(offences)
    # every allowance is still needed (a stale one names a copy that is gone)
    @test Set(keys(allowed)) == seen
    # the synthetic omission: a copied CODATA-2018 proton mass in GeV, and the 2022 one in MeV, are flagged
    @test "proton rest energy" in hit(only(last.(_madxref_constant_literals("const P = 0.93827208816", "synthetic.jl"))))
    @test "proton rest energy" in hit(only(last.(_madxref_constant_literals("m = 938.27208943", "synthetic.jl"))))
end
