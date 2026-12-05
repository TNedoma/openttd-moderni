class_name Ways
extends RefCounted
## Road and rail geometry following the terrain.

const TS := World.TS
const AS := 0.06      # asphalt above terrain
const SW := 0.2       # sidewalk above terrain
const MID := [Vector2(5, 0), Vector2(10, 5), Vector2(5, 10), Vector2(0, 5)]   # edge midpoints N E S W
const CORNER := {3: Vector2(10, 0), 6: Vector2(10, 10), 12: Vector2(0, 10), 9: Vector2(0, 0)}

static func is_urban(w: World, x: int, z: int) -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var px := x + dx; var pz := z + dz
			if w.inside(px, pz) and (w.building[w.idx(px, pz)] >= 0 or w.stop[w.idx(px, pz)] >= 0 or w.depot[w.idx(px, pz)] >= 0):
				return true
	return false

static func _half(k: int) -> Vector2:
	# end point of an arm: where it meets the neighbour's arm
	var d: Vector2i = World.DIRS8[k]
	return Vector2(5, 5) + Vector2(d.x, d.y) * 5.0

static func _dirs(m: int) -> Array:
	var dirs: Array = []
	for k in 8:
		if m & World.BITS8[k]: dirs.append(k)
	return dirs

static func _curve(k0: int, k1: int) -> Array:
	var a := _half(k0); var c := _half(k1); var mid := Vector2(5, 5)
	var pts: Array = []
	var n := 4 if World.OPP8[k0] == k1 else 8
	for i in n + 1:
		var t := float(i) / n
		pts.append(a.lerp(mid, t).lerp(mid.lerp(c, t), t))
	return pts

static func _centerline(m: int) -> Array:
	var dirs := _dirs(m)
	if dirs.size() == 2:
		return [_curve(dirs[0], dirs[1])]
	if dirs.size() == 1:
		var a2 := _half(dirs[0])
		return [[a2, a2.lerp(Vector2(5, 5), 0.5), Vector2(5, 5)]]
	return []

## Sweep a cross-section along a polyline. profile: [[off0, off1, h0, h1, material], ...]
static func strip(b: MeshBuilder, w: World, ox: float, oz: float, pts: Array, profile: Array) -> void:
	var n := pts.size()
	var nor: Array = []
	for i in n:
		var d: Vector2 = (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		nor.append(Vector2(-d.y, d.x))
	for i in n - 1:
		for pr in profile:
			var q: Array = []
			for c in [[i, pr[0], pr[2]], [i + 1, pr[0], pr[2]], [i + 1, pr[1], pr[3]], [i, pr[1], pr[3]]]:
				var p: Vector2 = pts[c[0]] + nor[c[0]] * float(c[1])
				var wx := ox + p.x; var wz := oz + p.y
				q.append(Vector3(wx, w.height_at(wx, wz) + float(c[2]), wz))
			b.quad(pr[4], q[0], q[1], q[2], q[3])

static func dashes(b: MeshBuilder, w: World, ox: float, oz: float, pts: Array, off: float, width: float, on: float, gap: float, h: float, mat := "marking") -> void:
	var acc := 0.0
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]; var c: Vector2 = pts[i + 1]
		var L := a.distance_to(c)
		var d := (c - a) / maxf(L, 0.001)
		var nrm := Vector2(-d.y, d.x)
		var t := 0.0
		while t < L:
			var phase := fmod(acc + t, on + gap)
			var seg := minf(L - t, (on - phase) if phase < on else (on + gap - phase))
			if phase < on and seg > 0.05:
				var p0 := a + d * t + nrm * off; var p1 := a + d * (t + seg) + nrm * off
				var q: Array = []
				for c2 in [p0 - nrm * width * 0.5, p1 - nrm * width * 0.5, p1 + nrm * width * 0.5, p0 + nrm * width * 0.5]:
					q.append(Vector3(ox + c2.x, w.height_at(ox + c2.x, oz + c2.y) + h, oz + c2.y))
				b.quad(mat, q[0], q[1], q[2], q[3])
			t += maxf(seg, 0.05)
		acc += L

const ROAD_URBAN := [[-5.0, -3.0, SW, SW, "sidewalk"], [-3.0, -3.0, SW, AS, "curb"], [-3.0, -1.5, AS, AS, "asphalt"], [-1.5, 0.0, AS, AS, "asphalt"], [0.0, 1.5, AS, AS, "asphalt"], [1.5, 3.0, AS, AS, "asphalt"], [3.0, 3.0, AS, SW, "curb"], [3.0, 5.0, SW, SW, "sidewalk"]]
const ROAD_RURAL := [[-3.9, -3.2, 0.0, AS, "gravel"], [-3.2, -1.6, AS, AS, "asphalt"], [-1.6, 0.0, AS, AS, "asphalt"], [0.0, 1.6, AS, AS, "asphalt"], [1.6, 3.2, AS, AS, "asphalt"], [3.2, 3.9, AS, 0.0, "gravel"]]

static func road_chunk(w: World, cx: int, cz: int, lamps: Array) -> ArrayMesh:
	var b := MeshBuilder.new()
	var x0 := cx * World.CH; var z0 := cz * World.CH
	var any := false
	for z in range(z0, mini(z0 + World.CH, World.NZ)):
		for x in range(x0, mini(x0 + World.CH, World.NX)):
			var m := w.road[w.idx(x, z)]
			if m == 0:
				continue
			any = true
			var urban := is_urban(w, x, z)
			var lines := _centerline(m)
			var ox := x * TS; var oz := z * TS
			if lines.is_empty():
				if (m & ~World.CARDINAL) == 0:
					_junction(b, w, x, z, m, urban)
				else:
					_star(b, w, x, z, m, urban)
				continue
			var pts: Array = lines[0]
			var rt: int = w.road_type[w.idx(x, z)]
			var prof: Array = ROAD_URBAN if urban else ROAD_RURAL
			if rt != 0:
				prof = []
				for e in (ROAD_URBAN if urban else ROAD_RURAL):
					var e2: Array = e.duplicate()
					if e2[4] == "asphalt": e2[4] = "dirt" if rt == 1 else "asphalt_dark"
					prof.append(e2)
			strip(b, w, ox, oz, pts, prof)
			if rt == 2:
				# expressway: solid double centre line and edge lines
				dashes(b, w, ox, oz, pts, 0.18, 0.12, 100.0, 0.0, AS + 0.02)
				dashes(b, w, ox, oz, pts, -0.18, 0.12, 100.0, 0.0, AS + 0.02)
				dashes(b, w, ox, oz, pts, 2.95, 0.14, 100.0, 0.0, AS + 0.02)
				dashes(b, w, ox, oz, pts, -2.95, 0.14, 100.0, 0.0, AS + 0.02)
			elif rt == 0:
				dashes(b, w, ox, oz, pts, 0.0, 0.14, 1.6, 1.8, AS + 0.02)
				if not urban:
					dashes(b, w, ox, oz, pts, 2.95, 0.12, 100.0, 0.0, AS + 0.02)
					dashes(b, w, ox, oz, pts, -2.95, 0.12, 100.0, 0.0, AS + 0.02)
			if w.oneway.has(Vector2i(x, z)):
				_arrow(b, w, ox, oz, World.DIRS8[int(w.oneway[Vector2i(x, z)])])
			var ones := _dirs(m).size()
			if ones == 1:
				# cul-de-sac end
				var e: Vector2 = pts[pts.size() - 1]; var d: Vector2 = (e - pts[0]).normalized()
				strip(b, w, ox, oz, [e, e + d * 3.0], [[-3.0, 3.0, AS, AS, "asphalt"]] if not urban else [[-5.0, -3.0, SW, SW, "sidewalk"], [-3.0, 3.0, AS, AS, "asphalt"], [3.0, 5.0, SW, SW, "sidewalk"]])
				if urban:
					strip(b, w, ox, oz, [e + d * 3.0, e + d * 5.0], [[-5.0, 5.0, SW, SW, "sidewalk"]])
			elif urban and pts.size() == 5 and (m & ~World.CARDINAL) == 0 and (x + z) % 2 == 0:
				var d2: Vector2 = (pts[4] - pts[0]).normalized()
				var side := 1.0 if (x * 7 + z * 3) % 4 < 2 else -1.0
				var lp: Vector2 = pts[2] + Vector2(-d2.y, d2.x) * 3.6 * side
				var wx := ox + lp.x; var wz := oz + lp.y
				lamps.append(Transform3D(Basis(Vector3.UP, atan2(-d2.y * side, d2.x * side) + PI * 0.5), Vector3(wx, w.height_at(wx, wz) + SW, wz)))
	# tram track: two tracks, one in each lane
	for z in range(z0, mini(z0 + World.CH, World.NZ)):
		for x in range(x0, mini(x0 + World.CH, World.NX)):
			var tm := w.tram[w.idx(x, z)]
			if tm == 0: continue
			any = true
			var ox2 := x * TS; var oz2 := z * TS
			var bare := w.road[w.idx(x, z)] == 0
			for pts2 in _rail_lines(tm):
				if bare:
					strip(b, w, ox2, oz2, pts2, [[-3.4, 3.4, 0.05, 0.05, "ballast"]])
					dashes(b, w, ox2, oz2, pts2, 1.7, 2.2, 0.24, 0.5, 0.08, "sleeper")
					dashes(b, w, ox2, oz2, pts2, -1.7, 2.2, 0.24, 0.5, 0.08, "sleeper")
				var hgt := (0.14 if bare else AS + 0.03)
				strip(b, w, ox2, oz2, pts2, [[-2.49, -2.41, hgt, hgt, "rail"], [-0.99, -0.91, hgt, hgt, "rail"], [0.91, 0.99, hgt, hgt, "rail"], [2.41, 2.49, hgt, hgt, "rail"]])
	if not any:
		return null
	return b.commit()

## White arrow painted on a one-way road, pointing the way of travel.
static func _arrow(b: MeshBuilder, w: World, ox: float, oz: float, d: Vector2i) -> void:
	var f := Vector2(d.x, d.y).normalized()
	var r := Vector2(-f.y, f.x)
	for side in [-1.5, 1.5]:
		var c: Vector2 = Vector2(5, 5) + r * side
		var pts := [c + f * 1.6, c - f * 0.6 + r * 0.7, c - f * 0.6 - r * 0.7, c - f * 0.6 + r * 0.2, c - f * 2.2 + r * 0.2, c - f * 2.2 - r * 0.2, c - f * 0.6 - r * 0.2]
		var v: Array = []
		for q in pts:
			var qq: Vector2 = q
			v.append(Vector3(ox + qq.x, w.height_at(ox + qq.x, oz + qq.y) + AS + 0.03, oz + qq.y))
		b.tri("marking", v[0], v[1], v[2]); b.tri("marking", v[0], v[2], v[1])
		b.quad("marking", v[3], v[4], v[5], v[6]); b.quad("marking", v[6], v[5], v[4], v[3])

## Junction that includes diagonal arms: asphalt arms over a paved plaza.
static func _star(b: MeshBuilder, w: World, x: int, z: int, m: int, urban: bool) -> void:
	var ox := x * TS; var oz := z * TS
	if urban:
		for j in 5:
			for i in 5:
				var q: Array = []
				for c in [[i, j + 1], [i + 1, j + 1], [i + 1, j], [i, j]]:
					var wx: float = ox + c[0] * 2.0; var wz: float = oz + c[1] * 2.0
					q.append(Vector3(wx, w.height_at(wx, wz) + AS - 0.03, wz))
				b.quad("sidewalk", q[0], q[1], q[2], q[3])
	for k in _dirs(m):
		var a := _half(k)
		strip(b, w, ox, oz, [a, a.lerp(Vector2(5, 5), 0.34), a.lerp(Vector2(5, 5), 0.67), Vector2(5, 5)], [[-3.0, -1.5, AS, AS, "asphalt"], [-1.5, 0.0, AS, AS, "asphalt"], [0.0, 1.5, AS, AS, "asphalt"], [1.5, 3.0, AS, AS, "asphalt"]])
		dashes(b, w, ox, oz, [a, a.lerp(Vector2(5, 5), 0.45)], 0.0, 0.14, 1.6, 1.8, AS + 0.02)
	var ring: Array = []
	for i in 12:
		var ang := TAU * i / 12.0
		var wx2 := ox + 5.0 + cos(ang) * 3.3; var wz2 := oz + 5.0 + sin(ang) * 3.3
		ring.append(Vector3(wx2, w.height_at(wx2, wz2) + AS, wz2))
	var cc := Vector3(ox + 5.0, w.height_at(ox + 5.0, oz + 5.0) + AS, oz + 5.0)
	for i in 12:
		b.tri("asphalt", cc, ring[(i + 1) % 12], ring[i])

static func _is_asphalt(m: int, i: int, j: int) -> bool:
	if i >= 1 and i <= 3 and j >= 1 and j <= 3:
		return true
	if j == 0 and i >= 1 and i <= 3: return (m & World.DIR_N) != 0
	if j == 4 and i >= 1 and i <= 3: return (m & World.DIR_S) != 0
	if i == 4 and j >= 1 and j <= 3: return (m & World.DIR_E) != 0
	if i == 0 and j >= 1 and j <= 3: return (m & World.DIR_W) != 0
	return false

static func _junction(b: MeshBuilder, w: World, x: int, z: int, m: int, urban: bool) -> void:
	var C := TS / 5.0
	for j in 5:
		for i in 5:
			var ax := x * TS + i * C; var az := z * TS + j * C
			var asph := _is_asphalt(m, i, j)
			if not asph and not urban:
				continue
			var off := AS if asph else SW
			var p := [Vector3(ax, 0, az + C), Vector3(ax + C, 0, az + C), Vector3(ax + C, 0, az), Vector3(ax, 0, az)]
			for k in 4:
				p[k].y = w.height_at(p[k].x, p[k].z) + off
			b.quad("asphalt" if asph else "sidewalk", p[0], p[1], p[2], p[3])
			if not asph:
				for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					var ni: int = i + d[0]; var nj: int = j + d[1]
					if ni < 0 or nj < 0 or ni > 4 or nj > 4 or not _is_asphalt(m, ni, nj):
						continue
					var e0: Vector3; var e1: Vector3
					if d[0] == 1: e0 = Vector3(ax + C, 0, az); e1 = Vector3(ax + C, 0, az + C)
					elif d[0] == -1: e0 = Vector3(ax, 0, az + C); e1 = Vector3(ax, 0, az)
					elif d[1] == 1: e0 = Vector3(ax + C, 0, az + C); e1 = Vector3(ax, 0, az + C)
					else: e0 = Vector3(ax, 0, az); e1 = Vector3(ax + C, 0, az)
					var h0 := w.height_at(e0.x, e0.z); var h1 := w.height_at(e1.x, e1.z)
					b.quad("curb", Vector3(e0.x, h0 + AS, e0.z), Vector3(e1.x, h1 + AS, e1.z), Vector3(e1.x, h1 + SW, e1.z), Vector3(e0.x, h0 + SW, e0.z))
	# zebra crossings on each arm
	var ox := x * TS; var oz := z * TS
	for k in 4:
		if not (m & World.BITS[k]):
			continue
		var a: Vector2 = MID[k]; var d2: Vector2 = (Vector2(5, 5) - a).normalized()
		if urban:
			for s in range(-4, 5, 2):
				var c := a + Vector2(-d2.y, d2.x) * (s * 0.62)
				dashes(b, w, ox, oz, [c + d2 * 0.35, c + d2 * 1.75], 0.0, 0.5, 100.0, 0.0, AS + 0.02)
		else:
			dashes(b, w, ox, oz, [a, a + d2 * 1.6], 0.0, 0.14, 100.0, 0.0, AS + 0.02)

# ------------------------------------------------------------------ rails

const RAIL_BED := [[-2.3, -1.5, 0.02, 0.38, "ballast"], [-1.5, 0.0, 0.38, 0.38, "ballast"], [0.0, 1.5, 0.38, 0.38, "ballast"], [1.5, 2.3, 0.38, 0.02, "ballast"]]
const RAIL_STEEL := [[-0.79, -0.79, 0.44, 0.6, "rail"], [-0.79, -0.71, 0.6, 0.6, "rail"], [-0.71, -0.71, 0.6, 0.44, "rail"], [0.71, 0.71, 0.44, 0.6, "rail"], [0.71, 0.79, 0.6, 0.6, "rail"], [0.79, 0.79, 0.6, 0.44, "rail"]]

static func _rail_lines(m: int) -> Array:
	var dirs := _dirs(m)
	if dirs.size() == 1:
		var a := _half(dirs[0])
		return [[a, a.lerp(Vector2(5, 5), 0.5), Vector2(5, 5)]]
	var out: Array = []
	for i in dirs.size():
		for j in range(i + 1, dirs.size()):
			var d0: Vector2i = World.DIRS8[dirs[i]]; var d1: Vector2i = World.DIRS8[dirs[j]]
			if Vector2(d0.x, d0.y).normalized().dot(Vector2(d1.x, d1.y).normalized()) < -0.6:
				out.append(_curve(dirs[i], dirs[j]))
	if out.is_empty():
		for k in dirs:
			var a3 := _half(k)
			out.append([a3, a3.lerp(Vector2(5, 5), 0.5), Vector2(5, 5)])
	return out

static func rail_chunk(w: World, cx: int, cz: int) -> ArrayMesh:
	var b := MeshBuilder.new()
	var x0 := cx * World.CH; var z0 := cz * World.CH
	var any := false
	for z in range(z0, mini(z0 + World.CH, World.NZ)):
		for x in range(x0, mini(x0 + World.CH, World.NX)):
			var m := w.rail[w.idx(x, z)]
			if m == 0:
				continue
			any = true
			var ox := x * TS; var oz := z * TS
			var on_road := w.road[w.idx(x, z)] != 0
			var lines := _rail_lines(m)
			for li in lines.size():
				var pts: Array = lines[li]
				if not on_road and li == 0:
					strip(b, w, ox, oz, pts, RAIL_BED)
				elif not on_road:
					strip(b, w, ox, oz, pts, [[-1.5, 1.5, 0.39, 0.39, "ballast"]])
				if not on_road:
					dashes(b, w, ox, oz, pts, 0.0, 2.5, 0.24, 0.42, 0.44, "sleeper")
					strip(b, w, ox, oz, pts, RAIL_STEEL)
				else:
					strip(b, w, ox, oz, pts, [[-0.79, -0.71, AS + 0.03, AS + 0.03, "rail"], [0.71, 0.79, AS + 0.03, AS + 0.03, "rail"]])
			if w.rail_el[w.idx(x, z)] == 1:
				# overhead line: a mast beside the track and the contact wire above it
				for li2 in lines.size():
					var cp: Array = lines[li2]
					strip(b, w, ox, oz, cp, [[-0.04, 0.04, 6.0, 6.0, "catenary"]])
				var p0: Vector2 = lines[0][0]; var p1: Vector2 = lines[0][lines[0].size() - 1]
				var dd := (p1 - p0).normalized()
				var nn := Vector2(-dd.y, dd.x)
				if (x + z) % 2 == 0:
					var mp: Vector2 = Vector2(5, 5) + nn * 2.6
					var mx := ox + mp.x; var mz := oz + mp.y; var mh := w.height_at(mx, mz)
					b.box("catenary", "catenary", mx - 0.12, mx + 0.12, mh, mh + 6.6, mz - 0.12, mz + 0.12)
					var arm_end := Vector2(5, 5) - nn * 0.3
					b.quad("catenary", Vector3(mx, mh + 6.4, mz), Vector3(ox + arm_end.x, mh + 6.4, oz + arm_end.y), Vector3(ox + arm_end.x, mh + 6.55, oz + arm_end.y), Vector3(mx, mh + 6.55, mz))
					b.quad("catenary", Vector3(mx, mh + 6.55, mz), Vector3(ox + arm_end.x, mh + 6.55, oz + arm_end.y), Vector3(ox + arm_end.x, mh + 6.4, oz + arm_end.y), Vector3(mx, mh + 6.4, mz))
			if on_road:
				# crossing gates on both road approaches
				var rm := w.road[w.idx(x, z)]
				var along := Vector2(0, 1) if rm == (World.DIR_N | World.DIR_S) else Vector2(1, 0)
				var side := Vector2(-along.y, along.x)
				for sgn in [-1.0, 1.0]:
					var gp: Vector2 = Vector2(5, 5) + along * 3.2 * sgn + side * 3.4 * sgn
					var gx := ox + gp.x; var gz := oz + gp.y; var gh := w.height_at(gx, gz) + SW
					b.tube("lamp_pole", Vector3(gx, gh, gz), Vector3(gx, gh + 1.3, gz), 0.12, 0.12, 8)
					b.box("light_red", "light_red", gx - 0.18, gx + 0.18, gh + 1.9, gh + 2.25, gz - 0.18, gz + 0.18)
			if lines.size() == 1 and lines[0].size() == 3 and _dirs(m).size() == 1:
				var e: Vector2 = lines[0][2]
				var wx := ox + e.x; var wz := oz + e.y; var hh := w.height_at(wx, wz)
				b.box("light_red", "light_red", wx - 1.0, wx + 1.0, hh + 0.5, hh + 1.3, wz - 1.0, wz + 1.0)
	if not any:
		return null
	return b.commit()

static var _lamp: ArrayMesh
static func lamp_mesh() -> ArrayMesh:
	if _lamp != null:
		return _lamp
	var b := MeshBuilder.new()
	b.tube("lamp_pole", Vector3(0, 0, 0), Vector3(0, 6.0, 0), 0.09, 0.06, 8)
	b.tube("lamp_pole", Vector3(0, 6.0, 0), Vector3(0, 6.3, -1.6), 0.05, 0.04, 6)
	b.box("lamp_pole", "lamp_pole", -0.16, 0.16, 6.22, 6.34, -2.1, -1.4)
	b.box("light_white", "light_white", -0.12, 0.12, 6.19, 6.22, -2.05, -1.45)
	_lamp = b.commit()
	return _lamp
