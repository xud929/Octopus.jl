# Only freshly formed, real designs use the scratch. A 256-bit term
# requires a new BigFloat in every step without it. Check a long and a
# short sum against one another, using the same precision in both.
function _design_series_cost(f,x)
    one_ = one(x)
    least_allocated(() -> f(Octopus._ExactForms(),x,one_))
end

@testset "Real bend series use bounded storage without touching the operands" begin
    O = Octopus
    setprecision(BigFloat,256) do
        for f in (O._form_curv_sin,O._form_curv_vers,O._form_curv_sin_excess)
            short = _design_series_cost(f,BigFloat(2)^(-40))
            long = _design_series_cost(f,BigFloat(0.9))
            @test long <= short + 256
            for mode in (RoundDown,RoundNearest,RoundUp)
                setrounding(BigFloat,mode) do
                    for v in (-0.99,-0.0,0.02,0.9,1.)
                        x,y = BigFloat(v),BigFloat(1)
                        # The independently accumulated full sums are also
                        # checked by the design memo tests at nearest rounding.
                        got = f(O._ExactForms(),x,y)
                        @test isequal(got,f(O._ExactForms(),BigFloat(v),BigFloat(1)))
                        @test isequal(x,BigFloat(v)) && isone(y)
                    end
                end
            end
        end
    end
end
