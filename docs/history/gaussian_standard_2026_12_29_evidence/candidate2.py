from pathlib import Path
import sys
D=Path(sys.argv[1])
dest=D/'trial2'
def source(f): return (D/'open'/f).read_text()
def save(f,s): (dest/f).write_text(s)
f='src/elements/gaussian_quadrature.jl'
s=source(f)
s=s.replace('ia, ic = inv(a), inv(c)','iac = inv(a*c)\n        ia, ic = c*iac, a*iac').replace('/sqrt(a*c)','*sqrt(iac)').replace('p*t*ia*ic','p*t*iac').replace('2eta*ia*ic','2eta*iac')
s=s.replace('4.5','7.0').replace('3.5','3.0').replace('q < 8','q < 10').replace('2eta < b','eta < b').replace('4eta','2eta').replace('4h*eta','2h*eta').replace('dw*4h','dw*2h').replace('ds*4/b','ds*2/b')
save(f,s+(D/'core2.jl').read_text())
for f,dev in [('src/elements/strong_beam.jl',''),('src/track/strong_beam_track.jl','cuda_')]:
 s=source(f)
 I='\t' if dev else '    '
 p='_'+dev+'gaussian_beambeam_kick'
 old='_'+dev+'standard_exterior'
 idx=s.index('@inline function '+p+'_principal(')
 start=s.index('@inline function '+p+'_response_principal(',idx)
 end=s.index('@inline function '+p+'_response(',start)
 wrapper=s[start:s.index(I+'if eta ==',start)]+f'''    if _primal(eta) isa Float64 && 0 < eta < 0.3
        return _standard_core(kbb, sig1, sig2, x, y, v, eta, {old})
    end
    return {old}(kbb, sig1, sig2, x, y)
end

'''.replace('    ',I)
 kick=s[idx:s.index(I+'if eta ==',idx)]+f'''    if _primal(eta) isa Float64 && 0 < eta < 0.3
        kx, ky, _, _, _ = _standard_core(one(v), sig1, sig2, x, y, v, eta, {old})
        return kx, ky
    end
'''.replace('    ',I)+s[s.index(I+'if eta ==',idx):start]
 s=s[:idx]+kick+wrapper+s[start:end].replace(p+'_response_principal(',old+'(')+s[end:]
 s=s.replace('elseif eta <= inner','elseif !(_primal(eta) isa Float64) && eta <= inner',1)
 save(f,s)
