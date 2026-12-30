"""Temporary device experiment. Start with a fresh export of b85044ca."""
from pathlib import Path
import sys
f=Path(sys.argv[1])/'src/track/strong_beam_track.jl'
s=f.read_text()
a='return _standard_core(kbb, sig1, sig2, x, y, v, eta, _cuda_elliptic_gaussian_kick_principal)'
b='@inline function _cuda_gaussian_beambeam_kick_response_principal('
assert s.count(a)==s.count(b)==1
s=s.replace(b,'''@noinline function _perf_compact(kbb, sig1, sig2, x, y, v, eta)
    return _standard_core(kbb, sig1, sig2, x, y, v, eta, _cuda_elliptic_gaussian_kick_principal)
end

'''+b)
s=s.replace('\t\t'+a,'''        if eta >= 0.3
            return _elliptic_response(_cuda_elliptic_gaussian_kick_principal, kbb, sig1, sig2, x, y, v, eta)
        end
        return _perf_compact(kbb, sig1, sig2, x, y, v, eta)''')
assert s.count('return _perf_compact(')==1
f.write_text(s)
