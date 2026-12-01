@testset "MAD-X live RBEND geometry: removable zero-angle limit and knob sensitivity" begin
    reset_knobs!()
    try
        @knob mdxgeom.angle = 0.0
        @knob mdxgeom.chord = 1.37
        arc = knob_expression("mdxgeom.chord / sinc(mdxgeom.angle / (2 * pi))")
        @test knob_value(arc) === 1.37
        @test knob_expression(string(arc)) == arc
        @test knob_expression(string(knob_to_expr(arc))) == arc
        dangle = knob_derivative(arc, "mdxgeom.angle")
        dchord = knob_derivative(arc, "mdxgeom.chord")
        @test knob_value(dangle) == 0.0
        @test knob_value(dchord) === 1.0
        @test knob_expression(string(dangle)) == dangle

        # No fixed geometry value: changes to either input reach the
        # already-constructed bend and the frame survey.
        bend = RBendSpec(L=arc, angle=@knob_expr(mdxgeom.angle), nst=2)
        for angle in (0.0, 1.0e-12, -0.31, 0.23)
            set_knob!("mdxgeom.angle", angle)
            expected = 1.37 / sinc(angle / (2pi))
            @test knob_value(arc) == expected
            @test survey((bend,))[end].s == expected
            if !iszero(angle)
                t = angle / 2
                derivative = 1.37 * (sin(t) - t * cos(t)) / (2sin(t)^2)
                # The direct analytic expression cancels near zero; the
                # first nonzero series coefficient is the independent pin.
                abs(angle) < 1e-6 && (derivative = 1.37 * angle / 12)
                @test isapprox(knob_value(dangle), derivative; atol=2e-16, rtol=2e-13)
            end
        end
        set_knob!("mdxgeom.chord", 0.83)
        @test survey((bend,))[end].s == 0.83 / sinc(0.23 / (2pi))

        # The neighbouring geometry readers must see live patch parameters,
        # design rolls on a sub-line, and merged placement overrides too.
        @knob mdxgeom.roll = 0.27
        @knob mdxgeom.dx = 0.003
        @knob mdxgeom.patch_angle = -0.04
        patch = PatchSpec(dx=@knob_expr(mdxgeom.dx),
                          angle_y=@knob_expr(mdxgeom.patch_angle),
                          ref_tilt=@knob_expr(mdxgeom.roll))
        cell = BeamLine("live_cell", bend, patch; expand=false)
        assembly = BeamLine("live_assembly", cell, DriftSpec(L=0.37); expand=false)
        assembly[1].ref_tilt = @knob_expr(2 * mdxgeom.roll)
        plain = BeamLine("plain_assembly",
            BeamLine("plain_cell", RBendSpec(L=0.83 / sinc(0.23 / (2pi)), angle=0.23),
                     PatchSpec(dx=0.003, angle_y=-0.04, ref_tilt=0.27);
                     ref_tilt=0.54, expand=false), DriftSpec(L=0.37); expand=false)
        for (live, numeric) in zip(survey(assembly), survey(plain))
            @test live == numeric
        end
        @test length(survey(assembly)) == 3
        @test Octopus._girder_design_frames(assembly, 0.2) ==
              Octopus._girder_design_frames(plain, 0.2)
        lattice = Lattice("live_geometry"; line=assembly, knob_root=:mdxgeom)
        @test length(survey(lattice)) == 3
        @test survey(lattice) == survey(assembly)
        @test survey(Machine(lattice)) == survey(lattice)
        second_lattice = Lattice("second_geometry"; line=BeamLine("other", DriftSpec(L=2.0)))
        @test_throws ArgumentError survey(Machine("ambiguous"; lattices=(lattice, second_lattice)))
        # These remain bounded, pure unary functions; wrong arities and
        # arbitrary calls are rejected by the same closed-expression gate.
        @test_throws ArgumentError knob_expression("sinc(mdxgeom.angle, 1)")
        @test_throws ArgumentError knob_expression("cosc()")
        @test_throws ArgumentError knob_expression("run(mdxgeom.angle)")
        @test_throws ArgumentError knob_derivative(dangle, "mdxgeom.angle")
    finally
        reset_knobs!()
    end
end

@testset "MAD-X live geometry keeps its zero-angle limit through Symbolics" begin
    @test knob_symbolics_available()  # Symbolics is a test dependency loaded by the driver.
    reset_knobs!()
    try
        @knob mdxgeom_symbolic.angle = 0.0
        for op in (:sinc, :cosc)
            expr = knob_expression(string(op) * "(mdxgeom_symbolic.angle)")
            restored = knob_from_symbolic(knob_symbolic(expr))
            @test restored == expr
            for angle in (0.0, 1e-12, -0.23, 0.31)
                set_knob!("mdxgeom_symbolic.angle", angle)
                @test isequal(knob_value(restored), getfield(Base, op)(angle))
            end
        end
        arc = knob_expression("1.37 / sinc(mdxgeom_symbolic.angle / (2 * pi))")
        restored_arc = knob_from_symbolic(knob_symbolic(arc))
        for angle in (0.0, 1e-12, -0.23, 0.31)
            set_knob!("mdxgeom_symbolic.angle", angle)
            @test isapprox(knob_value(restored_arc), 1.37 / sinc(angle / (2pi)); rtol=3eps())
        end
    finally
        reset_knobs!()
    end
end
