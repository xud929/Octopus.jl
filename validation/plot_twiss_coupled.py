"""Plot the common-point ring scan from twiss_coupled_study.jl.

Run python validation/plot_twiss_coupled.py with NumPy and Matplotlib.
Reads result/twiss_coupled/ring.tsv and writes ring.pdf and ring.png there.
No interpolation, smoothing, or environment overrides. The dotted vertical
line marks the first sample whose two longitudinal assignments differ.
"""
import csv
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np


def main():
    out = Path(__file__).resolve().parents[1] / "result" / "twiss_coupled"
    with (out / "ring.tsv").open() as stream:
        data = list(csv.DictReader(stream, delimiter="\t"))

    def series(key):
        return np.array([float(row[key]) if row[key] != "missing" else np.nan for row in data])

    x = series("strength")
    assert len(data) > 1 and np.all(np.diff(x) > 0)
    changed = [i for i, row in enumerate(data) if row["local_order"][-1] != row["continued"][-1]]
    switch = x[changed[0]]
    navy, orange, teal = "#123456", "#bc4815", "#00847c"
    plt.rcParams.update({"font.size": 10, "axes.spines.top": False, "axes.spines.right": False,
                         "axes.edgecolor": "#96a4b2", "text.color": navy, "axes.labelcolor": navy,
                         "xtick.color": navy, "ytick.color": navy, "pdf.fonttype": 42})
    fig, grid = plt.subplots(3, 2, figsize=(10, 9.4), sharex=True)
    ax = grid.flat
    for a in ax:
        a.grid(axis="y", color="#dde5eb", lw=.7)
        a.axvline(switch, color="#738598", ls=":", lw=1.2)
        a.set_xlim(x[0], x[-1])
        a.locator_params(axis="y", nbins=5)
        a.tick_params(length=3)
    ax[0].plot(x, 1000 * series("separation"), lw=2, color=navy)
    ax[0].set_title("a   Closest phase advances (mrad/turn)", loc="left", fontsize=11)
    ax[1].plot(x, series("score_gap"), lw=2, color=navy, label="Signed score")
    ax[1].plot(x, series("overlap_gap"), lw=1.8, color=teal, label="Overlap")
    ax[1].set_title("b   Best minus second assignment score", loc="left", fontsize=11)
    ax[1].legend(loc="lower left", frameon=False, fontsize=9)
    panels = [
        ("sigma_min", "tracked_sigma_min", "c   Minimum singular value of $U_{ls}$", 1),
        ("condition", "tracked_condition", "d   Condition number of $U_{ls}$", 1),
        ("h", "tracked_h", "e   Longitudinal area $h$", 1),
        ("eta_x", "tracked_eta_x", r"f   Momentum dispersion $\eta_x$ (µm)", 1e6),
    ]
    for a, (local, tracked, title, factor) in zip(grid.flat[2:], panels):
        # Break the local curve at its discontinuity.
        for segment in (slice(None, changed[0]), slice(changed[0], None)):
            a.plot(x[segment], factor * series(local)[segment], lw=2.4, color=navy)
        a.plot(x, factor * series(tracked), lw=1.9, color=orange, ls="--")
        a.set_title(title, loc="left", fontsize=11)
    for a in grid[-1]:
        a.set_xlabel(r"RF strength $qV/(P_0 c)$")
    fig.subplots_adjust(left=.09, right=.975, bottom=.09, top=.825, hspace=.41, wspace=.23)
    fig.text(.09,.954,"Longitudinal mode exchange in a double-bend achromat ring",
             size=16, weight="bold")
    fig.text(.09,.92,"Eight cells   /   Fixed observation point after RF   /   "
             f"First disagreement at {switch:.5f}", size=10)
    fig.legend([grid[1,0].lines[1], grid[1,0].lines[-1]],
               ["Local signed assignment", "Continued from weak coupling"],
               loc="upper left", bbox_to_anchor=(.08,.91), ncol=2, frameon=False, handlelength=3)
    fig.savefig(out / "ring.pdf", metadata={"CreationDate": None})
    fig.savefig(out / "ring.png", dpi=200)


if __name__ == "__main__":
    main()
