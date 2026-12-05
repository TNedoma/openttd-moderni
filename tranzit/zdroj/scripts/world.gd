class_name World
extends RefCounted
## Map data: terrain heights, roads, buildings, stops, depots. Tile size TS metres; x to the east, z to the south.

const N := 160
const TS := 10.0
const CH := 16          # chunk size in tiles
const SEA := 0.0
const DIR_N := 1        # -z
const DIR_E := 2        # +x
const DIR_S := 4        # +z
const DIR_W := 8        # -x
const DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const BITS := [1, 2, 4, 8]

var heights := PackedFloat32Array()     # (N+1)^2 corner heights
var road := PackedByteArray()           # connection mask per tile
var building := PackedInt32Array()      # building index or -1
var stop := PackedInt32Array()          # stop index or -1
var depot := PackedInt32Array()         # depot index or -1
var buildings: Array = []               # Dictionary per building
var dirty_chunks := {}                  # Vector2i -> true
var rng := RandomNumberGenerator.new()

func _init(seed_value: int = 1) -> void:
	rng.seed = seed_value
	heights.resize((N + 1) * (N + 1))
	road.resize(N * N)
	building.resize(N * N); building.fill(-1)
	stop.resize(N * N); stop.fill(-1)
	depot.resize(N * N); depot.fill(-1)
	_generate_terrain(seed_value)

func _generate_terrain(seed_value: int) -> void:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.012
	n.fractal_octaves = 4
	var n2 := FastNoiseLite.new()
	n2.seed = seed_value + 17
	n2.frequency = 0.035
	for z in N + 1:
		for x in N + 1:
			var v := n.get_noise_2d(x, z)
			var h := 9.0 + v * 24.0 + n2.get_noise_2d(x, z) * 2.0
			# soften the plains so towns have room
			if h > 2.0 and h < 14.0:
				h = 2.0 + (h - 2.0) * 0.55
			# edge of the map slopes into the sea a little
			var edge: float = min(min(x, z), min(N - x, N - z))
			if edge < 4:
				h = lerp(-4.0, h, edge / 4.0)
			heights[z * (N + 1) + x] = h

func idx(x: int, z: int) -> int:
	return z * N + x

func inside(x: int, z: int) -> bool:
	return x >= 0 and z >= 0 and x < N and z < N

func corner(cx: int, cz: int) -> float:
	return heights[clampi(cz, 0, N) * (N + 1) + clampi(cx, 0, N)]

func set_corner(cx: int, cz: int, h: float) -> void:
	heights[cz * (N + 1) + cx] = h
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
	var fx := clampf(wx / TS, 0.0, N - 0.001)
	var fz := clampf(wz / TS, 0.0, N - 0.001)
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
	if x < 0 or z < 0 or x >= N or z >= N:
		return
	dirty_chunks[Vector2i(x / CH, z / CH)] = true

func is_free(x: int, z: int) -> bool:
	if not inside(x, z):
		return false
	var i := idx(x, z)
	return road[i] == 0 and building[i] < 0 and depot[i] < 0

func can_have_road(x: int, z: int) -> bool:
	if not inside(x, z) or is_water(x, z):
		return false
	var i := idx(x, z)
	if building[i] >= 0 or depot[i] >= 0:
		return false
	return tile_max(x, z) - tile_min(x, z) < 4.5

func can_build_lot(x: int, z: int) -> bool:
	return is_free(x, z) and not is_water(x, z) and tile_max(x, z) - tile_min(x, z) < 5.0

func flatten(x: int, z: int) -> void:
	var h := maxf(tile_h(x, z), SEA + 0.6)
	for c in [Vector2i(x, z), Vector2i(x + 1, z), Vector2i(x, z + 1), Vector2i(x + 1, z + 1)]:
		set_corner(c.x, c.y, h)

## Connect two neighbouring tiles with a road. Returns false if not possible.
func connect_tiles(a: Vector2i, b: Vector2i) -> bool:
	var d := b - a
	var k := DIRS.find(d)
	if k < 0 or not can_have_road(a.x, a.y) or not can_have_road(b.x, b.y):
		return false
	road[idx(a.x, a.y)] |= BITS[k]
	road[idx(b.x, b.y)] |= BITS[(k + 2) % 4]
	mark_dirty(a.x, a.y); mark_dirty(b.x, b.y)
	return true

## Build a straight or L-shaped road from a to b. Returns number of new tiles (or -1 if blocked).
func plan_road(a: Vector2i, b: Vector2i) -> Array:
	var path: Array = [a]
	var p := a
	while p.x != b.x:
		p = p + Vector2i(signi(b.x - p.x), 0); path.append(p)
	while p.y != b.y:
		p = p + Vector2i(0, signi(b.y - p.y)); path.append(p)
	return path

func road_path_ok(path: Array) -> bool:
	for p in path:
		if not can_have_road(p.x, p.y):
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
	return added

func remove_road(x: int, z: int) -> bool:
	if not inside(x, z) or road[idx(x, z)] == 0 or stop[idx(x, z)] >= 0:
		return false
	for k in 4:
		var n: Vector2i = Vector2i(x, z) + DIRS[k]
		if inside(n.x, n.y):
			road[idx(n.x, n.y)] &= ~BITS[(k + 2) % 4]
			mark_dirty(n.x, n.y)
	road[idx(x, z)] = 0
	mark_dirty(x, z)
	return true

func road_neighbors(p: Vector2i) -> Array:
	var out: Array = []
	var m := road[idx(p.x, p.y)]
	for k in 4:
		if m & BITS[k]:
			out.append(p + DIRS[k])
	return out

## A* over the road network (binary heap). Returns tile list from a to b inclusive, or [] if unreachable.
func find_path(a: Vector2i, b: Vector2i) -> Array:
	if not inside(a.x, a.y) or not inside(b.x, b.y) or road[idx(a.x, a.y)] == 0 or road[idx(b.x, b.y)] == 0:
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
		for nb in road_neighbors(cur):
			if not inside(nb.x, nb.y) or closed.has(nb):
				continue
			var ng: float = g[cur] + 1.0
			if ng < g.get(nb, INF):
				came[nb] = cur; g[nb] = ng
				_heap_push(heap, [ng + abs(nb.x - b.x) + abs(nb.y - b.y), nb])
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
