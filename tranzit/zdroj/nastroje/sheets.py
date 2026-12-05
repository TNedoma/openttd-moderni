"""Cut vehicle view sheets (green background) into side / top / front / rear textures with alpha.

usage: python3 -I sheets.py <dir with sheets> <output dir>
Writes <name>_side.png, _top.png, _front.png, _rear.png (when present) and meta.json with the
proportions the game needs: height/length, width/length, roof height as a fraction of the height.
"""
import sys, os, json, glob
import numpy as np
from PIL import Image
from scipy import ndimage


def key(im):
    a = np.asarray(im.convert("RGB")).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    green = (g > 110) & (g > r * 1.35) & (g > b * 1.35)
    alpha = np.where(green, 0, 255).astype(np.uint8)
    # despill: pull green down to the larger of red and blue on the fringe
    lim = np.maximum(r, b)
    spill = (g > lim) & ~green
    g2 = np.where(spill, lim * 0.6 + g * 0.4, g)
    out = np.dstack([r, g2, b]).clip(0, 255).astype(np.uint8)
    # soften the edge by one pixel
    er = ndimage.binary_erosion(alpha > 0, iterations=1)
    alpha = np.where(er, 255, (alpha > 0) * 120).astype(np.uint8)
    # thin separator lines between the regions are not part of any view: keep only pixels near solid shapes
    solid = ndimage.binary_opening(alpha > 0, structure=np.ones((7, 7), bool))
    keep = ndimage.binary_dilation(solid, iterations=8)
    alpha = np.where(keep, alpha, 0).astype(np.uint8)
    return out, alpha


def components(alpha, merge=14, min_area=2500):
    m = ndimage.binary_dilation(alpha > 0, iterations=merge)
    lab, n = ndimage.label(m)
    boxes = []
    for sl in ndimage.find_objects(lab):
        if sl is None:
            continue
        y0, y1, x0, x1 = sl[0].start, sl[0].stop, sl[1].start, sl[1].stop
        sub = alpha[y0:y1, x0:x1] > 0
        if sub.sum() < min_area:
            continue
        ys, xs = np.where(sub)
        boxes.append((x0 + xs.min(), y0 + ys.min(), x0 + xs.max() + 1, y0 + ys.max() + 1))
    return boxes


def classify(name, boxes, W, H):
    """Returns dict view -> box."""
    out = {}
    cx = lambda b: (b[0] + b[2]) / 2
    cy = lambda b: (b[1] + b[3]) / 2
    area = lambda b: (b[2] - b[0]) * (b[3] - b[1])
    if name.startswith(("let_", "vrt_")):
        right = [b for b in boxes if cx(b) > W * 0.5]
        left = [b for b in boxes if cx(b) <= W * 0.5]
        if right:
            out["top_up"] = max(right, key=area)
        up = [b for b in left if cy(b) < H * 0.5]
        lo = [b for b in left if cy(b) >= H * 0.5]
        if up:
            out["side"] = max(up, key=area)
        if lo:
            out["front"] = max(lo, key=area)
        return out
    up = [b for b in boxes if cy(b) < H * 0.5]
    lo = sorted([b for b in boxes if cy(b) >= H * 0.5], key=cx)
    if up:
        out["side"] = max(up, key=area)
        others = [b for b in up if b is not out["side"] and area(b) > 0.03 * area(out["side"])]
        if others:
            out["front"] = max(others, key=area)      # cars: the front view sits beside the side view
    if lo:
        out["top"] = max(lo, key=lambda b: b[2] - b[0])
        rest = sorted([b for b in lo if b is not out["top"]], key=cx)
        if "front" in out:
            if rest:
                out["rear"] = rest[-1]
        else:
            if rest:
                out["front"] = rest[0]
            if len(rest) > 1:
                out["rear"] = rest[1]
    return out


def save(rgb, alpha, box, path, max_w=640, rot=0, glass=False):
    x0, y0, x1, y1 = box
    c = rgb[y0:y1, x0:x1].copy(); a = alpha[y0:y1, x0:x1].copy()
    if glass:
        # windows were painted in the key colour: every hole enclosed by the body becomes dark glass
        holes = ndimage.binary_fill_holes(a > 0) & (a == 0)
        c[holes] = (38, 48, 58); a[holes] = 255
    im = Image.fromarray(np.dstack([c, a]), "RGBA")
    if rot:
        im = im.rotate(rot, expand=True)
    if im.width > max_w:
        im = im.resize((max_w, max(1, round(im.height * max_w / im.width))), Image.LANCZOS)
    im.save(path)
    return im.size


def roof_fraction(alpha, box):
    """Height of the roof line above the bottom, as a fraction of the view height (skips aerials)."""
    x0, y0, x1, y1 = box
    sub = alpha[y0:y1, x0:x1] > 0
    widths = sub.sum(axis=1)
    full = widths.max()
    for i, wd in enumerate(widths):
        if wd > full * 0.6:
            return 1.0 - i / sub.shape[0]
    return 1.0


def main(src, dst):
    os.makedirs(dst, exist_ok=True)
    meta = {}
    for f in sorted(glob.glob(os.path.join(src, "*.png"))):
        name = os.path.splitext(os.path.basename(f))[0]
        im = Image.open(f)
        rgb, alpha = key(im)
        H, W = alpha.shape
        boxes = components(alpha)
        views = classify(name, boxes, W, H)
        if "side" not in views:
            print("SKIP", name, "no side view found", len(boxes))
            continue
        m = {}
        sb = views["side"]
        sw, sh = sb[2] - sb[0], sb[3] - sb[1]
        save(rgb, alpha, sb, os.path.join(dst, name + "_side.png"), glass=True)
        m["h_per_len"] = sh / sw
        m["roof"] = roof_fraction(alpha, sb)
        if "top" in views:
            tb = views["top"]
            save(rgb, alpha, tb, os.path.join(dst, name + "_top.png"))
            m["w_per_len"] = (tb[3] - tb[1]) / (tb[2] - tb[0])
            m["top"] = True
        if "top_up" in views:
            tb = views["top_up"]
            # nose up -> nose right
            save(rgb, alpha, tb, os.path.join(dst, name + "_top.png"), rot=-90)
            m["w_per_len"] = (tb[2] - tb[0]) / (tb[3] - tb[1])
            m["top"] = True
        for v in ("front", "rear"):
            if v in views:
                b = views[v]
                save(rgb, alpha, b, os.path.join(dst, name + "_%s.png" % v), max_w=256, glass=True)
                m[v] = True
                m[v + "_w_per_h"] = (b[2] - b[0]) / (b[3] - b[1])
        meta[name] = m
        print("OK  ", name, sorted(views.keys()), "h/len %.3f" % m["h_per_len"], "w/len %.3f" % m.get("w_per_len", 0), "roof %.2f" % m["roof"])
    json.dump(meta, open(os.path.join(dst, "meta.json"), "w"), indent=1)
    print(len(meta), "vehicles")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
