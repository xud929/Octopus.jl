"""Experiment only, in a fresh archive. Keep the ordinary exterior on
the flat path, force a device call for the compact path. No formula changes.
"""
from pathlib import Path
import sys
root=Path(sys.argv[1])
f=root/'src/track/strong_beam_track.jl'
s=f.read_text()
a='return _standard_core(kbb, sig1, sig2, x, y, v, eta, _cuda_elliptic_gaussian_kick_principal)'
assert s.count(a)==1
s=s.replace(a,'''if eta >= 0.3
            return _elliptic_response(_cuda_elliptic_gaussian_kick_principal, kbb, sig1, sig2, x, y, v, eta)
        end
        return @noinline _standard_core(kbb, sig1, sig2, x, y, v, eta, _cuda_elliptic_gaussian_kick_principal, _STANDARD_GL)''')
f.write_text(s)
