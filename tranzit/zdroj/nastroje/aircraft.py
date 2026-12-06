"""Aircraft and helicopter bodies built part by part from the three views.

Unlike the plain visual hull (hull.py) this knows what an aircraft is made of:
  fuselage  - round cross-sections: height from the side view, width from the top view
  fin       - a thin slab with the outline of the side view above the fuselage
  wings and tailplane - the planform of the top view with an aerofoil thickness, set at the
              height and dihedral seen in the front view
  engines   - round nacelles where the front view shows them, as long as the top view says
  gear      - legs where the side view shows them below the belly
Output format as hull.py (.vmesh). x forward (nose at +x), y up, z to the side.
"""
import sys, os, json, struct, warnings
import numpy as np
from PIL import Image
from scipy import ndimage
from skimage import measure
import fast_simplification


def mask(path, w, h):
    im = Image.open(path).convert("RGBA").resize((w, h), Image.LANCZOS)
    return np.asarray(im)[..., 3] > 100


def runs(col):
    """[(start, end)] of True runs in a 1D bool array (end exclusive)."""
    d = np.diff(np.concatenate([[0], col.astype(np.int8), [0]]))
    return list(zip(np.where(d == 1)[0], np.where(d == -1)[0]))


def disk(r):
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
    return (xx * xx + yy * yy) <= r * r


REAL_LEN = {"let_dc3": 19.7, "let_l410": 14.4, "let_tu134": 37.1, "let_concorde": 61.7, "let_a320": 37.6, "let_b787": 56.7, "let_a380": 72.7}
# landing gear of the real machines: main legs [(wheel diameter m, wheels in tandem, twin wheels, half track m, shift along the body m)], nose or tail wheel (diameter, twin)
GEAR = {
    "let_dc3": dict(mains=[(1.14, 1, False, None, 0.0)], nose=(0.46, False)),
    "let_l410": dict(mains=[(0.72, 1, False, 1.83, 0.0)], nose=(0.55, False)),
    "let_tu134": dict(mains=[(0.93, 2, True, 4.72, 0.0)], nose=(0.66, True)),
    "let_concorde": dict(mains=[(1.2, 2, True, 3.85, 0.0)], nose=(0.79, True)),
    "let_a320": dict(mains=[(1.17, 1, True, 3.8, 0.0)], nose=(0.76, True)),
    "let_b787": dict(mains=[(1.27, 2, True, 4.9, 0.0)], nose=(1.02, True)),
    "let_a380": dict(mains=[(1.4, 2, True, 6.2, 1.9), (1.4, 3, True, 2.6, -1.7)], nose=(1.27, True)),
}
# engine nacelles of the real machines: (diameter m or (width, height) of a box, length m)
ENG = {"let_a320": (2.3, 4.6), "let_b787": (3.5, 6.6), "let_a380": (3.5, 6.6), "let_tu134": (1.5, 5.6), "let_dc3": (1.45, 4.6), "let_l410": (0.75, 2.9), "let_concorde": ((2.9, 1.5), 11.0)}
# what the pictures cannot tell
HINTS = {
    "let_dc3": dict(vbox=[(0.0, 0.18, 0.50, 0.575)], prop=3, prop_d=0.178, single=True, wing_root=0.22, eng_up=0.45, tail_wheel=True,
                    paint=[(0.465, 0.67, 0.53, 1.0, "u"), (0.66, 0.905, 0.455, 1.0, "u"), (0.852, 0.888, 0.27, 0.46, "p")]),
    "let_l410": dict(vbox=[(0.09, 0.23, 0.36, 0.445)], prop=5, prop_d=0.16, single=True, gear_pod=(0.44, 0.63, 0.195, 0.042, 0.42), paint=[(0.39, 0.745, 0.0, 0.345, "u"), (0.696, 0.724, 0.345, 0.67, "p")]),
    "let_concorde": dict(boxy=True, tc=0.035, eng_x=(0.155, 0.385), eng_z=0.38, paint=[(0.10, 0.79, 0.70, 1.0, "u")]),
    "let_a380": dict(vbox=[(0.0, 0.18, 0.545, 0.67, "d")], n_eng=2, lower=1.3, paint=[(0.325, 0.83, 0.57, 1.0, "u"), (0.285, 0.52, 0.335, 0.57, "pf")], win=[(0.56, 0.74, 0.33, 0.555, 0.44, 0.57)]),
    "let_a320": dict(vbox=[(0.0, 0.16, 0.495, 0.635, "d")]),
    "let_b787": dict(vbox=[(0.0, 0.16, 0.545, 0.665, "d")]),
    "let_tu134": dict(pods=True, lower=0.9, paint=[(0.20, 0.635, 0.755, 1.0, "u"), (0.175, 0.345, 0.12, 0.68, "pf")]),
}


def pad_edges(img, depth=2):
    """Colours near the outline (green-screen fringe) and outside it are taken from the inside."""
    img = img.copy()
    c = img[..., :3].astype(np.int16)
    mag = (c[..., 0] - c[..., 1] > 45) & (c[..., 2] - c[..., 1] > 45) & (img[..., 3] > 0)   # purple remains of the cut-out
    if mag.any() and not mag.all():
        mag = ndimage.binary_dilation(mag, iterations=1)
        idx = ndimage.distance_transform_edt(mag, return_distances=False, return_indices=True)
        img[..., :3] = img[idx[0], idx[1], :3]
    inside = ndimage.binary_erosion(img[..., 3] > 200, iterations=depth)
    if not inside.any(): return img
    idx = ndimage.distance_transform_edt(~inside, return_distances=False, return_indices=True)
    img[..., :3] = img[idx[0], idx[1], :3]
    return img


def vfill(img, boxes):
    """Paint out what a box holds (the tailplane drawn on the body or the fin): in every column the paint just above the
    box runs into the paint just below it. Boxes (from, to across, from, to down) as parts of the picture."""
    img = img.copy(); H, W = img.shape[:2]
    for bx in boxes:
        x0, x1, y0, y1 = bx[:4]; below = len(bx) > 4                # a fifth entry: only the paint below counts (a fin stands above)
        a, b = int(y0 * H), int(np.ceil(y1 * H))
        last = None
        for x in range(min(int(np.ceil(x1 * W)), W) - 1, int(x0 * W) - 1, -1):
            def band(r0, r1):
                seg = img[max(r0, 0):min(r1, H), x]
                seg = seg[seg[:, 3] > 200]
                return seg[:, :3].astype(np.float32).mean(axis=0) if len(seg) else None
            up, dn = (None if below else band(a - 4, a - 1)), band(b + 1, b + 4)
            if up is None and dn is None:
                if last is None: continue
                up, dn = last
            elif up is None: up = dn
            elif dn is None: dn = up
            last = (up, dn)
            t = (np.arange(a, b) - a + 0.5) / max(b - a, 1)
            opaque = img[a:b, x, 3] > 100
            img[a:b, x, :3] = np.where(opaque[:, None], up[None, :] * (1 - t[:, None]) + dn[None, :] * t[:, None], img[a:b, x, :3])
    return img


def flat(rgb):
    return 0x1000000 | (int(rgb[0]) << 16) | (int(rgb[1]) << 8) | int(rgb[2])


def sample(img, u0, u1, v0, v1, default=(226, 228, 232)):
    H, W = img.shape[:2]
    a, b = int(np.clip(v0, 0, 1) * H), int(np.clip(v1, 0, 1) * H); c, d = int(np.clip(u0, 0, 1) * W), int(np.clip(u1, 0, 1) * W)
    reg = img[a:max(b, a + 1), c:max(d, c + 1)].reshape(-1, 4)
    reg = reg[reg[:, 3] > 200]
    if not len(reg): return default
    lum = reg[:, :3].astype(np.float32) @ np.array([0.3, 0.59, 0.11], np.float32)
    reg = reg[lum >= np.median(lum)]                                  # the lit paint, not the shadows and gaps
    return tuple(int(v) for v in np.median(reg[:, :3], axis=0))


def rings_loft(rings):
    """rings [M, K, 3] -> vertices and the faces of the skin between neighbouring rings."""
    M, K, _ = rings.shape
    i = np.arange(M - 1)[:, None]; k = np.arange(K)[None, :]
    a = i * K + k; b = i * K + (k + 1) % K; c = (i + 1) * K + k; d = (i + 1) * K + (k + 1) % K
    f = np.concatenate([np.stack([a, b, d], -1).reshape(-1, 3), np.stack([a, d, c], -1).reshape(-1, 3)])
    return rings.reshape(-1, 3), f


def cap(ring):
    K = len(ring); k = np.arange(K)
    return np.vstack([ring, ring.mean(axis=0)]), np.stack([k, (k + 1) % K, np.full(K, K)], -1)


def aerofoil(n=9):
    """Chord positions 0..1 (leading edge first) and half thickness per unit of thickness ratio, as a closed ring."""
    c = (1 - np.cos(np.pi * np.arange(n + 1) / n)) / 2
    t = 5 * (0.2969 * np.sqrt(c) - 0.1260 * c - 0.3516 * c ** 2 + 0.2843 * c ** 3 - 0.1036 * c ** 4)
    return np.concatenate([c, c[-2:0:-1]]), np.concatenate([t, -t[-2:0:-1]])


class Mesh:
    def __init__(self, scale):
        self.chunks = []; self.scale = np.asarray(scale, np.float64); self.tilt = None; self.shift = 0.0

    def add(self, v, f, tex, ref=None, flatshade=False, inward=False):
        v = np.asarray(v, np.float64); f = np.asarray(f, np.int64)
        if len(f) == 0: return
        r = v * self.scale
        n = np.cross(r[f[:, 1]] - r[f[:, 0]], r[f[:, 2]] - r[f[:, 0]])
        refp = r.mean(axis=0) if ref is None else np.asarray(ref, np.float64) * self.scale
        out = (n * (r[f].mean(axis=1) - refp)).sum() >= 0
        if out == inward: f = f[:, ::-1]; n = -n
        tex = np.full(len(f), tex, np.int64) if np.isscalar(tex) else np.asarray(tex, np.int64)
        if flatshade:
            v = v[f].reshape(-1, 3); vn = np.repeat(n, 3, axis=0); f = np.arange(len(v)).reshape(-1, 3)
        else:
            vn = np.zeros_like(r)
            for k in range(3): np.add.at(vn, f[:, k], n)
        vn = vn / np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-12)
        self.chunks.append((v, vn, f, tex, self.shift))

    def loft(self, rings, tex, caps=(True, True), cap_tex=None, **kw):
        rings = np.asarray(rings, np.float64)
        v, f = rings_loft(rings)
        self.add(v, f, tex, **kw)
        mid = rings.reshape(-1, 3).mean(axis=0)
        for on, ring in zip(caps, (rings[0], rings[-1])):
            if on:
                cv, cf = cap(ring)
                self.add(cv, cf, tex if cap_tex is None else cap_tex, ref=mid, flatshade=True)

    def write(self, path, nx, ny, nz, wl, dy):
        texes = sorted(set(int(t) for ch in self.chunks for t in np.unique(ch[3])))
        out = [struct.pack("<i", len(texes))]; total = 0
        for t in texes:
            P = []; N = []; U = []; I = []; off = 0
            for v, vn, f, tex, shift in self.chunks:
                fs = f[tex == t]
                if not len(fs): continue
                used, inv = np.unique(fs.reshape(-1), return_inverse=True)
                g = v[used]
                pos = np.stack([g[:, 0] / nx - 0.5, (g[:, 1] + shift) * dy, (g[:, 2] / nz - 0.5) * wl], axis=1); nrm = vn[used].copy()   # the paint is taken at the place in the picture, the part may sit lower
                if self.tilt:                                         # nose up about the main wheels
                    th, xm = self.tilt; c_, s_ = np.cos(th), np.sin(th)
                    px, py = pos[:, 0] - xm, pos[:, 1].copy()
                    pos[:, 0] = xm + px * c_ - py * s_; pos[:, 1] = py * c_ + px * s_
                    n0, n1 = nrm[:, 0].copy(), nrm[:, 1].copy()
                    nrm[:, 0] = n0 * c_ - n1 * s_; nrm[:, 1] = n1 * c_ + n0 * s_
                P.append(pos); N.append(nrm)
                U.append(np.stack([g[:, 0] / nx, g[:, 2] / nz], axis=1) if t == 1 else np.stack([g[:, 0] / nx, 1.0 - g[:, 1] / ny], axis=1))
                I.append(inv + off); off += len(used)
            P = np.concatenate(P); N = np.concatenate(N); U = np.clip(np.concatenate(U), 0.004, 0.996); I = np.concatenate(I)
            out.append(struct.pack("<iii", t, len(P), len(I)))
            out.append(P.astype("<f4").tobytes()); out.append(N.astype("<f4").tobytes()); out.append(U.astype("<f4").tobytes()); out.append(I.astype("<i4").tobytes())
            total += len(I) // 3
        open(path, "wb").write(b"".join(out))
        return total


def emit_plane(L):
    """Aeroplane from clean parametric parts: lofted fuselage, aerofoil wings, fin, nacelles, wheels."""
    g = lambda k: L[k]
    name, dst, nx, ny, nz, dx, dy, dz, wl = g("name"), g("dst"), g("nx"), g("ny"), g("nz"), g("dx"), g("dy"), g("dz"), g("wl")
    ok, yc, hy, w, yb, zc, Ht = g("ok"), g("yc"), g("hy"), g("w"), g("yb"), g("zc"), g("Ht")
    wing_line, surf_rec, eng_rec, gear_rec, fin, F, T = g("wing_line"), g("surf_rec"), g("eng_rec"), g("gear_rec"), g("fin"), g("F"), g("T")
    wy, wtop = g("wy"), g("wtop")
    hint = HINTS.get(name, {})
    zce = nz / 2.0
    side_img = np.asarray(Image.open(f"{dst}/{name}_side.png").convert("RGBA"))
    top_img = np.asarray(Image.open(f"{dst}/{name}_top.png").convert("RGBA"))
    M = Mesh([dx, dy, dz])
    DARK = 4
    cc, tt = aerofoil(9)
    fus_h = 2.0 * float(np.max(hy))                                    # fuselage height in y voxels
    drop = hint.get("lower", 0.0) / REAL_LEN[name] / dy             # the picture stands higher on its legs than the real machine
    M.shift = -drop
    props = []

    # ------------------------------------------------------------ fuselage
    xo = np.where(ok)[0]
    st = np.arange(float(xo.min()), xo.max() + 0.001, 1.0)
    ax = np.arange(nx)
    ycs = np.interp(st, ax, yc); hys = np.maximum(np.interp(st, ax, np.where(ok, hy, 0.0)), 0.2); ws = np.maximum(np.interp(st, ax, np.where(ok, w, 0.0)), 0.2)
    hys = ndimage.gaussian_filter1d(hys, 0.8, mode="nearest"); ws = ndimage.gaussian_filter1d(ws, 0.8, mode="nearest"); ycs = ndimage.gaussian_filter1d(ycs, 0.8, mode="nearest")
    # the tail cone: where the tailplane hides it in the side view it runs straight to the tip
    tails = [(m, ty) for kind, m, ty in surf_rec if kind == "tail"]
    if tails and tails[0][1] < Ht - 1.0:
        tx1 = float(np.where(tails[0][0].any(axis=1))[0].max()) + 1.0
        sel = st < tx1
        if sel.sum() > 3:
            i1 = int(np.where(sel)[0].max())
            top1, bot1 = ycs[i1] + hys[i1], ycs[i1] - hys[i1]
            ytip = top1 - 0.3 * (top1 - bot1)
            fs = ((st[sel] - st[0]) / max(st[i1] - st[0], 1.0)) ** 0.8
            top = ytip + (top1 - ytip) * fs; bot = ytip + (bot1 - ytip) * fs
            ycs[sel] = (top + bot) / 2.0; hys[sel] = np.maximum((top - bot) / 2.0, 0.25); ws[sel] = np.maximum(np.minimum(ws[sel], ws[i1] * fs), 0.25)
    X = st + 0.5
    for end, sg in ((0, -1.0), (-1, 1.0)):                            # rounded tips
        ext = min(hys[end] * dy, ws[end] * dz) / dx
        ex = [X[end] + sg * ext * np.sin(np.radians(a)) for a in (35, 62, 84)]
        sc = [np.cos(np.radians(a)) for a in (35, 62, 84)]
        add = lambda arr, vals: np.concatenate([vals[::-1], arr]) if end == 0 else np.concatenate([arr, vals])
        X2 = add(X, np.array(ex)); y2 = add(ycs, np.full(3, ycs[end])); h2 = add(hys, hys[end] * np.array(sc)); w2 = add(ws, ws[end] * np.array(sc))
        X, ycs, hys, ws = X2, y2, h2, w2
    K = 32
    th = 2 * np.pi * np.arange(K) / K
    rings = np.stack([np.broadcast_to(X[:, None], (len(X), K)), ycs[:, None] + hys[:, None] * np.sin(th), zce + ws[:, None] * np.cos(th)], axis=-1)
    v, f = rings_loft(rings)
    kq = np.tile(np.arange(K), len(X) - 1); kq = np.concatenate([kq, kq])
    M.add(v, f, np.where(np.sin(2 * np.pi * (kq + 0.5) / K) > 0.82, 1, 3))
    for ring in (rings[0], rings[-1]):
        cv, cf = cap(ring); M.add(cv, cf, 3, ref=rings.reshape(-1, 3).mean(axis=0))

    # ------------------------------------------------------------ wings and tailplane
    Th = mask(f"{dst}/{name}_top.png", nx * 4, nz * 4).T
    Th = Th | Th[:, ::-1]
    eng_w = max([e["rz"] for e in eng_rec if not e["near"]] + [2.0])
    wtop_pic = wtop
    if wtop is not None and "wing_root" in hint:
        # the front view of a machine standing on its tail wheel shows the wing too high: set the root from the side view
        zs_ = float(np.max(w)) * 1.15
        shift = (float(g("Hb")) + hint["wing_root"] * fus_h) - wtop(zs_)
        wtop0 = wtop
        wtop = lambda zo: wtop0(zo) + shift
        wtop_pic = wtop0
        wy0 = wy
        wy = lambda zo: wy0(zo) + shift
    def yw_at(zoff):
        return (wtop(zoff) - half_at(zoff)) if wtop is not None else float(np.median(yc[ok]))
    wing_plan = None; hs_wing = float(nz); half_plan = None
    half_at = lambda zo: float(np.interp(abs(zo), half_plan[0], half_plan[1])) if half_plan is not None else 1.0
    for kind, m, ty in surf_rec:
        zs = np.where(m.any(axis=0))[0]
        x0 = np.zeros(len(zs)); x1 = np.zeros(len(zs))
        for n_, j in enumerate(zs):
            col = np.where(m[:, j])[0]
            x0[n_], x1[n_] = col.min(), col.max() + 1
            a_, b_ = int(max((x0[n_] - 1.5) * 4, 0)), int(min((x1[n_] + 1.5) * 4, nx * 4))
            lo = []; hi = []
            for jj in range(4 * j, min(4 * j + 4, nz * 4)):
                c = np.where(Th[a_:b_, jj])[0]
                if len(c): lo.append(a_ + c.min()); hi.append(a_ + c.max() + 1)
            if lo: x0[n_] = np.mean(lo) / 4.0; x1[n_] = np.mean(hi) / 4.0
        if kind == "wing" and len(zs) > 12:
            hwin = int(2 * eng_w + 5) | 1
            x1 = ndimage.grey_opening(x1, size=hwin, mode="nearest")     # nacelles in front of the leading edge
            x0 = ndimage.grey_closing(x0, size=hwin if hint.get("boxy") else 7, mode="nearest")   # flap track fairings, nozzles behind the trailing edge
        x0 = ndimage.gaussian_filter1d(x0, 0.8, mode="nearest"); x1 = ndimage.gaussian_filter1d(x1, 0.8, mode="nearest")
        zoff = np.concatenate([[0.0], zs + 0.5 - zce])                    # from the centre line outwards
        x0 = np.concatenate([[x0[0]], x0]); x1 = np.concatenate([[x1[0]], x1])
        if kind == "wing": wing_plan = (zoff.copy(), x0.copy(), x1.copy()); hs_wing = float(zoff[-1])
        keep = np.unique(np.concatenate([np.arange(0, len(zoff), 2), [len(zoff) - 1]]))
        zoff, x0, x1 = zoff[keep], x0[keep], x1[keep]
        chord = np.maximum(x1 - x0, 0.3)
        frac = zoff / max(zoff[-1], 1.0)
        tc = hint.get("tc", 0.0) or (0.13 - 0.04 * frac if kind == "wing" else 0.09)
        half = np.minimum(tc * chord * dx / dy, 0.32 * fus_h) / 2.0     # the greatest half thickness, y voxels
        half = np.maximum(half, 0.35)
        yw = (np.array([wtop(z) for z in zoff]) - half) if kind == "wing" else np.full(len(zoff), float(ty))
        if kind == "wing": half_plan = (zoff.copy(), half.copy())
        for sgn in (1.0, -1.0):
            rg = np.stack([x1[:, None] - cc[None, :] * chord[:, None],
                           yw[:, None] + (tt[None, :] / tt.max()) * half[:, None],
                           np.broadcast_to((zce + sgn * zoff)[:, None], (len(zoff), len(cc)))], axis=-1)
            M.loft(rg, 1, caps=(False, True))
        if kind == "wing":
            # winglets: the front view rises well above the wing at the tip
            hs = zoff[-1]; rise = 0.0
            for j in range(int(zc + hs * 0.94), min(int(zc + hs) + 2, nz)):
                r = runs(F[j])
                if r: rise = max(rise, max(a1 for a0, a1 in r) - wtop_pic(j - zc))
            if rise * dy > 0.02:
                ct = chord[-1]; col = flat(sample(top_img, (x0[-1] + 0.3 * ct) / nx, (x0[-1] + 0.7 * ct) / nx, (zce + hs - 2.5) / nz, (zce + hs - 0.5) / nz))
                tf = np.linspace(0.0, 1.0, 6)
                for sgn in (1.0, -1.0):
                    rg = []
                    for t in tf:
                        c_ = ct * (1.0 - 0.6 * t); le = x1[-1] - t * 0.62 * ct
                        hz = np.maximum(0.09 * c_ * dx / dz, 0.5) / 2.0
                        rg.append(np.stack([le - cc * c_, np.full(len(cc), yw[-1] + t * rise), zce + sgn * (hs - 0.3 + t * rise * dy / dz * 0.12) + (tt / tt.max()) * hz], axis=-1))
                    M.loft(np.array(rg), col, caps=(False, True))

    # ------------------------------------------------------------ fin
    if fin is not None and fin.any():
        rows = []
        for y in np.where(fin.any(axis=0))[0]:
            r = runs(fin[:, y])
            a0, a1 = max(r, key=lambda q: q[1] - q[0])
            if rows and y != rows[-1][0] + 1: break
            rows.append((y, a0, a1))
        if len(rows) >= 3:
            ys = np.array([r[0] for r in rows], float) + 0.5
            xa = ndimage.gaussian_filter1d(np.array([r[1] for r in rows], float), 1.0, mode="nearest")
            xb = ndimage.gaussian_filter1d(np.array([r[2] for r in rows], float), 1.0, mode="nearest")
            ys = np.concatenate([[ys[0] - 0.12 * fus_h - 0.5], ys, [ys[-1] + 0.5]])
            xa = np.concatenate([[xa[0]], xa, [xa[-1] + 0.1 * (xb[-1] - xa[-1])]]); xb = np.concatenate([[xb[0]], xb, [xb[-1] - 0.1 * (xb[-1] - xa[-1])]])
            ch = np.maximum(xb - xa, 0.3); medc = float(np.median(ch))
            hz = np.maximum(0.10 * np.minimum(ch, 1.2 * medc) * dx / dz, 0.6) / 2.0
            rg = np.stack([xb[:, None] - cc[None, :] * ch[:, None], np.broadcast_to(ys[:, None], (len(ys), len(cc))), zce + (tt[None, :] / tt.max()) * hz[:, None]], axis=-1)
            M.loft(rg, 0, caps=(False, True))

    # ------------------------------------------------------------ engines
    def revolve(prof, x0, x1, cy, cz, ry, rz, K=22, p=2.0):
        a = 2 * np.pi * np.arange(K) / K
        sy = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** (2.0 / p); sz = np.sign(np.cos(a)) * np.abs(np.cos(a)) ** (2.0 / p)
        return np.array([np.stack([np.full(K, x1 - s_ * (x1 - x0)), cy + r_ * ry * sy, cz + r_ * rz * sz], axis=-1) for s_, r_ in prof])
    Lr = REAL_LEN[name]
    rr_ = lambda e: min(e["ry"] * dy, e["rz"] * dz)
    near = [e for e in eng_rec if e["near"]]
    far = sorted([e for e in eng_rec if not e["near"] and float(np.max(w)) * 1.2 < abs(e["ez"]) < 0.9 * hs_wing], key=lambda e: e["ry"] * e["rz"], reverse=True)
    n_eng = hint.get("n_eng", 0 if near else 1)
    pods = far[n_eng:n_eng + 1] if hint.get("pods") else []
    boxy = hint.get("boxy", False)
    if boxy and "eng_z" in hint:                                      # under a delta wing the pictures do not separate the box from the wing
        far = [dict(x0=0, x1=1, ey=0.0, ry=1.0, ez=hint["eng_z"] * hs_wing, rz=1.0, near=False, top=0.0, bot=0.0)]
    for e in pods:
        # a gear pod on the wing: a closed spindle from the middle of the chord to behind the trailing edge
        r = 0.6 / Lr; ry, rz = r / dy, r / dz
        e = dict(e); e["ez"] = GEAR[name]["mains"][0][3] / Lr / dz
        zo, px0, px1 = wing_plan
        te = float(np.interp(abs(e["ez"]), zo, px0)); le = float(np.interp(abs(e["ez"]), zo, px1)); ch = le - te
        ey = yw_at(e["ez"]) - 0.45 * ry
        prof = [(0.0, 0.06), (0.06, 0.45), (0.18, 0.82), (0.38, 1.0), (0.62, 0.92), (0.84, 0.55), (1.0, 0.07)]
        for sgn in (1.0, -1.0):
            M.loft(revolve(prof, te - 0.55 * ch, te + 0.8 * ch, ey, zce + sgn * e["ez"], ry, rz), 1, caps=(True, True))
    sel_eng = far[:n_eng] + near
    for e in sel_eng:
        x0, x1 = float(e["x0"]), float(e["x1"])
        dia, ln = ENG[name]
        if boxy:
            rz, ry = dia[0] / 2.0 / Lr / dz, dia[1] / 2.0 / Lr / dy
            ey = yw_at(e["ez"]) - ry * 0.9
            x0, x1 = hint["eng_x"][0] * nx, hint["eng_x"][1] * nx
        else:
            stretch = (wl / g("hl")) / float(L["meta"].get("front_w_per_h", wl / g("hl")))
            art = 2.0 * min(e["ry"] * dy, e["rz"] * dz / max(stretch, 1.0)) * Lr      # as drawn in the front view, m
            k_ = float(np.clip(art / dia, 0.9, 1.15)) if not e["near"] and "prop" not in hint else 1.0
            r = dia * k_ / 2.0 / Lr; ry, rz = r / dy, r / dz; ln = ln * k_
            if e["near"]:
                ey = e["ey"]; xm_ = (x0 + x1) / 2.0; x0, x1 = xm_ - ln / Lr / dx / 2.0, xm_ + ln / Lr / dx / 2.0
            else:
                if "prop" in hint: ey = yw_at(e["ez"]) + hint.get("eng_up", 0.0) * ry   # the nacelle sits on the wing
                else: ey = max(e["bot"] + ry, wtop(e["ez"]) - 2.0 * half_at(e["ez"]) - 1.3 * ry)   # as drawn, but never far below the wing
                x0 = x1 - ln / Lr / dx
        print("   engine", dict(x0=round(x0, 1), x1=round(x1, 1), ey=round(float(ey), 1), ry=round(float(ry), 1), ez=round(float(e["ez"]), 1), rz=round(float(rz), 1), near=bool(e["near"])))
        col = flat(sample(side_img, x0 / nx, x1 / nx, 1 - (ey + 0.5 * ry) / ny, 1 - (ey - 0.5 * ry) / ny))
        for sgn in (1.0, -1.0):
            cz = zce + sgn * e["ez"]
            mid = [(x0 + x1) / 2.0, ey, cz]
            if boxy:
                outer = [(0.0, 0.94), (0.04, 1.0), (0.9, 1.0), (1.0, 0.9)]
                M.loft(revolve(outer, x0, x1, ey, cz, ry, rz, p=6.0), col, caps=(False, False))
                for s_, r_ in ((0.012, 0.94), (0.995, 0.9)):
                    cv, cf = cap(revolve([(s_, r_ * 0.93)], x0, x1, ey, cz, ry, rz, p=6.0)[0]); M.add(cv, cf, DARK, ref=mid, flatshade=True)
                continue
            if "prop" in hint:
                outer = [(0.0, 0.62), (0.03, 0.86), (0.1, 0.98), (0.3, 1.0), (0.55, 0.92), (0.8, 0.66), (1.0, 0.3)]
                M.loft(revolve(outer, x0, x1, ey, cz, ry, rz), col, caps=(True, True), cap_tex=DARK)
                sp = [(0.0, 0.34), (-0.05, 0.3), (-0.1, 0.2), (-0.14, 0.04)]
                M.loft(revolve(sp, x0, x1, ey, cz, ry, rz, K=14), flat((150, 152, 158)), caps=(False, True))
                props.append([float((x1 + 0.07 * (x1 - x0)) / nx - 0.5), float(ey * dy), float((cz / nz - 0.5) * wl), float(hint["prop_d"] / 2.0), int(hint["prop"])])
            else:
                outer = [(0.0, 0.8), (0.03, 0.91), (0.1, 0.98), (0.25, 1.0), (0.55, 0.98), (0.8, 0.86), (1.0, 0.66)]
                M.loft(revolve(outer, x0, x1, ey, cz, ry, rz), col, caps=(False, False))
                M.loft(revolve([(0.0, 0.8), (0.1, 0.72)], x0, x1, ey, cz, ry, rz), DARK, caps=(False, False), inward=True)
                cv, cf = cap(revolve([(0.1, 0.72)], x0, x1, ey, cz, ry, rz)[0]); M.add(cv, cf, flat((52, 54, 60)), ref=mid, flatshade=True)
                M.loft(revolve([(0.1, 0.26), (0.06, 0.2), (0.03, 0.1), (0.015, 0.02)], x0, x1, ey, cz, ry, rz, K=14), flat((205, 207, 212)), caps=(False, True))
                cv, cf = cap(revolve([(1.0, 0.66)], x0, x1, ey, cz, ry, rz)[0]); M.add(cv, cf, DARK, ref=mid, flatshade=True)
                M.loft(revolve([(0.95, 0.44), (1.08, 0.36), (1.22, 0.12)], x0, x1, ey, cz, ry, rz, K=14), flat((118, 120, 126)), caps=(False, True))
            ln = x1 - x0
            if e["near"]:
                # stub between the rear fuselage and the engine
                xa, xb = x0 + 0.22 * ln, x1 - 0.25 * ln; c_ = xb - xa
                hyy = np.maximum(0.12 * c_ * dx / dy, 0.6) / 2.0
                rg = [np.stack([xb - cc * c_, ey + (tt / tt.max()) * hyy, np.full(len(cc), zz)], axis=-1) for zz in (zce, cz)]
                M.loft(np.array(rg), col, caps=(False, False))
            else:
                yw = yw_at(e["ez"])
                if yw > ey + 0.75 * ry:
                    rg = []
                    for yy, sh in ((ey + 0.55 * ry, 0.0), (yw, 0.3)):
                        xa, xb = x0 + (0.2 - sh) * ln, x1 - (0.12 + sh) * ln; c_ = xb - xa
                        hz = np.maximum(0.1 * c_ * dx / dz, 0.6) / 2.0
                        rg.append(np.stack([xb - cc * c_, np.full(len(cc), yy), cz + (tt / tt.max()) * hz], axis=-1))
                    M.loft(np.array(rg), col, caps=(False, False))

    if "gear_pod" in hint:
        # the fairings of the main gear on the sides of the body, as the side picture shows them (and paints them)
        px0, px1, pyc, phh, pw_m = hint["gear_pod"]
        xi_ = int(np.clip(round((px0 + px1) / 2.0 * nx), 0, nx - 1))
        prof = [(0.0, 0.08), (0.07, 0.5), (0.2, 0.86), (0.42, 1.0), (0.66, 0.9), (0.86, 0.55), (1.0, 0.08)]
        for sgn in (1.0, -1.0):
            M.loft(revolve(prof, px0 * nx, px1 * nx, pyc * ny, zce + sgn * float(w[xi_]) * 0.82, phh * ny, pw_m / Lr / dz), 3, caps=(True, True))
    # ------------------------------------------------------------ landing gear: places from the pictures, sizes of the real machine
    M.shift = 0.0
    gh = GEAR.get(name)
    if gh:
        HUB = flat((172, 174, 180)); LEG = flat((150, 153, 160))
        ground = [q for q in gear_rec if q["gy"].min() <= 5.0 and len(q["gx"]) >= 8]
        wm = [m for kind, m, ty in surf_rec if kind == "wing"]
        wcx = float(np.where(wm[0])[0].mean()) if wm else nx * 0.45
        mains_b = [q for q in ground if abs(float(q["gx"].mean()) - wcx) < 0.14 * nx]
        others = [q for q in ground if abs(float(q["gx"].mean()) - wcx) >= 0.14 * nx]
        xmain = (min(q["gx"].min() for q in mains_b) + max(q["gx"].max() for q in mains_b) + 1) / 2.0 if mains_b else wcx - 0.02 * nx
        high_wing = wy is not None and wy(0.0) > float(np.median(yc[ok])) + 0.2 * float(np.max(hy))
        a16 = 2 * np.pi * np.arange(16) / 16; a8 = 2 * np.pi * np.arange(8) / 8

        def bogie(xc, z0, D, n, dual, top, y_low=0.0):
            R = D / Lr / 2.0; wt = 0.36 * D / Lr
            cy = y_low + R / dy
            cxs = [xc + (i - (n - 1) / 2.0) * 1.12 * 2 * R / dx for i in range(n)]
            for cx in cxs:
                for o in ([-0.62 * wt / dz, 0.62 * wt / dz] if dual else [0.0]):
                    zw = zce + z0 + o
                    prof = [(-0.5, 0.82), (-0.36, 1.0), (0.36, 1.0), (0.5, 0.82)]
                    rg = np.array([np.stack([cx + R * r_ / dx * np.cos(a16), cy + R * r_ / dy * np.sin(a16), np.full(16, zw + s_ * wt / dz)], axis=-1) for s_, r_ in prof])
                    M.loft(rg, DARK, caps=(True, True))
                    for s_ in (-0.52, 0.52):
                        hub = np.stack([cx + 0.48 * R / dx * np.cos(a16), cy + 0.48 * R / dy * np.sin(a16), np.full(16, zw + s_ * wt / dz)], axis=-1)
                        cv, cf = cap(hub); M.add(cv, cf, HUB, ref=[cx, cy, zw], flatshade=True)
            rl = 0.1 * D / Lr
            tx, ty_, tz = top(cy)
            ty_ = max(ty_ - drop, cy + 0.5)
            rg = np.array([np.stack([px + rl / dx * np.cos(a8), np.full(8, py), pz + rl / dz * np.sin(a8)], axis=-1) for px, py, pz in ((xc, cy, zce + z0), (tx, ty_, tz))])
            M.loft(rg, LEG, caps=(False, False))
            if n > 1 or dual:                                         # the bogie beam and the axles
                for cx in (cxs if dual else []):
                    rg = np.array([np.stack([cx + 0.5 * rl / dx * np.cos(a8), cy + 0.5 * rl / dy * np.sin(a8), np.full(8, zce + z0 + o)], axis=-1) for o in (-0.62 * wt / dz, 0.62 * wt / dz)])
                    M.loft(rg, LEG, caps=(False, False))
                if n > 1:
                    rg = np.array([np.stack([np.full(8, px), cy + 0.6 * rl / dy * np.cos(a8), zce + z0 + 0.6 * rl / dz * np.sin(a8)], axis=-1) for px in (cxs[0], cxs[-1])])
                    M.loft(rg, LEG, caps=(False, False))

        for D, n, dual, half_track, xshift in gh["mains"]:
            z0 = (half_track / Lr / dz) if half_track else (abs(sel_eng[0]["ez"]) if sel_eng else float(np.max(w)) * 2.0)
            xc = xmain + xshift / Lr / dx
            xi = int(np.clip(round(xc), 0, nx - 1))
            for sg in (1.0, -1.0):
                if z0 < float(w[xi]) * 0.95: top = lambda cy, sg=sg: (xc, float(yb[xi] + 0.5 * hy[xi]), zce + sg * z0)
                elif high_wing: top = lambda cy, sg=sg: (xc, float(yb[xi] + 0.7 * hy[xi]), zce + sg * float(w[xi]) * 0.8)
                else: top = lambda cy, sg=sg: (xc, max(yw_at(z0), cy + 1.0), zce + sg * z0)
                bogie(xc, sg * z0, D, n, dual, top)
        if hint.get("tail_wheel"):
            # a machine that stands on its tail wheel is drawn level, the wheel in the air: put the wheel where it is drawn
            # and set the whole machine down on it
            tw = [q for q in gear_rec if float(q["gx"].mean()) < wcx - 0.2 * nx and len(q["gx"]) >= 6]
            if tw:
                q = max(tw, key=lambda q: len(q["gx"]))
                xc = (float(q["gx"].min()) + float(q["gx"].max()) + 1.0) / 2.0; xi = int(np.clip(round(xc), 0, nx - 1))
                D, dual = gh["nose"]
                y_low = float(q["gy"].min())
                bogie(xc, 0.0, D, 1, dual, lambda cy: (xc + 0.8 * D / Lr / dx, float(yb[xi] + 0.3 * hy[xi]), zce), y_low)
                M.tilt = (float(np.arctan2(y_low * dy, (xmain - xc) * dx)), float(xmain / nx - 0.5))
        elif others:
            q = max(others, key=lambda q: len(q["gx"]))
            xc = (float(q["gx"].min()) + float(q["gx"].max()) + 1.0) / 2.0; xi = int(np.clip(round(xc), 0, nx - 1))
            D, dual = gh["nose"]
            bogie(xc, 0.0, D, 1, dual, lambda cy: (xc, float(yc[xi]), zce))

    ntri = M.write(f"{dst}/{name}.vmesh", nx, ny, nz, wl, dy)
    L["meta"].pop("tilt", None)
    if M.tilt:
        th, xm = M.tilt; c_, s_ = np.cos(th), np.sin(th)
        for pr in props:
            px, py = pr[0] - xm, pr[1]
            pr[0] = float(xm + px * c_ - py * s_); pr[1] = float(py * c_ + px * s_)
        L["meta"]["tilt"] = float(th)
    L["meta"]["props"] = props
    if not props: L["meta"].pop("props", None)
    return ntri, {"engines": len(eng_rec), "gear": len(gear_rec), "surfaces": len(surf_rec)}



# helicopters: what the pictures cannot tell (places as parts of the side picture: along 0 tail..1 nose, up 0 ground..1 top)
HELI = {
    "vrt_mi8": dict(real=20.7, mast=(0.705, 0.80), rotor_r=0.514, blades=5, tail_rotor=(0.10, 0.745, 0.094, 3),
                    wheels=dict(main=(0.626, 0.865, 2.25), nose=(0.892, 0.595))),
    "vrt_h145": dict(real=11.7, mast=(0.677, 0.915), rotor_r=0.47, blades=4, belly=0.165, skids=(0.535, 0.905, 1.2),
                     top_map=(0.24, 0.46), boom=(0.46, 0.30, 0.15)),
}


def tube(M, pts, r, d, tex, K=8, caps=(True, True)):
    """A round tube through the points (voxel coordinates), radius r in units of the length."""
    dx, dy, dz = d
    pts = np.asarray(pts, np.float64)
    a = 2 * np.pi * np.arange(K) / K
    rings = []
    for i, p_ in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]) * np.array([dx, dy, dz])
        t /= max(np.linalg.norm(t), 1e-9)
        u = np.cross(t, [0.0, 0.0, 1.0] if abs(t[2]) < 0.9 else [0.0, 1.0, 0.0]); u /= max(np.linalg.norm(u), 1e-9)
        v = np.cross(t, u)
        ring = p_[None, :] + (r * (np.cos(a)[:, None] * u[None, :] + np.sin(a)[:, None] * v[None, :])) / np.array([dx, dy, dz])
        rings.append(ring)
    M.loft(np.array(rings), tex, caps=caps)


def wheel(M, cx, cy, zw, R, wt, d, hub_tex):
    dx, dy, dz = d
    a = 2 * np.pi * np.arange(16) / 16
    prof = [(-0.5, 0.82), (-0.36, 1.0), (0.36, 1.0), (0.5, 0.82)]
    rg = np.array([np.stack([cx + R * r_ / dx * np.cos(a), cy + R * r_ / dy * np.sin(a), np.full(16, zw + s_ * wt / dz)], axis=-1) for s_, r_ in prof])
    M.loft(rg, 4, caps=(True, True))
    for s_ in (-0.52, 0.52):
        hub = np.stack([cx + 0.48 * R / dx * np.cos(a), cy + 0.48 * R / dy * np.sin(a), np.full(16, zw + s_ * wt / dz)], axis=-1)
        cv, cf = cap(hub); M.add(cv, cf, hub_tex, ref=[cx, cy, zw], flatshade=True)


def emit_heli(L):
    """Helicopter from clean parts: lofted body with tail boom and fin, mast and hub, stabilisers, wheels or skids."""
    g = lambda k: L[k]
    name, dst, nx, ny, nz, dx, dy, dz, wl = g("name"), g("dst"), g("nx"), g("ny"), g("nz"), g("dx"), g("dy"), g("dz"), g("wl")
    ok, yt, yb, w, T, Tb, zc = g("ok"), g("yt"), g("yb"), g("w"), g("T"), g("Tb"), g("zc")
    hh = HELI[name]; Lr = hh["real"]; d = (dx, dy, dz)
    zce = nz / 2.0
    M = Mesh([dx, dy, dz])
    GREY = flat((74, 77, 84)); HUB = flat((172, 174, 180)); LEG = flat((150, 153, 160))
    okb = ok & g("has")
    mast_i = int(np.clip(hh["mast"][0] * nx, 0, nx - 1))
    rb = [q for q in runs(okb) if q[0] <= mast_i < q[1]]               # the body: the unbroken piece under the rotor
    xo = np.arange(rb[0][0], rb[0][1]) if rb else np.where(okb)[0]
    st = np.arange(float(xo.min()), xo.max() + 0.001, 1.0)
    ax = np.arange(nx)
    top = np.interp(st, ax, yt); bot = np.interp(st, ax, yb)
    if "belly" in hh: bot = np.minimum(np.maximum(bot, hh["belly"] * ny), top - 0.4)
    top = ndimage.gaussian_filter1d(top, 0.9, mode="nearest"); bot = ndimage.gaussian_filter1d(bot, 0.9, mode="nearest")
    ycs = (top + bot) / 2.0; hys = np.maximum((top - bot) / 2.0, 0.25)
    wsrc = np.where(ok, w, 0.0)
    if "top_map" in hh:
        # the top view is cut shorter than the side view: the cabin of the one is laid on the cabin of the other
        t0, s0_ = hh["top_map"]
        xs_t = np.where(st / nx >= s0_, t0 + (st / nx - s0_) * (1.0 - t0) / (1.0 - s0_), st / nx) * nx
        ws = np.interp(xs_t, ax, g("hw_top"))
    else:
        ws = np.interp(st, ax, wsrc)
    if "boom" in hh:
        be, w_root, w_tail = hh["boom"]
        fb_ = np.clip(st / nx / be, 0.0, 1.0)
        boom_w = (w_tail + (w_root - w_tail) * fb_) / Lr / dz
        blend = np.clip((st / nx - be) / 0.06, 0.0, 1.0)
        ws = boom_w * (1.0 - blend) + ws * blend
    ws = np.maximum(ndimage.gaussian_filter1d(ws, 0.9, mode="nearest"), 0.25)
    ws_st = ws.copy()
    pw = 2.0 + 0.7 * np.clip((ws / ws.max() - 0.3) / 0.3, 0.0, 1.0)     # round boom, boxier cabin
    X = st + 0.5
    for end, sg in ((0, -1.0), (-1, 1.0)):
        ext = min(hys[end] * dy, ws[end] * dz) / dx
        ex = np.array([X[end] + sg * ext * np.sin(np.radians(a_)) for a_ in (35, 62, 84)]); sc = np.array([np.cos(np.radians(a_)) for a_ in (35, 62, 84)])
        add = lambda arr, vals: np.concatenate([vals[::-1], arr]) if end == 0 else np.concatenate([arr, vals])
        X, ycs, hys, ws, pw = add(X, ex), add(ycs, np.full(3, ycs[end])), add(hys, hys[end] * sc), add(ws, ws[end] * sc), add(pw, np.full(3, pw[end]))
    K = 32
    th = 2 * np.pi * np.arange(K) / K
    sy = np.sign(np.sin(th))[None, :] * np.abs(np.sin(th))[None, :] ** (2.0 / pw[:, None]); sz = np.sign(np.cos(th))[None, :] * np.abs(np.cos(th))[None, :] ** (2.0 / pw[:, None])
    rings = np.stack([np.broadcast_to(X[:, None], (len(X), K)), ycs[:, None] + hys[:, None] * sy, zce + ws[:, None] * sz], axis=-1)
    v, f = rings_loft(rings)
    M.add(v, f, 3)
    for ring in (rings[0], rings[-1]):
        cv, cf = cap(ring); M.add(cv, cf, 3, ref=rings.reshape(-1, 3).mean(axis=0))
    body_top = lambda x: float(np.interp(x, st, np.interp(st, ax, yt)))
    body_bot = lambda x: float(np.interp(x, st, bot[:len(st)] if len(bot) == len(st) else np.interp(st, ax, yb)))
    body_w = lambda x: float(np.interp(x, st, ws_st))
    # stabilisers: short flat pieces beside the boom in the top view
    cc, tt = aerofoil(7)
    Tres = ndimage.binary_opening(T & ~ndimage.binary_dilation(Tb, iterations=1), structure=np.ones((2, 2), bool))
    Tres[:, :int(np.ceil(zc))] = False
    lab, n = ndimage.label(Tres)
    for i in range(1, n + 1):
        m = lab == i
        if m.sum() < 12: continue
        zs = np.where(m.any(axis=0))[0]
        xm_ = float(np.where(m)[0].mean())
        if len(zs) < 3 or xm_ < st[0] + 3 or xm_ > st[-1] - 3 or "top_map" in hh: continue
        x0 = np.array([np.where(m[:, j])[0].min() for j in zs], float); x1 = np.array([np.where(m[:, j])[0].max() + 1 for j in zs], float)
        zoff = np.concatenate([[0.0], zs + 0.5 - zce]); x0 = np.concatenate([[x0[0]], x0]); x1 = np.concatenate([[x1[0]], x1])
        ch = np.maximum(x1 - x0, 0.3); yy = (body_top(x0.mean()) + body_bot(x0.mean())) / 2.0
        half = np.maximum(0.09 * ch * dx / dy, 0.5) / 2.0
        for sgn in (1.0, -1.0):
            rg = np.stack([x1[:, None] - cc[None, :] * ch[:, None], yy + (tt[None, :] / tt.max()) * half[:, None], np.broadcast_to((zce + sgn * zoff)[:, None], (len(zoff), len(cc)))], axis=-1)
            M.loft(rg, 1, caps=(False, True))
    # mast and rotor hub
    mx, hub_y = hh["mast"][0] * nx, hh["mast"][1] * ny
    roof = body_top(mx - 0.5)
    tube(M, [(mx, roof - 1.0, zce), (mx, hub_y, zce)], 0.011, d, GREY, K=10)
    tube(M, [(mx, hub_y - 0.012 / dy, zce), (mx, hub_y + 0.006 / dy, zce)], 0.03, d, GREY, K=14)
    L["meta"]["rotor"] = [float(mx / nx - 0.5), float(hub_y * dy), 0.0, float(hh["rotor_r"]), int(hh["blades"])]
    L["meta"].pop("tail_rotor", None)
    if "tail_rotor" in hh:
        tx, ty_, tr, tb = hh["tail_rotor"]
        if tx * nx < st[0] + 1.5:                                    # on the end of the fin, not behind it
            tx = (st[0] + 1.5) / nx; ty_ = min(ty_ * ny, body_top(tx * nx) - 0.6) / ny
        zt = zce + (body_w(tx * nx) + 0.012 / dz)
        tube(M, [(tx * nx, ty_ * ny, zce), (tx * nx, ty_ * ny, zt)], 0.008, d, GREY, K=8)
        L["meta"]["tail_rotor"] = [float(tx - 0.5), float(ty_ * ny * dy), float((zt / nz - 0.5) * wl), float(tr), int(tb)]
    # landing gear
    if "wheels" in hh:
        wx, D, ht = hh["wheels"]["main"]
        R = D / Lr / 2.0; cx = wx * nx; z0 = ht / Lr / dz
        for sg in (1.0, -1.0):
            wheel(M, cx, R / dy, zce + sg * z0, R, 0.36 * D / Lr, d, HUB)
            side = zce + sg * body_w(cx) * 0.92
            ymid = (body_top(cx) + body_bot(cx)) / 2.0
            tube(M, [(cx, R / dy, zce + sg * (z0 - 0.2 * D / Lr / dz)), (cx, ymid, side)], 0.006, d, LEG, caps=(False, False))
            tube(M, [(cx, R / dy, zce + sg * (z0 - 0.2 * D / Lr / dz)), (cx + 0.06 / dx, body_bot(cx + 0.06 / dx) + 0.5, zce + sg * body_w(cx) * 0.6)], 0.004, d, LEG, caps=(False, False))
            tube(M, [(cx, R / dy, zce + sg * (z0 - 0.2 * D / Lr / dz)), (cx - 0.05 / dx, body_bot(cx - 0.05 / dx) + 0.5, zce + sg * body_w(cx) * 0.6)], 0.004, d, LEG, caps=(False, False))
        nxp, Dn = hh["wheels"]["nose"]
        Rn = Dn / Lr / 2.0; wt = 0.36 * Dn / Lr
        for o in (-0.62 * wt / dz, 0.62 * wt / dz):
            wheel(M, nxp * nx, Rn / dy, zce + o, Rn, wt, d, HUB)
        tube(M, [(nxp * nx, Rn / dy, zce), (nxp * nx, body_bot(nxp * nx) + 1.0, zce)], 0.006, d, LEG, caps=(False, False))
    if "skids" in hh:
        s0, s1, ht = hh["skids"]
        rs = 0.0042; z0 = ht / Lr / dz
        xa, xb = s0 * nx, s1 * nx
        for sg in (1.0, -1.0):
            pts = [(x_, rs / dy, zce + sg * z0) for x_ in np.linspace(xa, xb - 0.03 / dx, 6)]
            pts += [(xb - 0.03 / dx + 0.03 / dx * np.sin(a_), rs / dy + 0.022 / dy * (1 - np.cos(a_)), zce + sg * z0) for a_ in np.radians([25, 50, 75])]
            tube(M, pts, rs, d, GREY)
            for fx in (0.22, 0.78):
                x_ = xa + fx * (xb - xa)
                tube(M, [(x_, rs / dy, zce + sg * z0), (x_, body_bot(x_) * 0.55 + rs / dy, zce + sg * z0 * 0.9), (x_, body_bot(x_) + 0.6, zce + sg * body_w(x_) * 0.45)], rs * 0.9, d, GREY, caps=(False, False))
    ntri = M.write(f"{dst}/{name}.vmesh", nx, ny, nz, wl, dy)
    return ntri, {"heli": True, "body part of the picture": round(float((st[-1] - st[0] + 1) / nx), 3)}



def build(src, name, meta, dst, target):
    heli = name.startswith("vrt_")
    nx, ny = 220, 110
    nz = 110 if heli else 220
    hl = float(meta["h_per_len"]); wl = float(meta["w_per_len"])
    dx, dy, dz = 1.0 / nx, hl / ny, wl / nz            # voxel size in units of the length
    S = mask(f"{src}/{name}_side.png", nx, ny)[::-1].T                 # S[x, y]
    T = mask(f"{src}/{name}_top.png", nx, nz).T                        # T[x, z]
    T = T | T[:, ::-1]
    F = mask(f"{src}/{name}_front.png", nz, ny)[::-1].T if os.path.exists(f"{src}/{name}_front.png") else np.ones((nz, ny), bool)
    F = F | F[::-1]
    zc = (nz - 1) / 2.0
    X, Y, Z = np.meshgrid(np.arange(nx), np.arange(ny), np.arange(nz), indexing="ij")
    part = np.zeros((nx, ny, nz), np.uint8)

    # ---------------------------------------------------------------- body outline in the side view
    if heli:
        Sb = ndimage.binary_opening(S, structure=np.ones((1, 4), bool))          # rotor disc
        Sb = ndimage.binary_opening(Sb, structure=np.ones((4, 1), bool))         # mast, aerials, struts
        core = ndimage.binary_opening(Sb, structure=disk(3))
        lab, n = ndimage.label(core)
        if n:
            sizes = ndimage.sum(core, lab, range(1, n + 1))
            core = lab == (int(np.argmax(sizes)) + 1)
        Sb = ndimage.binary_dilation(core, structure=disk(3)) & Sb
    else:
        Sb = S
    has = Sb.any(axis=1)
    col_top = np.where(has, ny - 1 - np.argmax(Sb[:, ::-1], axis=1), 0).astype(np.float32)
    col_bot = np.where(has, np.argmax(Sb, axis=1), 0).astype(np.float32)
    if not heli:
        Sh = mask(f"{src}/{name}_side.png", nx * 4, ny * 4)[::-1].T
        hh = Sh.any(axis=1)
        # in every column the piece that belongs to the body: followed from the middle outwards, so a wing tip or a
        # tailplane that stands apart from the body in the picture is not taken for it
        tH = np.full(nx * 4, np.nan); bH = np.full(nx * 4, np.nan)
        mid_x = int(np.median(np.where(hh)[0]))
        for rng in (range(mid_x, nx * 4), range(mid_x - 1, -1, -1)):
            prev = None
            for xh in rng:
                rr_h = runs(Sh[xh])
                if not rr_h: break
                if prev is None: q = max(rr_h, key=lambda t: t[1] - t[0])
                else: q = max(rr_h, key=lambda t: min(t[1], prev[1]) - max(t[0], prev[0]))
                if prev is not None and min(q[1], prev[1]) - max(q[0], prev[0]) <= 0: break
                prev = q; bH[xh] = q[0]; tH[xh] = q[1]
        has = has & ~np.isnan(tH.reshape(nx, 4)).all(axis=1)
        tH = tH.reshape(nx, 4); bH = bH.reshape(nx, 4)
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            tm = np.nanmean(tH, axis=1) / 4.0; bm = np.nanmean(bH, axis=1) / 4.0
        col_top = np.where(has & ~np.isnan(tm), tm - 1.0, col_top).astype(np.float32)
        col_bot = np.where(has & ~np.isnan(bm), bm, col_bot).astype(np.float32)
    xs = np.where(has)[0]
    if heli:
        yt = col_top + 1.0; yb = col_bot
    else:
        mid = xs[(xs > nx * 0.2) & (xs < nx * 0.85)]
        Ht = float(np.median(col_top[mid])) + 1.0
        Hb = float(np.percentile(col_bot[mid], 75))
        yt = np.minimum(col_top + 1.0, Ht); yb = np.maximum(col_bot, Hb)
        # behind the wing the belly sweeps up to the tail cone and the nose drops: follow the outline there
    hy = np.maximum((yt - yb) / 2.0, 0.0); yc = (yt + yb) / 2.0
    hy = ndimage.uniform_filter1d(hy, 5); yc = ndimage.uniform_filter1d(yc, 5)

    # ---------------------------------------------------------------- body width from the top view
    Tb = T
    if heli:
        Tb = ndimage.binary_opening(T, structure=np.ones((11, 1), bool))         # stabilisers are short along x
    hasT = Tb.any(axis=1)
    hw_top = np.where(hasT, (nz - 1 - np.argmax(Tb[:, ::-1], axis=1) - np.argmax(Tb, axis=1) + 1) / 2.0, 0).astype(np.float32)
    if heli:
        w = hw_top.copy()
    else:
        r_f = float(np.max(hy)) * dy / dz * 1.04                                  # round fuselage: as wide as high
        clean = hw_top[(hw_top > 0)]
        r_top = float(np.percentile(clean, 22)) if len(clean) else r_f
        r_f = min(r_f, max(r_top, r_f * 0.75))
        w = np.minimum(np.minimum(hw_top, r_f), hy * dy / dz * 1.2)
    w = ndimage.uniform_filter1d(w, 5)
    p = 2.7 if heli else 2.0
    ok = (hy > 0.4) & (w > 0.4)
    HY = np.where(ok, hy, 1.0)[:, None, None]; WW = np.where(ok, w, 1.0)[:, None, None]
    fus = (np.abs((Y - yc[:, None, None]) / HY) ** p + np.abs((Z - zc) / WW) ** p <= 1.0) & ok[:, None, None]
    part[fus] = 1

    def slab(mask_xy, half_z, pid):
        """Thin vertical slab (fin): outline in x-y, half thickness in z voxels (array over y allowed)."""
        m = mask_xy[:, :, None] & (np.abs(Z - zc) <= half_z)
        part[m & (part == 0)] = pid

    wing_line = None; wy = None; wtop = None; surf_rec = []; eng_rec = []; gear_rec = []; fin = None; wing = None
    if not heli:
        # ------------------------------------------------------------ fin
        fin = S & (Y[:, :, 0] > yt[:, None] - 0.5)
        fin[int(nx * 0.55):] = False
        fin = ndimage.binary_opening(fin, structure=np.ones((2, 2), bool))
        tz = max(1.3, 0.011 / dz)
        slab(fin, tz, 2)

        # ------------------------------------------------------------ wings and tailplane
        half = T.copy(); half[:, :int(np.ceil(zc))] = False
        # wings begin outside the fuselage; the piece inside it is added below so that they join the body
        fus_r = min(r_top, r_f * 1.25)
        P = half & ((Z[:, 0, :] - zc) > fus_r + 1.0)
        lab, n = ndimage.label(P, structure=np.ones((3, 3), bool))
        comps = []
        for i in range(1, n + 1):
            m = lab == i
            a = int(m.sum())
            if a >= 12: comps.append((a, m))
        comps.sort(key=lambda c: -c[0])
        surfaces = []
        if comps:
            wing = comps[0][1]
            wcx = np.where(wing)[0].mean()
            surfaces.append(("wing", wing))
            for a, m in comps[1:]:
                if a > 0.03 * comps[0][0] and np.where(m)[0].mean() < wcx - nx * 0.15:
                    surfaces.append(("tail", m)); break
            hs = np.where(wing)[1].max() - zc                         # half span in voxels
            # height of the wing along the span from the front view (outer part: nothing else is there)
            pts = []
            for j in range(int(zc + hs * 0.45), int(zc + hs * 0.9)):
                r = runs(F[j])
                if len(r) >= 1:
                    a0, a1 = max(r, key=lambda t: t[1] - t[0]) if len(r) > 1 else r[0]
                    pts.append((j - zc, (a0 + a1) / 2.0, a1 - a0))
            if len(pts) >= 4:
                pts = np.array(pts)
                b, a = np.polyfit(pts[:, 0], pts[:, 1], 1)
            else:
                a, b = float(np.median(yc[ok])) - float(np.max(hy)) * 0.5, 0.0
            wing_line = (a, b)
            # follow the upper side of the wing in the front view from the tip inwards (wings bend, engines hang below)
            hth = float(np.clip(0.06 * (wing.sum() / max(hs, 1.0)) * dx / dy, 0.8, float(np.max(hy)) * 0.3))
            zside = float(np.max(w)) * 1.15
            tr = []; prev = None; miss = 0
            for j in range(min(int(zc + hs * 0.92), nz - 1), int(zc + zside), -1):
                r = runs(F[j])
                if not r: continue
                guess = prev if prev is not None else a + b * (j - zc) + hth
                a1 = min((q[1] for q in r), key=lambda t: abs(t - guess))
                if prev is not None and abs(a1 - prev) > 3.0 + 0.5 * miss: miss += 1; continue
                prev = float(a1); miss = 0; tr.append((j - zc, prev))
            if len(tr) >= 8:
                tr = np.array(tr); keep_t = np.ones(len(tr), bool)
                for it in range(4):                                   # nacelles on the wing stand above it: leave them out
                    tfit = np.polyfit(tr[keep_t, 0], tr[keep_t, 1], 2)
                    res = tr[:, 1] - np.polyval(tfit, tr[:, 0])
                    nk = (res < 1.0) & (res > -2.5)
                    if nk.sum() < 8 or (nk == keep_t).all(): break
                    keep_t = nk
                wtop = lambda zo, tfit=tfit, zside=zside, hs=hs: float(np.polyval(tfit, min(max(abs(zo), zside), hs)))
            else:
                wtop = lambda zo, a=a, b=b, hth=hth: a + b * abs(zo) + hth
            wy = lambda zo, wtop=wtop, hth=hth: wtop(zo) - hth
            for kind, m in surfaces:
                zs = np.where(m.any(axis=0))[0]
                if kind == "tail":
                    # the tailplane: a run in the front view that is not the wing
                    cands = []
                    for j in zs:
                        for a0, a1 in runs(F[j]):
                            c = (a0 + a1) / 2.0
                            if abs(c - wy(j - zc)) > 2.5 and a1 - a0 <= 0.07 * ny and abs(j - zc) > float(np.max(w)) * 1.15:
                                cands.append(c)
                    ty = float(np.median(cands)) if len(cands) >= 3 else float(np.median(yc[:int(nx * 0.25)][ok[:int(nx * 0.25)]])) if ok[:int(nx * 0.25)].any() else a
                j_in = int(zs.min())
                surf_rec.append((kind, m, ty if kind == "tail" else None))
                cols = [(j, j) for j in zs] + [(jj, j_in) for jj in range(int(np.ceil(zc)), j_in)]
                for j, jsrc in cols:
                    colx = np.where(m[:, jsrc])[0]
                    x0, x1 = colx.min(), colx.max() + 1
                    chord = x1 - x0
                    th = float(np.clip((HINTS.get(name, {}).get("tc", 0.12) if kind == "wing" else 0.09) * chord * dx / dy, 1.5, max(1.6, float(np.max(hy)) * 0.9)))
                    yw = wy(j - zc) if kind == "wing" else ty
                    s = (np.arange(x0, x1) - x0 + 0.5) / max(chord, 1)
                    t = th * (0.42 + 2.32 * s * (1.0 - s))                # aerofoil: thickest in the middle
                    for jj in (j, int(round(2 * zc - j))):
                        if jj < 0 or jj >= nz: continue
                        for k, xx in enumerate(range(x0, x1)):
                            y0 = int(np.floor(yw - t[k] / 2.0)); y1 = int(np.ceil(yw + t[k] / 2.0))
                            y0 = max(y0, 0); y1 = min(max(y1, y0 + 1), ny)
                            seg = part[xx, y0:y1, jj]
                            seg[seg == 0] = 3
            # the wing root: blend the wing into the fuselage (inner columns were cut at 0.6 of the radius)

        # ------------------------------------------------------------ engines: what the front view shows besides
        Vf = (part > 0).any(axis=0).T                                  # [z, y]
        R = F & ~ndimage.binary_dilation(Vf, iterations=1)
        R = ndimage.binary_opening(R, structure=np.ones((2, 2), bool))
        R[:int(np.ceil(zc))] = False
        lab, n = ndimage.label(R)
        belly = float(np.min(yb[ok])) if ok.any() else 0.0
        for i in range(1, n + 1):
            m = lab == i
            area = int(m.sum())
            if area < max(10, 0.0012 * nz * ny): continue
            zz, yy = np.where(m)
            ez, ey = zz.mean(), yy.mean()
            rz = max((zz.max() - zz.min() + 1) / 2.0, 1.5); ry = max((yy.max() - yy.min() + 1) / 2.0, 1.5)
            if ry * dy > 0.09 or rz * dz > 0.09: continue               # too big to be an engine
            if yy.min() > Ht - 1.0 or (abs(ez - zc) < float(np.max(w)) * 0.9 and ey > float(np.median(yc[ok]))): continue   # the fin or the tailplane, not an engine
            if yy.max() < belly and abs(ez - zc) < rz + 0.05 / dz and ry * dy < 0.02: continue   # a wheel
            # along the fuselage: where the top view shows something at this span position
            band = T[:, max(int(ez - rz), 0):int(ez + rz) + 1].any(axis=1)
            if not band.any(): continue
            near_fus = abs(ez - zc) < float(np.max(w)) + rz * 1.6
            if near_fus:
                # engines on the rear fuselage: they are a separate bulge beside it in the top view
                found = None
                for a_c, m_c in comps[1:]:
                    if any(m_c is sm for _, sm in surfaces): continue
                    zs_c = np.where(m_c.any(axis=0))[0]
                    if zs_c.min() <= ez + rz and zs_c.max() >= ez - rz: found = m_c; break
                if found is None: continue
                bx = np.where(found.any(axis=1))[0]
                x0, x1 = bx.min(), bx.max() + 1
            elif wing_line is not None and ey > wy(ez - zc) + 1.0 and not np.any(T[:, int(round(ez))] & ~wing[:, int(round(ez))]):
                continue                                              # above the wing and not on it: part of the wing-body fairing
            else:
                x1 = np.where(band)[0].max() + 1
                x0 = x1 - int(1.9 * (2 * ry * dy) / dx)
            x0 = max(x0, 0)
            if x1 - x0 < 3: continue
            rec = dict(x0=x0, x1=x1, ey=ey + 0.5, ry=ry, ez=ez - zc, rz=rz, near=near_fus, top=float(yy.max() + 1), bot=float(yy.min()))
            if near_fus:
                zs_c = np.where(found.any(axis=0))[0]
                rec["rz"] = (zs_c.max() - zs_c.min() + 1) / 2.0; rec["ez"] = (zs_c.max() + zs_c.min()) / 2.0 - zc
                sel = np.abs(zz - (rec["ez"] + zc)) <= rec["rz"]
                if sel.any(): rec["ey"] = float(yy[sel].mean()) + 0.5; rec["top"] = float(yy[sel].max() + 1)
            eng_rec.append(rec)
            for sgn in (1, -1):
                cz_e = zc + sgn * (ez - zc)
                xs_e = np.arange(x0, x1)
                s = (xs_e - x0 + 0.5) / (x1 - x0)
                f = np.clip(np.minimum(s / 0.18, (1 - s) / 0.1), 0.35, 1.0) ** 0.5       # rounded lip and tail
                e = (((Y[x0:x1] - ey) / (ry * f[:, None, None])) ** 2 + ((Z[x0:x1] - cz_e) / (rz * f[:, None, None])) ** 2) <= 1.0
                sub = part[x0:x1]
                sub[e & (sub == 0)] = 4
                # pylon up to the wing
                if wing_line is not None and not near_fus:
                    yw = wy(cz_e - zc)
                    if yw > ey + ry:
                        xa, xb = x0 + (x1 - x0) // 3, x1 - (x1 - x0) // 5
                        zi = int(round(cz_e))
                        seg = part[xa:xb, int(ey + ry * 0.6):int(yw) + 1, max(zi - 1, 0):zi + 2]
                        seg[seg == 0] = 4

    # ---------------------------------------------------------------- landing gear from the side view
    Vs = (part > 0).any(axis=2)                                        # [x, y]
    Rs = S & ~ndimage.binary_dilation(Vs, iterations=1)
    if heli:
        Rs &= ~ndimage.binary_dilation(~ndimage.binary_opening(S, structure=np.ones((1, 4), bool)) & S, iterations=1)   # not the rotor
    low = float(np.min(yb[ok])) + (float(np.max(hy)) * 0.6 if heli else 1.0)
    Rs[:, int(low):] = False
    Rs = ndimage.binary_opening(Rs, structure=np.ones((2, 2), bool))
    lab, n = ndimage.label(Rs)
    # track of the main gear: the widest thing low in the front view
    lowrows = F[:, :max(int(low * 0.6), 2)].any(axis=1)
    zg = (np.where(lowrows)[0].max() - zc) * 0.85 if lowrows.any() else float(np.max(w)) * 1.5
    zg = float(np.clip(zg, float(np.max(w)) * 0.5, float(np.max(w)) * (1.6 if heli else 3.0)))
    for i in range(1, n + 1):
        m = lab == i
        if m.sum() < 8: continue
        gx, gy = np.where(m)
        gear_rec.append(dict(gx=gx, gy=gy))
        nose = gx.mean() > nx * 0.62 or (heli and False)
        spots = [zc] if (nose and not heli) else [zc - zg, zc + zg]
        hz = 1.6
        for z0 in spots:
            gm = m[:, :, None] & (np.abs(Z - z0) <= hz)
            part[gm & (part == 0)] = 5
        # legs: join the wheel to the body above it
        xm = int(round(gx.mean())); ytop = int(gy.max())
        for z0 in spots:
            zi = int(round(z0))
            leg_top = int(yc[xm]) if abs(z0 - zc) < 1.0 else int(wy(z0 - zc)) if wing_line is not None else int(yb[xm]) + 1
            col = part[max(xm - 1, 0):xm + 1, ytop:max(leg_top, ytop) + 1, max(zi - 1, 0):zi + 1]
            col[col == 0] = 5

    if heli:
        # stabilisers on the tail boom: short, flat pieces seen in the top view
        Tres = T & ~ndimage.binary_dilation(Tb, iterations=1)
        Tres = ndimage.binary_opening(Tres, structure=np.ones((2, 2), bool))
        for xx, zz in zip(*np.where(Tres)):
            if hy[xx] > 0.4:
                y0 = int(yc[xx]); part[xx, max(y0 - 1, 0):y0 + 1, zz] = np.where(part[xx, max(y0 - 1, 0):y0 + 1, zz] == 0, 3, part[xx, max(y0 - 1, 0):y0 + 1, zz])

    if os.environ.get("AIRDBG"):
        pal = np.array([[0, 255, 0], [230, 230, 230], [40, 90, 220], [240, 160, 30], [220, 40, 40], [30, 30, 30]], np.uint8)
        side = np.zeros((nx, ny), np.uint8); top = np.zeros((nx, nz), np.uint8); front = np.zeros((nz, ny), np.uint8)
        for k in (1, 3, 2, 4, 5):
            mk = part == k
            side[mk.any(axis=2)] = k; top[mk.any(axis=1)] = k; front[mk.any(axis=0).T] = k
        im = Image.new("RGB", (nx * 2 + nz, max(ny, nz) + ny), (0, 255, 0))
        im.paste(Image.fromarray(pal[side].transpose(1, 0, 2)[::-1]), (0, 0))
        im.paste(Image.fromarray(pal[top].transpose(1, 0, 2)), (nx, 0))
        im.paste(Image.fromarray(pal[front].transpose(1, 0, 2)[::-1]), (nx * 2, 0))
        ref = Image.fromarray((np.dstack([S.T[::-1]] * 3) * 255).astype(np.uint8)); im.paste(ref, (0, max(ny, nz)))
        reff = Image.fromarray((np.dstack([F.T[::-1]] * 3) * 255).astype(np.uint8)); im.paste(reff, (nx * 2, max(ny, nz)))
        im.save("/tmp/airdbg_%s.png" % name)
    # ---- clean fuselage picture: the side view with the wing, engines and gear painted out
    img = np.asarray(Image.open(f"{src}/{name}_side.png").convert("RGBA")).copy()
    Hh, Wd = img.shape[:2]
    cover = ndimage.binary_dilation(np.isin(part, (3, 4, 5)).any(axis=2), iterations=3)       # [x, y]
    zone_cols = np.zeros(nx, bool); other_cols = np.zeros(nx, bool)
    def mark(arr, a0, a1, pad=3): arr[max(int(a0) - pad, 0):min(int(a1) + pad + 1, nx)] = True
    if heli:
        other_cols = ndimage.binary_dilation(cover.any(axis=1), iterations=4)
    else:
        wcx_ = nx * 0.45
        if wing is not None:
            wx = np.where(wing.any(axis=1))[0]; wcx_ = float(wx.mean()); mark(zone_cols, wx.min(), wx.max())
        for e in eng_rec: mark(other_cols if e["near"] else zone_cols, e["x0"], e["x1"])
        for q in gear_rec:
            if q["gy"].min() > 5.0: continue
            mark(zone_cols if abs(float(q["gx"].mean()) - wcx_) < 0.14 * nx else other_cols, q["gx"].min(), q["gx"].max(), 2)
        for kind, m, ty_ in surf_rec:
            if kind == "tail" and ty_ < Ht - 1.0:
                tx = np.where(m.any(axis=1))[0]; mark(other_cols, tx.min(), tx.max())
        other_cols &= ~zone_cols
        if HINTS.get(name, {}).get("vbox"): other_cols[:int(0.3 * nx)] = False     # the tail is painted out by hand
    xv_px = (np.arange(Wd) + 0.5) / Wd * nx - 0.5                    # voxel column of every picture column
    xi_px = np.clip(np.round(xv_px).astype(int), 0, nx - 1)
    topr = (1 - np.interp(xv_px, np.arange(nx), yt) / ny) * Hh        # the band of the body in picture rows
    botr = (1 - np.interp(xv_px, np.arange(nx), yb) / ny) * Hh
    okp = ok[xi_px]
    rows_v = np.clip(((1 - (np.arange(Hh) + 0.5) / Hh) * ny).astype(int), 0, ny - 1)
    cov_px = cover[xi_px][:, rows_v].T                                 # [row, column]
    lum = img[..., :3].astype(np.float32) @ np.array([0.3, 0.59, 0.11], np.float32)
    orig = img.copy()

    def column_from(x, sx):
        """The body paint of column sx brought to the height of the body at column x."""
        r0, r1 = int(np.ceil(topr[x])), int(np.floor(botr[x]))
        if r1 <= r0: return None, None
        r = np.arange(max(r0, 0), min(r1, Hh))
        rel = (r + 0.5 - topr[x]) / max(botr[x] - topr[x], 1e-3)
        rs = np.clip(np.round(topr[sx] + rel * (botr[sx] - topr[sx]) - 0.5).astype(int), 0, Hh - 1)
        return r, orig[rs, sx, :3]

    free_cols = ok & ~zone_cols & ~other_cols
    zr = runs(zone_cols)
    boxes = HINTS.get(name, {}).get("paint")
    if boxes:
        # the places the wing, nacelle and propeller hide are given by hand: (from, to along the body 0 tail..1 nose, from, to down the body 0 roof..1 belly, kind)
        NR = 96
        relk = (np.arange(NR) + 0.5) / NR
        lvl = lambda sx: np.clip(np.round(topr[sx] + relk * (botr[sx] - topr[sx]) - 0.5).astype(int), 0, Hh - 1)
        for bx0, bx1, rl0, rl1, kind in boxes:
            a_, b_ = int(bx0 * Wd), int(bx1 * Wd)
            cand_b = list(range(max(a_ - 45, 0), a_)) if "f" not in kind else []
            cand_f = list(range(b_, min(b_ + 45, Wd))) if "b" not in kind else []
            inbox = lambda sx, rl0=rl0, rl1=rl1: any(q[0] * Wd <= sx < q[1] * Wd and q[2] < rl1 and q[3] > rl0 for q in boxes)
            samp = [sx for sx in cand_b + cand_f if okp[sx] and not inbox(sx)]
            if not samp: continue
            plain = np.median(np.array([orig[lvl(sx), sx, :3] for sx in samp]).astype(np.float32), axis=0)
            k0, k1 = int(rl0 * NR), max(int(np.ceil(rl1 * NR)), int(rl0 * NR) + 1)
            if "u" in kind:                                           # one paint: stripes that only pass the free columns at this height are left out
                med = np.median(plain[k0:k1], axis=0)
                good = np.abs(plain - med).max(axis=1) <= 45
                gi = np.where(good)[0]
                if len(gi):
                    for k_ in range(NR):
                        if not good[k_]: plain[k_] = plain[gi[np.argmin(np.abs(gi - k_))]]
            for x in range(a_, b_):
                r0, r1 = int(np.ceil(topr[x])), int(np.floor(botr[x]))
                if r1 <= r0: continue
                r = np.arange(max(r0, 0), min(r1, Hh))
                rel = (r + 0.5 - topr[x]) / max(botr[x] - topr[x], 1e-3)
                selr = (rel >= rl0) & (rel <= rl1)
                img[r[selr], x, :3] = plain[np.clip((rel[selr] * NR).astype(int), 0, NR - 1)]; img[r[selr], x, 3] = 255
        # windows the wing hides: the rhythm of the visible ones is continued (from, to of the visible row; from, to of the hidden part; rows)
        for s0, s1, d0, d1, rl0, rl1 in HINTS.get(name, {}).get("win", []):
            a_, b_ = int(s0 * Wd), int(s1 * Wd)
            def band_rows(x):
                r = np.arange(max(int(np.ceil(topr[x])), 0), min(int(np.floor(botr[x])), Hh))
                rel = (r + 0.5 - topr[x]) / max(botr[x] - topr[x], 1e-3)
                return r[(rel >= rl0) & (rel <= rl1)]
            d = np.array([(lum[band_rows(x), x] < 110).sum() for x in range(a_, b_)], np.float32)
            d = d - d.mean()
            lo_, hi_ = max(int(0.42 / REAL_LEN[name] * Wd), 3), min(int(1.35 / REAL_LEN[name] * Wd) + 1, len(d) // 2)
            cs = np.array([float((d[:-lag] * d[lag:]).mean() / (d.var() + 1e-9)) for lag in range(lo_, hi_)])
            Pw = int(np.argmax(cs)) + lo_
            src_im = img.copy()
            for x in range(int(d0 * Wd), int(d1 * Wd)):
                sx_ = a_ + (x - a_) % Pw
                r = band_rows(x); rs_ = band_rows(sx_)
                n_ = min(len(r), len(rs_))
                if n_: img[r[:n_], x, :3] = src_im[rs_[:n_], sx_, :3]
        for bx0, bx1, rl0, rl1, kind in boxes: other_cols[int(bx0 * nx):int(np.ceil(bx1 * nx)) + 1] = False
        zr = []
    if zr:
        z0, z1 = zr[0][0], zr[-1][1]
        fr = runs(free_cols[xi_px] & okp)                              # free runs in picture columns
        zx0, zx1 = int(np.argmax(xi_px >= z0)), int(Wd - np.argmax(xi_px[::-1] < z1))
        fb = max([q for q in fr if q[1] <= zx0 + 2], key=lambda q: q[1], default=None)
        ff = min([q for q in fr if q[0] >= zx1 - 2], key=lambda q: q[0], default=None)
        P = 0; best = 0.0
        for q in (fb, ff):
            if q is None: continue
            d = np.array([(lum[int(np.ceil(topr[x])):int(botr[x]), x] < 95).sum() for x in range(q[0], q[1])], np.float32)
            if len(d) < 24 or d.std() < 0.05: continue
            d = d - d.mean()
            lo_, hi_ = max(int(0.42 / REAL_LEN[name] * Wd), 3), min(int(1.35 / REAL_LEN[name] * Wd) + 1, len(d) // 3)
            if hi_ <= lo_ + 1: continue
            cs = np.array([float((d[:-lag] * d[lag:]).mean() / (d.var() + 1e-9)) for lag in range(lo_, hi_)])
            i_p = int(np.argmax(cs))
            if cs[i_p] > best: best, P = float(cs[i_p]), i_p + lo_
        if best < 0.45: P = 0
        if fb is not None and fb[1] - fb[0] < 4: fb = None
        if ff is not None and ff[1] - ff[0] < 4: ff = None
        if fb is not None or ff is not None:
            # the plain paint at every height of the body: the middle colour of the free tube on both sides
            NR = 96
            relk = (np.arange(NR) + 0.5) / NR
            lvl = lambda sx: np.clip(np.round(topr[sx] + relk * (botr[sx] - topr[sx]) - 0.5).astype(int), 0, Hh - 1)
            samp_b = list(range(max(fb[0], fb[1] - 70), fb[1])) if fb is not None else []
            samp_f = list(range(ff[0], min(ff[1], ff[0] + 70))) if ff is not None else []
            colsamp = np.array([orig[lvl(sx), sx, :3] for sx in samp_b + samp_f]).astype(np.float32)        # [n, NR, 3]
            plain_b = np.median(colsamp[:len(samp_b)] if samp_b else colsamp, axis=0)
            plain_f = np.median(colsamp[len(samp_b):] if samp_f else colsamp, axis=0)
            own_b, own_f = plain_b.copy(), plain_f.copy()
            own_of = lambda sx: own_b if (fb is not None and sx < fb[1]) else own_f
            feat = np.concatenate([np.abs(colsamp[:len(samp_b)] - own_b).max(axis=2), np.abs(colsamp[len(samp_b):] - own_f).max(axis=2)]) > 40    # [n, NR]
            body_c = np.median(np.concatenate([plain_b, plain_f]), axis=0)
            for k_ in range(NR):                                       # a livery that ends at the zone is not continued through it
                if np.abs(plain_b[k_] - plain_f[k_]).max() > 40:
                    if np.abs(plain_b[k_] - body_c).sum() > np.abs(plain_f[k_] - body_c).sum(): plain_b[k_] = plain_f[k_]
                    else: plain_f[k_] = plain_b[k_]
            band = ndimage.binary_dilation((feat.mean(axis=0) > 0.1) & (feat.mean(axis=0) < 0.7), iterations=2)
            print("   paint: zone", (zx0, zx1), "free", fb, ff, "window step", P, round(best, 2))
            # one typical step of the window rhythm
            strip = None
            if P and band.any():
                cands = []
                for q, back in ((fb, True), (ff, False)):
                    if q is None: continue
                    for k in range((q[1] - q[0]) // P):
                        a_ = q[1] - (k + 1) * P if back else q[0] + k * P
                        cnt = sum(int((np.abs(orig[lvl(sx), sx, :3].astype(np.float32) - own_of(sx)).max(axis=1) > 40)[band].sum()) for sx in range(a_, a_ + P))
                        cands.append((cnt, k, a_))
                if cands:
                    top_c = max(c[0] for c in cands)
                    cands = [c for c in cands if c[0] >= 0.4 * top_c] if top_c > 0 else cands   # steps that hold a window
                    medc = float(np.median([c[0] for c in cands]))
                    strip = min(cands, key=lambda c: (abs(c[0] - medc), c[1]))[2]
            pred = orig.copy(); have = np.zeros((Hh, Wd), bool)
            for x in range(zx0, zx1):
                r0, r1 = int(np.ceil(topr[x])), int(np.floor(botr[x]))
                if r1 <= r0: continue
                r = np.arange(max(r0, 0), min(r1, Hh))
                rel = (r + 0.5 - topr[x]) / max(botr[x] - topr[x], 1e-3)
                k = np.clip((rel * NR).astype(int), 0, NR - 1)
                t_ = (x - zx0) / max(zx1 - zx0 - 1, 1)
                colv = plain_b[k] * (1.0 - t_) + plain_f[k] * t_
                if strip is not None:
                    sx_ = strip + (x - strip) % P
                    rs = np.clip(np.round(topr[sx_] + rel * (botr[sx_] - topr[sx_]) - 0.5).astype(int), 0, Hh - 1)
                    sv = orig[rs, sx_, :3].astype(np.float32)
                    colv = np.where((band[k] & (np.abs(sv - own_of(sx_)[k]).max(axis=1) > 25))[:, None], sv, colv)
                pred[r, x, :3] = colv; have[r, x] = True
            # what to replace: what the wing, engines and gear hide, down to the belly (up to the roof under a high wing),
            # and what joins it and does not look like the body paint
            high = wy is not None and wy(0.0) > float(np.median(yc[ok])) + 0.2 * float(np.max(hy))
            near_body = np.abs(Z - zc) < 2.2 * float(np.max(w))
            cov_in = ndimage.binary_dilation(((part == 3) & near_body | (part == 4) | (part == 5)).any(axis=2), iterations=2)
            seed = cov_in[xi_px][:, rows_v].T & have
            seed = (np.maximum.accumulate(seed, axis=0) if not high else np.maximum.accumulate(seed[::-1], axis=0)[::-1]) & have
            differs = (np.abs(orig[..., :3].astype(np.int16) - pred[..., :3].astype(np.int16)).max(axis=2) > 32) & have
            if strip is not None and HINTS.get(name, {}).get("tube", True):
                rep_m = have                                          # windows are continued: the whole tube of the zone is painted anew
            else:
                rep_m = ndimage.binary_dilation(seed, mask=seed | differs, iterations=7)
                rep_m = ndimage.binary_opening(ndimage.binary_closing(rep_m, structure=np.ones((5, 5), bool)), structure=np.ones((3, 3), bool))
                rep_m = ndimage.binary_dilation(rep_m, iterations=1) & have
            img[rep_m, :3] = pred[rep_m, :3]; img[rep_m, 3] = 255
    # elsewhere (tail, nose gear, engines on the rear fuselage): the plain paint of the nearest free cross-sections
    free = np.where(free_cols)[0]
    if len(free):
        for x in np.where(other_cols[xi_px] & okp)[0]:
            xv = xi_px[x]
            # free cross-sections of about the same height carry the same paint: prefer those
            hgt = lambda c: float(yt[c] - yb[c])
            cand = free[np.argsort(np.abs(free - xv))]
            same = cand[np.abs(np.array([hgt(c) for c in cand]) - hgt(xv)) < 0.12 * max(hgt(xv), 1.0)]
            near_f = (same if len(same) >= 5 else cand)[:9]
            rr0 = np.where(cov_px[:, x])[0]
            if not len(rr0): continue
            cols = []; r = None
            for xcv in near_f:
                r, cv = column_from(x, int(np.clip(round((xcv + 0.5) / nx * Wd), 0, Wd - 1)))
                if r is None: break
                cols.append(cv)
            if r is None or not cols: continue
            med = np.median(np.array(cols), axis=0)
            selr = cov_px[r, x]
            img[r[selr], x, :3] = med[selr]; img[r[selr], x, 3] = 255
    vb_ = HINTS.get(name, {}).get("vbox", [])
    Image.fromarray(pad_edges(vfill(img, vb_)), "RGBA").save(f"{dst}/{name}_rear.png")
    for view in ("side", "top"):
        pic = np.asarray(Image.open(f"{src}/{name}_{view}.png").convert("RGBA"))
        if view == "side": pic = vfill(pic, vb_)
        Image.fromarray(pad_edges(pic), "RGBA").save(f"{dst}/{name}_{view}.png")
    if not heli:
        return emit_plane(locals())
    if name in HELI:
        return emit_heli(locals())
    # ---------------------------------------------------------------- surface
    V = np.pad((part > 0).astype(np.float32), 2)
    V = ndimage.gaussian_filter(V, 0.75)
    verts, faces, _, _ = measure.marching_cubes(V, 0.5)
    verts -= 2.0
    if len(faces) > target:
        verts, faces = fast_simplification.simplify(verts.astype(np.float32), faces.astype(np.int32), target_count=target)
    verts = np.asarray(verts, np.float32); faces = np.asarray(faces, np.int32)
    for it in range(2):
        acc = np.zeros_like(verts); cnt = np.zeros(len(verts), np.float32)
        for k in range(3):
            for j in (1, 2):
                np.add.at(acc, faces[:, k], verts[faces[:, (k + j) % 3]]); np.add.at(cnt, faces[:, k], 1.0)
        verts = verts * 0.55 + (acc / np.maximum(cnt, 1.0)[:, None]) * 0.45
    v0, v1, v2 = verts[faces[:, 0]], verts[faces[:, 1]], verts[faces[:, 2]]
    fn = np.cross(v1 - v0, v2 - v0)
    if ((v0 - verts.mean(axis=0)) * fn).sum() < 0:
        faces = faces[:, ::-1]; fn = -fn
    scale = np.array([dx, dy, dz], np.float32)
    fnr = fn / scale
    fnr /= np.maximum(np.linalg.norm(fnr, axis=1, keepdims=True), 1e-9)
    vn = np.zeros_like(verts)
    for k in range(3): np.add.at(vn, faces[:, k], fnr)
    vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)
    # which part does a face belong to: the nearest filled voxel
    idx = ndimage.distance_transform_edt(part == 0, return_distances=False, return_indices=True)
    cen = np.clip(np.round(verts[faces].mean(axis=1)).astype(int), 0, [nx - 1, ny - 1, nz - 1])
    pid = part[idx[0][cen[:, 0], cen[:, 1], cen[:, 2]], idx[1][cen[:, 0], cen[:, 1], cen[:, 2]], idx[2][cen[:, 0], cen[:, 1], cen[:, 2]]]
    tex = np.zeros(len(faces), np.int32)
    tex[pid == 3] = 1                                              # wings and tailplane: the top view, above and below
    tex[pid == 1] = 3                                              # fuselage: the side view with wings, engines and gear painted out
    tex[(pid == 1) & (fnr[:, 1] > 0.8)] = 1                        # the back of the fuselage as seen from above
    tex[pid == 5] = 4                                              # gear: dark
    if not heli:
        # engines: plain light metal with a dark intake and nozzle (the side picture rarely lines up with every engine)
        tex[pid == 4] = 5
        tex[(pid == 4) & (np.abs(fnr[:, 0]) > 0.75)] = 4
        # steep faces at the wing root: the fuselage paint, not the stretched top view
        cz_f = np.abs(verts[faces].mean(axis=1)[:, 2] - zc)
        root = (pid == 3) & (np.abs(fnr[:, 1]) < 0.4) & (cz_f < float(np.max(w)) * 1.9)
        tex[root] = 3
    pos = np.stack([verts[:, 0] * dx - 0.5, verts[:, 1] * dy, (verts[:, 2] / nz - 0.5) * wl], axis=1).astype(np.float32)
    out = [struct.pack("<i", 0)]; ns = 0
    for t in (0, 1, 3, 4, 5):
        fsel = faces[tex == t]
        if len(fsel) == 0: continue
        used, inv = np.unique(fsel.reshape(-1), return_inverse=True)
        g = verts[used]
        if t == 1: uv = np.stack([g[:, 0] / nx, g[:, 2] / nz], axis=1)
        else: uv = np.stack([g[:, 0] / nx, 1.0 - g[:, 1] / ny], axis=1)
        uv = np.clip(uv, 0.004, 0.996).astype(np.float32)
        out.append(struct.pack("<iii", t, len(used), len(inv)))
        out.append(pos[used].astype("<f4").tobytes()); out.append(vn[used].astype("<f4").tobytes()); out.append(uv.astype("<f4").tobytes())
        out.append(inv.astype("<i4").tobytes()); ns += 1
    out[0] = struct.pack("<i", ns)
    open(f"{dst}/{name}.vmesh", "wb").write(b"".join(out))
    counts = {int(k): int((part == k).sum()) for k in range(1, 6)}
    return len(faces), counts


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    meta = json.load(open(f"{src}/meta.json"))
    only = sys.argv[3:]
    for name in sorted(meta):
        if not name.startswith(("let_", "vrt_")): continue
        if only and name not in only: continue
        n, counts = build(src, name, meta[name], dst, 16000)
        print(name, n, "tris", counts)
    json.dump(meta, open(f"{dst}/meta.json", "w"), indent=1)
