class_name Meshes
extends RefCounted
## Procedural geometry: terrain, roads, trees, buildings, vehicles.

const TS := World.TS

## Weights for the photo terrain: sand near water, rock on steep ground, forest floor under trees,
## snow high up in the north. Returned as (sand, rock, forest, snow).
static func ground_weights(v: Vector3, n: Vector3, forest: float) -> Color:
	var sand := 0.0
	if v.y < World.SEA + 0.8: sand = 1.0
	elif v.y < World.SEA + 1.6: sand = 0.5
	var rock := clampf((0.82 - n.y) * 5.0, 0.0, 1.0)
	if v.y > 30.0 and World.climate != 2: rock = maxf(rock, clampf((v.y - 30.0) / 8.0, 0.0, 0.8))
	var fo := clampf((forest - 0.45) * 4.0, 0.0, 1.0) * 0.75
	var snow := 0.0
	if World.climate != 2 and v.y > 34.0: snow = clampf((v.y - 34.0) / 6.0, 0.0, 0.9)
	return Color(sand, rock, fo, snow)

static func terrain_chunk(w: World, cx: int, cz: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := cx * World.CH; var z0 := cz * World.CH
	var noise := FastNoiseLite.new(); noise.frequency = 0.08; noise.seed = 3
	for z in range(z0, mini(z0 + World.CH, World.NZ)):
		for x in range(x0, mini(x0 + World.CH, World.NX)):
			var p00 := Vector3(x * TS, w.corner(x, z), z * TS)
			var p10 := Vector3((x + 1) * TS, w.corner(x + 1, z), z * TS)
			var p01 := Vector3(x * TS, w.corner(x, z + 1), (z + 1) * TS)
			var p11 := Vector3((x + 1) * TS, w.corner(x + 1, z + 1), (z + 1) * TS)
			var fid := w.field_id(x, z)
			var shade := 1.0 - 0.28 * clampf((w.forest_density(x, z) - 0.45) * 4.0, 0.0, 1.0)
			if w.canal[w.idx(x, z)] != 0 and not w.is_water(x, z):
				# channel bed of a canal, river or lock
				p00.y -= 2.2; p10.y -= 2.2; p01.y -= 2.2; p11.y -= 2.2
				shade *= 0.55
			var fd := w.forest_density(x, z)
			for t in [[p00, p10, p11], [p00, p11, p01]]:
				var n: Vector3 = (t[2] - t[0]).cross(t[1] - t[0]).normalized()
				for v in t:
					st.set_normal(n)
					var col := _ground_colour(v, n, noise) * shade * 0.82
					if fid >= 0:
						col = FIELD_COLOURS[fid] * (0.8 + 0.05 * float((x + z * 3) % 3))
					col.a = 1.0
					if Mats.photo:
						var br := shade * (0.94 + 0.06 * noise.get_noise_2d(v.x * 0.05, v.z * 0.05))
						if fid >= 0: br *= 0.95 + 0.05 * float((x + z * 3) % 3)
						var gw: Color = ground_weights(v, n, fd) if fid < 0 else Color(0, ground_weights(v, n, fd).g, 0, 0)
						col = Color(br, gw.a, 0.0, 1.0)
						st.set_uv(Vector2(gw.r, gw.g))
						st.set_uv2(Vector2(fid + 1 if fid >= 0 else 0, gw.b))
					st.set_color(col)
					st.add_vertex(v)
	st.set_material(Mats.get_mat("terrain"))
	return st.commit()

## Coarse terrain for distant land: one quad per `step` tiles.
static func terrain_lod(w: World, x0: int, z0: int, span: int, step: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new(); noise.frequency = 0.08; noise.seed = 3
	var x1 := mini(x0 + span, World.NX); var z1 := mini(z0 + span, World.NZ)
	for z in range(z0, z1, step):
		for x in range(x0, x1, step):
			var xa := mini(x + step, World.NX); var za := mini(z + step, World.NZ)
			var p00 := Vector3(x * TS, w.corner(x, z) - 0.8, z * TS)
			var p10 := Vector3(xa * TS, w.corner(xa, z) - 0.8, z * TS)
			var p01 := Vector3(x * TS, w.corner(x, za) - 0.8, za * TS)
			var p11 := Vector3(xa * TS, w.corner(xa, za) - 0.8, za * TS)
			var mx := mini(x + step / 2, World.NX - 1); var mz := mini(z + step / 2, World.NZ - 1)
			var fid := w.field_id(mx, mz)
			var bi := w.building[w.idx(mx, mz)]
			var shade := 1.0 - 0.4 * clampf((w.forest_density(mx, mz) - 0.45) * 4.0, 0.0, 1.0)
			for t in [[p00, p10, p11], [p00, p11, p01]]:
				var n: Vector3 = (t[2] - t[0]).cross(t[1] - t[0]).normalized()
				for v in t:
					var col := _ground_colour(v + Vector3(0, 0.8, 0), n, noise) * shade * 0.82
					if fid >= 0: col = FIELD_COLOURS[fid] * 0.82
					if bi >= 0 or w.road[w.idx(mx, mz)] != 0: col = Color(0.55, 0.54, 0.52)
					col.a = 1.0
					if Mats.photo:
						var br := shade
						if bi >= 0 or w.road[w.idx(mx, mz)] != 0: br *= 0.6
						var gw2: Color = ground_weights(v + Vector3(0, 0.8, 0), n, w.forest_density(mx, mz)) if fid < 0 else Color(0, 0, 0, 0)
						col = Color(br, gw2.a, 0.0, 1.0)
						st.set_uv(Vector2(gw2.r, gw2.g))
						st.set_uv2(Vector2(fid + 1 if fid >= 0 else 0, gw2.b))
					st.set_normal(n); st.set_color(col); st.add_vertex(v)
	st.set_material(Mats.get_mat("terrain"))
	return st.commit()

const FIELD_COLOURS := [Color(0.62, 0.55, 0.27), Color(0.33, 0.5, 0.17), Color(0.4, 0.31, 0.2), Color(0.7, 0.66, 0.16), Color(0.47, 0.58, 0.25)]

static func _ground_colour(v: Vector3, n: Vector3, noise: FastNoiseLite) -> Color:
	var k := noise.get_noise_2d(v.x * 0.1, v.z * 0.1) * 0.5 + 0.5
	var grass := Color(0.30, 0.45, 0.18).lerp(Color(0.42, 0.52, 0.22), k)
	var sand := Color(0.70, 0.64, 0.48)
	var rock := Color(0.45, 0.43, 0.40)
	if World.climate == 1:
		grass = Color(0.5, 0.5, 0.22).lerp(Color(0.62, 0.56, 0.3), k)
		sand = Color(0.85, 0.78, 0.58); rock = Color(0.62, 0.55, 0.45)
	elif World.climate == 2:
		grass = Color(0.86, 0.88, 0.92).lerp(Color(0.95, 0.96, 0.98), k)
		if v.y < 6.0:
			grass = grass.lerp(Color(0.38, 0.42, 0.3), clampf((6.0 - v.y) / 5.0, 0.0, 0.7) * k)
		sand = Color(0.72, 0.74, 0.76); rock = Color(0.4, 0.4, 0.42)
	if v.y < World.SEA + 0.8:
		grass = sand
	elif v.y < World.SEA + 1.6:
		grass = grass.lerp(sand, 0.5)
	if n.y < 0.82:
		grass = grass.lerp(rock, clampf((0.82 - n.y) * 5.0, 0.0, 1.0))
	if v.y > 30.0 and World.climate != 2:
		grass = grass.lerp(Color(0.5, 0.49, 0.47), clampf((v.y - 30.0) / 8.0, 0.0, 0.8))
	return grass

static var _tree_meshes: Array = []

## Three species: 0 broadleaf, 1 conifer, 2 birch.
static func tree_meshes() -> Array:
	if not _tree_meshes.is_empty():
		return _tree_meshes
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	# broadleaf
	var b := MeshBuilder.new()
	b.tube("trunk", Vector3.ZERO, Vector3(0, 3.0, 0), 0.3, 0.2, 7)
	for k in 4:
		var c := Vector3(rng.randf_range(-0.9, 0.9), 3.6 + k * 0.9, rng.randf_range(-0.9, 0.9))
		_blob(b, c, 2.3 - k * 0.3, Color(0.75, 0.8, 0.7).lerp(Color(1, 1, 0.95), k / 3.0), rng)
	_tree_meshes.append(b.commit())
	# conifer
	b = MeshBuilder.new()
	b.tube("trunk", Vector3.ZERO, Vector3(0, 2.0, 0), 0.24, 0.2, 6)
	for k in 4:
		var y0 := 1.4 + k * 2.0
		b.tube("leaf", Vector3(0, y0, 0), Vector3(0, y0 + 3.2, 0), 2.3 - k * 0.48, 0.15, 9, Color(0.55, 0.68, 0.6).lerp(Color(0.75, 0.9, 0.78), k / 3.0))
	_tree_meshes.append(b.commit())
	# birch
	b = MeshBuilder.new()
	b.tube("birch", Vector3.ZERO, Vector3(0, 5.5, 0), 0.16, 0.1, 6)
	for k in 3:
		var c2 := Vector3(rng.randf_range(-0.4, 0.4), 5.0 + k * 1.4, rng.randf_range(-0.4, 0.4))
		_blob(b, c2, 1.5 - k * 0.25, Color(1.0, 1.1, 0.75), rng)
	_tree_meshes.append(b.commit())
	return _tree_meshes

static func tree_mesh() -> ArrayMesh:
	return tree_meshes()[0]

static func _blob(b: MeshBuilder, c: Vector3, r: float, col: Color, rng: RandomNumberGenerator) -> void:
	var seg := 8
	var rings := 5
	var pts := []
	for i in rings + 1:
		var row := []
		var phi := PI * i / rings
		for j in seg:
			var th := TAU * j / seg
			var rr := r * rng.randf_range(0.82, 1.12)
			row.append(c + Vector3(sin(phi) * cos(th) * rr, cos(phi) * rr * 0.85, sin(phi) * sin(th) * rr))
		pts.append(row)
	for i in rings:
		for j in seg:
			var shade := 0.72 + 0.4 * (1.0 - float(i) / rings)
			b.squad("leaf", pts[i][j], pts[i][(j + 1) % seg], pts[i + 1][(j + 1) % seg], pts[i + 1][j], col * shade)

static var _bush: ArrayMesh
static var _rock: ArrayMesh
static func bush_mesh() -> ArrayMesh:
	if _bush == null:
		var b := MeshBuilder.new()
		var rng := RandomNumberGenerator.new(); rng.seed = 11
		_blob(b, Vector3(0, 0.6, 0), 1.0, Color(0.9, 1.0, 0.85), rng)
		_blob(b, Vector3(0.8, 0.45, 0.3), 0.7, Color(0.8, 0.95, 0.8), rng)
		_bush = b.commit()
	return _bush

static func rock_mesh() -> ArrayMesh:
	if _rock == null:
		var b := MeshBuilder.new()
		var rng := RandomNumberGenerator.new(); rng.seed = 21
		var pts := []
		for i in 4:
			var row := []
			for j in 6:
				var th := TAU * j / 6.0; var phi := PI * i / 3.0
				var rr := rng.randf_range(0.7, 1.2)
				row.append(Vector3(sin(phi) * cos(th) * rr * 1.3, cos(phi) * rr * 0.7 + 0.3, sin(phi) * sin(th) * rr))
			pts.append(row)
		for i in 3:
			for j in 6:
				b.quad("rock", pts[i][j], pts[i][(j + 1) % 6], pts[i + 1][(j + 1) % 6], pts[i + 1][j])
		_rock = b.commit()
	return _rock

const LEAF_TINTS := [Color(0.2, 0.38, 0.13), Color(0.26, 0.44, 0.15), Color(0.17, 0.33, 0.12), Color(0.33, 0.47, 0.16), Color(0.22, 0.4, 0.2)]
const CONIFER_TINTS := [Color(0.1, 0.25, 0.14), Color(0.13, 0.29, 0.15), Color(0.09, 0.22, 0.13)]

## Vegetation for a chunk. Returns MultiMeshes: [broadleaf, conifer, birch, bush, rock].
static func trees_chunk(w: World, cx: int, cz: int) -> Array:
	var xf := [[], [], [], [], []]
	var cols := [[], [], [], [], []]
	var x0 := cx * World.CH; var z0 := cz * World.CH
	for z in range(z0, mini(z0 + World.CH, World.NZ)):
		for x in range(x0, mini(x0 + World.CH, World.NX)):
			if not w.is_free(x, z) or w.is_water(x, z) or w.corner_used(x, z):
				continue
			var fid := w.field_id(x, z)
			var dens := w.forest_density(x, z)
			var h := hash(Vector2i(x, z))
			var elev := w.tile_h(x, z)
			var steep := w.tile_max(x, z) - w.tile_min(x, z)
			var count := 0
			var ovr: int = w.tree_ovr[w.idx(x, z)]
			if ovr == World.TREES_CLEARED: continue
			if ovr > 0: fid = -1
			if fid >= 0:
				# field edges get an occasional lone tree or hedge bush
				if w.field_id(x + 1, z) != fid and h % 5 == 0: count = 1
			elif dens > 0.62: count = 2 + (h % 3)
			elif dens > 0.5: count = 1 + (h % 2)
			elif h % 17 == 0: count = 1
			if ovr > 0: count = ovr
			if elev < World.SEA + 1.2: count = 0
			for k in count:
				var hh := hash(Vector3i(x, z, k))
				var px := (x + 0.1 + 0.8 * float(hh % 997) / 997.0) * TS
				var pz := (z + 0.1 + 0.8 * float((hh / 997) % 991) / 991.0) * TS
				var s := 0.75 + 0.7 * float((hh / 7) % 100) / 100.0
				var sp := 0
				var conif := clampf((elev - 12.0) / 10.0, 0.05, 0.9)
				if World.climate == 2: conif = 0.92
				elif World.climate == 1: conif = 0.35
				var r := float((hh / 13) % 1000) / 1000.0
				if r < conif: sp = 1
				elif r > 0.9: sp = 2
				if fid >= 0 and k == 0 and hh % 2 == 0: sp = 3
				var tint: Color = CONIFER_TINTS[(hh / 3) % 3] if sp == 1 else LEAF_TINTS[(hh / 3) % 5]
				tint = tint * (0.9 + 0.25 * float((hh / 11) % 100) / 100.0)
				xf[sp].append(Transform3D(Basis(Vector3.UP, float(hh % 628) / 100.0).scaled(Vector3(s, s * (0.9 + 0.35 * float(hh % 10) / 10.0), s)), Vector3(px, w.height_at(px, pz) - 0.1, pz)))
				cols[sp].append(tint)
			# undergrowth and rocks
			if fid < 0:
				if h % 7 == 1 and dens > 0.35:
					var bx := (x + 0.5 + 0.3 * sin(float(h))) * TS; var bz := (z + 0.5 + 0.3 * cos(float(h))) * TS
					var bs := 0.7 + float(h % 50) / 60.0
					xf[3].append(Transform3D(Basis(Vector3.UP, float(h % 628) / 100.0).scaled(Vector3(bs, bs, bs)), Vector3(bx, w.height_at(bx, bz) - 0.1, bz)))
					cols[3].append(LEAF_TINTS[h % 5] * 0.9)
				if (steep > 3.0 and h % 3 == 0) or h % 61 == 0:
					var rx := (x + 0.3 + 0.4 * float(h % 89) / 89.0) * TS; var rz := (z + 0.3 + 0.4 * float(h % 83) / 83.0) * TS
					var rs := 0.6 + float(h % 40) / 25.0
					xf[4].append(Transform3D(Basis(Vector3.UP, float(h % 628) / 100.0).scaled(Vector3(rs, rs, rs)), Vector3(rx, w.height_at(rx, rz) - 0.2, rz)))
					cols[4].append(Color(1, 1, 1) * (0.8 + float(h % 30) / 100.0))
	var meshes: Array = tree_meshes() + [bush_mesh(), rock_mesh()]
	var out: Array = []
	for sp in 5:
		if xf[sp].is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[sp]
		mm.instance_count = xf[sp].size()
		for i in xf[sp].size():
			mm.set_instance_transform(i, xf[sp][i])
			mm.set_instance_color(i, cols[sp][i])
		out.append(mm)
	return out

const PLASTER := ["0.93,0.91,0.86", "0.95,0.93,0.88", "0.88,0.84,0.76", "0.82,0.80,0.78", "0.90,0.80,0.68", "0.78,0.56,0.45", "0.86,0.88,0.90", "0.72,0.74,0.70"]
const AWNING := ["0.75,0.15,0.12", "0.12,0.35,0.6", "0.15,0.5,0.3", "0.85,0.6,0.1"]
static var _bcache := {}

## Building mesh. Front faces +z. Ground at y=0, tile centred on origin (10 x 10 m).
static func building_mesh(kind: String, floors: int, variant: int) -> ArrayMesh:
	var key := "%s/%d/%d/%d" % [kind, floors, variant, Mats.era_pick("facade:x:normal", Mats.era) if Mats.photo else 0]
	if _bcache.has(key):
		return _bcache[key]
	var b := MeshBuilder.new()
	var col: String = PLASTER[variant % PLASTER.size()]
	var FH := 3.0
	match kind:
		"house":
			var hw := 3.4 + (variant % 3) * 0.2; var hd := 3.6
			var top := floors * FH + 0.4
			b.box("facade:%s:normal" % col, "", -hw, hw, -1.0, top, -hd, hd, 3.0, FH, 0.4)
			b.box("plain:0.45,0.42,0.40", "", -hw - 0.05, hw + 0.05, -1.0, 0.4, -hd - 0.05, hd + 0.05)
			var roof := "roof_tile" if variant % 3 != 2 else "roof_dark"
			b.gable_x(roof, "plain:%s" % col, -hw, hw, top, -hd, hd, 2.8 + 0.2 * (variant % 2))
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

## Canals, rivers and locks of one chunk: water surface, stone banks and lock gates.
static func water_chunk(w: World, cx: int, cz: int) -> ArrayMesh:
	var b := MeshBuilder.new()
	var any := false
	var x0 := cx * World.CH; var z0 := cz * World.CH
	for z in range(z0, mini(z0 + World.CH, World.NZ)):
		for x in range(x0, mini(x0 + World.CH, World.NX)):
			var kind: int = w.canal[w.idx(x, z)]
			if kind == 0 or w.is_water(x, z): continue
			any = true
			var t := Vector2i(x, z)
			var y := w.water_y(t)
			var X0 := x * TS; var Z0 := z * TS; var X1 := X0 + TS; var Z1 := Z0 + TS
			if kind == World.LOCK:
				var ya := w.corner(x, z) - 0.6; var yb := w.corner(x + 1, z) - 0.6; var yc := w.corner(x + 1, z + 1) - 0.6; var yd := w.corner(x, z + 1) - 0.6
				b.quad("canal_water", Vector3(X0, ya, Z0), Vector3(X1, yb, Z0), Vector3(X1, yc, Z1), Vector3(X0, yd, Z1))
			else:
				b.quad("canal_water", Vector3(X0, y, Z0), Vector3(X1, y, Z0), Vector3(X1, y, Z1), Vector3(X0, y, Z1))
			# banks towards land: stone walls for canals and locks, earth for rivers
			var bank := "dirt" if kind == World.RIVER else "portal"
			for k in 4:
				var n: Vector2i = t + World.DIRS[k]
				if w.navigable(n): continue
				var d: Vector2i = World.DIRS[k]
				var cx2 := (x + 0.5 + d.x * 0.5) * TS; var cz2 := (z + 0.5 + d.y * 0.5) * TS
				var top := maxf(w.height_at(cx2, cz2), y + 0.4) + (0.25 if kind != World.RIVER else 0.0)
				var hw := TS * 0.5
				b.box(bank, bank, cx2 - (0.3 if d.x != 0 else hw), cx2 + (0.3 if d.x != 0 else hw), y - 2.0, top, cz2 - (0.3 if d.y != 0 else hw), cz2 + (0.3 if d.y != 0 else hw))
			# open ends towards other water: fill the step between beds
			for k3 in 4:
				var n3: Vector2i = t + World.DIRS[k3]
				if not w.navigable(n3) or w.canal[w.idx(n3.x, n3.y)] != 0: continue
				var d3: Vector2i = World.DIRS[k3]
				var ex := (x + 0.5 + d3.x * 0.5) * TS; var ez := (z + 0.5 + d3.y * 0.5) * TS
				b.box(bank, bank, ex - (0.2 if d3.x != 0 else 5.0), ex + (0.2 if d3.x != 0 else 5.0), minf(y - 2.0, World.SEA - 3.0), y - 0.3, ez - (0.2 if d3.y != 0 else 5.0), ez + (0.2 if d3.y != 0 else 5.0))
			if kind == World.LOCK:
				for k2 in 4:
					var n2: Vector2i = t + World.DIRS[k2]
					if not w.navigable(n2): continue
					var d2: Vector2i = World.DIRS[k2]
					var gx := (x + 0.5 + d2.x * 0.45) * TS; var gz := (z + 0.5 + d2.y * 0.45) * TS
					var gy := w.height_at(gx, gz) + 0.9
					b.box("bridge_wood", "bridge_wood", gx - (0.25 if d2.x != 0 else 4.5), gx + (0.25 if d2.x != 0 else 4.5), gy - 1.5, gy + 1.0, gz - (0.25 if d2.y != 0 else 4.5), gz + (0.25 if d2.y != 0 else 4.5))
	if not any: return null
	return b.commit()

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

## Truck loading ramp: a raised concrete dock with a canopy and orange edge.
static func ramp_mesh() -> ArrayMesh:
	if _vcache.has("ramp"):
		return _vcache["ramp"]
	var b := MeshBuilder.new()
	b.box("plain:0.62,0.62,0.6", "plain:0.62,0.62,0.6", -2.6, 2.6, 0.0, 1.1, -0.9, 0.6)
	b.box("plain:0.95,0.55,0.1", "plain:0.95,0.55,0.1", -2.6, 2.6, 1.1, 1.18, 0.5, 0.62)
	for x in [-2.4, 0.0, 2.4]:
		b.box("metal", "", x - 0.08, x + 0.08, 1.1, 4.0, -0.8, -0.65)
	b.box("stop_roof", "stop_roof", -2.8, 2.8, 4.0, 4.15, -1.0, 1.0)
	b.box("plain:0.55,0.4,0.25", "plain:0.55,0.4,0.25", -1.8, -0.6, 1.1, 2.0, -0.6, 0.2)
	var m := b.commit()
	_vcache["ramp"] = m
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
