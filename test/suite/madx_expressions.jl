@testset "MAD-X expression constants and powers match the independent source oracle" begin
    oracle = Octopus.TOML.parsefile(joinpath(@__DIR__, "..", "..", "validation", "reference", "madx_expression_5.09.03.toml"))
    program = Octopus._MADXProgram(pwd())
    location = MADXSourceLocation("expression-witness.madx", 1, 1)
    for (name, expected) in merge(oracle["constants"], oracle["expressions"])
        expression = Octopus._madx_expression(Octopus._madx_lex(name, location.file))
        actual = Octopus._madx_value(program, expression, location)
        if name in Octopus._MADX_OCTOPUS_CONSTANTS
            # one source per particle constant (plan step 8, FX-CV, R1-3): these read src/constants (CODATA 2022),
            # MAD-X 5.09.03 carries CODATA 2018; the two differ by a CODATA revision, under 3e-9 relative
            @test 0 < abs(actual - expected) <= 3.0e-9 * abs(expected)
        else
            @test isapprox(actual, expected; rtol=4eps(), atol=0)
        end
    end
    @test Octopus._MADX_CONSTANTS["pmass"] == PMASS_EV / 1e9 && Octopus._MADX_CONSTANTS["emass"] == EMASS_EV / 1e9 &&
          Octopus._MADX_CONSTANTS["erad"] == Octopus.RE && Octopus._MADX_CONSTANTS["prad"] == Octopus.RE * EMASS_EV / PMASS_EV
    # A new scalar builtin cannot silently fall through to an implicit zero;
    # an invented source-language function cannot gain Julia's meaning.
    @test Set(keys(Octopus._MADX_CONSTANTS)) ==
          union(Set(keys(oracle["constants"])), Set(("true", "false")))
    @test Set(string.(keys(Octopus._MADX_FUNCTIONS))) ⊆ Set(oracle["source_functions"])
    for name in string.(keys(Octopus._MADX_FUNCTIONS))
        expression = Octopus._madx_expression(Octopus._madx_lex(name * "(0.3)", location.file))
        @test isapprox(Octopus._madx_value(program, expression, location),
                       oracle["pure_functions_at_0_3"][name]; rtol=4eps(), atol=0)
    end
    for invalid in ("2**3", "2^-3^2", "min(1,2)", "max(1,2)", "atan2(1,2)", "atan(1,2)", "log(2,8)")
        @test_throws MADXTranslationError Octopus._madx_expression(Octopus._madx_lex(invalid, location.file))
    end
end

@testset "MAD-X scalar conventions reach numeric fields and live native knobs" begin
    mktempdir() do dir
        input = joinpath(dir, "expressions.madx")
        write(input, """
            beam,particle=proton,energy=3;
            a=2;
            b:sbend,l=1,angle=3*raddeg;
            q:quadrupole,l=.3,k1=qelect/1e-19;
            s:sextupole,l=.2,k2:=a^3^2;
            d:drift,l=1/e;
            ring:line=(b,q,s,d);
            use,sequence=ring;
            """)
        t = translate_madx(input)
        try
            @test getparam(t.elements["b"], :h) ≈ 3pi/180
            @test getparam(t.elements["q"], :kn)[2] ≈ 1.602176634
            @test getparam(t.elements["d"], :L) ≈ inv(exp(1.0))
            @test getparam(resolve_knobs(t.elements["s"]), :kn)[3] == 64.0
            native = getparam(t.elements["s"], :kn)[3]
            @test knob_expression(string(native)) == native
            generated = Module(gensym(:MADXPowersGenerated))
            restored = Base.include_string(generated, t.julia)
            @test isempty(machine_diff(t.machine, restored))
            @test knob_value(getparam(line_entries(restored.lattices[1].line)[3], :kn)[3]) == 64.0
            set_knob!(t.variables["a"], 3.0)
            @test getparam(resolve_knobs(t.elements["s"]), :kn)[3] == 729.0
            @test knob_value(getparam(line_entries(restored.lattices[1].line)[3], :kn)[3]) == 729.0
        finally
            for path in reverse(collect(values(t.variables)))
                Octopus._forget_knob!(path)
            end
        end
    end
end
