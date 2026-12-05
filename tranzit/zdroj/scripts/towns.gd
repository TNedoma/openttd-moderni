class_name Towns
extends RefCounted
## How towns grow: demand from transport and supplies, land value, districts, avenues (also diagonal),
## big buildings over several tiles, renewal of old houses, decline, and villages merging into cities.
## One tile is 10 x 10 metres, so a hospital or a stadium takes many tiles.

## id, name, tiles wide, tiles deep, inhabitants needed, first year, where: 0 centre, 1 anywhere, 2 edge
const LANDMARKS := [
	["church", "Kostel", 2, 3, 150, 0, 0],
	["townhall", "Radnice", 2, 2, 800, 0, 0],
	["school", "Škola", 3, 2, 1500, 0, 1],
	["bank", "Banka", 2, 3, 3000, 0, 0],
	["store", "Obchodní dům", 3, 4, 5000, 1900, 0],
	["hospital", "Nemocnice", 4, 5, 8000, 0, 2],
	["stadium", "Stadion", 6, 8, 15000, 1920, 2],
	["tower", "Mrakodrap", 3, 3, 20000, 1965, 0],
	["hall", "Výstaviště", 5, 6, 30000, 1925, 2],
]

static func radius(t: Dictionary) -> float:
	return 4.0 + sqrt(float(t.pop)) / 2.2

static func active(t: Dictionary) -> bool:
	return int(t.get("merged", -1)) < 0

static func landmark_name(kind: String) -> String:
	for l in LANDMARKS:
		if l[0] == kind: return l[1]
	return ""

# ------------------------------------------------------------------ land value and districts

## What surrounds a lot: [near station, near water, near rail, near industry, near airport].
static func surroundings(g: Game, lot: Vector2i) -> Array:
	var w := g.world
	var station := false; var airport := false
	for s in g.stops:
		if not s.alive or s.get("waypoint", false) or s.get("buoy", false): continue
		var d := (Vector2(s.tile) - Vector2(lot)).length()
		if s.get("airport", false):
			if d < 14.0: airport = true
		elif d < 5.5: station = true
	var water := false; var rail := false; var industry := false
	for dz in range(-4, 5):
		for dx in range(-4, 5):
			var p := lot + Vector2i(dx, dz)
			if not w.inside(p.x, p.y): continue
			var m := maxi(absi(dx), absi(dz))
			if m <= 3 and w.navigable(p): water = true
			if m <= 2 and w.rail[w.idx(p.x, p.y)] != 0: rail = true
			if w.industry[w.idx(p.x, p.y)] >= 0: industry = true
			var bi := w.building[w.idx(p.x, p.y)]
			if bi >= 0 and w.buildings[bi].kind == "industry": industry = true
	return [station, water, rail, industry, airport]

## Land value 0..1.3: centre and stations raise it, noise lowers it.
static func land_value(g: Game, t: Dictionary, lot: Vector2i, sur: Array) -> float:
	var v := clampf(1.0 - (Vector2(lot) - Vector2(t.center)).length() / radius(t), 0.0, 1.0)
	if sur[0]: v += 0.25
	if sur[1]: v += 0.12
	if sur[2]: v -= 0.25
	if sur[3]: v -= 0.3
	if sur[4]: v -= 0.35
	return clampf(v, 0.0, 1.3)

static func pick_kind(g: Game, t: Dictionary, lot: Vector2i) -> Array:
	var sur := surroundings(g, lot)
	var v := land_value(g, t, lot, sur)
	var pop: int = t.pop
	var edge := (Vector2(lot) - Vector2(t.center)).length() / radius(t)
	var r := g.rng.randf()
	# industrial zone: by the railway or next to other industry, away from the centre
	if pop > 1200 and edge > 0.5 and (sur[2] or sur[3]) and r < 0.45:
		return ["industry", 1]
	if pop > 250 and r < 0.045:
		return ["park", 1]
	if pop > 1200 and edge > 0.75 and r < 0.1:
		return ["industry", 1]
	if pop > 3000 and v > 0.8 and r < 0.35 and g.year >= 1965:
		return ["office", g.rng.randi_range(8, 12 + mini(pop / 1500, 14))]
	if pop > 400 and v > 0.55 and r < 0.4:
		return ["shop", g.rng.randi_range(2, 3)]
	if pop > 300 and v > 0.4 and r < 0.7:
		return ["apartment", g.rng.randi_range(3, 4 + mini(pop / 1200, 5))]
	# villas by the water or forest, small houses elsewhere
	return ["house", 2 if sur[1] and not sur[2] else g.rng.randi_range(1, 2)]

# ------------------------------------------------------------------ growth step

## Directions (0..7) of the main avenues: towards the nearest towns, the rest of the cross.
static func avenues(g: Game, ti: int) -> Array:
	var t: Dictionary = g.towns[ti]
	if t.has("avenues") and int(t.get("avenues_year", -1)) == g.year: return t.avenues
	var out: Array = [0, 1, 2, 3]
	var near: Array = []
	for j in g.towns.size():
		if j == ti or not active(g.towns[j]): continue
		near.append([(Vector2(g.towns[j].center) - Vector2(t.center)).length(), j])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for e in near.slice(0, 2):
		var d: Vector2 = (Vector2(g.towns[e[1]].center) - Vector2(t.center)).normalized()
		var best := 0; var bd := -2.0
		for k in 8:
			var dk: Vector2 = Vector2(World.DIRS8[k]).normalized()
			if dk.dot(d) > bd: bd = dk.dot(d); best = k
		if not out.has(best): out.append(best)
	t["avenues"] = out; t["avenues_year"] = g.year
	return out

static func grow(g: Game, ti: int) -> void:
	var t: Dictionary = g.towns[ti]
	if not active(t): return
	# growth speed from the game settings: skip some turns or take extra ones
	var gf := Rules.factor(g, "town_growth")
	if not g.generating and not g.get("_grow_extra"):
		if gf <= 0.0 or g.rng.randf() > gf: return
		if gf > 1.0:
			g.set("_grow_extra", true)
			for extra in int(gf - 1.0 + g.rng.randf()): grow(g, ti)
			g.set("_grow_extra", false)
	var w := g.world
	var c: Vector2i = t.center
	var rad := int(radius(t))
	if g.rng.randf() < 0.12 and try_landmark(g, ti): return
	if not g.generating and g.rng.randf() < 0.05 and renew(g, ti): return
	var roads: Array = []
	for dz in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var p := c + Vector2i(dx, dz)
			if w.inside(p.x, p.y) and w.road[w.idx(p.x, p.y)] != 0:
				roads.append(p)
	if roads.is_empty(): return
	for attempt in 12:
		var r: Vector2i = roads[g.rng.randi() % roads.size()]
		var dist := float((r - c).length())
		if g.rng.randf() < 0.72:
			var k := g.rng.randi() % 4
			var lot: Vector2i = r + World.DIRS[k]
			if w.inside(lot.x, lot.y) and w.building[w.idx(lot.x, lot.y)] >= 0:
				if g._try_upgrade(ti, lot, dist): return
				continue
			if w.can_build_lot(lot.x, lot.y) and not g._on_grid(t, lot) and not w.owned.has(lot) and not _on_avenue(g, ti, lot):
				g._add_building(ti, lot, (k + 2) % 4, pick_kind(g, t, lot))
				return
		elif g.rng.randf() < 0.45:
			if _extend_avenue(g, ti): return
		else:
			if _extend_grid(g, ti, r): return

static func _on_avenue(g: Game, ti: int, p: Vector2i) -> bool:
	var d: Vector2i = p - g.towns[ti].center
	if d == Vector2i.ZERO: return true
	for k in avenues(g, ti):
		if k < 4: continue
		var dk: Vector2i = World.DIRS8[k]
		if d.x * dk.y == d.y * dk.x and signi(d.x) == dk.x and signi(d.y) == dk.y: return true
	return false

## Lengthen one of the avenues by a tile (also diagonal ones).
static func _extend_avenue(g: Game, ti: int) -> bool:
	if not g.generating and not g.rule("town_roads"): return false
	var t: Dictionary = g.towns[ti]
	var w := g.world
	var av := avenues(g, ti)
	var k: int = av[g.rng.randi() % av.size()]
	var d: Vector2i = World.DIRS8[k]
	var p: Vector2i = t.center
	var lim := int(radius(t)) + 3
	for s in lim:
		var n := p + d
		if not w.inside(n.x, n.y): return false
		if w.road[w.idx(n.x, n.y)] != 0 and (w.road[w.idx(p.x, p.y)] & World.BITS8[k]) != 0:
			p = n; continue
		if w.owned.has(n) or not w.can_have_road(n.x, n.y) or w.tile_max(n.x, n.y) - w.tile_min(n.x, n.y) > 3.0: return false
		if w.building[w.idx(n.x, n.y)] >= 0: return false
		return w.connect_tiles(p, n)
	return false

static func _extend_grid(g: Game, ti: int, r: Vector2i) -> bool:
	if not g.generating and not g.rule("town_roads"): return false
	var t: Dictionary = g.towns[ti]
	var w := g.world
	var c: Vector2i = t.center
	var k := g.rng.randi() % 4
	var d: Vector2i = World.DIRS[k]
	var n := r + d
	if not w.inside(n.x, n.y) or w.road[w.idx(n.x, n.y)] != 0 or w.owned.has(n): return false
	if not g._on_grid(t, n) or (n - c).length() > radius(t) + 2: return false
	var rel: Vector2i = n - c
	if (d.x != 0 and posmod(rel.y, 4) != 0) or (d.y != 0 and posmod(rel.x, 4) != 0): return false
	if not w.can_have_road(n.x, n.y) or w.tile_max(n.x, n.y) - w.tile_min(n.x, n.y) >= 3.0: return false
	w.connect_tiles(r, n)
	for k2 in 4:
		var m: Vector2i = n + World.DIRS[k2]
		if m != r and w.inside(m.x, m.y) and w.road[w.idx(m.x, m.y)] != 0 and g._on_grid(t, m):
			var rel2: Vector2i = m - c
			if posmod(rel2.x, 4) == 0 and posmod(rel2.y, 4) == 0 or (World.DIRS[k2].x != 0 and posmod(rel.y, 4) == 0) or (World.DIRS[k2].y != 0 and posmod(rel.x, 4) == 0):
				w.connect_tiles(n, m)
	return true

## Replace a house older than 70 years by a new one of today's style.
static func renew(g: Game, ti: int) -> bool:
	var t: Dictionary = g.towns[ti]
	if t.buildings.is_empty() or float(t.get("demand", 0.5)) < 0.5: return false
	for attempt in 6:
		var bi: int = t.buildings[g.rng.randi() % t.buildings.size()]
		var b: Dictionary = g.world.buildings[bi]
		if b.kind == "" or b.has("w") or b.kind == "park" or g.year - int(b.get("year", g.year)) < 70: continue
		g._replace_building(bi, [b.kind, b.floors])
		return true
	return false

# ------------------------------------------------------------------ big buildings

static func has_landmark(g: Game, ti: int, kind: String) -> int:
	var n := 0
	for bi in g.towns[ti].buildings:
		if g.world.buildings[bi].kind == kind: n += 1
	return n

static func try_landmark(g: Game, ti: int) -> bool:
	var t: Dictionary = g.towns[ti]
	for l in LANDMARKS:
		if int(t.pop) < int(l[4]) or g.year < int(l[5]): continue
		var have := has_landmark(g, ti, l[0])
		var want := 1
		if l[0] == "tower": want = 1 + (int(t.pop) - 20000) / 12000
		elif l[0] == "school": want = 1 + int(t.pop) / 12000
		elif l[0] == "church": want = 1 + int(t.pop) / 25000
		if have >= want: continue
		return place_landmark(g, ti, l)
	return false

static func place_landmark(g: Game, ti: int, l: Array) -> bool:
	var t: Dictionary = g.towns[ti]
	var w := g.world
	var rad := radius(t)
	var roads: Array = []
	var ri := int(rad) + 3
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			var q: Vector2i = t.center + Vector2i(dx, dz)
			if w.inside(q.x, q.y) and w.road[w.idx(q.x, q.y)] != 0:
				var e := Vector2(dx, dz).length() / rad
				if (int(l[6]) == 0 and e < 0.55) or int(l[6]) == 1 or (int(l[6]) == 2 and e > 0.5): roads.append(q)
	if roads.is_empty(): return false
	for attempt in 300:
		var W: int = l[2]; var H: int = l[3]
		if g.rng.randf() < 0.5:
			W = l[3]; H = l[2]
		# the building stands beside a street
		var r: Vector2i = roads[g.rng.randi() % roads.size()]
		var o: Vector2i
		match g.rng.randi() % 4:
			0: o = r + Vector2i(1, -(g.rng.randi() % H))
			1: o = r + Vector2i(-W, -(g.rng.randi() % H))
			2: o = r + Vector2i(-(g.rng.randi() % W), 1)
			_: o = r + Vector2i(-(g.rng.randi() % W), -H)
		var ok := true
		var hmin := 1e9; var hmax := -1e9
		for z in H:
			for x in W:
				var p := o + Vector2i(x, z)
				if not w.inside(p.x, p.y) or not w.can_build_lot(p.x, p.y) or w.owned.has(p) or w.stop[w.idx(p.x, p.y)] >= 0 or _on_avenue(g, ti, p):
					ok = false; break
				hmin = minf(hmin, w.tile_min(p.x, p.y)); hmax = maxf(hmax, w.tile_max(p.x, p.y))
			if not ok: break
		if not ok or hmax - hmin > 4.0: continue
		_build_landmark(g, ti, l[0], o, W, H)
		return true
	return false

static func _build_landmark(g: Game, ti: int, kind: String, o: Vector2i, W: int, H: int) -> int:
	var w := g.world
	var tiles: Array = []
	var h := 0.0
	for z in H:
		for x in W:
			tiles.append(o + Vector2i(x, z)); h += w.tile_h(o.x + x, o.y + z)
	h = maxf(h / tiles.size(), World.SEA + 0.6)
	for z in H + 1:
		for x in W + 1:
			w.set_corner(o.x + x, o.y + z, h)
	var floors := 1
	var pop := 0
	if kind == "tower":
		floors = g.rng.randi_range(22, 30 + mini(int(g.towns[ti].pop) / 4000, 25))
		pop = floors * 60
	var b := {"kind": kind, "floors": floors, "variant": g.rng.randi() % 840, "tile": o, "town": ti, "dir": 0, "pop": pop, "node": null,
		"year": g.year if not g.generating else g.year - g.rng.randi_range(0, 60), "w": W, "h": H}
	var bi := w.buildings.size()
	w.buildings.append(b)
	for p in tiles:
		w.building[w.idx(p.x, p.y)] = bi
		w.tree_ovr[w.idx(p.x, p.y)] = World.TREES_CLEARED
		w.mark_dirty(p.x, p.y)
	g.towns[ti].pop += pop
	g.towns[ti].buildings.append(bi)
	g._make_building_node(bi)
	if not g.generating:
		g.message.emit("%s: nová stavba – %s." % [g.towns[ti].name, landmark_name(kind)])
	return bi

static func footprint(b: Dictionary) -> Array:
	var out: Array = []
	for z in int(b.get("h", 1)):
		for x in int(b.get("w", 1)):
			out.append(b.tile + Vector2i(x, z))
	return out

# ------------------------------------------------------------------ demand, decline, merging

## A town on a river builds its own bridges: from a street that ends at the bank straight across
## the water (rivers and canals up to 5 tiles wide). Returns true when a bridge was built.
static func try_bridge(g: Game, ti: int) -> bool:
	var t: Dictionary = g.towns[ti]
	var w := g.world
	var have: int = int(t.get("bridges", 0))
	if have >= 1 + int(t.pop / 4000): return false
	var R := int(clampf(radius(t), 6.0, 22.0))
	var cands: Array = []
	for dz in range(-R, R + 1):
		for dx in range(-R, R + 1):
			var a: Vector2i = t.center + Vector2i(dx, dz)
			if not w.inside(a.x, a.y) or w.road[w.idx(a.x, a.y)] == 0 or w.jumps.has(a) or w.stop[w.idx(a.x, a.y)] >= 0: continue
			for k in 4:
				var d: Vector2i = World.DIRS[k]
				var p := a + d
				# the street may end a few tiles short of the bank: the town extends it first
				var gap := 0
				while gap < 10 and w.inside(p.x, p.y) and not (w.canal[w.idx(p.x, p.y)] != 0 or w.is_water(p.x, p.y)) and w.road[w.idx(p.x, p.y)] == 0 and w.can_have_road(p.x, p.y):
					p += d; gap += 1
				if not w.inside(p.x, p.y) or not (w.canal[w.idx(p.x, p.y)] != 0 or w.is_water(p.x, p.y)): continue
				var bank := p - d
				var n := 0
				while w.inside(p.x, p.y) and (w.canal[w.idx(p.x, p.y)] != 0 or w.is_water(p.x, p.y)) and n < 11:
					p += d; n += 1
				if n > 10 or not w.inside(p.x, p.y) or not w.can_have_road(p.x, p.y) or w.jumps.has(p): continue
				cands.append([Vector2(dx, dz).length() + n * 2.0 + gap * 1.5, bank, p, a])
	if cands.is_empty(): return false
	cands.sort_custom(func(x, y): return x[0] < y[0])
	var was_editor := g.editor; var was_block := g.is_blocking_signals()
	var pt := g.player_tiles; var na := g.assets.size()
	g.editor = true; g.set_block_signals(true)
	w.town_bridge = true
	var ok := false
	for c in cands.slice(0, 12):
		var types: Array = g.bridge_types(int((c[2] - c[1]).length()) + 1)
		if types.is_empty(): continue
		if c[3] != c[1] and not g.build_road(c[3], c[1]): continue
		if g.build_link(c[1], c[2], "bridge", "road", int(types[0])) >= 0:
			ok = true
			# a short street on the far bank so that the town can grow there
			var d2: Vector2i = Train._unit(c[2] - c[1])
			g.build_road(c[2], c[2] + d2 * 2)
			break
	g.editor = was_editor; g.set_block_signals(was_block)
	w.town_bridge = false
	g.player_tiles = pt
	if g.assets.size() > na: g.assets.resize(na)
	if ok: t["bridges"] = have + 1
	return ok

static func month(g: Game) -> void:
	for ti in g.towns.size():
		var t: Dictionary = g.towns[ti]
		if not active(t): continue
		if int(t.pop) >= 400 and g.rule("town_roads") and g.rng.randf() < 0.06:
			if try_bridge(g, ti): g.message.emit("Město %s si postavilo most přes řeku." % t.name)
		var pop := float(t.pop)
		var d := 0.35
		d += minf(0.4, float(t.served) / (pop * 0.15 + 20.0) * 0.4)
		var goods := float(t.get("goods", 0.0))
		d += minf(0.3, goods / (pop * 0.02 + 10.0) * 0.3)
		if pop > 3000.0 and goods < 1.0: d -= 0.12
		var rs := 0.0; var rn := 0
		for s in g.stops:
			if s.alive and s.has("rating") and g.town_of(s.tile) == ti:
				rs += float(s.rating); rn += 1
		if rn > 0 and rs / rn > 60.0: d += 0.15
		var jobs := 0
		for ind in g.industries:
			if (Vector2(ind.tile) - Vector2(t.center)).length() < 25.0: jobs += 1
		d += minf(0.15, jobs * 0.03)
		t["demand"] = clampf(d, 0.05, 1.5)
		t["interval"] = clampf(7.0 / float(t.demand), 3.0, 40.0)
		t["goods"] = goods * 0.5
		# a neglected town slowly loses people
		if d < 0.3 and pop > 800.0 and g.rng.randf() < 0.3:
			_abandon(g, ti)
	_merge_check(g)

static func _abandon(g: Game, ti: int) -> void:
	var t: Dictionary = g.towns[ti]
	var best := -1; var bd := -1.0
	for bi in t.buildings:
		var b: Dictionary = g.world.buildings[bi]
		if b.kind != "house": continue
		var d := (Vector2(b.tile) - Vector2(t.center)).length()
		if d > bd: bd = d; best = bi
	if best >= 0:
		g.remove_building(best)
		g.refresh_chunks()
		if not t.get("warned_decline", false):
			t["warned_decline"] = true
			g.message.emit("%s upadá: chybí doprava a zásobování, lidé se stěhují pryč." % t.name)

## How far the built-up area of each town really reaches (tiles): 1.5 × mean distance of its buildings from the centre.
static func extents(g: Game) -> Array:
	var sum: Array = []; var cnt: Array = []
	for t in g.towns:
		sum.append(0.0); cnt.append(0)
	for bd in g.world.buildings:
		if bd.kind == "" or int(bd.town) < 0 or int(bd.town) >= sum.size(): continue
		sum[bd.town] += (Vector2(bd.tile) - Vector2(g.towns[bd.town].center)).length()
		cnt[bd.town] += 1
	var out: Array = []
	for i in sum.size():
		out.append(1.5 * sum[i] / cnt[i] if cnt[i] > 0 else 0.0)
	return out

## A city swallows a much smaller neighbour only when its houses really reach the village:
## some building of the city must stand within the village's own built-up radius.
static func _merge_check(g: Game) -> void:
	var big := {}
	for a in g.towns.size():
		if active(g.towns[a]) and int(g.towns[a].pop) >= 2500: big[a] = true
	if big.is_empty(): return
	var ext: Array = extents(g)
	# nearest building of each big city to every small town centre
	var near := {}          # b -> [distance, a]
	for bd in g.world.buildings:
		if bd.kind == "" or not big.has(int(bd.town)): continue
		var a: int = bd.town
		for b in g.towns.size():
			if b == a: continue
			var B: Dictionary = g.towns[b]
			if not active(B) or int(B.pop) * 3 > int(g.towns[a].pop): continue
			var d := (Vector2(bd.tile) - Vector2(B.center)).length()
			if not near.has(b) or d < float(near[b][0]): near[b] = [d, a]
	for b in near:
		if not active(g.towns[b]) or not active(g.towns[int(near[b][1])]): continue
		if float(near[b][0]) <= minf(float(ext[b]), 12.0) * 0.6 + 2.0:
			merge(g, int(near[b][1]), b)

## Village b becomes a suburb of city a: buildings, stations, ratings and subsidies move over.
static func merge(g: Game, a: int, b: int) -> void:
	var A: Dictionary = g.towns[a]; var B: Dictionary = g.towns[b]
	TownHall.ensure(A); TownHall.ensure(B)
	var district := "%s-%s" % [A.name, B.name]
	for si in g.stops.size():
		var s: Dictionary = g.stops[si]
		if not s.alive: continue
		if str(s.name).begins_with(B.name):
			s.name = district + str(s.name).substr(str(B.name).length())
			if s.has("label") and is_instance_valid(s.label): s.label.text = s.name
	for bi in B.buildings:
		g.world.buildings[bi].town = a
		A.buildings.append(bi)
	A.pop = int(A.pop) + int(B.pop)
	A.served = int(A.served) + int(B.served)
	A.rating = (float(A.rating) * 3.0 + float(B.rating)) / 4.0
	for k in ["ad_days", "fund_days", "exclusive_days", "ban_days", "roadworks_days"]:
		A[k] = maxf(float(A[k]), float(B[k]))
	A.statue = A.statue or B.statue
	B.buildings = []; B.pop = 0; B["merged"] = a
	if not A.has("districts"): A["districts"] = []
	A.districts.append(B.name)
	for sub in g.subsidies:
		if sub.cargo == "pass":
			if int(sub.src) == b: sub.src = a
			if int(sub.dst) == b: sub.dst = a
	if B.has("label") and is_instance_valid(B.label):
		B.label.queue_free()
	B.erase("label")
	g.update_town_labels()
	if not g.generating:
		g.message.emit("%s se stala předměstím města %s. Stanice se přejmenovaly na %s, linky jezdí dál beze změny." % [B.name, A.name, district])
		g.sfx.emit("news")
