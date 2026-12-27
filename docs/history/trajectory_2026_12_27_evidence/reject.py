"""PYTHONPATH=validation python3 -B reject.py RUN1. Mutate only temporary copies."""
from pathlib import Path
import shutil
import sys
import tempfile

import h5py
import numpy as np
import replay

p = Path(sys.argv[1])
T, case = replay.fixtures[0]
arm, k = "fixed", 5
label = f"{T}_{case}_{arm}_{k}"
with tempfile.TemporaryDirectory() as root:
    folder = Path(root)/"capture"
    folder.mkdir()
    for src in (p/"capture").glob(label+"_*"):
        shutil.copyfile(src,folder/src.name)

    def test():
        return replay.record(Path(root),replay.inputs(p),T,case,arm,k,{})

    def negative(reason):
        try:
            test()
        except (AssertionError,FileNotFoundError) as error:
            print(reason,type(error).__name__)
        else:
            raise AssertionError(f"missed {reason}")

    assert len(test())==6
    for field,index,change in (("moments/beam1/data",(2,1),lambda a:np.nextafter(a,np.inf)),
                               ("luminosity/ip/values",0,lambda _:np.inf),
                               ("losses/beam_1/data",(0,0),lambda _:0),
                               ("execution/start_turn",0,lambda _:0)):
        name = folder/f"{label}_w1.h5"
        with h5py.File(name,"r+") as h:
            v = h[field][index]
            h[field][index] = change(v)
            assert h[field][index]!=v
        negative(field)
        shutil.copyfile(p/"capture"/name.name,name)
    (folder/f"{label}_beam2_0.bin").unlink()
    negative("missing second beam at first turn")
