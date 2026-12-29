"""The skinned mesh in numpy, thinned out: what touches the floor, and where."""
import numpy as np

import body
import rig
from rig import OUT


class Skin:
    def __init__(self, every=6):
        m = np.load(OUT / "mesh.npz")
        self.v, self.b, self.w = m["v"][::every], m["bones"][::every], m["weights"][::every]
        self.r = np.stack([rig.basis(n) for n in rig.NAMES])
        self.o = np.stack([rig.at(n) for n in rig.NAMES])

        main = self.b[np.arange(len(self.v)), self.w.argmax(1)]
        self.trunk = np.isin(main, [rig.INDEX[n] for n in ("Hips", "Spine", "Chest", "Neck", "Head")])

    def __call__(self, R, P):
        r = np.stack([R[n] for n in rig.NAMES]) @ self.r.transpose(0, 2, 1)
        o = np.stack([P[n] for n in rig.NAMES]) - np.einsum("bij,bj->bi", r, self.o)
        q = np.einsum("nkij,nj->nki", r[self.b], self.v) + o[self.b]
        return (q * self.w[:, :, None]).sum(1)


def settle(poses, times, start, sink=1.0):
    """From `start` on, the body lies on the ground: the trunk's lowest
    point meets it. The limbs find it through Pose.lie."""
    skin = Skin()
    low = np.array([skin(*body.solve(p))[skin.trunk, 1].min() if t >= start - .1 else 9.0 for p, t in zip(poses, times)])
    first = next((i for i, (t, y) in enumerate(zip(times, low)) if t >= start or y < 0), len(times))
    fix = -low[first:]
    # one soft bounce, then he stays down
    from scipy.ndimage import gaussian_filter1d
    fix = np.maximum(gaussian_filter1d(fix, 2.0, mode="nearest"), fix - .004)
    for p, d in zip(poses[first:], fix):
        p.hips = p.hips + np.array([0, d, 0])
