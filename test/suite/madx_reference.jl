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
        @test t.lattice.reference.charge==1
        @test t.lattice.reference.mc2==510998.95
        @test t.lattice.reference.E0==1e9
    end
    _madxref_case("beam,energy=3;") do t
        @test t.lattice.reference.mc2==510998.95
        @test t.lattice.reference.E0==3e9
    end
    _madxref_case("beam,energy=3; beam,pc=2;") do t
        @test t.lattice.reference.energy_key==:p0c
        @test t.lattice.reference.p0c==2e9
        @test t.lattice.reference.E0≈2.0000000652799805e9 rtol=2e-16
    end
    _madxref_case("beam,energy=3; beam,gamma=4;") do t
        @test t.lattice.reference.energy_key==:gamma0
        @test t.lattice.reference.gamma0==4
        @test t.lattice.reference.E0==2043995.8
    end
    _madxref_case("beam,energy=3,pc=2,gamma=4,beta=.8,brho=10;") do t
        @test t.lattice.reference.energy_key==:E0
        @test t.lattice.reference.E0==3e9
        @test count(d->d.code==:ignored_beam_attribute,t.diagnostics)==4
    end
end

@testset "MAD-X reference: source species and signed charge" begin
    _madxref_case("beam,particle=proton,mass=2,charge=2,pc=3;") do t
        @test t.lattice.reference.mc2==0.93827208816e9
        @test t.lattice.reference.charge==1
        @test count(d->d.code==:ignored_beam_attribute,t.diagnostics)==2
    end
    _madxref_case("beam,particle=proton,pc=3; beam,particle=electron;") do t
        @test t.lattice.reference.mc2==510998.95
        @test t.lattice.reference.charge==-1
        @test t.lattice.reference.E0≈3.1433031211482176e9 rtol=2e-16
    end
    _madxref_case("beam,mass=2,charge=-2,brho=10;") do t
        @test t.lattice.reference.mc2==2e9
        @test t.lattice.reference.charge==-2
        @test t.lattice.reference.brho==10
        @test t.lattice.reference.p0c≈5.99584916e9 rtol=2e-16
    end
    _madxref_case("beam,particle=electron,beta=.8;") do t
        @test t.lattice.reference.beta0≈.8 rtol=2e-16
        @test t.lattice.reference.p0c≈681331.9333333334 rtol=4e-16
    end
    _madxref_case("beam,particle=electron,energy=3; beam,charge=2;") do t
        @test t.lattice.reference.charge==-1
        @test any(d->d.code==:ignored_beam_attribute,t.diagnostics)
    end
    _madxref_case("beam,particle=negmuon,energy=3;") do t
        @test t.lattice.reference.mc2==0.1056583755e9
        @test t.lattice.reference.charge==-1
    end
    _madxref_case("beam,particle=posmuon,energy=3;") do t
        @test t.lattice.reference.mc2==0.1056583755e9
        @test t.lattice.reference.charge==1
    end
    _madxref_case("beam,particle=ion,mass=2,charge=-2,pc=3;") do t
        @test t.lattice.reference.mc2==2e9
        @test t.lattice.reference.charge==-2
        @test t.lattice.reference.brho≈5.00346142797228 rtol=2e-16
    end
    _madxref_case("beam,particle=custom,mass=2,charge=-2,pc=3;") do t
        @test t.lattice.reference.mc2==2e9
        @test t.lattice.reference.charge==-2
    end
    _madxref_case("beam,particle=proton,pc=3; beam,mass=2,charge=-2;") do t
        @test t.lattice.reference.mc2==2e9
        @test t.lattice.reference.charge==-2
        @test t.lattice.reference.E0≈3.1433031211482176e9 rtol=2e-16
    end
end

@testset "MAD-X reference: source snapshots, native output and refusals" begin
    _madxref_case("energy_value=3; beam,particle=electron,energy:=energy_value; energy_value=4;") do t
        @test t.lattice.reference.E0==3e9
        @test any(d->d.code==:frozen_beam_reference,t.diagnostics)
        restored=Base.include_string(Module(gensym(:MADXReference)),t.julia)
        @test restored.lattices[1].reference==t.lattice.reference
    end
    _madxref_case("beam,pc=2; oldpc=beam->pc; oldenergy=beam->energy; beam,energy=3;";drift_length="oldpc+oldenergy") do t
        @test knob_value(t.variables["oldpc"])==2
        @test knob_value(t.variables["oldenergy"])≈2.0000000652799805 rtol=2e-16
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
