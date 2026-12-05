class_name Meshes
extends RefCounted
## Procedural geometry: terrain, roads, trees, buildings, vehicles.

const TS := World.TS

static func terrain_chunk(w: World, cx: int, cz: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := cx * World.CH; var z0 := cz * World.CH
	var noise := FastNoiseLite.new(); noise.frequency = 0.08; noise.seed = 3
	for z in range(z0, mini(z0 + World.CH, World.N)):
		for x in range(x0, mini(x0 + World.CH, World.N)):
			var p00 := Vector3(x * TS, w.corner(x, z), z * TS)
			var p10 := Vector3((x + 1) * TS, w.corner(x + 1, z), z * TS)
			var p01 := Vector3(x * TS, w.corner(x, z + 1), (z + 1) * TS)
			var p11 := Vector3((x + 1) * TS, w.corner(x + 1, z + 1), (z + 1) * TS)
			for t in [[p00, p10, p11], [p00, p11, p01]]:
				var n: Vector3 = (t[2] - t[0]).cross(t[1] - t[0]).normalized()
				for v in t:
					st.set_normal(n)
					st.set_color(_ground_colour(v, n, noise))
					st.add_vertex(v)
	st.set_material(Mats.get_mat("terrain"))
	return st.commit()

static func _ground_colour(v: Vector3, n: Vector3, noise: FastNoiseLite) -> Color:
	var k := noise.get_noise_2d(v.x * 0.1, v.z * 0.1) * 0.5 + 0.5
	var grass := Color(0.30, 0.45, 0.18).lerp(Color(0.42, 0.52, 0.22), k)
	if v.y < World.SEA + 0.8:
		grass = Color(0.70, 0.64, 0.48)
	elif v.y < World.SEA + 1.6:
		grass = grass.lerp(Color(0.70, 0.64, 0.48), 0.5)
	if n.y < 0.82:
		grass = grass.lerp(Color(0.45, 0.43, 0.40), clampf((0.82 - n.y) * 5.0, 0.0, 1.0))
	if v.y > 26.0:
		grass = grass.lerp(Color(0.5, 0.49, 0.47), clampf((v.y - 26.0) / 6.0, 0.0, 0.8))
	return grass

## Roads: each tile is a 5x5 grid of 2 m cells; cells are asphalt or sidewalk.
static func road_chunk(w: World, cx: int, cz: int) -> ArrayMesh:
	var b := MeshBuilder.new()
	var x0 := cx * World.CH; var z0 := cz * World.CH
	var any := false
	for z in range(z0, mini(z0 + World.CH, World.N)):
		for x in range(x0, mini(x0 + World.CH, World.N)):
			var m := w.road[w.idx(x, z)]
			if m == 0:
				continue
			any = true
			_road_tile(b, w, x, z, m)
	if not any:
		return null
	return b.commit()

static func _is_asphalt(m: int, i: int, j: int) -> bool:
	if i >= 1 and i <= 3 and j >= 1 and j <= 3:
		return true
	if j == 0 and i >= 1 and i <= 3: return (m & World.DIR_N) != 0
	if j == 4 and i >= 1 and i <= 3: return (m & World.DIR_S) != 0
	if i == 4 and j >= 1 and j <= 3: return (m & World.DIR_E) != 0
	if i == 0 and j >= 1 and j <= 3: return (m & World.DIR_W) != 0
	return false

static func _road_tile(b: MeshBuilder, w: World, x: int, z: int, m: int) -> void:
	var C := TS / 5.0
	var SW := 0.16; var AS := 0.05
	for j in 5:
		for i in 5:
			var ax := x * TS + i * C; var az := z * TS + j * C
			var asph := _is_asphalt(m, i, j)
			var off := AS if asph else SW
			var mat := "asphalt" if asph else "sidewalk"
			var p := [Vector3(ax, 0, az + C), Vector3(ax + C, 0, az + C), Vector3(ax + C, 0, az), Vector3(ax, 0, az)]
			for k in 4:
				p[k].y = w.height_at(p[k].x, p[k].z) + off
			b.quad(mat, p[0], p[1], p[2], p[3])
			if not asph:
				# curbs toward neighbouring asphalt cells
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
	# centre line dashes on straight pieces
	var cxw := (x + 0.5) * TS; var czw := (z + 0.5) * TS
	var straight_ns := m == (World.DIR_N | World.DIR_S)
	var straight_ew := m == (World.DIR_E | World.DIR_W)
	if straight_ns or straight_ew:
		for k in [-1, 1]:
			var t0: float = k * TS * 0.25 - 1.0; var t1: float = k * TS * 0.25 + 1.0
			var q: Array
			if straight_ns:
				q = [Vector3(cxw - 0.08, 0, czw + t1), Vector3(cxw + 0.08, 0, czw + t1), Vector3(cxw + 0.08, 0, czw + t0), Vector3(cxw - 0.08, 0, czw + t0)]
			else:
				q = [Vector3(cxw + t0, 0, czw + 0.08), Vector3(cxw + t1, 0, czw + 0.08), Vector3(cxw + t1, 0, czw - 0.08), Vector3(cxw + t0, 0, czw - 0.08)]
			for n in 4:
				q[n].y = w.height_at(q[n].x, q[n].z) + AS + 0.02
			b.quad("marking", q[0], q[1], q[2], q[3])

static var _tree_mesh: ArrayMesh

static func tree_mesh() -> ArrayMesh:
	if _tree_mesh != null:
		return _tree_mesh
	var b := MeshBuilder.new()
	b.cylinder("trunk", Vector3.ZERO, 0.22, 2.6, 6)
	# foliage: stacked irregular octahedra
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for k in 3:
		var c := Vector3(rng.randf_range(-0.4, 0.4), 3.2 + k * 1.1, rng.randf_range(-0.4, 0.4))
		var r := 2.0 - k * 0.45
		var col := Color(0.12, 0.25, 0.08).lerp(Color(0.22, 0.36, 0.12), k / 2.0)
		_blob(b, c, r, col, rng)
	_tree_mesh = b.commit()
	return _tree_mesh

static func _blob(b: MeshBuilder, c: Vector3, r: float, col: Color, rng: RandomNumberGenerator) -> void:
	var seg := 7
	var rings := 4
	var pts := []
	for i in rings + 1:
		var row := []
		var phi := PI * i / rings
		for j in seg:
			var th := TAU * j / seg
			var rr := r * rng.randf_range(0.85, 1.1)
			row.append(c + Vector3(sin(phi) * cos(th) * rr, cos(phi) * rr * 0.85, sin(phi) * sin(th) * rr))
		pts.append(row)
	for i in rings:
		for j in seg:
			var a: Vector3 = pts[i][j]; var bb: Vector3 = pts[i][(j + 1) % seg]
			var cc: Vector3 = pts[i + 1][(j + 1) % seg]; var d: Vector3 = pts[i + 1][j]
			var shade := 0.85 + 0.25 * (1.0 - float(i) / rings)
			b.quad("leaf", a, bb, cc, d, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, col * shade)

## Trees for a chunk: deterministic positions on free land tiles.
static func trees_chunk(w: World, cx: int, cz: int, forest: FastNoiseLite) -> MultiMesh:
	var xf := []
	var x0 := cx * World.CH; var z0 := cz * World.CH
	for z in range(z0, mini(z0 + World.CH, World.N)):
		for x in range(x0, mini(x0 + World.CH, World.N)):
			if not w.is_free(x, z) or w.is_water(x, z):
				continue
			var dens := forest.get_noise_2d(x, z) * 0.5 + 0.5
			var h := hash(Vector2i(x, z))
			var count := 0
			if dens > 0.62: count = 3 + (h % 3)
			elif dens > 0.5: count = 1 + (h % 2)
			elif h % 23 == 0: count = 1
			for k in count:
				var hh := hash(Vector3i(x, z, k))
				var px := (x + 0.15 + 0.7 * float(hh % 997) / 997.0) * TS
				var pz := (z + 0.15 + 0.7 * float((hh / 997) % 991) / 991.0) * TS
				var s := 0.8 + 0.6 * float((hh / 7) % 100) / 100.0
				var t := Transform3D(Basis(Vector3.UP, float(hh % 628) / 100.0).scaled(Vector3(s, s * (0.9 + 0.3 * float(hh % 10) / 10.0), s)), Vector3(px, w.height_at(px, pz) - 0.1, pz))
				xf.append(t)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tree_mesh()
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	return mm

const PLASTER := ["0.93,0.91,0.86", "0.95,0.93,0.88", "0.88,0.84,0.76", "0.82,0.80,0.78", "0.90,0.80,0.68", "0.78,0.56,0.45", "0.86,0.88,0.90", "0.72,0.74,0.70"]
const AWNING := ["0.75,0.15,0.12", "0.12,0.35,0.6", "0.15,0.5,0.3", "0.85,0.6,0.1"]
static var _bcache := {}

## Building mesh. Front faces +z. Ground at y=0, tile centred on origin (10 x 10 m).
static func building_mesh(kind: String, floors: int, variant: int) -> ArrayMesh:
	var key := "%s/%d/%d" % [kind, floors, variant]
	if _bcache.has(key):
		return _bcache[key]
	var b := MeshBuilder.new()
	var col: String = PLASTER[variant % PLASTER.size()]
	var FH := 3.0
	match kind:
		"house":
			var hw := 3.4 + (variant % 3) * 0.2; var hd := 3.6
			var top := floors * FH + 0.4
			b.box("facade:%s:old" % col, "", -hw, hw, -1.0, top, -hd, hd, 3.0, FH, 0.4)
			b.box("plain:0.45,0.42,0.40", "", -hw - 0.05, hw + 0.05, -1.0, 0.4, -hd - 0.05, hd + 0.05)
			var roof := "roof_tile" if variant % 3 != 2 else "roof_dark"
			b.gable_x(roof, "facade:%s:old" % col, -hw, hw, top, -hd, hd, 2.8 + 0.2 * (variant % 2))
			b.box("plain:0.55,0.35,0.3", "plain:0.3,0.3,0.3", hw - 1.6, hw - 0.9, top, top + 3.0, -1.6, -0.9)
			# door
			b.box("plain:0.35,0.24,0.16", "", -0.5, 0.5, 0.4, 2.5, hd, hd + 0.05)
			# hedge / fence
			b.box("plain:0.22,0.36,0.16", "plain:0.25,0.4,0.18", -4.6, 4.6, 0.0, 0.9, 4.3, 4.7)
		"apartment":
			var hw := 4.4; var hd := 4.1
			var top := floors * FH + 0.6
			var fac := "facade:%s:wide" % col if variant % 2 == 0 else "facade:%s:normal" % col
			b.box(fac, "roof_flat", -hw, hw, -1.0, top, -hd, hd, 3.0, FH, 0.6)
			b.box("plain:0.4,0.4,0.42", "", -hw - 0.05, hw + 0.05, -1.0, 0.6, -hd - 0.05, hd + 0.05)
			b.box("plain:0.6,0.6,0.62", "plain:0.6,0.6,0.62", -hw - 0.1, hw + 0.1, top, top + 0.8, -hd - 0.1, -hd + 0.15)
			b.box("plain:0.6,0.6,0.62", "plain:0.6,0.6,0.62", -hw - 0.1, hw + 0.1, top, top + 0.8, hd - 0.15, hd + 0.1)
			b.box("plain:0.6,0.6,0.62", "plain:0.6,0.6,0.62", -hw - 0.1, -hw + 0.15, top, top + 0.8, -hd, hd)
			b.box("plain:0.6,0.6,0.62", "plain:0.6,0.6,0.62", hw - 0.15, hw + 0.1, top, top + 0.8, -hd, hd)
			b.box("plain:0.7,0.7,0.72", "roof_flat", -1.5, 1.5, top, top + 2.4, -1.0, 1.4)
			# balconies on front and back
			for f in range(1, floors):
				var y := 0.6 + f * FH
				for sgn in [-1, 1]:
					var z0 := hd if sgn == 1 else -hd - 1.2
					var z1 := hd + 1.2 if sgn == 1 else -hd
					b.box("plain:0.85,0.85,0.85", "plain:0.85,0.85,0.85", -hw + 0.6, -0.4, y - 0.15, y, z0, z1)
					b.box("plain:0.85,0.85,0.85", "plain:0.85,0.85,0.85", 0.4, hw - 0.6, y - 0.15, y, z0, z1)
					var zr := z1 - 0.05 if sgn == 1 else z0
					b.box("bus_glass", "", -hw + 0.6, -0.4, y, y + 1.0, zr, zr + 0.05)
					b.box("bus_glass", "", 0.4, hw - 0.6, y, y + 1.0, zr, zr + 0.05)
			b.box("plain:0.25,0.25,0.27", "", -0.8, 0.8, 0.6, 2.8, hd, hd + 0.05)
		"shop":
			var hw := 4.6; var hd := 4.4
			var top := floors * FH + 1.2
			b.box("facade:%s:shop" % col, "", -hw, hw, -1.0, 0.3 + 3.6, -hd, hd, 4.6, 3.6, 0.3)
			b.box("facade:%s:normal" % col, "roof_flat", -hw, hw, 3.9, top, -hd, hd, 3.0, FH, 3.9 - FH)
			var aw: String = AWNING[variant % AWNING.size()]
			b.box("plain:" + aw, "plain:" + aw, -hw, hw, 3.3, 3.6, hd, hd + 1.4)
			b.box("plain:0.95,0.95,0.95", "plain:" + aw, -hw - 0.05, hw + 0.05, top, top + 0.6, -hd - 0.05, hd + 0.05)
			b.box("sidewalk", "sidewalk", -5.0, 5.0, -0.2, 0.15, -5.0, 5.0)
		"office":
			var hw := 4.3 - (variant % 2) * 0.4; var hd := 4.3
			var top := 4.0 + floors * 3.6
			b.box("sidewalk", "sidewalk", -5.0, 5.0, -0.2, 0.15, -5.0, 5.0)
			b.box("facade:0.35,0.36,0.38:shop", "roof_flat", -4.6, 4.6, -1.0, 4.0, -4.6, 4.6, 4.6, 4.0, 0.0)
			var gl: String = ["glass_curtain", "glass_curtain:0.45,0.55,0.5", "glass_curtain:0.6,0.6,0.62", "glass_curtain:0.35,0.45,0.6"][variant % 4]
			b.box(gl, "roof_flat", -hw, hw, 4.0, top, -hd, hd, 1.6, 3.6, 4.0)
			for k in [-1.0, 1.0]:
				for e in [-1.0, 1.0]:
					b.box("metal", "metal", k * hw - 0.25, k * hw + 0.25, 4.0, top + 0.3, e * hd - 0.25, e * hd + 0.25)
			if variant % 3 == 0:
				b.box(gl, "roof_flat", -hw + 1.2, hw - 1.2, top, top + 7.2, -hd + 1.2, hd - 1.2, 1.6, 3.6, top)
				b.box("metal", "metal", -0.15, 0.15, top + 7.2, top + 14.0, -0.15, 0.15)
			else:
				b.box("plain:0.7,0.72,0.75", "roof_flat", -2.0, 2.0, top, top + 3.0, -2.0, 2.0)
	var mesh := b.commit()
	_bcache[key] = mesh
	return mesh

static func building_height(kind: String, floors: int) -> float:
	match kind:
		"house": return floors * 3.0 + 3.0
		"apartment": return floors * 3.0 + 1.4
		"shop": return floors * 3.0 + 1.8
		"office": return 4.0 + floors * 3.6
	return 10.0

## City bus. Length along +x. Colour as "r,g,b". model: 0 classic, 1 modern, 2 articulated, 3 future.
static var _vcache := {}

static func bus_mesh(model: int, colour: String) -> ArrayMesh:
	var key := "%d/%s" % [model, colour]
	if _vcache.has(key):
		return _vcache[key]
	var b := MeshBuilder.new()
	var L: float = [10.0, 12.0, 18.0, 12.5][model]
	var W := 1.25
	var H: float = [3.0, 3.1, 3.1, 3.2][model]
	var body := "paint:" + colour
	var white := "paint:0.92,0.93,0.94"
	var hx: float = L * 0.5
	if model == 0:
		b.box(body, white, -hx, hx - 1.2, 0.45, H, -W, W)
		b.box(body, body, hx - 1.2, hx, 0.45, 1.6, -W, W)          # bonnet
		b.box("bus_glass", "", hx - 1.25, hx - 1.15, 1.6, H - 0.4, -W + 0.15, W - 0.15)
		b.box("bus_glass", "", -hx + 0.4, hx - 1.6, 1.5, H - 0.5, -W - 0.02, W + 0.02)
		b.box(white, "", -hx, hx, 1.1, 1.3, -W - 0.03, W + 0.03)
	else:
		b.box(white, white, -hx, hx, 0.35, H, -W, W)
		b.box(body, "", -hx - 0.01, hx + 0.01, 0.35, 1.3, -W - 0.01, W + 0.01)
		b.box("bus_glass", "", -hx + 0.3, hx - 0.3, 1.35, H - 0.35, -W - 0.02, W + 0.02)
		b.box("bus_glass", "", hx - 0.05, hx + 0.03, 0.9, H - 0.25, -W + 0.12, W - 0.12)
		b.box("bus_glass", "", -hx - 0.03, -hx + 0.05, 1.6, H - 0.35, -W + 0.15, W - 0.15)
		b.box(body, body, -hx + 1.0, hx - 2.0, H, H + 0.35, -W + 0.25, W - 0.25)   # roof pods
		if model == 2:
			b.box("tyre", "", -0.4, 0.4, 0.4, H - 0.1, -W - 0.04, W + 0.04)        # bellows
		if model == 3:
			b.box("paint:0.1,0.85,0.95", "", -hx, hx, 1.32, 1.4, -W - 0.04, W + 0.04)   # light strip
	# wheels
	var axles := [hx - 2.0, -hx + 2.3] if model != 2 else [hx - 2.2, 0.0 - 2.0, -hx + 2.2]
	for ax in axles:
		for s in [-1.0, 1.0]:
			b.cylinder("tyre", Vector3(ax, 0.5, s * (W - 0.15) - 0.15 * s + (0.0 if s < 0 else 0.0)), 0.5, 0.3 * s, 10, 2)
	var mesh := b.commit()
	_vcache[key] = mesh
	return mesh

static func stop_mesh() -> ArrayMesh:
	if _vcache.has("stop"):
		return _vcache["stop"]
	var b := MeshBuilder.new()
	b.box("metal", "", -1.6, -1.5, 0.0, 2.6, -0.5, -0.4)
	b.box("metal", "", 1.5, 1.6, 0.0, 2.6, -0.5, -0.4)
	b.box("bus_glass", "", -1.5, 1.5, 0.3, 2.5, -0.48, -0.42)
	b.box("stop_roof", "stop_roof", -1.8, 1.8, 2.6, 2.75, -0.6, 0.8)
	b.box("plain:0.4,0.3,0.2", "plain:0.4,0.3,0.2", -1.2, 1.2, 0.45, 0.55, -0.4, 0.0)
	b.box("metal", "", 2.2, 2.28, 0.0, 2.8, 0.4, 0.48)
	b.box("stop_roof", "stop_roof", 1.95, 2.55, 2.4, 3.0, 0.42, 0.46)
	var m := b.commit()
	_vcache["stop"] = m
	return m

static func depot_mesh() -> ArrayMesh:
	if _vcache.has("depot"):
		return _vcache["depot"]
	var b := MeshBuilder.new()
	b.box("plain:0.42,0.44,0.48", "plain:0.42,0.44,0.48", -5.0, 5.0, -0.2, 0.12, -5.0, 5.0)
	b.box("facade:0.75,0.72,0.66:wide", "roof_flat", -4.6, 4.6, -1.0, 6.0, -4.8, 2.0, 3.0, 3.0, 0.0)
	b.box("plain:0.25,0.27,0.3", "", -3.4, 3.4, 0.1, 4.6, 2.0, 2.05)
	b.box("stop_roof", "stop_roof", -4.6, 4.6, 6.0, 6.6, -4.8, 2.0)
	var m := b.commit()
	_vcache["depot"] = m
	return m
