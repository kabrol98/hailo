"""Raw mesh exchange with package.gd: one JSON index beside one binary file."""
import json

import numpy as np

KINDS = dict(vertex=("<f4", 3), normal=("<f4", 3), uv=("<f4", 2), color=("<f4", 4), bones=("<i4", 4), weights=("<f4", 4), index=("<i4", 1))


def save(path, meshes):
    """meshes: {name: {vertex, normal, uv, index, bones?, weights?, color?}}. Triangles wind counter-clockwise."""
    blob = bytearray()
    index = {}
    for name, m in meshes.items():
        index[name] = {}
        for k, (kind, _) in KINDS.items():
            if k in m:
                a = np.asarray(m[k], dtype=kind).reshape(-1)
                index[name][k] = [len(blob), a.nbytes]
                blob += a.tobytes()
    path.with_suffix(".bin").write_bytes(blob)
    path.with_suffix(".json").write_text(json.dumps(index, indent=1))


def load(path):
    blob = path.with_suffix(".bin").read_bytes()
    out = {}
    for name, m in json.loads(path.with_suffix(".json").read_text()).items():
        out[name] = {}
        for k, (at, n) in m.items():
            kind, width = KINDS[k]
            a = np.frombuffer(blob, kind, n // 4, at)
            out[name][k] = a.reshape(-1, width) if width > 1 else a.reshape(-1, 3) if k == "index" else a
    return out
