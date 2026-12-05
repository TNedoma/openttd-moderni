"""Prepare load-state sheets so that they match the colours of the fully loaded original."""
import sys, numpy as np, colorsys
from PIL import Image
from scipy import ndimage

def hsv(a):
    r, g, b = [a[..., i].astype(np.float32) / 255 for i in range(3)]
    mx = np.maximum(np.maximum(r, g), b); mn = np.minimum(np.minimum(r, g), b)
    v = mx; s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    d = np.maximum(mx - mn, 1e-6)
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60
    return h, s, v

def green(a):
    r, g, b = [a[..., i].astype(np.float32) for i in range(3)]
    return (g > 110) & (g > r * 1.35) & (g > b * 1.35)

def reds(a):
    h, s, v = hsv(a)
    return ((h < 22) | (h > 338)) & (s > 0.38) & (v > 0.18) & ~green(a)

def greys(a):
    h, s, v = hsv(a)
    return (s < 0.16) & (v > 0.3) & (v < 0.75) & ~green(a)

def to_grey(src, ref, dst):
    """Body painted red in the variant, grey in the original: make it the original's grey."""
    a = np.asarray(Image.open(src).convert("RGB")).copy(); o = np.asarray(Image.open(ref).convert("RGB"))
    m = reds(a)
    tgt = np.median(o[greys(o)], axis=0)
    lum = a[m].astype(np.float32) @ np.array([0.3, 0.59, 0.11], np.float32)
    lum = lum / max(np.median(lum), 1.0)
    a[m] = np.clip(lum[:, None] * tgt[None, :], 0, 255).astype(np.uint8)
    Image.fromarray(a).save(dst)

def match_reds(src, ref, dst):
    a = np.asarray(Image.open(src).convert("RGB")).copy(); o = np.asarray(Image.open(ref).convert("RGB"))
    m = reds(a); mo = reds(o)
    if m.sum() < 500 or mo.sum() < 500:
        Image.fromarray(a).save(dst); return
    ratio = np.median(o[mo], axis=0) / np.maximum(np.median(a[m], axis=0), 1.0)
    a[m] = np.clip(a[m].astype(np.float32) * ratio[None, :], 0, 255).astype(np.uint8)
    Image.fromarray(a).save(dst)

def empty_barge(ref, dst):
    """The barge without coal: an empty steel hold in the top view, no heap in the side view."""
    a = np.asarray(Image.open(ref).convert("RGB")).copy()
    H, W = a.shape[:2]
    h, s, v = hsv(a)
    dark = (v < 0.2) & ~green(a)
    # top view: lower half, left 70 %: the big dark blob is the coal
    reg = np.zeros_like(dark); reg[H // 2:, :int(W * 0.72)] = True
    coalish = (v < 0.42) & (s < 0.3) & ~green(a) & reg
    lab, n = ndimage.label(ndimage.binary_opening(ndimage.binary_closing(coalish, iterations=5), iterations=6))
    if n:
        sizes = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
        coal = ndimage.binary_dilation(lab == (int(np.argmax(sizes)) + 1), iterations=3)
        ys, xs = np.where(coal)
        yy, xx = np.mgrid[0:H, 0:W]
        edge = np.minimum(np.minimum(xx - xs.min(), xs.max() - xx), np.minimum(yy - ys.min(), ys.max() - yy)).clip(0, 40) / 40.0
        rng = np.random.default_rng(3)
        base = 74 + 26 * edge + rng.normal(0, 3, (H, W))
        ribs = ((xx - xs.min()) % 46 < 3) * -14
        floor = np.dstack([base + ribs, base * 0.97 + ribs, base * 0.93 + ribs]).clip(0, 255).astype(np.uint8)
        a[coal] = floor[coal]
    # side view: upper half: dark pixels above the straight top edge of the hull are the heap
    up = dark[:H // 2]
    widths = up.sum(axis=1)
    full = widths.max()
    rows = np.where(widths > full * 0.8)[0]
    if len(rows):
        gun = rows.min()
        heap = np.zeros_like(dark)
        heap[:gun, int(W * 0.2):int(W * 0.9)] = up[:gun, int(W * 0.2):int(W * 0.9)]
        heap = ndimage.binary_dilation(heap, iterations=2); heap[gun:] = False
        a[heap] = (0, 255, 0)
    Image.fromarray(a).save(dst)

if __name__ == "__main__":
    S = "/tmp/sheets_in/"; N = "/tmp/nak_in/"; D = sys.argv[1] + "/"
    to_grey(N + "vuz_vysypny_uhli_prazdny.png", S + "vuz_vysypny_uhli.png", D + "vuz_vysypny_uhli_prazdny.png")
    to_grey(N + "vuz_vysypny_uhli_pul.png", S + "vuz_vysypny_uhli.png", D + "vuz_vysypny_uhli_pul.png")
    match_reds(N + "vuz_klanicovy_prazdny.png", S + "vuz_klanicovy.png", D + "vuz_klanicovy_prazdny.png")
    match_reds(N + "vuz_klanicovy_pul.png", S + "vuz_klanicovy.png", D + "vuz_klanicovy_pul.png")
    for f in ["nakl_1900_povoz_prazdny.png", "nakl_1935_prazdny.png"]:
        Image.open(N + f).convert("RGB").save(D + f)
    empty_barge(S + "lod_clun.png", D + "lod_clun_prazdny.png")
