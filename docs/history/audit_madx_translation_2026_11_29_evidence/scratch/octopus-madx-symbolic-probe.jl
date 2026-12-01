using Octopus, Symbolics, Test
@knob mdx_symbolic.x = 0.0
for op in ("sinc", "cosc")
    e = knob_expression(op * "(mdx_symbolic.x)")
    sym = knob_symbolic(e)
    println("SYMBOLIC ", op, " ", sym)
    restored = knob_from_symbolic(sym)
    @test isequal(knob_value(restored), knob_value(e))
end
println("MADX_SINC_SYMBOLIC_PASS")
