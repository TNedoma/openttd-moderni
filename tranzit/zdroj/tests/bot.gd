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

## Find a buildable route like a player would (breadth-first over buildable tiles) and build it.
func _connect(g: Game, a: Vector2i, b: Vector2i) -> bool:
	var w := g.world
	var came := {a: a}
	var queue: Array = [a]
	var qi := 0
	var found := false
	while qi < queue.size() and qi < 60000:
		var cur: Vector2i = queue[qi]; qi += 1
		if cur == b:
			found = true; break
		for k in 8:
			var n: Vector2i = cur + World.DIRS8[k]
			if came.has(n) or not w.can_have_road(n.x, n.y): continue
			if w.stop[w.idx(n.x, n.y)] >= 0 and n != b: continue
			if k >= 4 and not w.diagonal_clear(cur, n): continue
			if absf(w.tile_h(n.x, n.y) - w.tile_h(cur.x, cur.y)) > 3.5: continue
			came[n] = cur; queue.append(n)
	if not found:
		return false
	var path: Array = [b]
	while path[0] != a:
		path.push_front(came[path[0]])
	g.world.build_road_path(path)
	return not g.world.find_path(a, b).is_empty()

## Returns [line index, stop a, stop b] or [] on failure.
func build_demo(main, maxd := 60.0) -> Array:
	var g: Game = main.game
	g.money = 50000000
	for i in g.towns.size():
		for j in range(i + 1, g.towns.size()):
			var a: Vector2i = g.towns[i].center; var b: Vector2i = g.towns[j].center
			if (a - b).length() > maxd:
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

func _cargo_pairs(g: Game) -> Array:
	var out: Array = []
	for i in g.industries.size():
		for c in Industry.TYPES[g.industries[i].kind].out:
			for j in g.industries.size():
				if c in Industry.TYPES[g.industries[j].kind].inp:
					var d: float = (g.industries[i].tile - g.industries[j].tile).length()
					if d > 6: out.append([d, i, j, c])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out

## Build a short road with a stop next to an industry. Returns the stop index or -1.
func _industry_stop(g: Game, ind: Dictionary) -> int:
	var t: Vector2i = ind.tile
	for row in [[Vector2i(t.x - 1, t.y + 3), Vector2i(t.x + 3, t.y + 3)], [Vector2i(t.x - 1, t.y - 2), Vector2i(t.x + 3, t.y - 2)], [Vector2i(t.x + 3, t.y - 1), Vector2i(t.x + 3, t.y + 3)], [Vector2i(t.x - 2, t.y - 1), Vector2i(t.x - 2, t.y + 3)]]:
		var path := g.world.plan_road(row[0], row[1])
		if not g.world.road_path_ok(path): continue
		g.build_road(row[0], row[1])
		var si := g.build_stop(path[2])
		if si >= 0: return si
	return -1

## Free straight east-west run of n tiles near c, or [].
func _station_site(g: Game, c: Vector2i, n: int) -> Array:
	for r in range(3, 22):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r: continue
				var ok := true
				var run: Array = []
				for i in range(-3, n + 3):
					var t := c + Vector2i(dx + i, dz)
					if not g.world.is_free(t.x, t.y) or not g.world.can_have_rail(t.x, t.y) or g.world.tile_max(t.x, t.y) - g.world.tile_min(t.x, t.y) > 1.5: ok = false; break
					if i >= 0 and i < n: run.append(t)
				if ok: return run
	return []

func _flat_run(g: Game, n: int, avoid_center: Vector2i) -> Array:
	for r in range(10, 60):
		for dz in range(-r, r + 1, 3):
			for dx in range(-r, r + 1, 3):
				if maxi(absi(dx), absi(dz)) != r: continue
				var ok := true; var run: Array = []
				for zz in range(-2, 3):
					for i in n:
						var t := avoid_center + Vector2i(dx + i, dz + zz)
						if not g.world.is_free(t.x, t.y) or g.world.is_water(t.x, t.y) or g.world.spans.has(t) or g.world.stop[g.world.idx(t.x, t.y)] >= 0: ok = false
						elif zz == 0: run.append(t)
				if ok: return run
	return []

func _test_towns(g: Game) -> void:
	g.money += 50000000
	var t: Dictionary = g.towns[0]
	TownHall.ensure(t)
	var r0: float = t.rating
	check(TownHall.do_action(g, 0, "ad_l") and (t.rating > r0 or r0 >= 999.0), "advertising campaign raises the town rating")
	check(TownHall.do_action(g, 0, "statue") and t.statue and g.world.objects.values().has("socha"), "statue built in the town")
	check(TownHall.do_action(g, 0, "fund") and t.fund_days > 0, "new buildings funded")
	var caught := 0; var won := 0
	for i in 120:
		t.ban_days = 0.0; t.rating = 0.0
		var before: float = t.rating
		TownHall.do_action(g, 0, "bribe")
		if t.rating <= -999.0: caught += 1; t.rating = 0.0
		elif t.rating > before: won += 1
	check(won > 60 and caught > 0, "bribes usually work, sometimes get caught (%d ok, %d caught)" % [won, caught])
	t.rating = -500.0
	var bi := -1
	for b in t.buildings:
		if g.world.buildings[b].kind != "": bi = b; break
	if bi >= 0:
		var bt: Vector2i = g.world.buildings[bi].tile
		g.bulldoze(bt)
		check(g.world.building[g.world.idx(bt.x, bt.y)] == bi, "a town with appalling rating forbids demolition")
	t.rating = 300.0
	# station ratings move with service
	var rated := 0
	for s in g.stops:
		if s.alive and s.has("rating"): rated += 1
	check(rated > 0, "stations have ratings (%d)" % rated)
	# subsidies appear over time
	for m in 30:
		TownHall.subsidy_month(g)
	check(not g.subsidies.is_empty(), "subsidies are offered (%d)" % g.subsidies.size())
	var n := g.towns.size()
	var spot := _flat_run(g, 3, Vector2i(World.NX / 2, World.NZ / 2))
	if not spot.is_empty():
		g.found_town(spot[1], 200)
	check(spot.is_empty() or g.towns.size() == n + 1, "new town founded")
	var ni := g.industries.size()
	var ok_i := false
	for k in ["power", "factory", "sawmill"]:
		if g.fund_industry(k, g.towns[0].center) >= 0: ok_i = true; break
	check(ok_i and g.industries.size() > ni, "new industry funded")

func _test_growth(g: Game) -> void:
	var w := g.world
	var big := 0
	for b in w.buildings:
		if b.kind != "" and b.has("w"): big += 1
	check(big > 0, "towns have big buildings over several tiles (%d)" % big)
	# force a hospital in the largest town: 4 x 5 tiles, all pointing at one building
	var order: Array = range(g.towns.size())
	order.sort_custom(func(a, b): return g.towns[a].pop > g.towns[b].pop)
	var ti: int = order[0]
	var ok := false
	for oi in mini(3, order.size()):
		ti = order[oi]
		ok = Towns.place_landmark(g, ti, Towns.LANDMARKS[5])
		if ok: break
	var hb := -1
	for bi in g.towns[ti].buildings:
		if w.buildings[bi].kind == "hospital": hb = bi
	var n := 0
	if hb >= 0:
		for ft in Towns.footprint(w.buildings[hb]):
			if w.building[w.idx(ft.x, ft.y)] == hb: n += 1
	check(ok and n == 20, "hospital placed on 4 x 5 tiles (%d)" % n)
	if hb >= 0:
		g.remove_building(hb)
		var left := 0
		for i in w.building.size():
			if w.building[i] == hb: left += 1
		check(left == 0, "big building removed from all its tiles")
	# demand follows service and supplies
	Towns.month(g)
	check(g.towns[ti].has("demand") and float(g.towns[ti].interval) >= 3.0, "town demand %d %%, growth step every %.1f days" % [int(float(g.towns[ti].demand) * 100), float(g.towns[ti].interval)])
	# a village merges into a city: stations renamed, lines untouched
	var a: int = order[0]; var b: int = order[order.size() - 1]
	for cand in order:
		for s in g.stops:
			if s.alive and str(s.name).begins_with(g.towns[cand].name) and cand != a: b = cand
	var bname: String = g.towns[b].name; var aname: String = g.towns[a].name
	var pa: int = g.towns[a].pop; var pb: int = g.towns[b].pop
	var lines_before := g.lines.size(); var stops_named := 0
	for s in g.stops:
		if s.alive and str(s.name).begins_with(bname): stops_named += 1
	Towns.merge(g, a, b)
	var renamed := 0
	for s in g.stops:
		if s.alive and str(s.name).begins_with(aname + "-" + bname): renamed += 1
	check(g.towns[a].pop == pa + pb and g.towns[b].pop == 0 and renamed == stops_named and g.lines.size() == lines_before and g.town_of(g.towns[b].center) != b, "village %s merged into %s: %d stations renamed, lines kept" % [bname, aname, renamed])

func _test_company(g: Game) -> void:
	var n0 := g.history.size()
	g._new_month()
	check(g.history.size() == n0 + 1 and g.history[-1].has("value"), "monthly record for graphs kept")
	g.add_news("zkouška")
	check(g.news.size() > 0 and g.news[-1][1] == "zkouška", "news history kept")
	var all := Fleet.all(g)
	if all.is_empty(): return
	var v = all[0]
	var cnt := all.size(); var m0 := g.money
	g.sell_vehicle(v)
	check(Fleet.all(g).size() == cnt - 1 and g.money > m0, "single vehicle sold")

func _test_rivals(g: Game) -> void:
	var m0 := g.money
	Rival.create(g, 2, 30000000)
	var opened := 0
	for ci in range(1, g.companies.size()):
		g.act_as(ci)
		g.set_block_signals(false)
		var cb := func(m: String) -> void: print("RIVAL MSG: ", m)
		g.message.connect(cb)
		for k in 3:
			if Rival._expand_bus(g, ci, g.companies[ci]): opened += 1
		Rival._expand_air(g, ci, g.companies[ci])
		Rival._politics(g, ci, g.companies[ci])
		Rival.month(g, ci)
		g.message.disconnect(cb)
	g.act_as(0)
	check(g.money == m0 and g.company == 0, "rivals spend their own money, not the player's")
	var rl := 0; var rv := 0
	for l in g.lines:
		if int(l.get("owner", 0)) > 0 and l.alive:
			rl += 1; rv += l.buses.size()
	check(opened > 0 and rl > 0 and rv > 0, "rivals opened %d lines with %d vehicles" % [rl, rv])
	var before: int = g.companies[1].state.money
	for i in 1500: g.step(0.1)
	check(g.company == 0 and int(g.companies[1].state.money) != before, "rival accounts run on their own (%s -> %s)" % [Game.fmt_money(before), Game.fmt_money(int(g.companies[1].state.money))])
	var earned := 0
	for ci in range(1, g.companies.size()): earned += int(g.companies[ci].state.ledger.income) + int(g.companies[ci].state.ledger_last.get("income", 0))
	check(earned > 0, "rival vehicles earn money (%s)" % Game.fmt_money(earned))
	var si := -1
	for k in g.stops.size():
		if g.stops[k].alive and int(g.stops[k].get("owner", 0)) > 0 and not g.stops[k].get("airport", false): si = k
	if si >= 0:
		g.bulldoze(g.stops[si].tile)
		check(g.stops[si].alive, "player cannot demolish a rival's stop")
	check(g.value_of(1) != 0 and g.pending_news.size() >= 0, "league values computed")
	var gm := g.money
	g.check_goals()
	check(Vehicles.load_variant("wagon_hopper@vuz_vysypny_uhli", 0.0).ends_with("_prazdny") and Vehicles.load_variant("wagon_hopper@vuz_vysypny_uhli", 0.4).ends_with("_pul") and Vehicles.load_variant("wagon_hopper@vuz_vysypny_uhli", 1.0) == "wagon_hopper@vuz_vysypny_uhli" and Vehicles.load_variant("wagon_box@vuz_kryty", 0.0) == "wagon_box@vuz_kryty", "open wagons have empty, half and full looks")
	check(g.goals_done.size() > 0 and g.money >= gm, "company goals reached and rewarded: %d" % g.goals_done.size())

func _test_metro(g: Game) -> void:
	g.money += 400000000
	var big: Array = g.towns.duplicate()
	big.sort_custom(func(a, b): return a.pop > b.pop)
	var c: Vector2i = big[0].center
	var a := c + Vector2i(-8, 0); var b := c + Vector2i(8, 0); var d := c + Vector2i(14, 6)
	var m0 := g.money
	check(g.build_metro(a, b) and g.build_metro(b, d), "metro tunnel dug under the town, also diagonally")
	var spent := m0 - g.money
	check(spent > 20 * Game.TRAM_COST * 15, "metro is far more expensive than tram track (%s for 23 tiles)" % Game.fmt_money(spent))
	var s1 := g.build_metro_station(a); var s2 := g.build_metro_station(c); var s3 := g.build_metro_station(d)
	var wet: bool = g.world.is_water(a.x, a.y) or g.world.is_water(c.x, c.y) or g.world.is_water(d.x, d.y)
	check(wet or (s1 >= 0 and s2 >= 0 and s3 >= 0 and g.build_metro_station(b) < 0), "metro stations built on straight tunnel, not on the bend")
	if wet: return
	var li := g.create_line([s1, s2, s3], "metro")
	check(li >= 0 and g.add_bus(li), "metro line created and train bought without a depot")
	if li < 0 or g.lines[li].buses.is_empty(): return
	var v: Bus = g.lines[li].buses[0]
	g.stops[s1].waiting = 300; g.stops[s2].waiting = 300
	var inc0: int = g.ledger.income
	for i in 900: g.step(0.1)
	check(v.layer == "metro" and not v.lost and v.profit_year + v.profit_last > 0, "metro train runs underground and earns (%s)" % Game.fmt_money(v.profit_year + v.profit_last))
	check(int(g.stops[s2].catchment) > 0, "metro station has a catchment (%d people)" % int(g.stops[s2].catchment))

func _test_blueprint(g: Game) -> void:
	g.money += 50000000
	var w := g.world
	# find flat free land twice: a source square and a target square
	var spots: Array = []
	for z in range(4, World.NZ - 12, 5):
		for x in range(4, World.NX - 12, 5):
			var ok := true
			for dz in 8:
				for dx in 8:
					if not w.can_build_lot(x + dx, z + dz) or w.tile_max(x + dx, z + dz) - w.tile_min(x + dx, z + dz) > 1.5: ok = false
			if ok and (spots.is_empty() or (Vector2(spots[0]) - Vector2(x, z)).length() > 12.0): spots.append(Vector2i(x, z))
			if spots.size() == 2: break
		if spots.size() == 2: break
	if spots.size() < 2:
		print("TEST SKIP no flat land for blueprint"); return
	var o: Vector2i = spots[0]
	g.build_rail(o + Vector2i(0, 1), o + Vector2i(6, 1)); g.build_rail(o + Vector2i(3, 1), o + Vector2i(6, 4))
	g.build_road(o + Vector2i(0, 6), o + Vector2i(6, 6))
	g.build_signal(o + Vector2i(1, 1), 1)
	var bp := Blueprint.copy(g, o, o + Vector2i(7, 7))
	check(bp.runs.size() >= 3 and bp.signals.size() == 1, "blueprint copied: %d runs, %d signal" % [bp.runs.size(), bp.signals.size()])
	var rot := Blueprint.rotated(bp)
	var t: Vector2i = spots[1]
	Blueprint.paste(g, rot, t)
	var rails := 0; var roads := 0; var sigs := 0
	for dz in 8:
		for dx in 8:
			var q := t + Vector2i(dx, dz)
			if w.rail[w.idx(q.x, q.y)] != 0: rails += 1
			if w.road[w.idx(q.x, q.y)] != 0: roads += 1
			if w.signals.has(q): sigs += 1
	check(rails == 10 and roads == 7 and sigs == 1, "blueprint pasted rotated: %d rail tiles, %d road tiles, %d signal" % [rails, roads, sigs])
	var back := Blueprint.rotated(Blueprint.rotated(Blueprint.rotated(rot)))
	check(back.w == bp.w and back.runs.size() == bp.runs.size(), "four quarter turns give the same blueprint")
	check(Blueprint.save(bp, "test sekce") and "test sekce" in Blueprint.saved(), "section saved for later")
	var ld := Blueprint.load_saved("test sekce")
	check(ld.runs.size() == bp.runs.size() and ld.signals.size() == 1 and ld.runs[0][1] == bp.runs[0][1] and Blueprint.cost(g, ld) == Blueprint.cost(g, bp), "saved section loads the same")
	Blueprint.delete_saved("test sekce")
	check(not ("test sekce" in Blueprint.saved()), "saved section deleted")

func _test_heightmap() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for z in 64:
		for x in 64:
			var v := x / 63.0
			img.set_pixel(x, z, Color(v, v, v))
	img.save_png("user://test_vyska.png")
	var nx := World.NX; var nz := World.NZ
	var w := World.new(1, {"nx": 48, "nz": 48, "heightmap": ProjectSettings.globalize_path("user://test_vyska.png")})
	var ok: bool = w.is_water(0, 20) and not w.is_water(40, 20) and w.tile_h(46, 20) > w.tile_h(20, 20) + 30.0
	World.NX = nx; World.NZ = nz
	check(ok, "terrain loaded from a heightmap picture")

func _airport_site(g: Game, c: Vector2i, kind: int) -> Vector2i:
	var w := g.world
	for r in range(6, 70, 2):
		for dz in range(-r, r + 1, 2):
			for dx in range(-r, r + 1, 2):
				if maxi(absi(dx), absi(dz)) != r: continue
				var t := c + Vector2i(dx, dz)
				var ok := true
				var hmin := 1e9; var hmax := -1e9
				for q in g.airport_tiles(t, kind, 0):
					if not w.inside(q.x, q.y) or not w.is_free(q.x, q.y) or w.is_water(q.x, q.y) or w.stop[w.idx(q.x, q.y)] >= 0: ok = false; break
					hmin = minf(hmin, w.tile_min(q.x, q.y)); hmax = maxf(hmax, w.tile_max(q.x, q.y))
				if ok and hmax - hmin <= 6.0: return t
	return Vector2i(-1, -1)

func _test_air(g: Game) -> void:
	g.money += 500000000
	var big: Array = g.towns.duplicate()
	big.sort_custom(func(a, b): return a.pop > b.pop)
	var second: Dictionary = big[1]
	for cand in big.slice(1):
		if int(cand.get("merged", -1)) < 0 and cand.pop > 0 and (Vector2(cand.center) - Vector2(big[0].center)).length() > 90.0:
			second = cand; break
	var a1 := _airport_site(g, big[0].center, 0); var a2 := _airport_site(g, second.center, 0)
	if a1.x < 0 or a2.x < 0:
		print("TEST SKIP no room for airports"); return
	var msgs: Array = []
	var cb := func(m: String) -> void: msgs.append(m)
	g.message.connect(cb)
	var s1 := g.build_airport(a1, 0); var s2 := g.build_airport(a2, 0)
	g.message.disconnect(cb)
	if s1 < 0 or s2 < 0: print("AIRPORT REFUSED: ", msgs, " year ", g.year)
	check(s1 >= 0 and s2 >= 0, "two small airports built")
	if s1 < 0 or s2 < 0: return
	# noise: a town will not take an unlimited number of airports
	var refused := false
	for i in 6:
		var a3 := _airport_site(g, big[0].center, 0)
		if a3.x < 0: break
		if g.build_airport(a3, 0) < 0: refused = true; break
	check(refused, "town noise limit stops more airports")
	var li := g.create_line([s1, s2], "air")
	var jet: Dictionary = {}
	for m in Game.PLANE_MODELS:
		if m.name == "Airbus A320": jet = m
	var nofit := not g.add_plane(li, jet)
	check(li >= 0 and nofit, "air line built; a jet does not fit a small airport")
	var ok := g.add_bus(li)
	check(ok and not g.planes.is_empty(), "small aircraft bought (%s)" % ("" if g.planes.is_empty() else g.planes[0].model.name))
	if not ok: return
	var pl: Aircraft = g.planes[g.planes.size() - 1]
	g.stops[s1].waiting = 30; g.stops[s2].waiting = 30
	var m0 := g.money; var top := 0.0; var d0 := g.delivered_total
	for i in 20000:
		g.step(0.05)
		top = maxf(top, pl.position.y - g.world.height_at(pl.position.x, pl.position.z))
		if pl.flights >= 2: break
	check(pl.flights >= 2 and top > 60.0 and g.delivered_total > d0, "aircraft flew both ways (flights %d, %d m above ground, carried %d)" % [pl.flights, int(top), g.delivered_total - d0])
	pl.months_since_maint = 40.0
	var f0 := pl.flights
	for i in 20000:
		g.step(0.05)
		if pl.in_hangar or pl.flights > f0 + 2 or not g.planes.has(pl): break
	check(pl.in_hangar or pl.months_since_maint < 1.0 or not g.planes.has(pl), "overdue aircraft goes to the hangar for full maintenance")

func _test_water(g: Game) -> void:
	var w := g.world
	g.money += 100000000
	# a coast tile next to the sea, near a town
	var best := Vector2i(-1, -1); var bd := 1e9
	for z in range(14, World.NZ - 14):
		for x in range(14, World.NX - 14):
			if not w.is_free(x, z) or w.navigable(Vector2i(x, z)) or w.stop[w.idx(x, z)] >= 0 or w.tile_max(x, z) - w.tile_min(x, z) > 2.0: continue
			var wet := false
			for k in 4:
				var n: Vector2i = Vector2i(x, z) + World.DIRS[k]
				if w.is_water(n.x, n.y): wet = true
			if not wet: continue
			var d := 1e9
			for tw in g.towns: d = minf(d, (Vector2(tw.center) - Vector2(x, z)).length())
			if d < bd: bd = d; best = Vector2i(x, z)
	if best.x < 0:
		print("TEST SKIP no coast for ships"); return
	# a canal from the coast inland, with a dock at its end
	var dir := Vector2i(1, 0)
	for k in 4:
		var n2: Vector2i = best - World.DIRS[k]
		if w.is_water(n2.x, n2.y): dir = World.DIRS[k]
	var c0 := best; var c1 := best + dir * 6
	var dug := g.build_canal(c0, c1, World.CANAL)
	check(dug > 0 and w.navigable(c1), "canal dug inland (%d tiles)" % dug)
	var d1 := -1
	var perp := Vector2i(-dir.y, dir.x)
	for cand in [c1 + dir, c1 + perp, c1 - perp, c1 - dir + perp, c1 - dir - perp, c1 - dir * 2 + perp]:
		if d1 < 0 and w.is_free(cand.x, cand.y) and not w.navigable(cand): d1 = g.build_dock(cand)
	var sea := best - dir
	var sea_far := Vector2i(-1, -1)
	for r in range(8, 60):
		for k in 8:
			var q: Vector2i = sea + World.DIRS8[k] * r
			if w.inside(q.x, q.y) and w.is_water(q.x, q.y) and sea_far.x < 0:
				var free_shore := Vector2i(-1, -1)
				for k2 in 4:
					var sh: Vector2i = q + World.DIRS[k2]
					if w.inside(sh.x, sh.y) and not w.navigable(sh) and w.is_free(sh.x, sh.y): free_shore = sh
				if free_shore.x >= 0 and not w.find_water_path(sea, {q: true}).is_empty(): sea_far = free_shore
	var d2 := g.build_dock(sea_far) if sea_far.x >= 0 else -1
	var dep := g.build_ship_depot(sea)
	var buoy := g.build_buoy(sea + World.DIRS8[4] * 2) if w.navigable(sea + World.DIRS8[4] * 2) else -1
	check(d1 >= 0 and d2 >= 0 and dep >= 0, "docks at the canal end and on the coast, ship depot (%d %d %d far=%s)" % [d1, d2, dep, sea_far])
	if d1 < 0 or d2 < 0 or dep < 0: return
	var stops: Array = [d1, d2] if buoy < 0 else [d1, buoy, d2]
	var li := g.create_line(stops, "ship")
	check(li >= 0, "ship line through the canal")
	if li < 0: return
	var model: Dictionary = {}
	for m in g.current_models("ship"):
		if m.get("freight", false) == false: model = m
	check(not model.is_empty() and g.add_bus(li, model), "passenger ship bought")
	var sh2: Bus = g.lines[li].buses[0]
	var visited := {}
	g.stops[d1].waiting = 40; g.stops[d2].waiting = 40
	var inc0: int = sh2.profit_year
	for i in 12000:
		g.step(0.05); visited[sh2.tile] = true
	check(visited.size() > 8 and not sh2.lost and sh2 is Ship, "ship sails between the docks (%d water tiles)" % visited.size())
	var on_water := true
	for t in visited:
		if not w.navigable(t): on_water = false
	check(on_water, "ship stays on water")

func _test_roads(g: Game) -> void:
	var w := g.world
	g.money += 50000000
	var run := _flat_run(g, 10, g.towns[0].center)
	if run.is_empty():
		print("TEST SKIP no land for road tests"); return
	var a: Vector2i = run[0]; var b: Vector2i = run[9]
	g.build_road(a, b, 1)
	check(w.road_type[w.idx(run[4].x, run[4].y)] == 1 and w.road_speed(run[4], false) == 30.0, "dirt track built, 30 km/h")
	check(g.convert_road(a, b, 0) == 10 and w.road_type[w.idx(run[4].x, run[4].y)] == 0, "dirt track converted to road")
	g.set_oneway(a, b)
	check(not w.find_path(a, b).is_empty() and w.find_path(b, a).is_empty(), "one-way road: only one way through")
	g.set_oneway(run[3], run[3]); g.set_oneway(run[3], run[3])
	for t in run: w.oneway.erase(t)
	# stop kinds
	var bs := g.build_stop(run[2], "bus"); var ts := g.build_stop(run[7], "truck")
	check(g.stop_serves(bs, "bus") and not g.stop_serves(bs, "truck") and g.stop_serves(ts, "truck") and not g.stop_serves(ts, "bus"), "bus stops and lorry ramps are separate")
	check(g.create_line([bs, ts], "bus") < 0, "bus line refused through a lorry ramp")
	var bay_t: Vector2i = run[5] + Vector2i(0, 1)
	var bay := g.build_stop(bay_t, "bus", true)
	check(bay >= 0 and w.road[w.idx(bay_t.x, bay_t.y)] != 0 and w.find_path(run[2], bay_t).size() > 1, "bay stop beside the road")
	# trams on a road and on bare land
	var run2 := _flat_run(g, 12, g.towns[mini(2, g.towns.size() - 1)].center)
	if run2.is_empty(): return
	g.build_road(run2[0], run2[5])
	check(g.build_tram(run2[0], run2[11]), "tram track on road and on bare land")
	var s1 := g.build_stop(run2[1], "both"); var s2 := g.build_stop(run2[10], "both")
	var dp := g.build_depot(run2[6] + Vector2i(0, 1))
	var tl := g.create_line([s1, s2], "tram")
	var models: Array = g.current_models("tram")
	check(s1 >= 0 and s2 >= 0 and dp >= 0 and tl >= 0 and not models.is_empty(), "tram stops, depot and line (%d tram models this year)" % models.size())
	if tl >= 0 and g.add_bus(tl, models[0]):
		var tv: Bus = g.lines[tl].buses[0]
		var tiles := {}
		for i in 3000:
			g.step(0.05); tiles[tv.tile] = true
		check(tiles.size() > 6 and not tv.lost and w.tram[w.idx(tv.tile.x, tv.tile.y)] != 0, "tram runs on its track (%d tiles visited)" % tiles.size())

func _test_links(g: Game) -> void:
	var w := g.world
	g.money += 200000000
	var run := _flat_run(g, 13, g.towns[1].center).slice(2, 11)
	if run.is_empty():
		print("TEST SKIP no flat land for a bridge"); return
	# a road under a rail bridge
	var mid: Vector2i = run[4]
	g.build_road(mid + Vector2i(0, -2), mid + Vector2i(0, 2))
	g.level_land(run[0], run[0]); g.level_land(run[8], run[8])
	# raise two plateaus well above the road, then level them
	var target := w.tile_max(mid.x, mid.y) + 7.5
	# two plateaus at the same height well above the road (terraforming tested elsewhere)
	var th: float = ceil(target)
	for side in [[run[0] + Vector2i(-5, -3), run[1] + Vector2i(1, 4)], [run[7] + Vector2i(0, -3), run[8] + Vector2i(6, 4)]]:
		for z in range(side[0].y, side[1].y + 1):
			for x in range(side[0].x, side[1].x + 1):
				w.set_corner(x, z, th)
	g.refresh_chunks()
	var a: Vector2i = run[1]; var b: Vector2i = run[7]
	var li := g.build_link(a, b, "bridge", "rail", 1)
	g.build_rail(run[0] + Vector2i(-2, 0), a); g.build_rail(b, run[8] + Vector2i(2, 0))
	if li < 0:
		print("bridge refused: ", w.link_error)
		for t in run: print("  ", t, " h=", w.tile_h(t.x, t.y), " min=", w.tile_min(t.x, t.y), " max=", w.tile_max(t.x, t.y), " road=", w.road[w.idx(t.x, t.y)])
	check(li >= 0, "rail bridge built over a road (%s)" % ("" if li < 0 else "deck %.1f m, ends %.1f / %.1f m" % [w.links[li].deck, w.links[li].ha, w.links[li].hb]))
	if li >= 0:
		var goals := {run[8] + Vector2i(2, 0): true}
		var p := w.find_rail_path(run[0] + Vector2i(-2, 0), goals)
		check(p.has(a) and p.has(b) and not p.has(mid), "train route crosses the bridge (%d tiles)" % p.size())
		var steep := 0.0
		var trp := Train.new(); trp.game = g; trp.loco = Train.LOCOS[1]; trp.wagon = Train.WAGONS[0]; trp.n_locos = 1
		var pp := trp._center_points(p)
		for i in range(1, pp.size()):
			var hd := Vector2(pp[i].x - pp[i - 1].x, pp[i].z - pp[i - 1].z).length()
			var near := false
			for e in [a, b]:
				if Vector2(pp[i].x, pp[i].z).distance_to(Vector2((e.x + 0.5) * World.TS, (e.y + 0.5) * World.TS)) < 9.0: near = true
			if hd > 0.5 and near: steep = maxf(steep, absf(pp[i].y - pp[i - 1].y) / hd)
		trp.free()
		check(steep < 0.12, "bridge approach grade at most %.0f %%" % (steep * 100))
		check(w.find_path(mid + Vector2i(0, -2), mid + Vector2i(0, 2)).size() == 5, "road under the bridge still works")
		var tr := Train.new(); tr.game = g; tr.loco = Train.LOCOS[1]; tr.wagon = Train.WAGONS[0]; tr.n_locos = 1
		var pts := tr._center_points(p)
		var top := -100.0
		for q in pts: top = maxf(top, q.y)
		check(top > w.tile_h(mid.x, mid.y) + 6.0, "train runs on the deck (%.1f m above ground %.1f m)" % [top, w.tile_h(mid.x, mid.y)])
		tr.free()
	# tunnel through a hill
	var run2 := _flat_run(g, 9, g.towns[g.towns.size() - 1].center)
	if run2.is_empty():
		print("TEST SKIP no land for a tunnel"); return
	for k in 30:
		var cover := 1e9
		for i in range(1, 8): cover = minf(cover, w.tile_min(run2[i].x, run2[i].y) - maxf(w.tile_h(run2[0].x, run2[0].y), w.tile_h(run2[8].x, run2[8].y)))
		if cover >= 6.0: break
		g.terraform(run2[1] + Vector2i(0, -2), run2[8] + Vector2i(0, 3), 1)
	var ta: Vector2i = run2[0]; var tb: Vector2i = run2[8]
	var tl := g.build_link(ta, tb, "tunnel", "road")
	g.level_land(ta + Vector2i(-2, 0), ta + Vector2i(-1, 0)); g.level_land(tb + Vector2i(1, 0), tb + Vector2i(2, 0))
	var r1 := g.build_road(ta + Vector2i(-2, 0), ta); var r2 := g.build_road(tb, tb + Vector2i(2, 0))
	if not (r1 and r2): print("tunnel approach roads: ", r1, " ", r2)
	if tl < 0: print("tunnel refused: ", w.link_error)
	var tend: Vector2i = tb + Vector2i(2, 0) if r2 else tb
	check(tl >= 0 and w.find_path(ta + Vector2i(-2, 0), tend).has(tb), "road tunnel built and routed")
	var nl := w.links.size()
	g.bulldoze(ta)
	check(tl < 0 or w.links[tl].is_empty(), "tunnel demolished from its portal")
	if tl >= 0: g.build_link(ta, tb, "tunnel", "road")

func _test_landscape(g: Game) -> void:
	var w := g.world
	var spot := _station_site(g, g.towns[0].center + Vector2i(8, 8), 4)
	if spot.is_empty():
		print("TEST SKIP no free land for landscape tools"); return
	var a: Vector2i = spot[1]
	var c := Vector2i(a.x + 1, a.y + 1)
	# a corner in open country that nothing stands on
	for r in range(0, 30):
		var found := false
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := Vector2i(a.x + 1 + dx, a.y + 1 + dz)
				if maxi(absi(dx), absi(dz)) == r and q.x > 2 and q.y > 2 and q.x < World.NX - 2 and q.y < World.NZ - 2 and w.corner_movable(q) and w.corner(q.x, q.y) > 2.0 and w.can_build_lot(q.x, q.y) and w.can_build_lot(q.x - 1, q.y - 1) and w.can_build_lot(q.x - 1, q.y) and w.can_build_lot(q.x, q.y - 1):
					c = q; found = true; break
			if found: break
		if found: break
	g.money = maxi(g.money, 5000000)
	var h0 := w.corner(c.x, c.y); var m0 := g.money
	check(g.terraform(c, c, 1) and is_equal_approx(w.corner(c.x, c.y), h0 + 1.0) and g.money < m0, "raise land: corner %.1f -> %.1f m" % [h0, w.corner(c.x, c.y)])
	g.terraform(c, c, -1); g.terraform(c, c, -1)
	check(is_equal_approx(w.corner(c.x, c.y), h0 - 1.0), "lower land")
	g.level_land(spot[0], spot[3])
	var flat := true
	for t in spot:
		var free_c := true
		for c2 in [t, t + Vector2i(1, 0), t + Vector2i(0, 1), t + Vector2i(1, 1)]:
			if not w.corner_movable(c2): free_c = false
		if free_c and w.tile_max(t.x, t.y) - w.tile_min(t.x, t.y) > 0.01: flat = false
	if not flat:
		for t in spot: print("level debug ", t, " ", w.tile_min(t.x, t.y), " ", w.tile_max(t.x, t.y), " h0=", w.corner(spot[0].x, spot[0].y))
	check(flat, "level land over %d tiles" % spot.size())
	# structures protect the ground
	var rt: Vector2i = spot[0] + Vector2i(0, 3)
	g.build_road(rt, rt + Vector2i(1, 0))
	check(not w.corner_movable(Vector2i(rt.x + 1, rt.y)), "ground under a road cannot be moved")
	g.plant_trees(spot[0], spot[3])
	check(w.tree_ovr[w.idx(a.x, a.y)] == 3, "trees planted")
	check(g.buy_land(spot[2]) and w.owned.has(spot[2]) and not w.can_build_lot(spot[2].x, spot[2].y) or w.owned.has(spot[2]), "land bought")
	check(g.place_object(spot[3], "vysilac") and not w.is_free(spot[3].x, spot[3].y), "transmitter built")
	g.place_sign(spot[0], "Test")
	check(g.signs.get(spot[0], "") == "Test", "sign placed")
	var n := g.bulldoze_area(spot[0], spot[3])
	check(n >= 3 and not w.objects.has(spot[3]) and not w.owned.has(spot[2]) and w.tree_ovr[w.idx(a.x, a.y)] == World.TREES_CLEARED, "dynamite over an area cleared %d tiles" % n)
	g.place_object(spot[3], "majak"); g.place_sign(spot[1], "Zůstane")

## Rail route from tile a (heading da) to tile b arriving with heading db; turns of at most 45 degrees.
func _rail_route(g: Game, a: Vector2i, da: int, b: Vector2i, db: int) -> Array:
	var w := g.world
	var start := [a, da]
	var came := {start: start}
	var queue: Array = [start]
	var qi := 0
	var endk: Array = []
	while qi < queue.size() and qi < 500000:
		var cur: Array = queue[qi]; qi += 1
		if cur[0] == b and cur[1] == db:
			endk = cur; break
		for k in 8:
			var d0: Vector2i = World.DIRS8[cur[1]]; var d1: Vector2i = World.DIRS8[k]
			if Vector2(d0.x, d0.y).normalized().dot(Vector2(d1.x, d1.y).normalized()) < 0.6: continue
			var n: Vector2i = cur[0] + d1
			var nk := [n, k]
			if came.has(nk) or not w.can_have_rail(n.x, n.y) or w.rail[w.idx(n.x, n.y)] != 0 and n != b: continue
			var rm := w.road[w.idx(n.x, n.y)]
			if rm != 0:
				# level crossing: straight across a straight road, and keep going straight after it
				if k >= 4 or cur[1] != k: continue
				if (World.DIRS8[k].x != 0 and rm != (World.DIR_N | World.DIR_S)) or (World.DIRS8[k].y != 0 and rm != (World.DIR_E | World.DIR_W)): continue
			var prm := w.road[w.idx(cur[0].x, cur[0].y)]
			if prm != 0 and cur[1] != k: continue
			if k >= 4 and not w.diagonal_clear(cur[0], n): continue
			if absf(w.tile_h(n.x, n.y) - w.tile_h(cur[0].x, cur[0].y)) > 2.8: continue
			came[nk] = cur; queue.append(nk)
	if endk.is_empty():
		return []
	var path: Array = [endk[0]]
	var c2: Array = endk
	while c2 != start:
		c2 = came[c2]; path.push_front(c2[0])
	return path

func _test_trains(g: Game) -> void:
	# physics: weight changes acceleration and braking; more locomotives pull harder but do not brake better
	var lm: Dictionary = Train.LOCOS[1]; var hop: Dictionary = Train.WAGONS[5]
	var t1 := Train.new(); t1.game = g; t1.loco = lm; t1.wagon = hop; t1.n_locos = 1
	for i in 10: t1.wagons.append({"pass": [], "load": []})
	var a_empty := t1.acceleration(5.0); var b_empty := t1.braking(); var m_empty := t1.mass_t()
	for wg in t1.wagons: wg.load = ["coal", 55, Vector2i.ZERO, 0]
	var a_full := t1.acceleration(5.0); var b_full := t1.braking(); var m_full := t1.mass_t()
	check(is_equal_approx(m_empty, 325.0) and is_equal_approx(m_full, 875.0), "train mass: empty %d t, loaded %d t" % [m_empty, m_full])
	check(a_full < a_empty * 0.6 and b_full < b_empty, "loaded train accelerates and brakes worse (%.2f vs %.2f m/s2)" % [a_full, a_empty])
	t1.n_locos = 2
	check(t1.acceleration(5.0) > a_full * 1.5 and is_equal_approx(t1.braking(), b_full), "two locomotives pull harder, braking stays the same")
	var t2 := Train.new(); t2.game = g; t2.loco = lm; t2.wagon = Train.WAGONS[0]; t2.wagons.append({"pass": [[80, Vector2i.ZERO, 0]], "load": []})
	check(is_equal_approx(t2.cargo_mass_t(), 6.4), "80 passengers weigh 6.4 t")
	t1.free(); t2.free()
	check(World.rail_arm_ok(World.DIR_E | World.DIR_W, 4) and World.rail_arm_ok(World.DIR_W, 1) and not World.rail_arm_ok(World.DIR_W, 0) and not World.rail_arm_ok(World.DIR_E | World.DIR_W, 2), "track rules: 45 degree bends and smooth switches allowed, right angles refused")
	# a real railway between two towns
	var pairs: Array = []
	for i in g.towns.size():
		for j in range(i + 1, g.towns.size()):
			pairs.append([(g.towns[i].center - g.towns[j].center).length(), i, j])
	pairs.sort_custom(func(x, y): return x[0] < y[0])
	var tr: Train = null
	var route: Array = []
	for pr in pairs.slice(0, 14):
		var ra := _station_site(g, g.towns[pr[1]].center, 4); var rb := _station_site(g, g.towns[pr[2]].center, 4)
		if ra.is_empty() or rb.is_empty():
			continue
		for combo in [[ra[3], 1, rb[0], 1], [ra[0], 3, rb[3], 3], [ra[3], 1, rb[3], 3], [ra[0], 3, rb[0], 1]]:
			route = _rail_route(g, combo[0], combo[1], combo[2], combo[3])
			if not route.is_empty(): break
		if route.is_empty(): continue
		g.build_rail(ra[0], ra[3]); g.build_rail(rb[0], rb[3])
		g.world.build_rail_path(route)
		var s1 := g.build_station(ra[0], ra[3]); var s2 := g.build_station(rb[0], rb[3])
		var li := g.create_line([s1, s2], "train") if s1 >= 0 and s2 >= 0 else -1
		if li < 0:
			# clean up the failed attempt so that the next pair starts on clear ground
			for sx in [s1, s2]:
				if sx >= 0: g.remove_stop(sx)
			for q in route + ra + rb: g.world.remove_rail(q.x, q.y)
			route = []
			continue
		g.build_rail_depot(route[route.size() / 2])
		if g.add_train(li, lm, 1, Train.WAGONS[0], 3):
			tr = g.lines[li].buses[0]
		break
	if tr == null and route.is_empty():
		print("TEST SKIP no buildable railway route on this map")
		return
	check(tr != null, "railway with two stations, a depot and a train built (%d tiles)" % route.size())
	if tr == null: return
	var d0 := g.delivered_total; var f0 := tr.fuel; var top := 0.0
	for i in 6000:
		g.step(0.05); top = maxf(top, tr.speed)
	check(g.delivered_total > d0, "train carried passengers: %d" % (g.delivered_total - d0))
	check(tr.fuel < f0 and top > 8.0, "train burns fuel (%.0f of %.0f l left), top speed %.0f km/h" % [tr.fuel, f0, top * 3.6])
	tr.fuel = 0.1 * float(tr.loco.tank); var m1 := g.money
	for i in 6000:
		g.step(0.05)
		if tr.fuel > 0.9 * float(tr.loco.tank): break
	check(tr.fuel > 0.8 * float(tr.loco.tank), "train refuelled at the depot")
	# road vehicle refuels at a depot too
	if not g.buses.is_empty():
		var bus: Bus = g.buses[0]
		var tank: float = float(bus.model.fuel[0])
		bus.fuel = tank * 0.1
		for i in 8000:
			g.step(0.05)
			if bus.fuel > tank * 0.9: break
		check(bus.fuel > tank * 0.5, "road vehicle refuelled at a depot")
	# orders: no loading anywhere -> the train runs empty
	var tl: Dictionary = g.lines[tr.line_index]
	for k in tl.stops.size(): g.set_order(tr.line_index, k, Game.ORD_NO_LOAD, true)
	for i in 5000: g.step(0.05)
	var carried := 0
	for wg in tr.wagons:
		for r in wg.pass: carried += int(r[0])
	check(carried == 0, "order 'nenakládat': train runs empty")
	for k in tl.stops.size(): g.set_order(tr.line_index, k, Game.ORD_NO_LOAD, false)
	# full load: the train waits at the first station until it is full
	g.set_order(tr.line_index, 0, Game.ORD_FULL, true)
	var left_full := -1.0; var prev_t := tr.target
	for i in 12000:
		g.step(0.05)
		if prev_t == 0 and tr.target == 1 % tl.stops.size() and left_full < 0.0: left_full = tr.load_fraction()
		prev_t = tr.target
	check(left_full >= 0.99, "order 'plně naložit': train left the first station full (%d %%)" % int(left_full * 100))
	g.set_order(tr.line_index, 0, Game.ORD_FULL, false)
	tr.loading = false
	# transfer: passengers are left at the second station and the train is paid for its part
	g.set_order(tr.line_index, 1, Game.ORD_TRANSFER, true)
	var s2: Dictionary = g.stops[tl.stops[1]]
	var dt0 := g.delivered_total; var w_max := 0
	for i in 6000:
		g.step(0.05); w_max = maxi(w_max, int(s2.waiting))
	check(w_max > 0 and g.order_at(tl, 1) == Game.ORD_TRANSFER, "order 'překládka': passengers left at %s (%d waiting)" % [s2.name, w_max])
	g.set_order(tr.line_index, 1, Game.ORD_TRANSFER, false)
	# signals: one-direction path signals along the line; the train reserves only up to the next one
	var placed := 0
	var lastp := -99
	for i in range(4, route.size() - 4):
		if i - lastp < 5: continue
		var fwd := World.DIRS8.find(route[i + 1] - route[i])
		if not g.world.straight_axis(route[i]).is_empty() and g.build_signal(route[i], World.SIG_PATH, fwd, true):
			lastp = i
			if g.world.straight_axis(route[i]).size() == 2:
				g.world.signals[route[i]] = [World.SIG_PATH, World.BITS8[fwd]]
			placed += 1
	var d1 := g.delivered_total; var partial := false
	for i in 9000:
		g.step(0.05)
		if tr.path_tiles.size() > 4 and tr.res_end < tr.path_tiles.size() - 1: partial = true
	check(placed > 0 and partial and g.delivered_total > d1, "signals (%d): train reserves section by section and still delivers" % placed)
	# waypoint: the train passes through it without stopping
	var wpt := Vector2i(-1, -1)
	for i in range(3, route.size() - 3):
		if not g.world.signals.has(route[i]) and not g.world.straight_axis(route[i]).is_empty() and g.world.stop[g.world.idx(route[i].x, route[i].y)] < 0 and g.world.road[g.world.idx(route[i].x, route[i].y)] == 0:
			wpt = route[i]; break
	if wpt.x >= 0:
		var wid := g.build_waypoint(wpt)
		if wid >= 0: g.lines[tr.line_index].stops.insert(1, wid)
		g.lines[tr.line_index].orders = []
		var seen_wp := false; var d2 := g.delivered_total
		for i in 9000:
			g.step(0.05)
			if tr.path_tiles.has(wpt) and tr.speed > 0.5 and tr.dwell <= 0.0 and tr.tile == wpt: seen_wp = true
			if OS.has_environment("WPDBG") and i % 600 == 0: print("DBG ", i, " tile ", tr.tile, " wpt ", wpt, " tgt ", tr.target, " sp ", snappedf(tr.speed, 0.1), " dw ", snappedf(tr.dwell, 0.1), " has ", tr.path_tiles.has(wpt), " load ", snappedf(tr.load_fraction(), 0.01), " loading ", tr.loading, " retry ", snappedf(tr.retry, 0.1), " wait ", snappedf(tr.waiting_days, 0.1), " need ", tr.need_fuel, " dep ", tr.to_depot)
		check(wid >= 0 and seen_wp and g.delivered_total > d2, "waypoint: train passes it at speed and keeps delivering")
	# electric locomotive needs electrified track
	var el_loco: Dictionary = Train.LOCOS[3]
	var nt0 := g.trains.size()
	var refused := not g.add_train(tr.line_index, el_loco, 1, Train.WAGONS[0], 2)
	for rt in route: g.electrify(rt, rt, true)
	for sid in g.lines[tr.line_index].stops:
		for st in g.stops[sid].tiles: g.electrify(st, st, true)
	var ok_el := g.add_train(tr.line_index, el_loco, 1, Train.WAGONS[0], 2)
	check(refused and ok_el and g.trains.size() == nt0 + 1, "electric loco refused without overhead line, accepted after electrification")
	if ok_el:
		var et: Train = g.trains[g.trains.size() - 1]
		g.accident(et, "Vlak", 0.0)
	g.add_train(tr.line_index, lm, 2, Train.WAGONS[2], 5)     # a second train stays for the save test
	# accident: rating falls, insurance and loans get more expensive
	var r0 := g.rating; var ins0 := g.insurance_factor(); var lr0 := g.loan_rate(); var nt := g.trains.size()
	g.accident(tr, "Vlak", 12.0)
	check(g.rating < r0 and g.insurance_factor() > ins0 and g.loan_rate() > lr0 and g.trains.size() == nt - 1, "accident: rating %d -> %d, insurance x%.2f -> x%.2f, loan rate %.1f %% -> %.1f %%" % [r0, g.rating, ins0, g.insurance_factor(), lr0 * 100, g.loan_rate() * 100])
	g.take_loan(500000)
	check(g.loan == 500000, "loan taken")

func run(main) -> void:
	var g: Game = main.game
	g.message.connect(func(m: String): print("MSG: ", m))
	check(g.towns.size() >= 4, "towns generated: %d" % g.towns.size())
	if not g.world.preset_towns.is_empty():
		var ok_pop := 0
		for t in g.towns:
			if t.pop >= t.target * 0.7: ok_pop += 1
		check(ok_pop > g.towns.size() * 0.9, "custom map: %d of %d towns reached their size, map %dx%d" % [ok_pop, g.towns.size(), World.NX, World.NZ])
		var praha: Dictionary = g.towns[0]
		check(praha.name == "Praha" and praha.pop > 900, "Praha has %d inhabitants" % praha.pop)
		print("TEST INFO total population ", g.total_pop())
		var rt := 0
		for ci in g.world.canal.size():
			if g.world.canal[ci] == World.RIVER: rt += 1
		var pr: Vector2i = praha.center
		var near := false
		for dz in range(-12, 13):
			for dx in range(-12, 13):
				if g.world.inside(pr.x + dx, pr.y + dz) and g.world.canal[g.world.idx(pr.x + dx, pr.y + dz)] == World.RIVER: near = true
		check(rt > 3000 and near, "real rivers carved: %d river tiles, Vltava flows through Praha" % rt)
		var nb := 0
		for t in g.towns: nb += int(t.get("bridges", 0))
		check(nb >= 2 and int(praha.get("bridges", 0)) >= 1, "towns on rivers built their own bridges: %d, Praha %d" % [nb, int(praha.get("bridges", 0))])
		check(g.industries.size() > 100, "industries on the big map: %d" % g.industries.size())
		var sd2 := {}
		if SaveGame.save(g, "test-bot-cz.tzs"): sd2 = SaveGame.read("test-bot-cz.tzs")
		var g3 := Game.new(); g3.headless = true
		main.add_child(g3)
		if not sd2.is_empty(): SaveGame.restore(g3, sd2)
		check(not sd2.is_empty() and g3.total_pop() == g.total_pop() and World.NX == 1024 and g3.world.heights == g.world.heights, "big map saved and loaded")
		_finish(); return
	var pop0 := g.total_pop()
	check(pop0 > 200, "initial population %d" % pop0)
	var big := 0
	for b in g.world.buildings:
		if b.kind != "": big += 1
	check(big > 30, "initial buildings %d" % big)
	# pathfinding across a town grid
	var t0: Dictionary = g.towns[0]
	var far := 0
	for k in 4:
		for n in range(1, 5):
			var q: Vector2i = t0.center + World.DIRS[k] * n
			if g.world.inside(q.x, q.y) and g.world.road[g.world.idx(q.x, q.y)] != 0 and g.world.find_path(t0.center, q).size() == n + 1:
				far = maxi(far, n)
	check(far >= 1, "pathfinding along a street (%d tiles)" % (far + 1))
	var res := build_demo(main)
	if res.is_empty(): res = build_demo(main, 150.0)
	check(not res.is_empty(), "built a bus line between two towns")
	if res.is_empty():
		_finish(); return
	var li: int = res[0]
	var money0 := g.money
	var line: Dictionary = g.lines[li]
	check(line.buses.size() == 3, "3 buses on the line")
	var visited := {}
	for i in 5000:      # ~250 days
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
	# industries: a truck line from a producer to a consumer of its cargo
	check(g.industries.size() >= 8, "industries generated: %d" % g.industries.size())
	var pairs := _cargo_pairs(g)
	check(not pairs.is_empty(), "found producers and consumers to connect (%d pairs)" % pairs.size())
	var done := false
	for pi in mini(pairs.size(), 8):
		if done: break
		var pair: Array = pairs[pi]
		var src: Dictionary = g.industries[pair[1]]; var dst: Dictionary = g.industries[pair[2]]
		var sa2 := _industry_stop(g, src); var sb2 := _industry_stop(g, dst)
		if sa2 < 0 or sb2 < 0 or not _connect(g, g.stops[sa2].tile, g.stops[sb2].tile): continue
		var dp := -1
		for dd in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, -1)]:
			if dp < 0: dp = g.build_depot(g.stops[sa2].tile + dd * 2)
			if dp < 0: dp = g.build_depot(g.stops[sa2].tile + dd)
		var tl := g.create_line([sa2, sb2], "truck")
		if tl < 0 or dp < 0: continue
		g.add_bus(tl); g.add_bus(tl)
		var before := g.delivered_cargo
		for i in 3600: g.step(0.05)
		check(g.delivered_cargo > before, "cargo delivered: %d t of %s (%s -> %s)" % [g.delivered_cargo - before, pair[3], src.name, dst.name])
		check(dst.delivered > 0, "consumer received cargo")
		done = true
	check(done, "truck line between industries works")
	_test_trains(g)
	_test_landscape(g)
	_test_links(g)
	_test_roads(g)
	_test_water(g)
	_test_air(g)
	_test_towns(g)
	_test_growth(g)
	_test_blueprint(g)
	_test_metro(g)
	_test_company(g)
	_test_rivals(g)
	_test_heightmap()
	var jam := 0; var road_veh := 0
	for v in g.buses + g.cars:
		if v.layer == "road":
			road_veh += 1
			if v.blocked_time > 8.0: jam += 1
	print("TEST INFO road vehicles ", road_veh, ", stuck behind others right now ", jam)
	check(road_veh == 0 or jam < maxi(4, road_veh / 5), "streets are not jammed (%d of %d waiting long)" % [jam, road_veh])
	var sc: Array = Rules.score(g)
	check(int(sc[0]) > 0 and int(sc[0]) <= 1000 and sc[1].size() == 9, "performance rating: %d of 1000 (%s)" % [int(sc[0]), Rules.score_name(int(sc[0]))])
	var ci0 := g.cost_index()
	g.rules["inflation"] = false
	check(g.cost_index() == 1.0 and ci0 > 1.0, "inflation can be switched off")
	g.rules["inflation"] = true
	g.rules["max_road"] = 0
	var lim_li := -1
	for lq in g.lines.size():
		if g.lines[lq].alive and g.lines[lq].kind == "bus" and int(g.lines[lq].get("owner", 0)) == 0: lim_li = lq
	var over: bool = Rules.count_kind(g, "bus") >= 50
	check(lim_li < 0 or g.add_bus(lim_li) != over, "vehicle limit from the settings is enforced")
	g.rules.erase("max_road")
	var ni := g.industries.size()
	for yy in 12: Rules._economy(g)
	var changed := 0
	for ind in g.industries:
		if float(ind.get("rate", 1.0)) != 1.0 or ind.get("closed", false): changed += 1
	check(changed > 0 and g.industries.size() >= ni, "industries change production over the years (%d changed, %d new)" % [changed, g.industries.size() - ni])
	Rules._model_news(g); Rules.month(g); Rules._bankruptcy(g)
	g.editor = true; g.editor_money = 5000000
	var em := g.money
	check(g.spend(999999999999) and g.money == em, "scenario editor builds for free")
	g.start_scenario()
	check(not g.editor and g.money == 5000000, "scenario starts with the chosen money")
	g.money = em
	if OS.has_environment("AISIM"):
		for y in 8:
			for i in 3650: g.step(0.1)
			for ci in range(1, g.companies.size()):
				var co: Dictionary = g.companies[ci]
				var nl := 0; var nv := 0
				for l in g.lines:
					if l.alive and int(l.get("owner", 0)) == ci:
						nl += 1; nv += l.buses.size()
				print("AISIM %d %s money %s loan %s lines %d veh %d last income %s dead %s" % [g.year, co.name, Game.fmt_money(int(co.state.money)), Game.fmt_money(int(co.state.loan)), nl, nv, Game.fmt_money(int(co.state.ledger_last.get("income", 0))), str(co.get("dead", false))])
	# every company window opens without a script error
	if main.get("lines_panel") != null and main.lines_panel != null:
		Windows.vehicles(main); Windows.vehicles(main, "train", "age")
		for v in Fleet.all(g).slice(0, 40): Windows.vehicle(main, v)
		for gr in Windows.GRAPHS: Windows.graphs(main, gr[0])
		Windows.news(main); Windows.cheats(main); Windows.league(main); Windows.goals(main); Windows.blueprints(main); Windows.rules(main); Windows.score(main); Windows.stations(main)
		main._towns_window(); main._industry_window(); main._subsidy_window()
		for q in [g.towns[0].center, Vector2i(2, 2), g.stops[0].tile, Vector2i(World.NX / 2, World.NZ / 2)]: main._show_info(q)
		main._close_win()
		for tl in [main.Tool.COPY, main.Tool.PASTE, main.Tool.METRO, main.Tool.INFO]: main.set_tool(tl)
		for cat in ["metro", "firm", "land", "select"]: main._pick_cat(cat)
		for mm in Minimap.MODES:
			main.minimap.set_mode(mm[0]); main.minimap._rows(World.NZ); main.minimap._finish()
		check(true, "company windows open")
	# a station on bare land brings its own track
	var site := _station_site(g, g.towns[g.towns.size() - 1].center, 3)
	if not site.is_empty():
		var sid := g.build_station(site[0], site[2])
		var mm: int = g.world.rail[g.world.idx(site[1].x, site[1].y)]
		check(sid >= 0 and mm == (World.DIR_E | World.DIR_W), "station built without track lays its own rails")
	# accounting: profit is taxed at 21 % of the base rounded down to thousands
	g.ledger = {"income": 5000900, "running": 1000000, "maintenance": 500000, "infra": 0, "vehicles": 0, "other": 0, "tax": 0}
	g.assets = [[1000000, g.year, 5], [3000000, g.year, 30]]
	g.loss_carry = [[g.year - 1, 200000]]
	var tc := g.tax_calc(g.ledger)
	check(tc.depreciation == 300000 and tc.profit == 3200900 and tc.base == 3000000 and tc.tax == 630000, "tax: profit %d, base %d, tax %d" % [tc.profit, tc.base, tc.tax])
	var m0 := g.money
	g._new_year_accounts(); g.day_of_year = 89; g._new_day()
	check(g.money <= m0 - 630000 and g.tax_due == 0, "tax paid on 1 April")
	# save and load: the restored game matches
	var okw := SaveGame.save(g, "test-bot.tzs")
	var sd := SaveGame.read("test-bot.tzs")
	check(okw and not sd.is_empty(), "game saved")
	if not sd.is_empty():
		var g2 := Game.new(); g2.headless = true
		main.add_child(g2)
		SaveGame.restore(g2, sd)
		var same: bool = g2.money == g.money and g2.year == g.year and g2.towns.size() == g.towns.size() and g2.total_pop() == g.total_pop() and g2.buses.size() == g.buses.size() and g2.industries.size() == g.industries.size() and g2.world.road == g.world.road and g2.lines.size() == g.lines.size() and g2.trains.size() == g.trains.size() and is_equal_approx(g2.rating, g.rating) and g2.loan == g.loan and g2.world.objects.size() == g.world.objects.size() and g2.signs.size() == g.signs.size() and g2.world.tree_ovr == g.world.tree_ovr and g2.world.links.size() == g.world.links.size() and g2.world.jumps.size() == g.world.jumps.size() and g2.world.canal == g.world.canal and g2.planes.size() == g.planes.size()
		check(same, "loaded game matches: %d towns, %d inhabitants, %d vehicles, %d lines" % [g2.towns.size(), g2.total_pop(), g2.buses.size(), g2.lines.size()])
		var d0 := g2.delivered_total + g2.delivered_cargo
		for i in 3000: g2.step(0.05)
		check(g2.delivered_total + g2.delivered_cargo > d0, "loaded game keeps running (deliveries continue)")
		g2.queue_free()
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
