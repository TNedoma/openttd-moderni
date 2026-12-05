class_name Game
extends Node3D
## Game state, simulation and the 3D scene of the world.

signal money_changed
signal message(text: String)

const ROAD_COST := 4000
const STOP_COST := 15000
const DEPOT_COST := 60000
const DEMOLISH_ROAD := 1500
const RAIL_COST := 9000
const COVER := 4                      # stop catchment radius in tiles
const BUS_MODELS := [
	{"name": "Koňský omnibus", "kind": "bus", "from": 1800, "to": 1929, "cap": 14, "speed": 14.0, "price": 30000, "run": 9000, "mesh": "bus0"},
	{"name": "Klasik 30", "kind": "bus", "from": 1925, "to": 1978, "cap": 35, "speed": 55.0, "price": 180000, "run": 22000, "mesh": "bus0"},
	{"name": "Městský 80", "kind": "bus", "from": 1972, "to": 2018, "cap": 70, "speed": 70.0, "price": 360000, "run": 30000, "mesh": "bus1"},
	{"name": "Kloubový 18", "kind": "bus", "from": 1990, "to": 2060, "cap": 120, "speed": 70.0, "price": 620000, "run": 42000, "mesh": "bus2"},
	{"name": "eBus Aero", "kind": "bus", "from": 2020, "to": 9999, "cap": 95, "speed": 85.0, "price": 720000, "run": 26000, "mesh": "bus3"},
	{"name": "Dálkový autobus", "kind": "bus", "from": 1958, "to": 9999, "cap": 45, "speed": 100.0, "price": 520000, "run": 34000, "mesh": "icbus"},
	{"name": "Patrový dálkový autobus", "kind": "bus", "from": 2005, "to": 9999, "cap": 80, "speed": 100.0, "price": 950000, "run": 46000, "mesh": "icbus2"},
	{"name": "Koňský povoz (2 t)", "kind": "truck", "from": 1800, "to": 1930, "cap": 2, "speed": 10.0, "price": 12000, "run": 6000, "mesh": "truck_flat"},
	{"name": "Dodávka 3,5 t", "kind": "truck", "from": 1922, "to": 9999, "cap": 2, "speed": 80.0, "price": 140000, "run": 14000, "mesh": "van"},
	{"name": "Nákladní auto 10 t", "kind": "truck", "from": 1932, "to": 9999, "cap": 6, "speed": 75.0, "price": 380000, "run": 26000, "mesh": "truck_box"},
	{"name": "Tahač s návěsem 40 t", "kind": "truck", "from": 1962, "to": 9999, "cap": 25, "speed": 80.0, "price": 1150000, "run": 52000, "mesh": "semi"},
]
const LINE_COLOURS := ["0.85,0.2,0.15", "0.1,0.45,0.85", "0.1,0.6,0.3", "0.95,0.6,0.05", "0.55,0.25,0.75", "0.05,0.65,0.7", "0.85,0.3,0.6"]

var world: World
var towns: Array = []          # {name, center, pop, served, grow_timer, buildings}
var stops: Array = []          # {tile, waiting, name, node, accepts, served_days}
var depots: Array = []         # {tile, entrance, node}
var industries: Array = []     # see Industry
var ledger := {}               # this year's accounts
var ledger_last := {}
var loss_carry: Array = []     # losses of up to 5 past years
var assets: Array = []         # [cost, year, life] for depreciation
var tax_due := 0
var start_year := 1990
var player_tiles := 0
var lines: Array = []          # {name, colour, stops: [stop ids], buses: []}
var buses: Array = []          # Bus nodes
var cars: Array = []           # ambient traffic
var money := 3000000
var year := 1990
var day_of_year := 0
var day_timer := 0.0
var speed := 1.0
var delivered_total := 0
var delivered_cargo := 0
var income_month := 0
var rng := RandomNumberGenerator.new()
var headless := false
var opts := {}
var hide_trees := false
var bld_transparent := false
var traffic := true

var focus := Vector3.ZERO
var view_dist := 300.0
var lod_nodes := {}
var pending: Array = []
var stream_timer := 0.0
const SUPER := 4                  # chunks per LOD block side
var terrain_nodes := {}
var road_nodes := {}
var tree_nodes := {}
var forest := FastNoiseLite.new()
var bld_root := Node3D.new()
var veh_root := Node3D.new()
var obj_root := Node3D.new()

func setup(seed_value: int, start_year: int, n_towns: int, opts: Dictionary = {}) -> void:
	rng.seed = seed_value
	year = start_year
	self.start_year = start_year
	self.opts = opts.duplicate()
	self.opts["seed"] = seed_value
	world = World.new(seed_value, opts)
	add_child(bld_root); add_child(veh_root); add_child(obj_root)
	_make_water()
	if world.preset_towns.is_empty():
		_place_towns(n_towns)
		for i in 260:
			for t in towns.size():
				if i < 50 + (t * 5 % 8) * 30:
					_grow_town(t)
	else:
		for pt in world.preset_towns:
			_found_town(Vector2i(int(pt.x), int(pt.z)), pt.name, int(pt.pop))
	Industry.generate(self)
	_reset_ledger()
	world.dirty_chunks.clear()
	if not headless:
		_build_lod()
		if traffic:
			spawn_traffic()

func spawn_traffic() -> void:
	var k := 0
	for t in towns:
		var n := clampi(int(t.pop / 350) + 2, 2, 14)
		for i in n:
			var car := Car.new()
			car.setup_car(self, t.center, t.center, k * 13 + i * 5 + 1)
			k += 1
			veh_root.add_child(car)
			cars.append(car)

# ------------------------------------------------------------------ visuals

func set_buildings_transparent(on: bool) -> void:
	bld_transparent = on
	_apply_transparency(bld_root, 0.72 if on else 0.0)

func _apply_transparency(n: Node, v: float) -> void:
	if n is GeometryInstance3D:
		n.transparency = v
	for c in n.get_children():
		_apply_transparency(c, v)

func _make_water() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(World.NX * World.TS + 8000, World.NZ * World.TS + 8000)
	pm.subdivide_width = 4; pm.subdivide_depth = 4
	mi.mesh = pm
	mi.material_override = Mats.get_mat("water")
	mi.position = Vector3(World.NX * World.TS * 0.5, World.SEA, World.NZ * World.TS * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Rebuild loaded chunks that changed. Chunks outside the view are built when they come into view.
func refresh_chunks(_all := false) -> void:
	var keys: Array = world.dirty_chunks.keys()
	world.dirty_chunks.clear()
	for k in keys:
		if terrain_nodes.has(k):
			_rebuild_chunk(k)

func _build_lod() -> void:
	var span := SUPER * World.CH
	for sz in ceili(float(World.NZ) / span):
		for sx in ceili(float(World.NX) / span):
			var mi := MeshInstance3D.new()
			mi.mesh = Meshes.terrain_lod(world, sx * span, sz * span, span, 4)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			lod_nodes[Vector2i(sx, sz)] = mi

## Load chunks around the camera, unload distant ones.
func _stream(delta: float) -> void:
	stream_timer -= delta
	var cs := World.CH * World.TS
	if stream_timer <= 0.0:
		stream_timer = 0.3
		var r := clampi(int((view_dist * 1.25 + 260.0) / cs), 3, 13)
		var c := Vector2i(int(focus.x / cs), int(focus.z / cs))
		var maxx := ceili(float(World.NX) / World.CH); var maxz := ceili(float(World.NZ) / World.CH)
		pending.clear()
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var k := c + Vector2i(dx, dz)
				if k.x < 0 or k.y < 0 or k.x >= maxx or k.y >= maxz or dx * dx + dz * dz > r * r + 1:
					continue
				if not terrain_nodes.has(k):
					pending.append([dx * dx + dz * dz, k])
		pending.sort_custom(func(a, b): return a[0] < b[0])
		for k in terrain_nodes.keys():
			if absi(k.x - c.x) > r + 3 or absi(k.y - c.y) > r + 3:
				for d in [terrain_nodes, road_nodes, tree_nodes]:
					if d.has(k):
						d[k].queue_free(); d.erase(k)
		for sk in lod_nodes:
			var full := true
			for j in SUPER:
				for i in SUPER:
					var ck := Vector2i(sk.x * SUPER + i, sk.y * SUPER + j)
					if ck.x < maxx and ck.y < maxz and not terrain_nodes.has(ck):
						full = false
			lod_nodes[sk].visible = not full
	var budget := 3
	while budget > 0 and not pending.is_empty():
		var k2: Vector2i = pending.pop_front()[1]
		if not terrain_nodes.has(k2):
			_rebuild_chunk(k2)
			budget -= 1

func _rebuild_chunk(k: Vector2i) -> void:
	for d in [terrain_nodes, road_nodes, tree_nodes]:
		if d.has(k):
			d[k].queue_free(); d.erase(k)
	var t := MeshInstance3D.new()
	t.mesh = Meshes.terrain_chunk(world, k.x, k.y)
	add_child(t); terrain_nodes[k] = t
	var lamps: Array = []
	var rm := Ways.road_chunk(world, k.x, k.y, lamps)
	var railm := Ways.rail_chunk(world, k.x, k.y)
	if rm != null or railm != null:
		var r := Node3D.new()
		if rm != null:
			var rmi := MeshInstance3D.new(); rmi.mesh = rm
			rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			r.add_child(rmi)
		if railm != null:
			var rli := MeshInstance3D.new(); rli.mesh = railm
			r.add_child(rli)
		if not lamps.is_empty():
			var lm := MultiMesh.new()
			lm.transform_format = MultiMesh.TRANSFORM_3D
			lm.mesh = Ways.lamp_mesh()
			lm.instance_count = lamps.size()
			for li in lamps.size():
				lm.set_instance_transform(li, lamps[li])
			var lmi := MultiMeshInstance3D.new(); lmi.multimesh = lm
			r.add_child(lmi)
		add_child(r); road_nodes[k] = r
	var veg := Node3D.new()
	for mmesh in Meshes.trees_chunk(world, k.x, k.y):
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mmesh
		veg.add_child(mmi)
	veg.visible = not hide_trees
	add_child(veg); tree_nodes[k] = veg

# ------------------------------------------------------------------ towns

const NAME_A := ["Nová", "Horní", "Dolní", "Velká", "Malá", "Stará", "Česká", "Zelená", ""]
const NAME_B := ["Lhota", "Ves", "Bystřice", "Hora", "Lhotka", "Rovná", "Dubová", "Lipová", "Habrovany", "Radkov", "Kamenice", "Libina", "Brodek", "Polná", "Svatava", "Rokytná"]

func _town_name() -> String:
	var a: String = NAME_A[rng.randi() % NAME_A.size()]
	var b: String = NAME_B[rng.randi() % NAME_B.size()]
	var n := (a + " " + b).strip_edges()
	for t in towns:
		if t.name == n:
			return _town_name()
	return n

func _place_towns(n: int) -> void:
	var tries := 0
	while towns.size() < n and tries < 4000:
		tries += 1
		var c := Vector2i(rng.randi_range(10, World.NX - 11), rng.randi_range(10, World.NZ - 11))
		var ok := true
		for t in towns:
			if (t.center - c).length() < 26:
				ok = false; break
		if not ok:
			continue
		var flat := 0
		for dz in range(-4, 5):
			for dx in range(-4, 5):
				var p := c + Vector2i(dx, dz)
				if world.can_have_road(p.x, p.y) and world.tile_max(p.x, p.y) - world.tile_min(p.x, p.y) < 2.5:
					flat += 1
		if flat < 60:
			continue
		var town := {"name": _town_name(), "center": c, "pop": 0, "served": 0, "grow_timer": 0.0, "buildings": []}
		towns.append(town)
		# initial cross of streets on the grid
		for k in 4:
			var d: Vector2i = World.DIRS[k]
			var path: Array = [c]
			for s in range(1, 5):
				var p := c + d * s
				if not world.can_have_road(p.x, p.y):
					break
				path.append(p)
			world.build_road_path(path)

## Found a town from a custom map and grow it to its target population.
func _found_town(c: Vector2i, tname: String, target: int) -> void:
	if not world.can_have_road(c.x, c.y):
		var found := false
		for r in range(1, 9):
			for dz in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if not found and world.can_have_road(c.x + dx, c.y + dz):
						c = c + Vector2i(dx, dz); found = true
		if not found:
			return
	var ti := towns.size()
	towns.append({"name": tname, "center": c, "pop": 0, "served": 0, "grow_timer": 0.0, "buildings": [], "target": target})
	var arm := clampi(1 + target / 60, 1, 4)
	for k in 4:
		var path: Array = [c]
		for s in range(1, arm + 1):
			var p: Vector2i = c + World.DIRS[k] * s
			if not world.can_have_road(p.x, p.y):
				break
			path.append(p)
		world.build_road_path(path)
	var tries := 0
	while towns[ti].pop < target and tries < target * 14 + 300:
		_grow_town(ti); tries += 1

func town_of(tile: Vector2i) -> int:
	var best := -1; var bd := 1e9
	for i in towns.size():
		var d := float((towns[i].center - tile).length())
		if d < bd:
			bd = d; best = i
	return best

func _on_grid(t: Dictionary, p: Vector2i) -> bool:
	var d: Vector2i = p - t.center
	return posmod(d.x, 4) == 0 or posmod(d.y, 4) == 0

func _grow_town(ti: int) -> void:
	var t: Dictionary = towns[ti]
	var c: Vector2i = t.center
	var radius := 4 + int(sqrt(float(t.pop)) / 2.2)
	# collect town road tiles
	var roads: Array = []
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var p := c + Vector2i(dx, dz)
			if world.inside(p.x, p.y) and world.road[world.idx(p.x, p.y)] != 0:
				roads.append(p)
	if roads.is_empty():
		return
	for attempt in 12:
		var r: Vector2i = roads[rng.randi() % roads.size()]
		var dist := float((r - c).length())
		if rng.randf() < 0.75:
			# build or upgrade a building next to the road
			var k := rng.randi() % 4
			var lot: Vector2i = r + World.DIRS[k]
			if world.inside(lot.x, lot.y) and world.building[world.idx(lot.x, lot.y)] >= 0:
				if _try_upgrade(ti, lot, dist):
					return
				continue
			if world.can_build_lot(lot.x, lot.y) and not _on_grid(t, lot):
				_add_building(ti, lot, (k + 2) % 4, _pick_kind(t, dist))
				return
		else:
			# extend the street grid
			var k := rng.randi() % 4
			var d: Vector2i = World.DIRS[k]
			var n := r + d
			if not world.inside(n.x, n.y) or world.road[world.idx(n.x, n.y)] != 0:
				continue
			if not _on_grid(t, n) or (n - c).length() > radius + 2:
				continue
			# only extend along the grid line we are on
			var rel: Vector2i = n - c
			if (d.x != 0 and posmod(rel.y, 4) != 0) or (d.y != 0 and posmod(rel.x, 4) != 0):
				continue
			if world.can_have_road(n.x, n.y) and world.tile_max(n.x, n.y) - world.tile_min(n.x, n.y) < 3.0:
				world.connect_tiles(r, n)
				# join with any road ahead/sides on the grid
				for k2 in 4:
					var m: Vector2i = n + World.DIRS[k2]
					if m != r and world.inside(m.x, m.y) and world.road[world.idx(m.x, m.y)] != 0 and _on_grid(t, m):
						var rel2: Vector2i = m - c
						if posmod(rel2.x, 4) == 0 and posmod(rel2.y, 4) == 0 or (World.DIRS[k2].x != 0 and posmod(rel.y, 4) == 0) or (World.DIRS[k2].y != 0 and posmod(rel.x, 4) == 0):
							world.connect_tiles(n, m)
				return

func _pick_kind(t: Dictionary, dist: float) -> Array:
	var pop: int = t.pop
	var radius := 4.0 + sqrt(float(pop)) / 2.2
	var rd := dist / radius           # 0 centre .. 1 edge
	var r := rng.randf()
	if pop > 250 and r < 0.045:
		return ["park", 1]
	if pop > 1200 and rd > 0.7 and r < 0.16:
		return ["industry", 1]
	if pop > 3000 and rd < 0.25 and r < 0.35 and year >= 1965:
		return ["office", rng.randi_range(8, 12 + mini(pop / 1500, 14))]
	if pop > 400 and rd < 0.45 and r < 0.4:
		return ["shop", rng.randi_range(2, 3)]
	if pop > 300 and rd < 0.6 and r < 0.7:
		return ["apartment", rng.randi_range(3, 4 + mini(pop / 1200, 5))]
	return ["house", rng.randi_range(1, 2)]

func _try_upgrade(ti: int, lot: Vector2i, dist: float) -> bool:
	var bi := world.building[world.idx(lot.x, lot.y)]
	var b: Dictionary = world.buildings[bi]
	var t: Dictionary = towns[ti]
	if b.kind == "house" and t.pop > 250 and dist < (4.0 + sqrt(float(t.pop)) / 2.2) * 0.45 and rng.randf() < 0.4:
		_replace_building(bi, ["apartment", rng.randi_range(3, 5 + mini(t.pop / 1000, 5))])
		return true
	if b.kind == "apartment" and t.pop > 4000 and dist < (4.0 + sqrt(float(t.pop)) / 2.2) * 0.2 and rng.randf() < 0.15 and year >= 1965:
		_replace_building(bi, ["office", rng.randi_range(10, 16 + mini(t.pop / 2000, 10))])
		return true
	return false

func _pop_of(kind: String, floors: int) -> int:
	match kind:
		"house": return 3 + floors * 2
		"apartment": return floors * 16
		"shop": return floors * 6
		"office": return floors * 20
		"park", "industry": return 0
	return 5

func _add_building(ti: int, lot: Vector2i, face_dir: int, kf: Array) -> void:
	world.flatten(lot.x, lot.y)
	var b := {"kind": kf[0], "floors": kf[1], "variant": rng.randi() % 840, "tile": lot, "town": ti, "dir": face_dir, "pop": _pop_of(kf[0], kf[1]), "node": null}
	var bi := world.buildings.size()
	world.buildings.append(b)
	world.building[world.idx(lot.x, lot.y)] = bi
	for ddz in range(-1, 2):
		for ddx in range(-1, 2):
			world.mark_dirty(lot.x + ddx, lot.y + ddz)
	towns[ti].pop += b.pop
	towns[ti].buildings.append(bi)
	_make_building_node(bi)

func _replace_building(bi: int, kf: Array) -> void:
	var b: Dictionary = world.buildings[bi]
	towns[b.town].pop -= b.pop
	b.kind = kf[0]; b.floors = kf[1]; b.pop = _pop_of(kf[0], kf[1])
	towns[b.town].pop += b.pop
	if b.node != null:
		b.node.queue_free()
	_make_building_node(bi)

func _make_building_node(bi: int) -> void:
	var b: Dictionary = world.buildings[bi]
	var mi: Node3D = Kit.building(b.kind, b.floors, b.variant)
	if mi == null:
		var m := MeshInstance3D.new()
		m.mesh = Meshes.building_mesh(b.kind, b.floors, b.variant)
		mi = m
	var c := world.center(b.tile.x, b.tile.y)
	mi.position = Vector3(c.x, world.tile_h(b.tile.x, b.tile.y), c.z)
	# mesh front is +z; face_dir index into World.DIRS
	var d: Vector2i = World.DIRS[b.dir]
	mi.rotation.y = atan2(float(d.x), float(d.y))
	bld_root.add_child(mi)
	b.node = mi
	if bld_transparent:
		_apply_transparency(mi, 0.72)

func remove_building(bi: int) -> void:
	var b: Dictionary = world.buildings[bi]
	if b.kind == "":
		return
	towns[b.town].pop -= b.pop
	towns[b.town].buildings.erase(bi)
	world.building[world.idx(b.tile.x, b.tile.y)] = -1
	world.mark_dirty(b.tile.x, b.tile.y)
	if b.node != null:
		b.node.queue_free()
	b.node = null; b.kind = ""; b.pop = 0

# ------------------------------------------------------------------ player construction

func _reset_ledger() -> void:
	ledger = {"income": 0, "running": 0, "maintenance": 0, "infra": 0, "vehicles": 0, "other": 0, "tax": 0}

## cat: infra (roads, rails, stops, depots), vehicles, running, maintenance, other, tax
func spend(cost: int, cat := "infra") -> bool:
	if money < cost:
		message.emit("Nedostatek peněz (potřeba %s)." % fmt_money(cost))
		return false
	charge(cost, cat)
	return true

func charge(cost: int, cat: String) -> void:
	money -= cost
	ledger[cat] = int(ledger.get(cat, 0)) + cost
	if cat == "infra": assets.append([cost, year, 30])
	elif cat == "vehicles": assets.append([cost, year, 5])
	money_changed.emit()

func earn(amount: int) -> void:
	money += amount
	ledger.income += amount
	income_month += amount
	money_changed.emit()

## Prices rise over the years: costs faster than fares.
func cost_index() -> float:
	return pow(1.025, year - start_year)

func fare_index() -> float:
	return pow(1.015, year - start_year)

func depreciation() -> int:
	var d := 0
	for a in assets:
		if year - int(a[1]) < int(a[2]):
			d += int(a[0]) / int(a[2])
	return d

## Czech corporate income tax: 21 % of the tax base rounded down to thousands;
## purchases are written off over time (vehicles 5 years, infrastructure 30 years);
## a loss can be deducted in the following 5 years.
func tax_calc(l: Dictionary) -> Dictionary:
	var dep := depreciation()
	var profit: int = int(l.income) - int(l.running) - int(l.maintenance) - int(l.other) - dep
	var used := 0
	if profit > 0:
		for lc in loss_carry:
			var u: int = mini(int(lc[1]), profit - used)
			used += u
	var base: int = maxi(0, profit - used)
	base = (base / 1000) * 1000
	return {"depreciation": dep, "profit": profit, "loss_used": used, "base": base, "tax": int(base * 0.21)}

func _new_year_accounts() -> void:
	var tc := tax_calc(ledger)
	if tc.profit > 0:
		var left: int = tc.loss_used
		for lc in loss_carry:
			var u: int = mini(int(lc[1]), left)
			lc[1] = int(lc[1]) - u; left -= u
	else:
		loss_carry.append([year, -int(tc.profit)])
	loss_carry = loss_carry.filter(func(lc): return int(lc[1]) > 0 and year - int(lc[0]) < 5)
	tax_due = tc.tax
	ledger_last = ledger.duplicate()
	ledger_last["calc"] = tc
	ledger_last["year"] = year
	_reset_ledger()
	if tax_due > 0:
		message.emit("Daň z příjmů za rok %d: %s. Splatná 1. dubna." % [year, fmt_money(tax_due)])

func build_road(a: Vector2i, b: Vector2i) -> bool:
	var path := world.plan_road(a, b)
	if not world.road_path_ok(path):
		message.emit("Silnici tudy postavit nejde (voda, budova nebo příliš strmý svah).")
		return false
	var newt := 0
	for p in path:
		if world.road[world.idx(p.x, p.y)] == 0:
			newt += 1
	if not spend(int(newt * ROAD_COST * cost_index())):
		return false
	player_tiles += newt
	world.build_road_path(path)
	refresh_chunks()
	return true

func build_rail(a: Vector2i, b: Vector2i) -> bool:
	var path := world.plan_road(a, b)
	if not world.rail_path_ok(path):
		message.emit("Koleje tudy postavit nejdou (voda, budova, svah nebo šikmé křížení se silnicí).")
		return false
	var newt := 0
	for p in path:
		if world.rail[world.idx(p.x, p.y)] == 0:
			newt += 1
	if not spend(int(newt * RAIL_COST * cost_index())):
		return false
	player_tiles += newt
	world.build_rail_path(path)
	refresh_chunks()
	return true

func road_cost(a: Vector2i, b: Vector2i) -> int:
	var n := 0
	for p in world.plan_road(a, b):
		if world.road[world.idx(p.x, p.y)] == 0:
			n += 1
	return n * ROAD_COST

func build_stop(t: Vector2i) -> int:
	if not world.inside(t.x, t.y) or world.road[world.idx(t.x, t.y)] == 0:
		message.emit("Zastávka musí stát na silnici.")
		return -1
	if world.stop[world.idx(t.x, t.y)] >= 0:
		return world.stop[world.idx(t.x, t.y)]
	var m := world.road[world.idx(t.x, t.y)]
	if m != (World.DIR_N | World.DIR_S) and m != (World.DIR_E | World.DIR_W):
		message.emit("Zastávku postav na rovný úsek silnice (ne na křižovatku nebo konec).")
		return -1
	if not spend(int(STOP_COST * cost_index())):
		return -1
	var ti := town_of(t)
	var s := {"tile": t, "waiting": 0, "name": "%s, zastávka %d" % [towns[ti].name if ti >= 0 else "Zastávka", stops.size() + 1], "node": null, "accepts": false, "served_days": 999, "alive": true, "cargo": {}, "inds": [], "catchment": 0}
	var si := stops.size()
	stops.append(s)
	world.stop[world.idx(t.x, t.y)] = si
	_make_stop_node(si)
	_update_acceptance(si)
	return si

func _make_stop_node(si: int) -> void:
	var s: Dictionary = stops[si]
	var root := Node3D.new()
	var c := world.center(s.tile.x, s.tile.y)
	root.position = c
	var m := world.road[world.idx(s.tile.x, s.tile.y)]
	root.rotation.y = 0.0 if m == (World.DIR_E | World.DIR_W) else PI * 0.5
	for side in [-1.0, 1.0]:
		var mi := MeshInstance3D.new(); mi.mesh = Meshes.stop_mesh()
		mi.position = Vector3(0, 0.16, side * 4.0)
		mi.rotation.y = PI if side > 0 else 0.0
		root.add_child(mi)
	var lbl := Label3D.new()
	lbl.text = s.name; lbl.position = Vector3(0, 5, 0); lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 48; lbl.pixel_size = 0.02; lbl.outline_size = 12; lbl.no_depth_test = true
	root.add_child(lbl)
	obj_root.add_child(root)
	s.node = root
	s.label = lbl

func _update_acceptance(si: int) -> void:
	var s: Dictionary = stops[si]
	var pop := 0
	for dz in range(-COVER, COVER + 1):
		for dx in range(-COVER, COVER + 1):
			var p: Vector2i = s.tile + Vector2i(dx, dz)
			if world.inside(p.x, p.y):
				var bi := world.building[world.idx(p.x, p.y)]
				if bi >= 0:
					pop += world.buildings[bi].pop
	s.catchment = pop
	s.accepts = pop >= 10
	s.inds = Industry.near(self, s.tile, COVER)

func remove_stop(si: int) -> void:
	var s: Dictionary = stops[si]
	if not s.alive:
		return
	world.stop[world.idx(s.tile.x, s.tile.y)] = -1
	s.node.queue_free(); s.alive = false
	for l in lines:
		l.stops.erase(si)

func build_depot(t: Vector2i) -> int:
	if not world.can_build_lot(t.x, t.y):
		message.emit("Depo potřebuje volný pozemek.")
		return -1
	var ent := Vector2i(-1, -1); var face := -1
	for k in 4:
		var n: Vector2i = t + World.DIRS[k]
		if world.inside(n.x, n.y) and world.road[world.idx(n.x, n.y)] != 0:
			ent = n; face = k; break
	if face < 0:
		message.emit("Depo musí sousedit se silnicí.")
		return -1
	if not spend(int(DEPOT_COST * cost_index())):
		return -1
	world.flatten(t.x, t.y)
	var di := depots.size()
	world.depot[world.idx(t.x, t.y)] = di
	depots.append({"tile": t, "entrance": ent, "face": face, "node": null})
	if not headless:
		_make_depot_node(di)
	refresh_chunks()
	return di

func _make_depot_node(di: int) -> void:
	var dp: Dictionary = depots[di]
	var mi := MeshInstance3D.new(); mi.mesh = Meshes.depot_mesh()
	var c := world.center(dp.tile.x, dp.tile.y)
	mi.position = Vector3(c.x, world.tile_h(dp.tile.x, dp.tile.y), c.z)
	var d: Vector2i = World.DIRS[dp.face]
	mi.rotation.y = atan2(float(d.x), float(d.y))
	obj_root.add_child(mi)
	dp.node = mi

func bulldoze(t: Vector2i) -> void:
	if not world.inside(t.x, t.y):
		return
	var i := world.idx(t.x, t.y)
	if world.stop[i] >= 0:
		remove_stop(world.stop[i]); message.emit("Zastávka zbourána."); return
	if world.rail[i] != 0:
		if spend(DEMOLISH_ROAD, "other") and world.remove_rail(t.x, t.y):
			refresh_chunks()
		return
	if world.road[i] != 0:
		for bus in buses:
			if bus.uses_tile(t):
				message.emit("Silnici právě používá autobus."); return
		if spend(DEMOLISH_ROAD, "other") and world.remove_road(t.x, t.y):
			refresh_chunks()
		return
	if world.building[i] >= 0:
		if spend(25000, "other"):
			remove_building(world.building[i]); refresh_chunks()
		return

# ------------------------------------------------------------------ lines and buses

func current_models(kind := "bus") -> Array:
	var out: Array = []
	for m in BUS_MODELS:
		if m.kind == kind and year >= m.from and year <= m.to:
			out.append(m)
	return out

func best_model(kind := "bus") -> Dictionary:
	var ms := current_models(kind)
	if ms.is_empty():
		return {}
	var best: Dictionary = ms[0]
	for m in ms:
		if m.cap * m.speed > best.cap * best.speed and (kind == "truck" or m.mesh != "icbus" and m.mesh != "icbus2"):
			best = m
	return best

func create_line(stop_ids: Array, kind := "bus") -> int:
	if stop_ids.size() < 2:
		message.emit("Linka potřebuje aspoň dvě zastávky.")
		return -1
	for i in stop_ids.size():
		var a: Vector2i = stops[stop_ids[i]].tile
		var b: Vector2i = stops[stop_ids[(i + 1) % stop_ids.size()]].tile
		if world.find_path(a, b).is_empty():
			message.emit("Zastávky %s a %s nejsou propojené silnicí." % [stops[stop_ids[i]].name, stops[stop_ids[(i + 1) % stop_ids.size()]].name])
			return -1
	var li := lines.size()
	lines.append({"name": ("Linka %d" if kind == "bus" else "Nákladní linka %d") % (li + 1), "colour": LINE_COLOURS[li % LINE_COLOURS.size()], "stops": stop_ids.duplicate(), "buses": [], "alive": true, "kind": kind})
	return li

func add_bus(li: int, model: Dictionary = {}) -> bool:
	var line: Dictionary = lines[li]
	if line.stops.is_empty():
		return false
	var first: Vector2i = stops[line.stops[0]].tile
	var best := -1; var bl := 1 << 30
	for di in depots.size():
		var p := world.find_path(depots[di].entrance, first)
		if not p.is_empty() and p.size() < bl:
			bl = p.size(); best = di
	if best < 0:
		message.emit("Postav autobusové depo připojené k síti linky.")
		return false
	if model.is_empty():
		model = best_model(line.kind)
	if model.is_empty():
		message.emit("V tomto roce není k dispozici žádné vozidlo.")
		return false
	if not spend(int(model.price * cost_index()), "vehicles"):
		return false
	var bus := Bus.new()
	bus.setup(self, li, model, depots[best].entrance, line.colour)
	veh_root.add_child(bus)
	buses.append(bus)
	line.buses.append(bus)
	return true

func remove_bus(li: int) -> void:
	var line: Dictionary = lines[li]
	if line.buses.is_empty():
		return
	var bus: Bus = line.buses.pop_back()
	buses.erase(bus)
	earn(int(bus.model.price * 0.3))
	bus.queue_free()

## A bus arrived at stop si carrying riders [count, from_tile, day]. Returns income.
func deliver(si: int, riders: Array) -> int:
	var s: Dictionary = stops[si]
	var income := 0
	if not s.accepts:
		return 0
	for r in riders:
		var from: Vector2i = r[1]
		var dist: int = absi(from.x - s.tile.x) + absi(from.y - s.tile.y)
		var days: float = float(abs_day() - r[2])
		var fac := clampf(1.6 - days / (dist * 0.5 + 12.0), 0.35, 1.0)
		income += int(r[0] * dist * 45 * fac)
		delivered_total += r[0]
		var ti := town_of(s.tile)
		if ti >= 0:
			towns[ti].served += r[0]
	income = int(income * fare_index())
	earn(income)
	return income

## A truck arrived at stop si with [cargo, amount, from_tile, day]. Returns income, or -1 if the stop does not take it.
func deliver_cargo(si: int, load: Array) -> int:
	var acc := Industry.accepts(self, si, load[0])
	if acc == -1:
		return -1
	var s: Dictionary = stops[si]
	var from: Vector2i = load[2]
	var dist: int = absi(from.x - s.tile.x) + absi(from.y - s.tile.y)
	var days: float = float(abs_day() - int(load[3]))
	var fac := clampf(1.6 - days / (dist * 0.5 + 20.0), 0.4, 1.0)
	var income := int(int(load[1]) * dist * int(Industry.CARGO[load[0]][1]) * fac * fare_index())
	if acc >= 0:
		var ind: Dictionary = industries[acc]
		ind.delivered += int(load[1])
		var mk: Array = Industry.TYPES[ind.kind].get("make", [])
		if not mk.is_empty():
			ind.stock[mk[0]] = int(ind.stock.get(mk[0], 0)) + int(ceil(int(load[1]) * float(mk[1])))
	else:
		var ti := town_of(s.tile)
		if ti >= 0:
			towns[ti].served += int(load[1]) * 2
	delivered_cargo += int(load[1])
	earn(income)
	return income

func abs_day() -> int:
	return year * 365 + day_of_year

# ------------------------------------------------------------------ simulation

func _process(delta: float) -> void:
	step(delta * speed)
	if not headless:
		_stream(delta)
	if not world.dirty_chunks.is_empty():
		refresh_chunks()

func step(dt: float) -> void:
	if dt <= 0.0:
		return
	day_timer += dt
	while day_timer >= 1.0:
		day_timer -= 1.0
		_new_day()
	for bus in buses:
		bus.advance(dt)
	for car in cars:
		car.advance(dt)

func _new_day() -> void:
	day_of_year += 1
	if day_of_year % 30 == 0:
		_new_month()
	if day_of_year == 90 and tax_due > 0:
		charge(tax_due, "tax")
		message.emit("Zaplacena daň z příjmů %s." % fmt_money(tax_due))
		tax_due = 0
	Industry.produce(self)
	if day_of_year >= 365:
		_new_year_accounts()
		day_of_year = 0
		year += 1
		if not headless:
			SaveGame.save(self, "automaticke-ulozeni.tzs")
		message.emit("Nový rok %d." % year)
	# passengers appear at stops
	for si in stops.size():
		var s: Dictionary = stops[si]
		if not s.alive:
			continue
		if s.served_days < 60:
			s.waiting = mini(s.waiting + int(round(s.catchment * 0.03)), 600)
		s.served_days += 1
		if s.has("label"):
			var txt := "%s\n%d čeká" % [s.name, s.waiting]
			for c in s.cargo:
				if int(s.cargo[c]) > 0: txt += "\n%s %d t" % [Industry.cargo_name(c), s.cargo[c]]
			s.label.text = txt
	# town growth
	for ti in towns.size():
		var t: Dictionary = towns[ti]
		t.grow_timer += 1.0
		var interval := 14.0 if t.served < 20 else 4.0
		if t.grow_timer >= interval:
			t.grow_timer = 0.0
			_grow_town(ti)
			for si in stops.size():
				if stops[si].alive and town_of(stops[si].tile) == ti:
					_update_acceptance(si)

func _new_month() -> void:
	var running := 0.0
	for bus in buses:
		var age: int = year - int(bus.bought)
		running += bus.model.run / 12.0 * (1.0 + maxf(0.0, age - 6.0) * 0.07)
	charge(int(running * cost_index()), "running")
	# upkeep grows faster than the network: a big company is expensive to run
	var alive_stops := 0
	for st in stops:
		if st.alive: alive_stops += 1
	var upkeep := (player_tiles * 70.0 * (1.0 + player_tiles / 600.0) + alive_stops * 900.0 + depots.size() * 3500.0 + buses.size() * buses.size() * 40.0) * cost_index()
	charge(int(upkeep), "maintenance")
	for t in towns:
		t.served = int(t.served * 0.5)
	income_month = 0

func date_string() -> String:
	const MONTHS := ["led", "úno", "bře", "dub", "kvě", "čvn", "čvc", "srp", "zář", "říj", "lis", "pro"]
	var m := mini(day_of_year / 31, 11)
	return "%d. %s %d" % [day_of_year % 31 + 1, MONTHS[m], year]

static func fmt_money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out + " Kč"

func total_pop() -> int:
	var p := 0
	for t in towns:
		p += t.pop
	return p
