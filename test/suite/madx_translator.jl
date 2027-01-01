# Standalone source conversion: no MAD-X, Python or external process in this
# suite. PTC comparisons live in the independent validation harness.

function _madxtest_file(dir,text;name="input.madx")
    path=joinpath(dir,name)
    write(path,text)
    return path
end
function _madxtest_cleanup(result)
    for path in reverse(collect(values(result.variables)))
        Octopus._forget_knob!(path)
    end
end
function _madxtest_native_parameter(result,name,key)
    getparam(resolve_knobs(result.elements[name]),key)
end

@testset "MAD-X source: immediate and deferred definitions, inheritance and native Julia" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"""
            BEAM, particle=antiproton, energy=275;
            a=2; immediate=a; deferred:=a; forward:=future+1; future=4; a=3;
            parent: quadrupole,l=.4,k1:=deferred;
            child: parent;
            grandchild: child;
            qf: child,k1=1;
            parent,k1=8;
            d:drift,l=1;
            s:sextupole,l=.2,k2:=forward;
            ring:line=(child,d,parent,s,grandchild,qf);
            USE,SEQUENCE=ring;
            SURVEY;
            TWISS;
            """)
        target=joinpath(dir,"native.jl")
        t=translate_madx(path;output=target,nst=3,integrator_order=4)
        try
            @test t.reference.charge==-1
            @test t.reference.E0==275e9
            @test t.options.nst==3 && t.options.integrator_order==4
            @test _madxtest_native_parameter(t,"child",:kn)[2]==3
            @test _madxtest_native_parameter(t,"qf",:kn)[2]==1
            @test !hasparam(t.elements["parent"], :template)
            @test getparam(t.elements["child"], :template) === "parent"
            @test getparam(t.elements["grandchild"], :template) === "child"
            text = machine_toml(t.machine)
            saved = parse_machine(text)[Symbol(t.lattice.name)]
            @test [get(Octopus.params(e.spec), :template, nothing) for e in line_entries(saved.line)] ==
                ["parent", nothing, nothing, nothing, "child", "child"]
            @test _madxtest_native_parameter(t,"parent",:kn)[2]==8
            @test _madxtest_native_parameter(t,"s",:kn)[3]==5
            @test getparam(t.elements["s"],:nst)==3
            @test getparam(t.elements["s"],:integrator_order)==4
            @test Set(d.command for d in t.diagnostics if d.code==:untranslated_command)==Set(("survey","twiss"))
            @test all(d->d.location.file==realpath(path),t.diagnostics)
            @test read(target,String)==t.julia
            @test occursin("SURVEY",t.julia) && occursin("TWISS",t.julia)
            @test !occursin("translate_madx(",t.julia)
            @test !occursin("parse_machine(",t.julia)
            generated=Module(gensym(:MADXGenerated))
            restored=Base.include(generated,target)
            @test restored isa Machine
            # The BEAM reference is the script's `reference`, saved as the machine's design reference
            # (API migration stage 4C: the lattice carries none).
            @test Base.invokelatest(getfield,generated,:reference)==t.reference
            @test restored.data[:design_references][Symbol(t.lattice.name)]==t.reference
            @test isempty(machine_diff(t.machine,restored))
            set_knob!(t.variables["a"],7)
            @test _madxtest_native_parameter(t,"child",:kn)[2]==7
            @test _madxtest_native_parameter(t,"grandchild",:kn)[2]==7
            @test _madxtest_native_parameter(t,"qf",:kn)[2]==1
            @test _madxtest_native_parameter(t,"parent",:kn)[2]==8
            @test compile_runtime(t.elements["child"]).nst==3
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: MATCH and macro bodies are indicated and never executed" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"""
            beam,particle=proton,energy=3;
            k=1;
            q:quadrupole,l=1,k1:=k;
            ring:line=(q);
            use,sequence=ring;
            match,use_macro;
              k=99;
              worker:macro={ k=100; use,sequence=undefined; twiss; };
              vary,name=k,step=.1;
              jacobian,calls=12;
            endmatch;
            worker2:macro={ k=200; };
            survey,file='never-written.tfs';
            """)
        t=translate_madx(path)
        try
            @test _madxtest_native_parameter(t,"q",:kn)[2]==1
            @test t.lattice.name=="ring"
            @test count(d->d.command=="match",t.diagnostics)==1
            @test count(d->d.command=="macro",t.diagnostics)==1
            @test count(d->d.command=="survey",t.diagnostics)==1
            @test occursin("pre-match",only(filter(d->d.command=="match",t.diagnostics)).message)
            @test !isfile(joinpath(dir,"never-written.tfs"))
        finally
            _madxtest_cleanup(t)
        end
        missing=_madxtest_file(dir,"""
            beam,energy=3; q:quadrupole,l=1,k1:=matched_value;
            ring:line=(q); match; matched_value=2; endmatch;
            """;name="missing.madx")
        @test_throws MADXTranslationError translate_madx(missing)
    end
end

@testset "MAD-X source: implicit zero is loud, immediate values freeze and computed outputs stay unresolved" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"""
            beam,energy=3;
            snapshot=not_yet;
            connected:=not_yet;
            not_yet=2;
            unused=table(twiss,ip,betx);
            q:quadrupole,l=1,k1:=snapshot;
            s:sextupole,l=1,k2:=connected+unset_supply;
            ring:line=(q,s);
            """)
        t=translate_madx(path)
        try
            @test _madxtest_native_parameter(t,"q",:kn)[2]==0
            @test _madxtest_native_parameter(t,"s",:kn)[3]==2
            @test count(d->d.code==:implicit_zero,t.diagnostics)==2
            @test any(d->d.code==:unresolved_immediate,t.diagnostics)
            @test knob_value(t.variables["unset_supply"])==0
            set_knob!(t.variables["unset_supply"],3)
            @test _madxtest_native_parameter(t,"s",:kn)[3]==5
        finally
            _madxtest_cleanup(t)
        end
        missing=_madxtest_file(dir,"""
            beam,energy=3; q:quadrupole,l=1,k1:=new_fit;
            ring:line=(q); match; vary,name=new_fit,step=.1; endmatch;
            """;name="missing_fit.madx")
        @test_throws MADXTranslationError translate_madx(missing)
        missing_table=_madxtest_file(dir,"""
            beam,energy=3; required=table(twiss,ip,betx);
            q:quadrupole,l=1,k1:=required; ring:line=(q);
            """;name="missing_table.madx")
        @test_throws MADXTranslationError translate_madx(missing_table)
    end
end

@testset "MAD-X source: virtual include directory, line structure and range" begin
    mktempdir() do dir
        mkpath(joinpath(dir,"settings"))
        _madxtest_file(dir,"a:drift,l=.1; b:drift,l=.2; pair:line=(a,b);";name="library.madx")
        _madxtest_file(joinpath(dir,"settings"),"k=5;";name="set.madx")
        path=_madxtest_file(dir,"""
            call,file='library.madx'; chdir,dir='settings'; call,file='set.madx';
            beam,energy=3; ring:line=(2*pair,-pair,(a,b)); use,sequence=ring,range=b[2]/a[4];
            """)
        before=pwd()
        t=translate_madx(path)
        try
            @test pwd()==before
            @test length(t.sources)==3
            @test [getparam(e,:name) for e in line_entries(t.lattice.line)]==["b","b","a","a"]
        finally
            _madxtest_cleanup(t)
        end
        cycle=_madxtest_file(dir,"call,file='cycle.madx';";name="cycle.madx")
        @test_throws MADXTranslationError translate_madx(cycle)
    end
end

@testset "MAD-X source: LINE namespace takes precedence over a same-named element" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"""
            beam,energy=3;
            assembly:drift;
            a:drift,l=2; b:drift,l=3;
            assembly:line=(a,b);
            ring:line=(assembly);
            use,sequence=ring;
            """)
        t=translate_madx(path)
        try
            @test [getparam(e,:name) for e in line_entries(t.lattice.line)]==["a","b"]
            @test Octopus.total_length(t.lattice.line)==5
            @test !haskey(t.elements,"assembly")
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: emitted Julia preserves a momentum-given reference" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"beam,mass=183.432828540740275,charge=-79,pc=2044.07; d:drift,l=1; ring:line=(d);")
        t=translate_madx(path)
        try
            @test t.reference.energy_key==:p0c
            generated=Module(gensym(:MADXMomentumGenerated))
            restored=Base.include_string(generated,t.julia)
            @test restored.data[:design_references][Symbol(t.lattice.name)]==t.reference
            @test isempty(machine_diff(t.machine,restored))
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: emitted Julia preserves gamma and rigidity references" begin
    mktempdir() do dir
        for (attribute,value,key) in (("gamma","2.3",:gamma0),("brho","12.3",:brho))
            path=_madxtest_file(dir,"beam,particle=proton,$(attribute)=$(value); d:drift,l=1; ring:line=(d);";name=attribute*".madx")
            t=translate_madx(path)
            try
                @test t.reference.energy_key==key
                generated=Module(gensym(:MADXSavedReference))
                restored=Base.include_string(generated,t.julia)
                @test restored.data[:design_references][Symbol(t.lattice.name)]==t.reference
                @test isempty(machine_diff(t.machine,restored))
            finally
                _madxtest_cleanup(t)
            end
        end
    end
end

@testset "MAD-X source: emitted comments and constructor labels stay data" begin
    # The witness itself must see newly created bindings under Julia 1.12's
    # world ages. LF is a positive control for an unescaped comment boundary.
    control=Module(gensym(:MADXCommentControl))
    Base.include_string(control,"# data\n__madx_injected__=true#\n42")
    @test Base.invokelatest(isdefined,control,:__madx_injected__)
    mktempdir() do dir
        for separator in ('\n','\r','\u2028','\u2029')
            path=joinpath(dir,"source"*string(separator)*"__madx_injected__=true#.madx")
            source="beam,particle=proton,energy=3; d:drift,l=1; ring:line=(d); survey;"
            write(path,source)
            t=translate_madx(path)
            try
                generated=Module(gensym(:MADXCommentData))
                restored=Base.include_string(generated,t.julia)
                @test !Base.invokelatest(isdefined,generated,:__madx_injected__)
                @test isempty(machine_diff(t.machine,restored))
                @test read(path,String)==source
                separator=='\n' || @test !occursin(separator,t.julia)
            finally
                _madxtest_cleanup(t)
            end
        end
        label="part\r__madx_injected__=true#\"\\\$(__madx_injected__=true)"
        quoted="'"*label*"'"
        source="beam,particle=proton,energy=3; "*quoted*":drift,l=1; ring:sequence,l=1,refer=entry; "*quoted*",at=0; endsequence;"
        path=_madxtest_file(dir,source;name="quoted-label.madx")
        t=translate_madx(path)
        try
            generated=Module(gensym(:MADXConstructorData))
            restored=Base.include_string(generated,t.julia)
            @test !Base.invokelatest(isdefined,generated,:__madx_injected__)
            @test getparam(first(line_entries(restored.lattices[1].line)),:name)==label
            @test isempty(machine_diff(t.machine,restored))
            @test !occursin('\r',t.julia)
            @test read(path,String)==source
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: SEQUENCE positions, refer conventions and RBEND chord" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"""
            beam,energy=3;
            theta=.2;
            a:rbend,l=1,angle:=theta;
            m:marker;
            ring:sequence,l=4,refer=centre;
              m,at=0;
              a,at=2;
            endsequence;
            """)
        t=translate_madx(path)
        try
            @test isapprox(_madxtest_native_parameter(t,"a",:L),1/sinc(.2/(2pi));atol=1e-15,rtol=0)
            @test isapprox(Octopus.total_length(t.lattice.line),4;atol=1e-14,rtol=0)
            @test getparam(first(line_entries(t.lattice.line)),:name)=="m"
            set_knob!(t.variables["theta"],0)
            @test _madxtest_native_parameter(t,"a",:L)==1
            @test isapprox(Octopus.total_length(t.lattice.line),4;atol=1e-14,rtol=0)
        finally
            _madxtest_cleanup(t)
        end
        overlap=_madxtest_file(dir,"beam,energy=3; d:drift,l=2; ring:sequence,l=3; d,at=1; d,at=2; endsequence;";name="overlap.madx")
        @test_throws MADXTranslationError translate_madx(overlap)
    end
end

@testset "MAD-X source: failures are located and no arbitrary program executes" begin
    mktempdir() do dir
        for (i,source) in enumerate((
            "beam,energy=3; system,command='touch bad';",
            "beam,energy=3; x=run(1);",
            "beam,energy=3; q:quadrupole,l=1,unknown_field=2; ring:line=(q);",
            "beam,energy=3; q:quadrupole,l=1,k1:=table(twiss,ip,betx); ring:line=(q);",
            "beam,energy=3; x:=y; y:=x; q:quadrupole,l=1,k1:=x; ring:line=(q);",
            "beam,energy=3; q:quadrupole,l=1; ring:line=(q); seqedit,sequence=ring;",
            "beam,energy=3; q:quadrupole,l=1; ring:line=(q); match;",
            "beam,energy=3; q:quadrupole,l=1; ring:line=(q); option,unknown_physics;",
            "beam,energy=3; q:quadrupole,l=1,k1=(2+3; ring:line=(q);"))
            path=_madxtest_file(dir,source;name="invalid$(i).madx")
            err=try; translate_madx(path); nothing; catch e; e; end
            @test err isa MADXTranslationError
            @test occursin(realpath(path),sprint(showerror,err))
        end
        @test !isfile(joinpath(dir,"bad"))
        path=_madxtest_file(dir,"beam,energy=3; d:drift,l=1; ring:line=(d);")
        original=read(path,String)
        @test_throws ArgumentError translate_madx(path;output=path)
        @test read(path,String)==original
        alias=joinpath(dir,"input-alias.madx")
        hardlink(path,alias)
        @test_throws ArgumentError translate_madx(path;output=alias)
        @test read(path,String)==original
        @test_throws ArgumentError translate_madx(path;nst=0)
        @test_throws ArgumentError translate_madx(path;integrator_order=6)
        @test_throws ArgumentError translate_madx(path;namespace="not.a.root")
        @test_throws ArgumentError translate_madx(path;namespace="while")
        @test_throws MADXTranslationError translate_madx(path;sequence="missing")
    end
end

@testset "MAD-X source: bare real attributes keep source dictionary defaults" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"beam,energy=3; q:quadrupole,l=1,k1=.1,tilt; b:sbend,l=1,angle=.1,fint; ring:line=(q,b);")
        t=translate_madx(path)
        try
            @test _madxtest_native_parameter(t,"q",:ref_tilt)==0
            @test _madxtest_native_parameter(t,"b",:fint1)==.5
            @test _madxtest_native_parameter(t,"b",:fint2)==.5
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: source-field conversion reaches finite-length constructors" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"""
            beam,particle=electron,energy=3;
            h:hkicker,l=.4,kick=.003;
            v:vkicker,l=.2,kick=-.005;
            s:sextupole,l=.3,k2=12;
            rf:rfcavity,l=.6,volt=2,freq=400,lag=.13;
            cc:crabcavity,l=1.2,volt=3,freq=200,lag=-.17,tilt=.2;
            ring:line=(h,v,s,rf,cc);
            """)
        t=translate_madx(path)
        try
            p0=t.reference.p0c
            @test _madxtest_native_parameter(t,"h",:hkick)==.003
            @test _madxtest_native_parameter(t,"v",:vkick)==-.005
            @test _madxtest_native_parameter(t,"s",:kn)[3]==12
            @test isapprox(_madxtest_native_parameter(t,"rf",:strength),-2e6/p0;rtol=1e-15)
            @test _madxtest_native_parameter(t,"rf",:frequency)==400e6
            @test _madxtest_native_parameter(t,"rf",:phase)==-2pi*.13
            @test isapprox(_madxtest_native_parameter(t,"cc",:strengthX),-3e6/p0*1.2;rtol=1e-15)
            @test _madxtest_native_parameter(t,"cc",:phase)==-2pi*(-.17)
            @test !hasparam(t.elements["cc"],:ref_tilt)
            @test any(d->d.code==:ptc_inert_attribute && d.command=="tilt",t.diagnostics)
            @test t.reference.charge==-1 # no extra sign reversal in PTC default NOCHARGE
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: the authoritative family table has executable conversion coverage" begin
    mktempdir() do dir
        covered=Set{String}()
        for (family,row) in Octopus._MADX_FAMILIES
            attributes=String[]
            "l" in row.attributes && push!(attributes,"l="*(family in ("marker","multipole") ? "0" : ".1"))
            "angle" in row.attributes && push!(attributes,"angle=.01")
            text="beam,energy=3; e:$(family)"*(isempty(attributes) ? "" : ","*join(attributes,","))*"; ring:line=(e);"
            path=_madxtest_file(dir,text;name=family*".madx")
            t=translate_madx(path)
            try
                @test length(t.lattice.line)==1
                @test getparam(t.elements["e"],:name)=="e"
                @test compile_runtime(t.elements["e"]) isa Octopus.AbstractTrackOp
                push!(covered,family)
            finally
                _madxtest_cleanup(t)
            end
        end
        @test covered==Set(keys(Octopus._MADX_FAMILIES))
    end
end

@testset "MAD-X source: current PTC dipole fields and additive normalized multipoles" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"""
            beam,energy=3; dipole=.3;
            b:sbend,l=1,angle=.1,k0:=dipole,knl={.02,.03};
            rb:rbend,l=1,angle=.4,k1=.3,knl={0,.05};
            q:quadrupole,l=.5,k0=.04,k1=.2,knl={.01,.03},ksl={.02,.04};
            ring:line=(b,rb,q);
            """)
        t=translate_madx(path)
        try
            @test _madxtest_native_parameter(t,"b",:h)==.1
            @test _madxtest_native_parameter(t,"b",:b0)==.3
            @test _madxtest_native_parameter(t,"b",:kn)==(.02,.03)
            @test isapprox(_madxtest_native_parameter(t,"q",:kn)[1],.06;atol=1e-16,rtol=0)
            @test isapprox(_madxtest_native_parameter(t,"q",:kn)[2],.26;atol=1e-16,rtol=0)
            @test _madxtest_native_parameter(t,"q",:ks)==(.04,.08)
            Larc=1/sinc(.4/(2pi))
            @test isapprox(_madxtest_native_parameter(t,"rb",:kn)[2],.3+.05/Larc;atol=1e-16,rtol=0)
            @test _madxtest_native_parameter(t,"rb",:e1)==.2
            set_knob!(t.variables["dipole"],0)
            @test _madxtest_native_parameter(t,"b",:b0)==.1 # current PTC's zero sentinel
            set_knob!(t.variables["dipole"],-.2)
            @test _madxtest_native_parameter(t,"b",:b0)==-.2
            @test !any(d->d.code==:ptc_inert_attribute && d.command=="k0",t.diagnostics)
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: live geometry and source fallback sentinels reach their consumers" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"""
            beam,particle=proton,energy=3; ell=1; f=0; fx=-1;
            d:drift,l:=ell; m:marker;
            b:sbend,l=1,angle=.1,fint=.5,fintx:=fx;
            rf:rfcavity,l=.2,volt=0,freq:=f,harmon=4;
            ring:sequence,l=4,refer=entry;
              d,at=0; m,at=1; b,at=2; rf,at=3;
            endsequence;
            """)
        t=translate_madx(path)
        try
            initial_frequency=4*t.reference.beta0*CLIGHT/4
            @test isapprox(_madxtest_native_parameter(t,"rf",:frequency),initial_frequency;rtol=1e-15)
            set_knob!(t.variables["f"],123)
            @test _madxtest_native_parameter(t,"rf",:frequency)==123e6
            set_knob!(t.variables["ell"],.5)
            @test isapprox(Octopus.total_length(t.lattice.line),4;atol=1e-14,rtol=0)
            plan=survey(t.lattice.line)
            marker_index=findfirst(e->getparam(e,:name)=="m",line_entries(t.lattice.line))
            @test plan[marker_index].s==1
            @test plan[marker_index].position==(0.0,0.0,1.0)
            # A direct length sum to the explicitly named marker avoids
            # mistaking a present zero-gap record for an effective placement.
            s=0.0
            for entry in line_entries(t.lattice.line)
                getparam(entry,:name)=="m" && break
                s+=getparam(resolve_knobs(getfield(entry,:spec)),:L,0.0)
            end
            @test s==1
            for (value,expected,kill) in ((-.5,.5,false),(0.0,0.0,true),(.2,.2,false))
                set_knob!(t.variables["fx"],value)
                runtime=compile_runtime(t.elements["b"])
                @test runtime.fint2==expected
                @test runtime.kill2==kill
            end
            set_knob!(t.variables["ell"],1.5)
            @test_throws DomainError compile_runtime(t.lattice.line)
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: current PTC patch angles and longitudinal translation" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"""
            beam,energy=3;
            rx:xrotation,angle=.1; ry:yrotation,angle=.2; rs:srotation,angle=.3;
            t:translation,dx=.01,dy=-.02,ds=.1;
            ring:line=(rx,ry,rs,t);
            """)
        t=translate_madx(path)
        try
            @test _madxtest_native_parameter(t,"rx",:angle_x)==-.1
            @test _madxtest_native_parameter(t,"ry",:angle_y)==-.2
            @test _madxtest_native_parameter(t,"rs",:angle_s)==-.3
            @test _madxtest_native_parameter(t,"t",:dx)==.01
            @test _madxtest_native_parameter(t,"t",:dy)==-.02
            @test _madxtest_native_parameter(t,"t",:dz)==.1
            @test _madxtest_native_parameter(t,"t",:t_offset)==-.1
            @test compile_runtime(t.elements["ry"]).method isa NonSymplectic6DMap
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: unsupported thin dipole reference geometry is refused" begin
    mktempdir() do dir
        for (i,attributes) in enumerate(("knl={.01}","ksl={.01}","knl:={zero,.1}","ksl:={zero,.1}"))
            path=_madxtest_file(dir,"beam,energy=3; zero=0; m:multipole,$(attributes); ring:line=(m);";name="dipole$(i).madx")
            err=try; translate_madx(path); nothing; catch e; e; end
            @test err isa MADXTranslationError
            @test occursin("reference-orbit/dipole-geometry",sprint(showerror,err))
        end
        path=_madxtest_file(dir,"beam,energy=3; higher=.2; m:multipole,knl:={0,higher},ksl:={0,-higher}; ring:line=(m);")
        t=translate_madx(path)
        try
            @test _madxtest_native_parameter(t,"m",:knl)==(0.0,.2)
            set_knob!(t.variables["higher"],.3)
            @test _madxtest_native_parameter(t,"m",:knl)==(0.0,.3)
            @test _madxtest_native_parameter(t,"m",:ksl)==(0.0,-.3)
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: failed conversion and conflicting imports preserve caller knobs" begin
    mktempdir() do dir
        path=_madxtest_file(dir,"beam,energy=3; k=2; q:quadrupole,l=1,k1:=k; ring:line=(q);")
        t=translate_madx(path)
        try
            before=Set(keys(Octopus._KNOB_TABLE))
            originalpath=t.variables["k"]
            write(path,"beam,energy=3; k=5; q:quadrupole,l=1,k1:=k; ring:line=(q);")
            @test_throws ArgumentError translate_madx(path)
            @test knob_value(originalpath)==2
            @test Set(keys(Octopus._KNOB_TABLE))==before
            bad=_madxtest_file(dir,"beam,energy=3; k=3; q:quadrupole,l=1,k1:=k; bad:drift,l=1,typo=3; ring:line=(q,bad);";name="bad.madx")
            @test_throws MADXTranslationError translate_madx(bad)
            @test Set(keys(Octopus._KNOB_TABLE))==before
            good=_madxtest_file(dir,"beam,energy=3; k=3; q:quadrupole,l=1,k1:=k; ring:line=(q);";name="good.madx")
            @test_throws SystemError translate_madx(good;output=dir)
            @test Set(keys(Octopus._KNOB_TABLE))==before
        finally
            _madxtest_cleanup(t)
        end
    end
end

@testset "MAD-X source: combined-function bends retain dipole errors around one per mille" begin
    mktempdir() do dir
        # Both h and |h|/1000 are dyadic. Step one Float64 either side of
        # exact equality without rounding a decimal percentage first.
        for h in (-125/1024, 125/1024)
            path = _madxtest_file(dir, """
                beam,energy=3; field=0;
                b:sbend,l=.5,angle=$(h/2),k0:=field,k1=.25;
                ring:line=(b);
                """)
            t = translate_madx(path)
            try
                b = getfield(only(line_entries(t.lattice.line)), :spec)
                for edge in (h - 1/8192, h + 1/8192), k in (prevfloat(edge), edge, nextfloat(edge), 0.0)
                    set_knob!(t.variables["field"], k)
                    s = resolve_knobs(b)
                    expected = iszero(k) ? h : k
                    @test getparam(s, :h) === h
                    @test getparam(s, :b0) === expected
                    # PTC model 1 carries the full field in the kick.
                    op = compile_runtime(s)
                    @test op.h === h && iszero(op.b0)
                    @test op.kn === (expected, 0.25)
                    @test isnothing(Octopus._declared_class(op))
                end
            finally
                _madxtest_cleanup(t)
            end
        end
    end
end
