@testset "Standard Gaussian forces and covariance derivatives retain core digits" begin
    O = Octopus
    inner, outer = O._near_round_eta_bounds(0.)
    for eta in (inner, (inner+outer)/2, outer, .0003, .005, .01, .085, .1, .199999, .200001),
        r in (1.e-6,.003,.03,.1,.99999,1.00001,3.), (a,b) in ((1.,0.), (0.,1.), (.8,-.6))
        p = (sqrt(1+eta),sqrt(1-eta),a*r,b*r)
        actual = O._gaussian_beambeam_kick_response_principal(1.,p...)
        ref = O._gaussian_beambeam_kick_response_principal(big(1.),BigFloat.(p)...)
        @test gaussian_beambeam_kick(p...) == actual[1:2]
        @test hypot((actual[1:2].-ref[1:2])...) <= 32eps(Float64)*hypot(ref[1:2]...)
        @test maximum(abs,actual[3:5].-ref[3:5]) <= 64eps(Float64)
    end
end
