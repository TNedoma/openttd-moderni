extends Node
## Test bot: builds a bus network between two towns and checks that the simulation works.

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("TEST PASS " if ok else "TEST FAIL ") + what)
	if not ok:
		fails += 1

func _straight_tile_near(g: Game, c: Vector2i) -> Vector2i:
	for r in range(0, 6):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := c + Vector2i(dx, dz)
				if not g.world.inside(p.x, p.y):
					continue
				var m := g.world.road[g.world.idx(p.x, p.y)]
				if (m == (World.DIR_N | World.DIR_S) or m == (World.DIR_E | World.DIR_W)) and g.world.stop[g.world.idx(p.x, p.y)] < 0:
					return p
	return Vector2i(-1, -1)

func _connect(g: Game, a: Vector2i, b: Vector2i) -> bool:
	var p1 := g.world.plan_road(a, b)
	if g.world.road_path_ok(p1):
		g.build_road(a, b); return true
	# other L orientation
	for mid in [Vector2i(a.x, b.y), Vector2i(b.x, a.y)]:
		var p2 := g.world.plan_road(a, mid); var p3 := g.world.plan_road(mid, b)
		if g.world.road_path_ok(p2) and g.world.road_path_ok(p3):
			g.build_road(a, mid); g.build_road(mid, b); return true
	return false

## Returns [line index, stop a, stop b] or [] on failure.
func build_demo(main) -> Array:
	var g: Game = main.game
	g.money = 50000000
	for i in g.towns.size():
		for j in range(i + 1, g.towns.size()):
			var a: Vector2i = g.towns[i].center; var b: Vector2i = g.towns[j].center
			if (a - b).length() > 90:
				continue
			if not _connect(g, a, b):
				continue
			var sa := g.build_stop(_straight_tile_near(g, a))
			var sb := g.build_stop(_straight_tile_near(g, b))
			# extra stops inside town A
			var sa2 := g.build_stop(_straight_tile_near(g, a + Vector2i(3, 3)))
			var dep := -1
			for k in 4:
				for r in range(2, 8):
					var cand: Vector2i = a + World.DIRS[k] * r + World.DIRS[(k + 1) % 4]
					if g.world.can_build_lot(cand.x, cand.y):
						dep = g.build_depot(cand)
						if dep >= 0: break
				if dep >= 0: break
			if sa < 0 or sb < 0 or dep < 0:
				continue
			var stops := [sa, sb] if sa2 < 0 or sa2 == sa else [sa, sa2, sb]
			var li := g.create_line(stops)
			if li < 0:
				continue
			for k in 3:
				g.add_bus(li)
			_demo_rail(g, a)
			return [li, sa, sb]
	return []

var rail_spot := Vector3.ZERO

func _demo_rail(g: Game, a: Vector2i) -> void:
	# a piece of track with a parked train next to the town, for screenshots
	for off in [7, -7, 9, -9, 11, -11]:
		var p0 := a + Vector2i(-9, off); var p1 := a + Vector2i(9, off)
		var path := g.world.plan_road(p0, p1)
		if not g.world.rail_path_ok(path):
			continue
		var free := true
		for p in path:
			if g.world.building[g.world.idx(p.x, p.y)] >= 0: free = false
		if not free: continue
		g.build_rail(p0, p1)
		var names := ["loco_electric", "coach", "coach", "coach"]
		var x: float = (a.x + 3) * World.TS
		var zc: float = (a.y + off + 0.5) * World.TS
		for n in names:
			var L: float = Vehicles.length(n)
			var mi := MeshInstance3D.new()
			mi.mesh = Vehicles.mesh(n, "0.1,0.35,0.7")
			x -= L * 0.5
			mi.position = Vector3(x, g.world.height_at(x, zc) + 0.6, zc)
			x -= L * 0.5 + 0.8
			g.obj_root.add_child(mi)
		rail_spot = Vector3((a.x - 1) * World.TS, g.world.height_at((a.x - 1) * World.TS, zc), zc)
		return

func run(main) -> void:
	var g: Game = main.game
	check(g.towns.size() >= 4, "towns generated: %d" % g.towns.size())
	if not g.world.preset_towns.is_empty():
		var ok_pop := 0
		for t in g.towns:
			if t.pop >= t.target * 0.7: ok_pop += 1
		check(ok_pop > g.towns.size() * 0.9, "custom map: %d of %d towns reached their size, map %dx%d" % [ok_pop, g.towns.size(), World.NX, World.NZ])
		var praha: Dictionary = g.towns[0]
		check(praha.name == "Praha" and praha.pop > 900, "Praha has %d inhabitants" % praha.pop)
		print("TEST INFO total population ", g.total_pop())
		_finish(); return
	var pop0 := g.total_pop()
	check(pop0 > 200, "initial population %d" % pop0)
	var big := 0
	for b in g.world.buildings:
		if b.kind != "": big += 1
	check(big > 30, "initial buildings %d" % big)
	# pathfinding across a town grid
	var t0: Dictionary = g.towns[0]
	var p := g.world.find_path(t0.center, t0.center + Vector2i(4, 0))
	check(p.size() == 5, "pathfinding along street (%d tiles)" % p.size())
	var res := build_demo(main)
	check(not res.is_empty(), "built a bus line between two towns")
	if res.is_empty():
		_finish(); return
	var li: int = res[0]
	var money0 := g.money
	var line: Dictionary = g.lines[li]
	check(line.buses.size() == 3, "3 buses on the line")
	var visited := {}
	for i in 2400:      # ~120 days
		g.step(0.05)
		for bus in line.buses:
			visited[bus.tile] = true
	# right-hand traffic: the bus is to the right of the road centre line
	var right_ok := 0; var right_n := 0
	for k in 200:
		g.step(0.05)
		for bus in line.buses:
			if bus.pts.size() < 2 or bus.seg >= bus.pts.size() - 1: continue
			var d: Vector3 = bus.pts[bus.seg + 1] - bus.pts[bus.seg]
			if d.length() < 0.1 or abs(d.x) > 0.1 and abs(d.z) > 0.1: continue
			var c := g.world.center(bus.tile.x, bus.tile.y)
			var off: Vector3 = bus.position - c
			var right := Vector3(-d.z, 0, d.x).normalized()
			right_n += 1
			if off.dot(right) > 0.5: right_ok += 1
	check(right_n > 20 and right_ok > right_n * 0.9, "buses drive on the right (%d/%d)" % [right_ok, right_n])
	# bus model faces the direction of travel (mesh front is +x)
	var face_ok := 0; var face_n := 0
	for bus in line.buses:
		if bus.pts.size() < 2 or bus.seg >= bus.pts.size() - 1: continue
		var d2: Vector3 = (bus.pts[bus.seg + 1] - bus.pts[bus.seg]).normalized()
		var fwd: Vector3 = bus.global_transform.basis.x.normalized()
		face_n += 1
		if fwd.dot(d2) > 0.7: face_ok += 1
	check(face_ok == face_n, "buses face forward (%d/%d)" % [face_ok, face_n])
	var lost := 0
	for bus in line.buses:
		if bus.lost: lost += 1
	check(lost == 0, "no bus lost")
	check(visited.size() > 10, "buses moved over %d tiles" % visited.size())
	check(g.delivered_total > 0, "passengers delivered: %d" % g.delivered_total)
	var inc := 0
	for bus in line.buses:
		inc += bus.profit_year
	check(inc > 0, "line income %s" % Game.fmt_money(inc))
	check(g.total_pop() > pop0, "towns grew %d -> %d" % [pop0, g.total_pop()])
	# removing a road used by a bus must be refused
	var bt: Vector2i = line.buses[0].tile
	var had := g.world.road[g.world.idx(bt.x, bt.y)]
	g.bulldoze(bt)
	check(g.world.road[g.world.idx(bt.x, bt.y)] == had, "road under a bus is protected")
	# a line with unconnected stops is refused
	var lone := -1
	for x in range(2, World.NX - 2):
		var tt := Vector2i(x, 3)
		if g.world.can_have_road(tt.x, tt.y) and g.world.can_have_road(tt.x + 1, tt.y) and g.world.can_have_road(tt.x - 1, tt.y):
			g.build_road(tt - Vector2i(1, 0), tt + Vector2i(1, 0)); lone = g.build_stop(tt); break
	if lone >= 0:
		check(g.create_line([res[1], lone]) < 0, "line between unconnected stops refused")
	# diagonal road: build one on free land and drive a path over it
	var dg := false
	for x in range(6, World.NX - 12, 3):
		for z in range(6, World.NZ - 12, 3):
			if dg: break
			var p0 := Vector2i(x, z); var p1 := Vector2i(x + 5, z + 5)
			var path := g.world.plan_road(p0, p1)
			var free := true
			for q in path:
				if not g.world.is_free(q.x, q.y): free = false
			if not free or not g.world.road_path_ok(path): continue
			g.build_road(p0, p1)
			var fp := g.world.find_path(p0, p1)
			check(fp.size() == 6, "diagonal road built and routed (%d tiles)" % fp.size())
			check((g.world.road[g.world.idx(x + 1, z + 1)] & (32 | 128)) == (32 | 128), "diagonal connection bits set")
			dg = true
	check(dg, "found a place for a diagonal road")
	_finish()

func _finish() -> void:
	print("TEST RESULT ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails > 0 else 0)
