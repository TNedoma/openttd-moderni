class_name World
extends RefCounted
## Map data: terrain heights, roads, buildings, stops, depots. Tile size TS metres; x to the east, z to the south.

static var NX := 160
static var NZ := 160
static var climate := 0          # 0 inland, 1 coast, 2 siberia
var preset_towns: Array = []      # from a custom map: {name, x, z, pop}
const TS := 10.0
const CH := 16          # chunk size in tiles
const SEA := 0.0
const DIR_N := 1        # -z
const DIR_E := 2        # +x
const DIR_S := 4        # +z
const DIR_W := 8        # -x
const DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const BITS := [1, 2, 4, 8]
## All eight directions: N E S W, then NE SE SW NW. Bit k of a mask = connection toward DIRS8[k].
const DIRS8 := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
const BITS8 := [1, 2, 4, 8, 16, 32, 64, 128]
const OPP8 := [2, 3, 0, 1, 6, 7, 4, 5]
const CARDINAL := 15

var heights := PackedFloat32Array()     # (N+1)^2 corner heights
var road := PackedByteArray()           # connection mask per tile
var rail := PackedByteArray()           # rail connection mask per tile
var building := PackedInt32Array()      # building index or -1
var stop := PackedInt32Array()          # stop index or -1
var depot := PackedInt32Array()         # depot index or -1
var industry := PackedInt32Array()      # industry index or -1
var buildings: Array = []               # Dictionary per building
## Rail signals: tile -> [type, dirs]. type 0 block, 1 path, 2 one-way path.
## dirs is a mask of BITS8: the signal applies to trains travelling in those headings.
var signals := {}
## Per tile: 0 = trees as the landscape grows them, 255 = cleared, 1..6 = trees planted by the player.
var tree_ovr := PackedByteArray()
var owned := {}                         # tile -> true, land bought by the player (towns do not build there)
var objects := {}                       # tile -> object kind (transmitter, lighthouse, headquarters)
const TREES_CLEARED := 255
## Bridges and tunnels. A link joins two end tiles along a straight cardinal line.
## {kind: "bridge"/"tunnel", way: "rail"/"road", a, b, k (heading a->b), type, ha, hb, deck}
var links: Array = []
var jumps := {}                         # end tile -> [heading, other end, link index]
var spans := {}                         # tile under a bridge or above a tunnel -> link index
const BRIDGE_TYPES := [
	{"name": "Dřevěný most", "max": 5, "speed": 50.0, "price": 60000, "from": 1800, "to": 1965},
	{"name": "Ocelový příhradový most", "max": 15, "speed": 110.0, "price": 170000, "from": 1870, "to": 9999},
	{"name": "Betonový most", "max": 25, "speed": 200.0, "price": 300000, "from": 1925, "to": 9999},
	{"name": "Visutý most", "max": 60, "speed": 250.0, "price": 650000, "from": 1950, "to": 9999},
]
const TUNNEL_PRICE := 260000            # per tile
const CLEAR_WAY := 7.0                  # clearance over roads, rails and water
var town_bridge := false                # a town is building its own low bridge
const CLEAR_LAND := 0.5
## Trams, road types, one-way roads and electrified track.
var tram := PackedByteArray()           # tram track connection mask per tile
var metro := PackedByteArray()          # underground metro connection mask per tile
var mstop := {}                         # tile -> stop index of a metro station
var road_type := PackedByteArray()      # 0 road, 1 dirt track, 2 expressway
var rail_el := PackedByteArray()        # 1 = electrified track
var oneway := {}                        # road tile -> the only heading allowed on it
var canal := PackedByteArray()          # 1 canal, 2 river, 3 lock (canal on a slope)
const CANAL := 1
const RIVER := 2
const LOCK := 3
const ROAD_TYPES := [
	{"name": "Silnice", "speed": 90.0, "cost": 4000, "from": 1800},
	{"name": "Prašná cesta", "speed": 30.0, "cost": 1500, "from": 1800},
	{"name": "Rychlostní silnice", "speed": 130.0, "cost": 12000, "from": 1955},
]
const URBAN_SPEED := 50.0
const SIG_BLOCK := 0
const SIG_PATH := 1
const SIG_ONEWAY := 2
var dirty_chunks := {}                  # Vector2i -> true
var rng := RandomNumberGenerator.new()
var forest := FastNoiseLite.new()
var farm := FastNoiseLite.new()
var plots := FastNoiseLite.new()

func _init(seed_value: int = 1, opts: Dictionary = {}) -> void:
	rng.seed = seed_value
	var custom: String = opts.get("map", "")
	var meta := {}
	if opts.get("skip_terrain", false):
		custom = ""
	if custom != "":
		meta = JSON.parse_string(FileAccess.get_file_as_string("res://maps/%s.json" % custom))
		NX = int(meta.nx); NZ = int(meta.nz)
		preset_towns = meta.towns
	else:
		NX = int(opts.get("nx", 160)); NZ = int(opts.get("nz", 160))
	climate = int(opts.get("climate", 0))
	heights.resize((NX + 1) * (NZ + 1))
	road.resize(NX * NZ)
	rail.resize(NX * NZ)
	building.resize(NX * NZ); building.fill(-1)
	stop.resize(NX * NZ); stop.fill(-1)
	depot.resize(NX * NZ); depot.fill(-1)
	industry.resize(NX * NZ); industry.fill(-1)
	tree_ovr.resize(NX * NZ)
	tram.resize(NX * NZ); metro.resize(NX * NZ); road_type.resize(NX * NZ); rail_el.resize(NX * NZ); canal.resize(NX * NZ)
	forest.seed = seed_value + 99; forest.frequency = 0.045
	farm.seed = seed_value + 5; farm.frequency = 0.02
	plots.seed = seed_value + 31; plots.noise_type = FastNoiseLite.TYPE_CELLULAR
	plots.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE; plots.frequency = 0.11
	plots.cellular_jitter = 0.6
	if opts.get("skip_terrain", false):
		pass
	elif custom != "":
		var f := FileAccess.open("res://maps/%s_height.dat" % custom, FileAccess.READ)
		var hmin := float(meta.hmin); var hr := float(meta.hrange)
		for i in heights.size():
			heights[i] = hmin + f.get_16() / 65535.0 * hr
		smooth_heights(2)
		_carve_rivers(meta.get("rivers", []))
	elif str(opts.get("heightmap", "")) != "" and _load_heightmap(str(opts.heightmap)):
		pass
	else:
		_generate_terrain(seed_value)

func _generate_terrain(seed_value: int) -> void:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.0075
	n.fractal_octaves = 3
	n.fractal_gain = 0.4
	var n2 := FastNoiseLite.new()
	n2.seed = seed_value + 17
	n2.frequency = 0.035
	var base: float = [9.0, 7.0, 11.0][climate]
	var amp: float = [16.0, 17.0, 20.0][climate]
	for z in NZ + 1:
		for x in NX + 1:
			var v := n.get_noise_2d(x, z)
			var h := base + v * amp + n2.get_noise_2d(x, z) * 0.7
			if climate == 1:
				h += (0.55 - float(z) / NZ) * 18.0
			if h > 2.0 and h < 14.0:
				h = 2.0 + (h - 2.0) * 0.55
			var edge: float = min(min(x, z), min(NX - x, NZ - z))
			if edge < 4:
				h = lerp(-4.0, h, edge / 4.0)
			heights[z * (NX + 1) + x] = h
	smooth_heights(2)

## Earthworks under a new road or track: the corners along the way are smoothed so the grade changes
## gradually (embankments and cuttings) instead of following every kink of the terrain.
func earthwork(path: Array, passes := 3) -> void:
	var cs := {}
	for t in path:
		for dz in [0, 1]:
			for dx in [0, 1]:
				cs[Vector2i(t.x + dx, t.y + dz)] = true
	var W := NX + 1
	for p in passes:
		var nh := {}
		for c in cs:
			if c.x <= 0 or c.y <= 0 or c.x >= NX or c.y >= NZ: continue
			var ok := true
			for dz in [-1, 0]:
				for dx in [-1, 0]:
					var t := Vector2i(c.x + dx, c.y + dz)
					var i := idx(t.x, t.y)
					if building[i] >= 0 or depot[i] >= 0 or industry[i] >= 0 or stop[i] >= 0 or objects.has(t) or jumps.has(t):
						ok = false
			if not ok: continue
			var acc := 0.0; var wsum := 0.0
			for dz in [-2, -1, 0, 1, 2]:
				for dx in [-2, -1, 0, 1, 2]:
					var wgt: float = 1.0 / (1.0 + dx * dx + dz * dz)
					acc += corner(c.x + dx, c.y + dz) * wgt; wsum += wgt
			var old := corner(c.x, c.y)
			var v := acc / wsum
			if old >= SEA + 0.6: v = maxf(v, SEA + 0.6)
			nh[c] = v
		for c in nh:
			heights[c.y * W + c.x] = nh[c]
			for dz in [-1, 0]:
				for dx in [-1, 0]:
					mark_dirty(c.x + dx, c.y + dz)

## Box blur of the corner heights: gentler, more realistic slopes (a few metres per tile at most).
## Real rivers of a custom map: each river is led through its waypoints along the lowest ground,
## its bed is cut so that it never climbs, and the tiles become river water (navigable).
func _carve_rivers(rivers: Array) -> void:
	var keep := {}
	for t in preset_towns:
		for dz in range(-3, 4):
			for dx in range(-3, 4): keep[Vector2i(int(t.x) + dx, int(t.z) + dz)] = true
	for rv in rivers:
		var pts: Array = rv.points
		var tiles: Array = []
		for i in range(pts.size() - 1):
			var seg := _lowest_path(Vector2i(int(pts[i][0]), int(pts[i][1])), Vector2i(int(pts[i + 1][0]), int(pts[i + 1][1])), keep)
			if not tiles.is_empty() and not seg.is_empty(): seg.remove_at(0)
			tiles.append_array(seg)
		var level := 1e9
		var wide: bool = int(rv.get("width", 1)) > 1
		for i in tiles.size():
			var t: Vector2i = tiles[i]
			level = maxf(minf(level, tile_min(t.x, t.y)), SEA + 0.8)
			var cells: Array = [t]
			if wide and i > 0:
				var d: Vector2i = t - tiles[i - 1]
				cells.append(t + (Vector2i(0, 1) if absi(d.x) >= absi(d.y) else Vector2i(1, 0)))
			for c in cells:
				if not inside(c.x, c.y) or c.x < 1 or c.y < 1 or c.x >= NX - 1 or c.y >= NZ - 1: continue
				for q in [c, c + Vector2i(1, 0), c + Vector2i(0, 1), c + Vector2i(1, 1)]:
					heights[q.y * (NX + 1) + q.x] = level
				canal[idx(c.x, c.y)] = RIVER
				tree_ovr[idx(c.x, c.y)] = TREES_CLEARED

func _lowest_path(a: Vector2i, b: Vector2i, keep: Dictionary) -> Array:
	var lo := Vector2i(maxi(1, mini(a.x, b.x) - 14), maxi(1, mini(a.y, b.y) - 14)); var hi := Vector2i(mini(NX - 2, maxi(a.x, b.x) + 14), mini(NZ - 2, maxi(a.y, b.y) + 14))
	var base := minf(tile_h(a.x, a.y), tile_h(b.x, b.y))
	var open: Array = [[0.0, a]]
	var cost := {a: 0.0}
	var came := {}
	while not open.is_empty():
		var cur: Array = open.pop_back()
		var p: Vector2i = cur[1]
		if p == b: break
		if float(cur[0]) > float(cost[p]) + 0.001: continue
		for k in 8:
			var n: Vector2i = p + DIRS8[k]
			if n.x < lo.x or n.y < lo.y or n.x > hi.x or n.y > hi.y: continue
			var c: float = float(cost[p]) + (1.0 if k < 4 else 1.42) * (1.0 + 0.45 * maxf(0.0, tile_h(n.x, n.y) - base)) + (40.0 if keep.has(n) else 0.0)
			if not cost.has(n) or c < float(cost[n]):
				cost[n] = c; came[n] = p
				var at := open.bsearch_custom([c, n], func(x, y): return x[0] > y[0])
				open.insert(at, [c, n])
	if not came.has(b) and a != b: return [a, b]
	var path: Array = [b]
	while came.has(path[0]): path.push_front(came[path[0]])
	# rivers run in four directions only, so ships and bridges fit: fill the diagonal steps
	var out: Array = [path[0]]
	for i in range(1, path.size()):
		var d: Vector2i = path[i] - path[i - 1]
		if d.x != 0 and d.y != 0: out.append(path[i - 1] + Vector2i(d.x, 0))
		out.append(path[i])
	return out

## Terrain from a greyscale picture (OpenTTD heightmap): black is sea, white is 130 m high.
func _load_heightmap(path: String) -> bool:
	var img := Image.new()
	if img.load(path) != OK: return false
	img.convert(Image.FORMAT_RGB8)
	img.resize(NX + 1, NZ + 1, Image.INTERPOLATE_BILINEAR)
	for z in NZ + 1:
		for x in NX + 1:
			var c := img.get_pixel(x, z)
			var lum := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
			heights[z * (NX + 1) + x] = (lum - 0.07) * 140.0 if lum > 0.07 else (lum - 0.07) * 60.0
	smooth_heights(2)
	return true

func smooth_heights(passes: int) -> void:
	var W := NX + 1; var H := NZ + 1
	for p in passes:
		var src := heights.duplicate()
		for z in range(1, H - 1):
			for x in range(1, W - 1):
				var acc := 0.0
				for dz in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						acc += src[(z + dz) * W + x + dx] * (4.0 if dx == 0 and dz == 0 else (2.0 if dx == 0 or dz == 0 else 1.0))
				heights[z * W + x] = acc / 16.0

func idx(x: int, z: int) -> int:
	return z * NX + x

func inside(x: int, z: int) -> bool:
	return x >= 0 and z >= 0 and x < NX and z < NZ

func corner(cx: int, cz: int) -> float:
	return heights[clampi(cz, 0, NZ) * (NX + 1) + clampi(cx, 0, NX)]

func set_corner(cx: int, cz: int, h: float) -> void:
	heights[cz * (NX + 1) + cx] = h
	for dz in [-1, 0]:
		for dx in [-1, 0]:
			mark_dirty(cx + dx, cz + dz)

func tile_min(x: int, z: int) -> float:
	return min(min(corner(x, z), corner(x + 1, z)), min(corner(x, z + 1), corner(x + 1, z + 1)))

func tile_max(x: int, z: int) -> float:
	return max(max(corner(x, z), corner(x + 1, z)), max(corner(x, z + 1), corner(x + 1, z + 1)))

func tile_h(x: int, z: int) -> float:
	return (corner(x, z) + corner(x + 1, z) + corner(x, z + 1) + corner(x + 1, z + 1)) * 0.25

func is_water(x: int, z: int) -> bool:
	return tile_min(x, z) < SEA + 0.3

func height_at(wx: float, wz: float) -> float:
	var fx := clampf(wx / TS, 0.0, NX - 0.001)
	var fz := clampf(wz / TS, 0.0, NZ - 0.001)
	var x := int(fx); var z := int(fz)
	var tx := fx - x; var tz := fz - z
	var h00 := corner(x, z); var h11 := corner(x + 1, z + 1)
	if tx >= tz:
		var h10 := corner(x + 1, z)
		return h00 + (h10 - h00) * tx + (h11 - h10) * tz
	var h01 := corner(x, z + 1)
	return h00 + (h11 - h01) * tx + (h01 - h00) * tz

func center(x: int, z: int) -> Vector3:
	var wx := (x + 0.5) * TS
	var wz := (z + 0.5) * TS
	return Vector3(wx, height_at(wx, wz), wz)

func mark_dirty(x: int, z: int) -> void:
	if x < 0 or z < 0 or x >= NX or z >= NZ:
		return
	dirty_chunks[Vector2i(x / CH, z / CH)] = true

func is_free(x: int, z: int) -> bool:
	if not inside(x, z):
		return false
	var i := idx(x, z)
	return canal[i] == 0 and tram[i] == 0 and road[i] == 0 and rail[i] == 0 and building[i] < 0 and depot[i] < 0 and industry[i] < 0 and not objects.has(Vector2i(x, z))

func can_have_road(x: int, z: int) -> bool:
	if not inside(x, z) or is_water(x, z):
		return false
	var i := idx(x, z)
	if canal[i] != 0: return false
	if building[i] >= 0 or depot[i] >= 0 or industry[i] >= 0:
		return false
	var rl := rail[i]
	if rl != 0 and rl != (DIR_N | DIR_S) and rl != (DIR_E | DIR_W):
		return false
	return tile_max(x, z) - tile_min(x, z) < 4.5 or jumps.has(Vector2i(x, z))

func can_build_lot(x: int, z: int) -> bool:
	return is_free(x, z) and not spans.has(Vector2i(x, z)) and not corner_used(x, z) and not is_water(x, z) and tile_max(x, z) - tile_min(x, z) < 5.0

func flatten(x: int, z: int) -> void:
	var h := maxf(tile_h(x, z), SEA + 0.6)
	for c in [Vector2i(x, z), Vector2i(x + 1, z), Vector2i(x, z + 1), Vector2i(x + 1, z + 1)]:
		set_corner(c.x, c.y, h)

## Is anything built on tile t that a change of the ground would break?
func has_structure(t: Vector2i) -> bool:
	if not inside(t.x, t.y): return false
	var i := idx(t.x, t.y)
	return road[i] != 0 or rail[i] != 0 or building[i] >= 0 or depot[i] >= 0 or industry[i] >= 0 or stop[i] >= 0 or objects.has(t) or spans.has(t) or canal[i] != 0 or tram[i] != 0

## Can corner c (corner coordinates) be moved? All four tiles around it must be bare.
func corner_movable(c: Vector2i) -> bool:
	if c.x <= 0 or c.y <= 0 or c.x >= NX or c.y >= NZ: return false
	for dz in [-1, 0]:
		for dx in [-1, 0]:
			if has_structure(c + Vector2i(dx, dz)): return false
	return true

## A diagonal link between a and b squeezes past the two tiles sharing its corner.
func diagonal_clear(a: Vector2i, b: Vector2i) -> bool:
	for t in [Vector2i(a.x, b.y), Vector2i(b.x, a.y)]:
		if inside(t.x, t.y) and (building[idx(t.x, t.y)] >= 0 or depot[idx(t.x, t.y)] >= 0 or industry[idx(t.x, t.y)] >= 0):
			return false
	return true

## True if a diagonal road or rail passes one of this tile's corners.
func corner_used(x: int, z: int) -> bool:
	for c in [[1, 0, 128 | 64], [-1, 0, 16 | 32]]:
		var px: int = x + c[0]
		if inside(px, z) and ((road[idx(px, z)] | rail[idx(px, z)]) & int(c[2])) != 0:
			return true
	return false

## Connect two neighbouring tiles (8 directions) with a road. Returns false if not possible.
func connect_tiles(a: Vector2i, b: Vector2i) -> bool:
	var k := DIRS8.find(b - a)
	if k < 0 or not can_have_road(a.x, a.y) or not can_have_road(b.x, b.y):
		return false
	if k >= 4 and not diagonal_clear(a, b):
		return false
	road[idx(a.x, a.y)] |= BITS8[k]
	road[idx(b.x, b.y)] |= BITS8[OPP8[k]]
	mark_dirty(a.x, a.y); mark_dirty(b.x, b.y)
	if k >= 4:
		mark_dirty(a.x, b.y); mark_dirty(b.x, a.y)
	return true

## Path for dragging from a to b: diagonal first, then straight (8 directions).
func plan_road(a: Vector2i, b: Vector2i) -> Array:
	var path: Array = [a]
	var p := a
	while p != b:
		p = p + Vector2i(signi(b.x - p.x), signi(b.y - p.y)); path.append(p)
	return path

func road_path_ok(path: Array) -> bool:
	for i in path.size():
		var p: Vector2i = path[i]
		if not can_have_road(p.x, p.y):
			return false
		if i > 0 and (p - path[i - 1]).x != 0 and (p - path[i - 1]).y != 0 and not diagonal_clear(path[i - 1], p):
			return false
	return true

func build_road_path(path: Array) -> int:
	var added := 0
	for i in path.size():
		var p: Vector2i = path[i]
		if road[idx(p.x, p.y)] == 0:
			added += 1
		if i > 0:
			connect_tiles(path[i - 1], p)
		elif path.size() == 1:
			mark_dirty(p.x, p.y)
	# join loose track ends that point at the new track (for example the end of a platform)
	for e in ([path[0], path[path.size() - 1]] if not path.is_empty() else []):
		for k in 8:
			var n: Vector2i = e + DIRS8[k]
			if not inside(n.x, n.y) or path.has(n): continue
			var nm := rail[idx(n.x, n.y)]
			if nm & BITS8[OPP8[k]] and (rail[idx(e.x, e.y)] & BITS8[k]) == 0 and rail_arm_ok(rail[idx(e.x, e.y)], k):
				if k >= 4 and not diagonal_clear(e, n): continue
				rail[idx(e.x, e.y)] |= BITS8[k]
				mark_dirty(e.x, e.y)
	return added

func remove_road(x: int, z: int) -> bool:
	if not inside(x, z) or road[idx(x, z)] == 0 or stop[idx(x, z)] >= 0:
		return false
	if jumps.has(Vector2i(x, z)): remove_link(int(jumps[Vector2i(x, z)][2]))
	for k in 8:
		var n: Vector2i = Vector2i(x, z) + DIRS8[k]
		if inside(n.x, n.y):
			road[idx(n.x, n.y)] &= ~BITS8[OPP8[k]]
			mark_dirty(n.x, n.y)
	road[idx(x, z)] = 0
	road_type[idx(x, z)] = 0
	oneway.erase(Vector2i(x, z))
	mark_dirty(x, z)
	return true

func road_neighbors(p: Vector2i, layer := "road") -> Array:
	var out: Array = []
	if layer == "metro":
		var mm: int = metro[idx(p.x, p.y)]
		for k in 8:
			if mm & BITS8[k]: out.append(p + DIRS8[k])
		return out
	var m: int = road[idx(p.x, p.y)] if layer == "road" else tram[idx(p.x, p.y)]
	for k in 8:
		if m & BITS8[k]:
			out.append(step_to(p, k))
	return out

# ------------------------------------------------------------------ water transport

## Ships sail on the sea, lakes, canals, rivers and through locks.
func navigable(t: Vector2i) -> bool:
	if not inside(t.x, t.y): return false
	return is_water(t.x, t.y) or canal[idx(t.x, t.y)] != 0

## Height of the water surface on tile t.
func water_y(t: Vector2i) -> float:
	if not inside(t.x, t.y) or is_water(t.x, t.y): return SEA
	return tile_min(t.x, t.y) - 0.6 if canal[idx(t.x, t.y)] != LOCK else tile_h(t.x, t.y) - 0.6

## Can a canal (or river) be dug on tile t? Locks go on a straight slope.
func can_have_canal(t: Vector2i) -> bool:
	if not inside(t.x, t.y) or is_water(t.x, t.y) or canal[idx(t.x, t.y)] != 0: return false
	if has_structure(t) or owned.has(t): return false
	return tile_max(t.x, t.y) - tile_min(t.x, t.y) < 4.0

## A* for ships: 8 directions, no cutting corners past land, across aqueducts.
func find_water_path(a: Vector2i, goals: Dictionary) -> Array:
	if not navigable(a) or goals.is_empty(): return []
	var goal_any: Vector2i = goals.keys()[0]
	var heap: Array = [[0.0, a]]
	var came := {}
	var g := {a: 0.0}
	var closed := {}
	var steps := 0
	while not heap.is_empty() and steps < 400000:
		steps += 1
		var cur: Vector2i = _heap_pop(heap)[1]
		if closed.has(cur): continue
		if goals.has(cur) and cur != a:
			var path: Array = [cur]
			while came.has(cur):
				cur = came[cur]; path.push_front(cur)
			return path
		closed[cur] = true
		var nbs: Array = []
		for k in 8:
			var n: Vector2i = cur + DIRS8[k]
			if not navigable(n): continue
			if k >= 4 and (not navigable(Vector2i(n.x, cur.y)) or not navigable(Vector2i(cur.x, n.y))): continue
			# a lock is entered and left only along the slope
			if canal[idx(n.x, n.y)] == LOCK and k >= 4: continue
			nbs.append(n)
		if jumps.has(cur) and links[int(jumps[cur][2])].way == "water":
			nbs.append(jumps[cur][1])
		for n in nbs:
			if closed.has(n): continue
			var d: float = Vector2(n - cur).length()
			var ng: float = g[cur] + d + (2.0 if canal[idx(n.x, n.y)] == LOCK else 0.0)
			if ng < g.get(n, INF):
				came[n] = cur; g[n] = ng
				var hx: int = absi(n.x - goal_any.x); var hz: int = absi(n.y - goal_any.y)
				_heap_push(heap, [ng + maxi(hx, hz) + 0.41 * mini(hx, hz), n])
	return []

## Tram track: on a road, or on bare land like a road.
func can_have_tram(x: int, z: int) -> bool:
	if not inside(x, z): return false
	if road[idx(x, z)] != 0: return true
	return can_have_road(x, z)

func tram_path_ok(path: Array) -> bool:
	for i in path.size():
		var p: Vector2i = path[i]
		if not can_have_tram(p.x, p.y): return false
		if i > 0 and (p - path[i - 1]).x != 0 and (p - path[i - 1]).y != 0 and not diagonal_clear(path[i - 1], p): return false
	return true

func build_tram_path(path: Array) -> int:
	var added := 0
	for i in path.size():
		var p: Vector2i = path[i]
		if tram[idx(p.x, p.y)] == 0: added += 1
		if i > 0:
			var k := DIRS8.find(p - path[i - 1])
			tram[idx(path[i - 1].x, path[i - 1].y)] |= BITS8[k]
			tram[idx(p.x, p.y)] |= BITS8[OPP8[k]]
		tree_ovr[idx(p.x, p.y)] = TREES_CLEARED
		mark_dirty(p.x, p.y)
	return added

## Underground metro: tunnels run under anything, even water and buildings.
func build_metro_path(path: Array) -> int:
	var added := 0
	for i in path.size():
		var p: Vector2i = path[i]
		if metro[idx(p.x, p.y)] == 0: added += 1
		if i > 0:
			var k := DIRS8.find(p - path[i - 1])
			metro[idx(path[i - 1].x, path[i - 1].y)] |= BITS8[k]
			metro[idx(p.x, p.y)] |= BITS8[OPP8[k]]
	return added

func remove_metro(x: int, z: int) -> bool:
	if not inside(x, z) or metro[idx(x, z)] == 0: return false
	for k in 8:
		if metro[idx(x, z)] & BITS8[k]:
			var n: Vector2i = Vector2i(x, z) + DIRS8[k]
			if inside(n.x, n.y): metro[idx(n.x, n.y)] &= ~BITS8[OPP8[k]]
	metro[idx(x, z)] = 0
	return true

func remove_tram(x: int, z: int) -> bool:
	if not inside(x, z) or tram[idx(x, z)] == 0: return false
	for k in 8:
		var n: Vector2i = Vector2i(x, z) + DIRS8[k]
		if inside(n.x, n.y):
			tram[idx(n.x, n.y)] &= ~BITS8[OPP8[k]]
			mark_dirty(n.x, n.y)
	tram[idx(x, z)] = 0
	mark_dirty(x, z)
	return true

## Speed limit in km/h for road vehicles on tile t.
var slow_zones: Array = []              # [centre, radius] of towns with road works
func road_speed(t: Vector2i, urban: bool) -> float:
	if not inside(t.x, t.y): return 90.0
	var v: float = ROAD_TYPES[road_type[idx(t.x, t.y)]].speed
	for z in slow_zones:
		if (Vector2(t) - Vector2(z[0])).length() <= float(z[1]): return 15.0
	if urban and road_type[idx(t.x, t.y)] != 2: v = minf(v, URBAN_SPEED)
	return v

## Next tile when leaving tile p with heading k: across a bridge or tunnel the other end.
func step_to(p: Vector2i, k: int) -> Vector2i:
	if jumps.has(p) and int(jumps[p][0]) == k:
		return jumps[p][1]
	return p + DIRS8[k]

## Check a bridge or tunnel from a to b. Returns {} with link_error set, or the link without type.
var link_error := ""
func plan_link(a: Vector2i, b: Vector2i, kind: String, way: String) -> Dictionary:
	link_error = ""
	if a == b or (a.x != b.x and a.y != b.y):
		link_error = "Most i tunel vedou rovně ve směru sever–jih nebo východ–západ."; return {}
	var k := DIRS8.find(Vector2i(signi(b.x - a.x), signi(b.y - a.y)))
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	if n < 2:
		link_error = "Mezi konci musí být aspoň jedno políčko."; return {}
	for e in [a, b]:
		if not inside(e.x, e.y) or is_water(e.x, e.y) or jumps.has(e) or stop[idx(e.x, e.y)] >= 0:
			link_error = "Konec nemůže být ve vodě, na nádraží ani na jiném mostě."; return {}
		if way == "water":
			if canal[idx(e.x, e.y)] != CANAL:
				link_error = "Akvadukt začíná a končí na kanálu."; return {}
			continue
		var m: int = rail[idx(e.x, e.y)] if way == "rail" else road[idx(e.x, e.y)]
		var axis: int = BITS8[k] | BITS8[OPP8[k]]
		if m != 0 and (m & ~axis) != 0:
			link_error = "Konec mostu nebo tunelu musí být na rovném úseku."; return {}
		if m == 0:
			# bridge heads and tunnel portals may sit on a slope
			var ie := idx(e.x, e.y)
			if building[ie] >= 0 or depot[ie] >= 0 or industry[ie] >= 0 or objects.has(e) or spans.has(e):
				link_error = "Na konci překáží stavba."; return {}
		if (rail[idx(e.x, e.y)] != 0 and way == "road") or (road[idx(e.x, e.y)] != 0 and way == "rail"):
			link_error = "Konec nemůže být na přejezdu."; return {}
	var ha := tile_h(a.x, a.y); var hb := tile_h(b.x, b.y)
	var mids: Array = []
	for i in range(1, n):
		var t: Vector2i = a + DIRS8[k] * i
		if spans.has(t) or jumps.has(t):
			link_error = "Most nebo tunel nemůže křížit jiný most nebo tunel."; return {}
		mids.append(t)
	var deck := maxf(ha, hb)
	if kind == "bridge":
		for t in mids:
			var i2 := idx(t.x, t.y)
			if building[i2] >= 0 or industry[i2] >= 0 or depot[i2] >= 0 or objects.has(t):
				link_error = "Pod mostem stojí budova."; return {}
			var need := CLEAR_WAY if (road[i2] != 0 or rail[i2] != 0 or stop[i2] >= 0 or is_water(t.x, t.y)) else CLEAR_LAND
			if canal[i2] != 0 or (town_bridge and is_water(t.x, t.y)): need = 0.5          # rivers and canals lie in a cut below the banks: a low bridge is enough
			deck = maxf(deck, maxf(tile_max(t.x, t.y), SEA) + need)
		if deck - minf(ha, hb) > 1.2:
			link_error = "Most by musel být o %d m výš než konec, nájezd by byl moc prudký. Postav ho ze svahu, nebo terén u konců zvedej postupně (W)." % int(ceil(deck - minf(ha, hb)))
			return {}
	else:
		if absf(hb - ha) / (n * TS) > 0.08:
			link_error = "Tunel by stoupal o %d %%, nejvýš jde 8 %%. Prodluž ho nebo vyrovnej výšku portálů." % int(ceil(absf(hb - ha) / (n * TS) * 100.0))
			return {}
		for i in mids.size():
			var t2: Vector2i = mids[i]
			var y := lerpf(ha, hb, float(i + 1) / n)
			if tile_min(t2.x, t2.y) - y < 4.0 or is_water(t2.x, t2.y):
				link_error = "Nad tunelem musí být aspoň 4 m země. Tunel patří do kopce."; return {}
	return {"kind": kind, "way": way, "a": a, "b": b, "k": k, "type": 0, "ha": ha, "hb": hb, "deck": deck, "n": n}

func add_link(l: Dictionary) -> int:
	var li := links.size()
	links.append(l)
	_index_link(li)
	if l.way == "water":
		mark_dirty(l.a.x, l.a.y); mark_dirty(l.b.x, l.b.y)
		return li
	var m: int = BITS8[l.k]; var mo: int = BITS8[OPP8[l.k]]
	var arr := rail if l.way == "rail" else road
	arr[idx(l.a.x, l.a.y)] |= m
	arr[idx(l.b.x, l.b.y)] |= mo
	tree_ovr[idx(l.a.x, l.a.y)] = TREES_CLEARED; tree_ovr[idx(l.b.x, l.b.y)] = TREES_CLEARED
	if l.way == "rail": rail = arr
	else: road = arr
	mark_dirty(l.a.x, l.a.y); mark_dirty(l.b.x, l.b.y)
	return li

func _index_link(li: int) -> void:
	var l: Dictionary = links[li]
	if l.is_empty(): return
	jumps[l.a] = [l.k, l.b, li]
	jumps[l.b] = [OPP8[l.k], l.a, li]
	for i in range(1, int(l.n)):
		spans[l.a + DIRS8[l.k] * i] = li

func reindex_links() -> void:
	jumps.clear(); spans.clear()
	for li in links.size(): _index_link(li)

func remove_link(li: int) -> void:
	var l: Dictionary = links[li]
	if l.is_empty(): return
	if l.way == "water":
		links[li] = {}; reindex_links(); return
	var arr := rail if l.way == "rail" else road
	arr[idx(l.a.x, l.a.y)] &= ~BITS8[l.k]
	arr[idx(l.b.x, l.b.y)] &= ~BITS8[OPP8[l.k]]
	if l.way == "rail": rail = arr
	else: road = arr
	links[li] = {}
	reindex_links()
	mark_dirty(l.a.x, l.a.y); mark_dirty(l.b.x, l.b.y)

## Height of the way at the edge of end tile e where it enters the bridge or tunnel.
func link_edge_y(li: int, e: Vector2i) -> float:
	var l: Dictionary = links[li]
	if l.kind == "bridge": return float(l.deck)
	return float(l.ha) if e == l.a else float(l.hb)

func link_speed(li: int) -> float:
	var l: Dictionary = links[li]
	if l.kind == "tunnel": return 999.0
	return float(BRIDGE_TYPES[int(l.type)].speed)

## A* over the road network (binary heap). Returns tile list from a to b inclusive, or [] if unreachable.
func find_path(a: Vector2i, b: Vector2i, layer := "road") -> Array:
	var lay: PackedByteArray = road if layer == "road" else (metro if layer == "metro" else tram)
	if not inside(a.x, a.y) or not inside(b.x, b.y) or lay[idx(a.x, a.y)] == 0 or lay[idx(b.x, b.y)] == 0:
		return []
	if a == b:
		return [a]
	var heap: Array = [[0.0, a]]
	var came := {}
	var g := {a: 0.0}
	var closed := {}
	while not heap.is_empty():
		var top: Array = _heap_pop(heap)
		var cur: Vector2i = top[1]
		if closed.has(cur):
			continue
		if cur == b:
			var path: Array = [cur]
			while came.has(cur):
				cur = came[cur]; path.push_front(cur)
			return path
		closed[cur] = true
		for nb in road_neighbors(cur, layer):
			if not inside(nb.x, nb.y) or closed.has(nb):
				continue
			if layer == "road" and not oneway.is_empty():
				var hk := DIRS8.find(Vector2i(signi(nb.x - cur.x), signi(nb.y - cur.y)))
				if (oneway.has(cur) and int(oneway[cur]) != hk) or (oneway.has(nb) and int(oneway[nb]) != hk):
					continue
			var ng: float = g[cur] + (1.0 if nb.x == cur.x or nb.y == cur.y else 1.41) * maxf(1.0, float(maxi(absi(nb.x - cur.x), absi(nb.y - cur.y))))
			if ng < g.get(nb, INF):
				came[nb] = cur; g[nb] = ng
				var hx: int = absi(nb.x - b.x); var hz: int = absi(nb.y - b.y)
				_heap_push(heap, [ng + maxi(hx, hz) + 0.41 * mini(hx, hz), nb])
	return []

func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if h[p][0] <= h[i][0]:
			break
		var t = h[p]; h[p] = h[i]; h[i] = t; i = p

func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1; var r := l + 1; var m := i
			if l < h.size() and h[l][0] < h[m][0]: m = l
			if r < h.size() and h[r][0] < h[m][0]: m = r
			if m == i: break
			var t = h[m]; h[m] = h[i]; h[i] = t; i = m
	return top

# ------------------------------------------------------------------ rails

func can_have_rail(x: int, z: int) -> bool:
	if not inside(x, z) or is_water(x, z):
		return false
	var i := idx(x, z)
	if canal[i] != 0: return false
	if building[i] >= 0 or depot[i] >= 0 or stop[i] >= 0 or industry[i] >= 0:
		return false
	# level crossings only over straight roads
	var r := road[i]
	if r != 0 and r != (DIR_N | DIR_S) and r != (DIR_E | DIR_W):
		return false
	return tile_max(x, z) - tile_min(x, z) < 3.0 or jumps.has(Vector2i(x, z))

## Would adding arm k to mask m make a corner sharper than 45 degrees with nothing to continue from?
## A new arm is fine on an empty tile or when it continues an existing arm in a gentle curve.
static func rail_arm_ok(m: int, k: int) -> bool:
	if m == 0 or (m & BITS8[k]) != 0:
		return true
	var d1: Vector2i = DIRS8[k]
	for j in 8:
		if m & BITS8[j]:
			var d0: Vector2i = DIRS8[j]
			if Vector2(d0.x, d0.y).normalized().dot(Vector2(d1.x, d1.y).normalized()) < -0.6:
				return true
	return false

var rail_error := ""

func rail_path_ok(path: Array) -> bool:
	rail_error = ""
	var tmp := {}
	for i in path.size():
		var p: Vector2i = path[i]
		if not can_have_rail(p.x, p.y):
			return false
		var r := road[idx(p.x, p.y)]
		if r != 0:
			# must cross the road at a right angle
			var d: Vector2i = (path[i + 1] - p) if i + 1 < path.size() else (p - path[i - 1] if i > 0 else Vector2i(1, 0))
			if d.x != 0 and d.y != 0:
				return false
			if (d.x != 0 and r != (DIR_N | DIR_S)) or (d.y != 0 and r != (DIR_E | DIR_W)):
				return false
			if i > 0 and i + 1 < path.size() and (path[i + 1] - p) != (p - path[i - 1]):
				return false
		if i > 0:
			var q: Vector2i = path[i - 1]
			if (p - q).x != 0 and (p - q).y != 0 and not diagonal_clear(q, p):
				return false
			# no right angles: track may only bend by 45 degrees
			var k := DIRS8.find(p - q)
			var mq: int = tmp.get(q, rail[idx(q.x, q.y)])
			var mp: int = tmp.get(p, rail[idx(p.x, p.y)])
			if not rail_arm_ok(mq, k) or not rail_arm_ok(mp, OPP8[k]):
				rail_error = "Koleje nejdou stavět do pravého úhlu. Oblouk může být nejvýš 45°, odbočka musí plynule navazovat."
				return false
			tmp[q] = mq | BITS8[k]; tmp[p] = mp | BITS8[OPP8[k]]
	return true

func build_rail_path(path: Array) -> int:
	var added := 0
	for i in path.size():
		var p: Vector2i = path[i]
		if rail[idx(p.x, p.y)] == 0:
			added += 1
		if i > 0:
			var k := DIRS8.find(p - path[i - 1])
			rail[idx(path[i - 1].x, path[i - 1].y)] |= BITS8[k]
			rail[idx(p.x, p.y)] |= BITS8[OPP8[k]]
			mark_dirty(path[i - 1].x, p.y); mark_dirty(p.x, path[i - 1].y)
		mark_dirty(p.x, p.y)
	return added

func remove_rail(x: int, z: int) -> bool:
	if not inside(x, z) or rail[idx(x, z)] == 0:
		return false
	if jumps.has(Vector2i(x, z)): remove_link(int(jumps[Vector2i(x, z)][2]))
	for k in 8:
		var n: Vector2i = Vector2i(x, z) + DIRS8[k]
		if inside(n.x, n.y):
			rail[idx(n.x, n.y)] &= ~BITS8[OPP8[k]]
			mark_dirty(n.x, n.y)
	rail[idx(x, z)] = 0
	rail_el[idx(x, z)] = 0
	signals.erase(Vector2i(x, z))
	mark_dirty(x, z)
	return true

## The two headings of a straight piece of track, or [] when the tile is not straight track.
func straight_axis(t: Vector2i) -> Array:
	if not inside(t.x, t.y): return []
	var m := rail[idx(t.x, t.y)]
	for k in 4:
		var a: int = [0, 1, 4, 5][k]
		if m == (BITS8[a] | BITS8[OPP8[a]]):
			return [a, OPP8[a]]
	return []

## Does a signal on tile t stop a train that travels with heading k?
func signal_stops(t: Vector2i, k: int) -> bool:
	if not signals.has(t) or k < 0: return false
	return (int(signals[t][1]) & BITS8[k]) != 0

## The block behind a block signal: track reachable from tile t without passing another signal.
func signal_block(t: Vector2i, limit := 400) -> Array:
	var out: Array = []
	var seen := {t: true}
	var todo: Array = [t]
	while not todo.is_empty() and out.size() < limit:
		var c: Vector2i = todo.pop_back()
		out.append(c)
		if signals.has(c) and c != t: continue
		var m := rail[idx(c.x, c.y)]
		for k in 8:
			if m & BITS8[k]:
				var n: Vector2i = step_to(c, k)
				if inside(n.x, n.y) and not seen.has(n) and rail[idx(n.x, n.y)] != 0:
					seen[n] = true; todo.append(n)
	return out

# ------------------------------------------------------------------ scenery

func forest_density(x: int, z: int) -> float:
	return forest.get_noise_2d(x, z) * 0.5 + 0.5

## Field type 0..4 for farm land, -1 elsewhere.
func field_id(x: int, z: int) -> int:
	if not inside(x, z) or tile_max(x, z) - tile_min(x, z) > 1.6 or tile_min(x, z) < SEA + 1.6 or tile_max(x, z) > 20.0:
		return -1
	if climate == 2 or farm.get_noise_2d(x, z) < 0.05 or forest_density(x, z) > 0.5:
		return -1
	return int(absf(plots.get_noise_2d(x, z)) * 97.0) % 5

## Route for a train: A* over (tile, heading) so that turns are at most 45 degrees.
## goals: Dictionary of goal tiles; avoid: Dictionary of tiles taken by other trains.
## heading: direction index the train currently faces, or -1 if it may leave either way.
func find_rail_path(a: Vector2i, goals: Dictionary, avoid: Dictionary = {}, heading := -1, electric := false) -> Array:
	if not inside(a.x, a.y) or rail[idx(a.x, a.y)] == 0 or goals.is_empty():
		return []
	var start := [a, heading]
	var heap: Array = [[0.0, start]]
	var came := {}
	var g := {start: 0.0}
	var closed := {}
	var goal_any: Vector2i = goals.keys()[0]
	var steps := 0
	while not heap.is_empty() and steps < 60000:
		steps += 1
		var cur: Array = _heap_pop(heap)[1]
		if closed.has(cur):
			continue
		var ct: Vector2i = cur[0]
		if goals.has(ct) and ct != a:
			var path: Array = [ct]
			var k: Array = cur
			while came.has(k):
				k = came[k]; path.push_front(k[0])
			return path
		closed[cur] = true
		var m := rail[idx(ct.x, ct.y)]
		for k2 in 8:
			if not (m & BITS8[k2]):
				continue
			if int(cur[1]) >= 0:
				var d0: Vector2i = DIRS8[int(cur[1])]; var d1: Vector2i = DIRS8[k2]
				if Vector2(d0.x, d0.y).normalized().dot(Vector2(d1.x, d1.y).normalized()) < 0.6:
					continue
			var nt: Vector2i = step_to(ct, k2)
			if not inside(nt.x, nt.y) or avoid.has(nt):
				continue
			if electric and rail_el[idx(nt.x, nt.y)] == 0:
				continue
			if signals.has(nt) and int(signals[nt][0]) == SIG_ONEWAY and (int(signals[nt][1]) & BITS8[k2]) == 0:
				continue
			var nk := [nt, k2]
			if closed.has(nk):
				continue
			var ng: float = g[cur] + (1.0 if k2 < 4 else 1.41) * maxf(1.0, float(maxi(absi(nt.x - ct.x), absi(nt.y - ct.y))))
			if ng < g.get(nk, INF):
				came[nk] = cur; g[nk] = ng
				_heap_push(heap, [ng + maxi(absi(nt.x - goal_any.x), absi(nt.y - goal_any.y)) * 0.5, nk])
	return []
