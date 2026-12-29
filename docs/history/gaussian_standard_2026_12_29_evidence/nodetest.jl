# Check normalized impulses separately from the final stored momenta.
using Octopus
const O=Octopus
for s in (1.,1e153,1e-155)
    p=(1.01s,s,10s,10s)
    ref=BigFloat.(p)
    kx,ky=O.gaussian_beambeam_kick(p...)
    r=O.gaussian_beambeam_kick(ref...)
    println((;s,kx,ky,err=Float64.(abs.(((kx,ky).-r)./r))))
end
