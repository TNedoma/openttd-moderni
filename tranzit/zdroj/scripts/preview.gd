class_name Preview
extends RefCounted
## Half-transparent preview of what is about to be built: track, road, station, depot, stop, signal.

const A := 0.8
var im: ImmediateMesh
var w: World
var bad := false

func _init(mesh: ImmediateMesh, world: World, invalid: bool) -> void:
	im = mesh; w = world; bad = invalid
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, Mats.get_mat("ghost_prev"))

func finish() -> void:
	im.surface_end()

func _c(c: Color) -> Color:
	if bad: c = c.lerp(Color(0.95, 0.12, 0.08), 0.75)
	c.a = A
	return c

func _h(x: float, z: float) -> float:
	return maxf(w.height_at(x, z), World.SEA)

func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.y < 0.0: n = -n
	im.surface_set_color(_c(col)); im.surface_set_normal(n)
	for v in [a, b, c]:
		im.surface_add_vertex(v)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	tri(a, b, c, col); tri(a, c, d, col)

## Oriented box: centre at ground point p (y is the bottom), size along fwd/up/right.
func box(p: Vector3, fwd: Vector3, length: float, width: float, height: float, col: Color) -> void:
	var f := fwd.normalized() * length * 0.5
	var r := Vector3(-fwd.z, 0, fwd.x).normalized() * width * 0.5
	var up := Vector3(0, height, 0)
	var c := [p - f - r, p + f - r, p + f + r, p - f + r]
	quad(c[0] + up, c[1] + up, c[2] + up, c[3] + up, col)
	var side := col.darkened(0.2)
	for i in 4:
		var a: Vector3 = c[i]; var b: Vector3 = c[(i + 1) % 4]
		quad(a, b, b + up, a + up, side)

## Centre line of a tile path, sampled every `step` metres: [point, direction] pairs.
func _samples(path: Array, step: float) -> Array:
	var out: Array = []
	if path.is_empty(): return out
	var TS := World.TS
	var pts: Array = []
	for t in path:
		pts.append(Vector3((t.x + 0.5) * TS, 0, (t.y + 0.5) * TS))
	if pts.size() == 1:
		pts = [pts[0] - Vector3(TS * 0.5, 0, 0), pts[0] + Vector3(TS * 0.5, 0, 0)]
	else:
		var d0: Vector3 = (pts[1] - pts[0]).normalized(); var d1: Vector3 = (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized()
		pts[0] -= d0 * TS * 0.5 * (1.0 if absf(d0.x) < 0.1 or absf(d0.z) < 0.1 else 1.41)
		pts[pts.size() - 1] += d1 * TS * 0.5 * (1.0 if absf(d1.x) < 0.1 or absf(d1.z) < 0.1 else 1.41)
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]; var b: Vector3 = pts[i + 1]
		var L := a.distance_to(b)
		var n := maxi(1, int(L / step))
		for k in n:
			var p := a.lerp(b, float(k) / n)
			out.append([p, (b - a).normalized()])
	out.append([pts[pts.size() - 1], (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized()])
	return out

func _strip(sm: Array, half: float, off: float, lift: float, col: Color) -> void:
	for i in sm.size() - 1:
		var p0: Vector3 = sm[i][0]; var p1: Vector3 = sm[i + 1][0]
		var r0: Vector3 = Vector3(-sm[i][1].z, 0, sm[i][1].x); var r1: Vector3 = Vector3(-sm[i + 1][1].z, 0, sm[i + 1][1].x)
		var a := p0 + r0 * (off - half); var b := p0 + r0 * (off + half)
		var c := p1 + r1 * (off + half); var d := p1 + r1 * (off - half)
		a.y = _h(a.x, a.z) + lift; b.y = _h(b.x, b.z) + lift; c.y = _h(c.x, c.z) + lift; d.y = _h(d.x, d.z) + lift
		quad(a, b, c, d, col)

## Light footprint under the preview so it stands out like the tile highlight in OpenTTD.
func footprint(path: Array) -> void:
	if path.is_empty(): return
	var TS := World.TS
	for t in path:
		var x0: float = t.x * TS + 0.3; var z0: float = t.y * TS + 0.3; var x1 := x0 + TS - 0.6; var z1 := z0 + TS - 0.6
		var q := [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
		for k in 4: q[k].y = _h(q[k].x, q[k].z) + 0.05
		im.surface_set_color(Color(1, 0.35, 0.3, 0.3) if bad else Color(0.75, 0.95, 1.0, 0.3))
		im.surface_set_normal(Vector3.UP)
		for v in [q[0], q[1], q[2], q[0], q[2], q[3]]: im.surface_add_vertex(v)

func rail(path: Array) -> void:
	footprint(path)
	var sm := _samples(path, 1.0)
	_strip(sm, 1.7, 0.0, 0.12, Color(0.7, 0.68, 0.62))
	for i in sm.size():
		if i % 2 == 0:
			var p: Vector3 = sm[i][0]; p.y = _h(p.x, p.z) + 0.16
			var r := Vector3(-sm[i][1].z, 0, sm[i][1].x)
			box(p, r, 2.6, 0.28, 0.14, Color(0.62, 0.42, 0.25))
	for side in [-0.72, 0.72]:
		_strip(sm, 0.11, side, 0.36, Color(0.95, 0.97, 1.0))

func road(path: Array) -> void:
	footprint(path)
	var sm := _samples(path, 1.0)
	_strip(sm, 3.4, 0.0, 0.1, Color(0.3, 0.31, 0.33))
	var dash := []
	for i in sm.size():
		if (i / 2) % 2 == 0: dash.append(sm[i])
		elif dash.size() > 1:
			_strip(dash, 0.1, 0.0, 0.14, Color(0.95, 0.95, 0.9)); dash = []
		else: dash = []

func station(path: Array) -> void:
	rail(path)
	var sm := _samples(path, 2.0)
	for side in [-3.2, 3.2]:
		for i in sm.size() - 1:
			var p: Vector3 = sm[i][0]
			var r := Vector3(-sm[i][1].z, 0, sm[i][1].x)
			var q: Vector3 = p + r * side; q.y = _h(q.x, q.z)
			box(q, sm[i][1], 2.05, 2.4, 0.9, Color(0.78, 0.76, 0.72))
	var mid: Array = sm[sm.size() / 2]
	var mp: Vector3 = mid[0]; var rr := Vector3(-mid[1].z, 0, mid[1].x)
	var roof: Vector3 = mp + rr * 3.2; roof.y = _h(roof.x, roof.z) + 3.4
	box(roof, mid[1], minf(path.size() * World.TS, 24.0), 2.8, 0.25, Color(0.35, 0.45, 0.6))

func tile_box(t: Vector2i, height: float, col: Color, size := 8.0) -> void:
	var c := w.center(t.x, t.y)
	c.y = _h(c.x, c.z)
	box(c, Vector3(1, 0, 0), size, size, height, col)

func stop(t: Vector2i) -> void:
	var c := w.center(t.x, t.y); c.y = _h(c.x, c.z)
	var m := w.road[w.idx(t.x, t.y)]
	var fwd := Vector3(0, 0, 1) if (m & (World.DIR_N | World.DIR_S)) else Vector3(1, 0, 0)
	var r := Vector3(-fwd.z, 0, fwd.x)
	var q: Vector3 = c + r * 4.2; q.y = _h(q.x, q.z)
	box(q, fwd, 4.5, 1.6, 2.6, Color(0.25, 0.55, 0.95))
	var sign: Vector3 = c + r * 4.4 + fwd * 3.0; sign.y = _h(sign.x, sign.z)
	box(sign, fwd, 0.2, 0.2, 3.0, Color(0.9, 0.85, 0.3))

func depot(t: Vector2i) -> void:
	tile_box(t, 5.5, Color(0.65, 0.42, 0.3), 8.5)

func rail_depot(t: Vector2i) -> void:
	tile_box(t, 7.0, Color(0.6, 0.3, 0.25), 9.5)

func sig(t: Vector2i, ty: int, k := -1) -> void:
	var ax := w.straight_axis(t)
	var c := w.center(t.x, t.y); c.y = _h(c.x, c.z)
	var d: Vector2i = World.DIRS8[k if k >= 0 and ax.has(k) else (ax[0] if not ax.is_empty() else 1)]
	var fwd := Vector3(d.x, 0, d.y).normalized()
	for sg in [1.0]:
		var f: Vector3 = fwd * sg
		var r := Vector3(-f.z, 0, f.x)
		var q: Vector3 = c + r * 2.6 + f * 2.0; q.y = _h(q.x, q.z)
		box(q, f, 0.22, 0.22, 4.2, Color(0.2, 0.2, 0.22))
		box(q + Vector3(0, 3.8, 0), f, 0.35, 0.5, 1.1, Color(0.9, 0.2, 0.15) if ty == World.SIG_BLOCK else Color(0.95, 0.95, 0.9))

func demolish(t: Vector2i) -> void:
	var old := bad
	bad = true
	tile_box(t, 1.2, Color(0.9, 0.2, 0.1), 9.6)
	bad = old

func corner(c: Vector2i, up: bool) -> void:
	var p := Vector3(c.x * World.TS, 0, c.y * World.TS)
	p.y = _h(p.x, p.z)
	box(p, Vector3(1, 0, 0), 1.4, 1.4, 1.6, Color(0.2, 0.85, 0.4) if up else Color(0.95, 0.55, 0.15))
	box(p + Vector3(0, 1.6 if up else -0.2, 0), Vector3(1, 0, 0), 0.6, 0.6, 2.4 if up else 0.2, Color(1, 1, 1))

func tree(t: Vector2i) -> void:
	var c := w.center(t.x, t.y)
	for k in 3:
		var p := c + Vector3(-2.5 + k * 2.5, 0, -2.0 + (k % 2) * 4.0)
		p.y = _h(p.x, p.z)
		box(p, Vector3(1, 0, 0), 0.5, 0.5, 2.0, Color(0.5, 0.35, 0.2))
		box(p + Vector3(0, 2.0, 0), Vector3(1, 0, 0), 2.6, 2.6, 4.0, Color(0.25, 0.65, 0.3))

## Bridge deck or tunnel line between the two ends.
func span(l: Dictionary) -> void:
	var d: Vector2i = World.DIRS8[l.k]
	var f := Vector3(d.x, 0, d.y)
	var ca := w.center(l.a.x, l.a.y); var cb := w.center(l.b.x, l.b.y)
	footprint([l.a, l.b])
	if l.kind == "tunnel":
		for e in [[ca + f * World.TS * 0.5, float(l.ha)], [cb - f * World.TS * 0.5, float(l.hb)]]:
			var p: Vector3 = e[0]; p.y = e[1]
			box(p, f, 1.0, 8.0, 8.0, Color(0.6, 0.58, 0.55))
		return
	var ea := ca + f * World.TS * 0.5; var eb := cb - f * World.TS * 0.5
	var L := ea.distance_to(eb)
	var mid := ea.lerp(eb, 0.5); mid.y = float(l.deck) - 0.8
	box(mid, f, L, 6.0, 1.0, Color(0.75, 0.78, 0.82))
	for e in [[ca, float(w.tile_h(l.a.x, l.a.y)), ea], [cb, float(w.tile_h(l.b.x, l.b.y)), eb]]:
		var c: Vector3 = e[0]; var ed: Vector3 = e[2]
		var m: Vector3 = c.lerp(ed, 0.5); m.y = minf(e[1], float(l.deck)) 
		box(m, f, World.TS * 0.5, 6.0, maxf(float(l.deck) - float(e[1]), 0.3), Color(0.75, 0.78, 0.82))

func water(t: Vector2i) -> void:
	var y := w.tile_min(t.x, t.y) - 0.5
	var c := w.center(t.x, t.y); c.y = y
	box(c, Vector3(1, 0, 0), World.TS, World.TS, 0.3, Color(0.25, 0.5, 0.85))
