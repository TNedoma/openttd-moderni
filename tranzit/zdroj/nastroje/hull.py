"""Real 3D vehicle bodies from the orthographic views (visual hull).

The side, top and front silhouettes are extruded and intersected in a voxel grid, the surface is
extracted, smoothed and simplified, and every face gets the view it faces as its texture.
Output: <name>.vmesh  (little endian: int32 nsurf; per surface int32 tex, int32 nverts, int32 nidx,
float32 pos[3n], float32 normal[3n], float32 uv[2n], int32 idx[nidx]).
tex: 0 side, 1 top, 2 front, 3 rear, 4 dark underside. Units: length = 1, x forward, y up.
"""
import sys, os, json, struct, glob
import numpy as np
from PIL import Image
from scipy import ndimage
from skimage import measure
import fast_simplification

def mask(path, w, h):
    im = Image.open(path).convert("RGBA").resize((w, h), Image.LANCZOS)
    return np.asarray(im)[..., 3] > 100

def build(src, name, meta, dst, target):
    flat = name.startswith(("let_", "vrt_"))
    nx = 112
    ny = 56
    nz = 112 if flat else 56
    side = mask(f"{src}/{name}_side.png", nx, ny)            # [row y from top, x]
    S = side[::-1].T                                         # S[x, y] with y up
    if os.path.exists(f"{src}/{name}_top.png"):
        T = mask(f"{src}/{name}_top.png", nx, nz).T          # T[x, z]
    else:
        T = np.ones((nx, nz), bool)
    if os.path.exists(f"{src}/{name}_front.png"):
        Fm = mask(f"{src}/{name}_front.png", nz, ny)[::-1].T  # F[z, y]
        if os.path.exists(f"{src}/{name}_rear.png"):
            Fm = Fm | mask(f"{src}/{name}_rear.png", nz, ny)[::-1].T[::-1]
        Fm = Fm | Fm[::-1]                                    # vehicles are symmetric
    else:
        Fm = np.ones((nz, ny), bool)
    T = T | T[:, ::-1]
    if name.startswith("vrt_"):
        # rotor blades are thin: drop them from the silhouettes, the game adds a spinning rotor itself
        yy, xx = np.mgrid[-2:3, -2:3]
        disk = (xx * xx + yy * yy) <= 5
        T = ndimage.binary_opening(T, structure=disk)
        Fm = ndimage.binary_opening(Fm, structure=np.ones((1, 4), bool))
        S = ndimage.binary_opening(S, structure=np.ones((1, 4), bool))
    V = S[:, :, None] & T[:, None, :] & Fm.T[None, :, :]
    # drop loose bits (a wheel of the landing gear seen from one side only, stray pixels)
    lab, n = ndimage.label(V)
    if n > 1:
        sizes = ndimage.sum(V, lab, range(1, n + 1))
        keep = [i + 1 for i, sz in enumerate(sizes) if sz >= 0.05 * sizes.max()]
        V = np.isin(lab, keep)
    # open bodies: an empty hopper or hold is hollow, not a solid block
    carve = {"vuz_vysypny_uhli_prazdny": (0.08, 0.92, 0.72, 0.45), "vuz_vysypny_uhli_pul": (0.08, 0.92, 0.72, 0.64),
             "lod_clun_prazdny": (0.25, 0.86, 0.62, 0.5)}.get(name)
    if carve:
        x0, x1, zin, depth = carve
        zc = nz / 2.0
        V[int(x0 * nx):int(x1 * nx), int(depth * ny):, int(zc - zin * nz / 2):int(zc + zin * nz / 2)] = False
    V = np.pad(V, 2).astype(np.float32)
    V = ndimage.gaussian_filter(V, 1.0 if flat else 0.7)
    verts, faces, _, _ = measure.marching_cubes(V, 0.5)
    verts -= 2.0
    if len(faces) > target:
        verts, faces = fast_simplification.simplify(verts.astype(np.float32), faces.astype(np.int32), target_count=target)
    verts = np.asarray(verts, np.float32); faces = np.asarray(faces, np.int32)
    if flat:
        # wings and fuselage: relax the surface so that the voxel steps disappear
        for it in range(3):
            acc = np.zeros_like(verts); cnt = np.zeros(len(verts), np.float32)
            for k in range(3):
                for j in (1, 2):
                    np.add.at(acc, faces[:, k], verts[faces[:, (k + j) % 3]]); np.add.at(cnt, faces[:, k], 1.0)
            avg = acc / np.maximum(cnt, 1.0)[:, None]
            verts = verts * 0.5 + avg * 0.5
    # outward orientation and normals
    v0, v1, v2 = verts[faces[:, 0]], verts[faces[:, 1]], verts[faces[:, 2]]
    fn = np.cross(v1 - v0, v2 - v0)
    centre = verts.mean(axis=0)
    if ((v0 - centre) * fn).sum() < 0:
        faces = faces[:, ::-1]; fn = -fn
    # normals in real proportions (the grid is anisotropic)
    hl = float(meta["h_per_len"]); wl = float(meta.get("w_per_len", 0.0)) or hl * float(meta.get("front_w_per_h", 0.8))
    scale = np.array([1.0 / nx, hl / ny, wl / nz], np.float32)
    fnr = fn / scale
    fnr /= np.maximum(np.linalg.norm(fnr, axis=1, keepdims=True), 1e-9)
    vn = np.zeros_like(verts)
    for k in range(3): np.add.at(vn, faces[:, k], fnr)
    vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)
    # which view does a face show?
    ax, ay, az = np.abs(fnr[:, 0]), np.abs(fnr[:, 1]), np.abs(fnr[:, 2])
    tex = np.zeros(len(faces), np.int32)                      # side
    top = (fnr[:, 1] > 0) & (ay * (1.25 if flat else 1.0) >= az) & (ay >= ax * 0.9)
    tex[top] = 1
    fr = (ax * 0.9 > ay) & (ax * 0.9 > az)
    tex[fr & (fnr[:, 0] > 0)] = 2
    tex[fr & (fnr[:, 0] <= 0)] = 3
    tex[(fnr[:, 1] < -0.75)] = 4
    has_rear = os.path.exists(f"{src}/{name}_rear.png")
    has_front = os.path.exists(f"{src}/{name}_front.png")
    if not has_front: tex[(tex == 2) | (tex == 3)] = 0
    if flat: tex[(tex == 2) | (tex == 3)] = 0                 # aircraft noses look better from the side picture
    if flat and not name.startswith("vrt_"):
        # wings and tailplane lie outside the fuselage: they show the top view on every face, so the
        # colours of the fin (seen in the side view) do not smear over them
        widths = T.sum(axis=1).astype(np.float32)
        fus_half = float(np.percentile(widths[widths > 0], 25)) / 2.0
        cz = verts[faces].mean(axis=1)[:, 2]
        outer = np.abs(cz - nz / 2.0) > fus_half * 1.25 + 1.0
        tex[outer] = 1
    pos = np.stack([verts[:, 0] / nx - 0.5, verts[:, 1] / ny * hl, (verts[:, 2] / nz - 0.5) * wl], axis=1).astype(np.float32)
    out = [struct.pack("<i", 0)]
    ns = 0
    for t in range(5):
        fsel = faces[tex == t]
        if len(fsel) == 0: continue
        used, inv = np.unique(fsel.reshape(-1), return_inverse=True)
        p = pos[used]; n = vn[used]; g = verts[used]
        if t == 0 or t == 4: uv = np.stack([g[:, 0] / nx, 1.0 - g[:, 1] / ny], axis=1)
        elif t == 1: uv = np.stack([g[:, 0] / nx, g[:, 2] / nz], axis=1)
        elif t == 2: uv = np.stack([g[:, 2] / nz, 1.0 - g[:, 1] / ny], axis=1)
        else: uv = np.stack([1.0 - g[:, 2] / nz, 1.0 - g[:, 1] / ny], axis=1)
        uv = np.clip(uv, 0.004, 0.996).astype(np.float32)
        tid = t if (t != 3 or has_rear) else 2
        out.append(struct.pack("<iii", tid if t != 4 else 4, len(used), len(inv)))
        out.append(p.astype("<f4").tobytes()); out.append(n.astype("<f4").tobytes()); out.append(uv.astype("<f4").tobytes())
        out.append(inv.astype("<i4").tobytes())
        ns += 1
    out[0] = struct.pack("<i", ns)
    open(f"{dst}/{name}.vmesh", "wb").write(b"".join(out))
    return len(faces)

if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    meta = json.load(open(f"{src}/meta.json"))
    only = sys.argv[3:] 
    for name in sorted(meta):
        if only and name not in only: continue
        n = build(src, name, meta[name], dst, 9000 if name.startswith(("let_", "vrt_", "lod_")) else 6000)
        print(name, n, "tris")
