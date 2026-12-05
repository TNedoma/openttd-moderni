class_name Rival
extends RefCounted
## Rival companies. They have the same money rules as the player (loans, taxes, upkeep, insurance),
## build real stops, depots, roads and airports, watch which of the player's lines earn money and
## compete on them, and sometimes play dirty at the town hall.
## Rival.month() runs while the game acts as the rival, so spend()/earn() go to its account.

const NAMES := [["Morava Trans", "0.8,0.15,0.1", "dravý"], ["Bohemia Bus", "0.1,0.6,0.2", "opatrný"], ["Slezská dopravní", "0.85,0.6,0.05", "kopírák"], ["Vltava Lines", "0.5,0.2,0.7", "dravý"], ["Haná Expres", "0.1,0.6,0.7", "opatrný"], ["Krušnohorská doprava", "0.9,0.4,0.6", "kopírák"]]
const STYLE_INFO := {"dravý": "roste rychle a bere si úvěry", "opatrný": "staví jen za vlastní peníze", "kopírák": "jde tam, kde vyděláváš ty"}

static func create(g: Game, n: int, start_money: int) -> void:
	g.ensure_companies()
	for i in mini(n, NAMES.size()):
		g.add_rival(NAMES[i][0], NAMES[i][1], NAMES[i][2], start_money)

static func _say(g: Game, text: String) -> void:
	g.pending_news.append(text)

static func own_lines(g: Game, ci: int) -> Array:
	var out: Array = []
	for li in g.lines.size():
		if int(g.lines[li].get("owner", 0)) == ci and g.lines[li].alive: out.append(li)
	return out

## ---------------------------------------------------------------- monthly brain
static func month(g: Game, ci: int) -> void:
	var co: Dictionary = g.companies[ci]
	if co.get("dead", false): return
	var mem: Dictionary = co.mem
	var m: int = g.abs_day() / 30
	_finance(g, co)
	if _bankrupt(g, ci, co): return
	_tune(g, ci, co, m)
	var period: int = {"dravý": 3, "opatrný": 6, "kopírák": 4}.get(co.style, 4)
	if (m + ci) % period == 0:
		if not _expand_bus(g, ci, co): _expand_air(g, ci, co)
	if (m + ci * 5) % 12 == 0: _politics(g, ci, co)

static func _finance(g: Game, co: Dictionary) -> void:
	var cushion := int(400000 * g.cost_index())
	if g.money < 0 and g.loan < g.loan_limit():
		g.take_loan(mini(g.loan_limit() - g.loan, -g.money + cushion))
	elif co.style == "dravý" and g.money < cushion and g.loan < g.loan_limit() / 2:
		g.take_loan(mini(g.loan_limit() / 2 - g.loan, cushion * 3))
	elif g.loan > 0 and g.money > cushion * 4:
		g.repay_loan(mini(g.loan, g.money - cushion * 3))

## A rival deep in debt for a year closes down.
static func _bankrupt(g: Game, ci: int, co: Dictionary) -> bool:
	var mem: Dictionary = co.mem
	if g.money < 0 and g.loan >= g.loan_limit():
		mem["broke"] = int(mem.get("broke", 0)) + 1
	else:
		mem["broke"] = 0
	if int(mem.broke) < 12: return false
	for li in own_lines(g, ci):
		while not g.lines[li].buses.is_empty(): g.remove_bus(li)
		g.lines[li].alive = false
	for si in g.stops.size():
		var s: Dictionary = g.stops[si]
		if s.alive and int(s.get("owner", 0)) == ci and not s.get("airport", false): g.remove_stop(si)
	co["dead"] = true
	_say(g, "Firma %s zkrachovala. Její linky skončily." % co.name)
	return true

## Add vehicles where people wait, sell the ones that lose money.
static func _tune(g: Game, ci: int, co: Dictionary, m: int) -> void:
	var mem: Dictionary = co.mem
	for li in own_lines(g, ci):
		var l: Dictionary = g.lines[li]
		var n: int = l.buses.size()
		if n == 0: continue
		var waiting := 0
		for si in l.stops: waiting += int(g.stops[si].waiting)
		var v = l.buses[0]
		var price := int(float(v.model.price) * g.cost_index())
		var cap: int = int(v.model.cap)
		if waiting > cap * (n + 1) and n < 10 and g.money > price * 2:
			g.add_bus(li)
		if m % 12 == 0:
			var profit := 0
			for b in l.buses: profit += int(b.profit_last)
			var key := "loss%d" % li
			if profit < 0:
				mem[key] = int(mem.get(key, 0)) + 1
				if n > 1: g.remove_bus(li)
				elif int(mem[key]) >= 3:
					g.remove_bus(li); l.alive = false
					_say(g, "Firma %s zrušila ztrátovou linku %s." % [co.name, l.name])
			else:
				mem[key] = 0

## ---------------------------------------------------------------- bus routes
static func _town_pairs(g: Game, ci: int, co: Dictionary) -> Array:
	# what the rival already serves and where the player earns
	var mine := {}
	var hot := {}
	for li in g.lines.size():
		var l: Dictionary = g.lines[li]
		if not l.alive or l.stops.size() < 2 or not (l.kind in ["bus", "air"]): continue
		var a: int = g.town_of(g.stops[l.stops[0]].tile); var b: int = g.town_of(g.stops[l.stops[l.stops.size() - 1]].tile)
		if a < 0 or b < 0 or a == b: continue
		var key := "%d-%d-%s" % [mini(a, b), maxi(a, b), l.kind]
		var owner := int(l.get("owner", 0))
		if owner == ci: mine[key] = true
		elif owner == 0:
			var profit := 0
			for v in l.buses: profit += int(v.profit_last) + int(v.profit_year)
			if profit > 0: hot[key] = profit
	return [mine, hot]

static func _stop_site(g: Game, t: Dictionary) -> Vector2i:
	var w := g.world
	for r in range(0, 7):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r: continue
				var p: Vector2i = t.center + Vector2i(dx, dz)
				if not w.inside(p.x, p.y): continue
				var i := w.idx(p.x, p.y)
				var rm: int = w.road[i]
				if w.stop[i] < 0 and (rm == (World.DIR_N | World.DIR_S) or rm == (World.DIR_E | World.DIR_W)) and not w.jumps.has(p) and w.tram[i] == 0:
					return p
	return Vector2i(-1, -1)

static func _depot_site(g: Game, near: Vector2i) -> Vector2i:
	var w := g.world
	for r in range(1, 12):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r: continue
				var p := near + Vector2i(dx, dz)
				if not w.inside(p.x, p.y) or not w.can_build_lot(p.x, p.y) or w.owned.has(p): continue
				for k in 4:
					var n: Vector2i = p + World.DIRS[k]
					if w.inside(n.x, n.y) and w.road[w.idx(n.x, n.y)] != 0 and w.stop[w.idx(n.x, n.y)] < 0: return p
	return Vector2i(-1, -1)

static func _has_depot(g: Game, from: Vector2i) -> bool:
	for dp in g.depots:
		if dp.get("rail", false) or dp.get("ship", false) or dp.get("dead", false): continue
		if not g.world.find_path(dp.entrance, from, "road").is_empty(): return true
	return false

## Cheapest road route from a to b: follows existing roads where it can, avoids water, buildings and steep ground.
static func _road_route(g: Game, a: Vector2i, b: Vector2i) -> Array:
	var w := g.world
	var open: Array = [[0.0, a]]
	var cost := {a: 0.0}
	var came := {}
	var lo := Vector2i(mini(a.x, b.x) - 25, mini(a.y, b.y) - 25); var hi := Vector2i(maxi(a.x, b.x) + 25, maxi(a.y, b.y) + 25)
	var steps := 0
	while not open.is_empty() and steps < 40000:
		steps += 1
		var cur: Array = open.pop_back()
		var p: Vector2i = cur[1]
		if p == b:
			var path: Array = [b]
			while came.has(path[0]): path.push_front(came[path[0]])
			return path
		for k in 4:
			var n: Vector2i = p + World.DIRS[k]
			if n.x < lo.x or n.y < lo.y or n.x > hi.x or n.y > hi.y or not w.can_have_road(n.x, n.y) or w.jumps.has(n): continue
			var ni := w.idx(n.x, n.y)
			if w.stop[ni] >= 0 and n != b: continue
			var dh := absf(w.tile_h(n.x, n.y) - w.tile_h(p.x, p.y))
			if dh > 2.5 and w.road[ni] == 0: continue
			var c: float = cost[p] + (0.15 if w.road[ni] != 0 else 1.0 + dh * 0.8 + (2.0 if w.rail[ni] != 0 else 0.0))
			if not cost.has(n) or c < cost[n]:
				cost[n] = c; came[n] = p
				var f := c + (absf(n.x - b.x) + absf(n.y - b.y)) * 0.15
				var at := open.bsearch_custom([f, n], func(x, y): return x[0] > y[0])
				open.insert(at, [f, n])
	return []

static func _expand_bus(g: Game, ci: int, co: Dictionary) -> bool:
	var model := g.best_model("bus")
	if model.is_empty(): return false
	var need := int((float(model.price) * 2.0 + 250000.0) * g.cost_index())
	var reserve: float = {"dravý": 1.0, "opatrný": 2.5, "kopírák": 1.5}.get(co.style, 1.5)
	if g.money < need * reserve: return false
	var info := _town_pairs(g, ci, co)
	var mine: Dictionary = info[0]; var hot: Dictionary = info[1]
	var best_score := 0.0; var ba := -1; var bb := -1
	for a in g.towns.size():
		var ta: Dictionary = g.towns[a]
		if not Towns.active(ta) or ta.pop < 150: continue
		for b in range(a + 1, g.towns.size()):
			var tb: Dictionary = g.towns[b]
			if not Towns.active(tb) or tb.pop < 150: continue
			var key := "%d-%d-bus" % [a, b]
			if mine.has(key): continue
			var d := (Vector2(ta.center) - Vector2(tb.center)).length()
			if d < 14.0 or d > 90.0: continue
			var score := float(ta.pop) * float(tb.pop) / (d * d + 400.0)
			if hot.has(key): score *= 4.0 if co.style == "kopírák" else 1.8
			elif co.style == "kopírák": score *= 0.4
			score *= 0.8 + g.rng.randf() * 0.4
			if score > best_score:
				best_score = score; ba = a; bb = b
	if ba < 0: return false
	var sa := _stop_site(g, g.towns[ba]); var sb := _stop_site(g, g.towns[bb])
	if sa.x < 0 or sb.x < 0: return false
	if g.world.find_path(sa, sb, "road").is_empty():
		# no road between the towns: the rival builds one if it can afford it
		var route := _road_route(g, sa, sb)
		if route.is_empty(): return false
		var newt := 0
		for p in route:
			if g.world.road[g.world.idx(p.x, p.y)] == 0: newt += 1
		if g.money < need * reserve + int(newt * int(World.ROAD_TYPES[0].cost) * g.cost_index()): return false
		var from: Vector2i = route[0]
		for i in range(1, route.size()):
			if i == route.size() - 1 or (route[i + 1] - route[i]) != (route[i] - route[i - 1]):
				if not g.build_road(from, route[i]): return false
				from = route[i]
		if g.world.find_path(sa, sb, "road").is_empty(): return false
		_say(g, "Firma %s postavila silnici %s – %s." % [co.name, g.towns[ba].name, g.towns[bb].name])
	var ia := g.build_stop(sa, "bus"); var ib := g.build_stop(sb, "bus")
	if ia < 0 or ib < 0: return false
	g.stops[ia]["owner"] = ci; g.stops[ib]["owner"] = ci
	g.stops[ia].name = "%s, %s" % [g.towns[ba].name, co.name]; g.stops[ib].name = "%s, %s" % [g.towns[bb].name, co.name]
	if not _has_depot(g, sa):
		var dt := _depot_site(g, sa)
		if dt.x < 0: return false
		var di := g.build_depot(dt)
		if di < 0: return false
		g.depots[di]["owner"] = ci
	var li := g.create_line([ia, ib], "bus")
	if li < 0: return false
	var l: Dictionary = g.lines[li]
	l["owner"] = ci; l.colour = co.colour; l.name = "%s: %s – %s" % [co.name, g.towns[ba].name, g.towns[bb].name]
	var bought := 0
	for i in 2:
		if g.add_bus(li): bought += 1
	if bought == 0:
		l.alive = false; return false
	_say(g, "Konkurence: %s otevřela autobusovou linku %s – %s%s." % [co.name, g.towns[ba].name, g.towns[bb].name, ", kde už jezdíš ty" if hot.has("%d-%d-bus" % [ba, bb]) else ""])
	return true

## ---------------------------------------------------------------- airlines
static func _airport_site(g: Game, c: Vector2i, kind: int) -> Array:
	var w := g.world
	for r in range(8, 44, 3):
		for dz in range(-r, r + 1, 3):
			for dx in range(-r, r + 1, 3):
				if maxi(absi(dx), absi(dz)) != r: continue
				var t := c + Vector2i(dx, dz)
				for rot in 2:
					var ok := true
					var hmin := 1e9; var hmax := -1e9
					var tiles: Array = g.airport_tiles(t, kind, rot)
					for q in tiles:
						if not w.inside(q.x, q.y) or not w.is_free(q.x, q.y) or w.is_water(q.x, q.y) or w.stop[w.idx(q.x, q.y)] >= 0 or w.owned.has(q):
							ok = false; break
						hmin = minf(hmin, w.tile_min(q.x, q.y)); hmax = maxf(hmax, w.tile_max(q.x, q.y))
					if ok and hmax - hmin <= 6.0 and g.airport_noise_ok(tiles[tiles.size() / 2], int(Game.AIRPORTS[kind].noise)) == "":
						return [t, rot]
	return []

static func _own_airport(g: Game, ci: int, ti: int) -> int:
	for si in g.stops.size():
		var s: Dictionary = g.stops[si]
		if s.alive and s.get("airport", false) and int(s.get("owner", 0)) == ci and g.town_of(s.tile) == ti: return si
	return -1

static func _expand_air(g: Game, ci: int, co: Dictionary) -> bool:
	var kind := 0
	for k in [2, 1, 0]:
		if g.year >= int(Game.AIRPORTS[k].from) and g.money > int(Game.AIRPORTS[k].price) * 3 * g.cost_index():
			kind = k; break
	var ap: Dictionary = Game.AIRPORTS[kind]
	if g.year < int(ap.from) or g.current_models("air").is_empty(): return false
	if g.money < int(ap.price) * 2.6 * g.cost_index(): return false
	var mine: Dictionary = _town_pairs(g, ci, co)[0]
	var big: Array = []
	for ti in g.towns.size():
		if Towns.active(g.towns[ti]) and g.towns[ti].pop >= 1500: big.append(ti)
	big.sort_custom(func(a, b): return g.towns[a].pop > g.towns[b].pop)
	for i in mini(big.size(), 5):
		for j in range(i + 1, mini(big.size(), 6)):
			var a: int = big[i]; var b: int = big[j]
			if mine.has("%d-%d-air" % [mini(a, b), maxi(a, b)]): continue
			if (Vector2(g.towns[a].center) - Vector2(g.towns[b].center)).length() < 70.0: continue
			var ends: Array = []
			for ti in [a, b]:
				var si := _own_airport(g, ci, ti)
				if si < 0:
					var site := _airport_site(g, g.towns[ti].center, kind)
					if site.is_empty(): break
					si = g.build_airport(site[0], kind, site[1])
					if si < 0: break
					g.stops[si]["owner"] = ci
					g.stops[si].name = "%s letiště %s" % [g.towns[ti].name, co.name]
				ends.append(si)
			if ends.size() < 2: return false
			var li := g.create_line(ends, "air")
			if li < 0: return false
			var l: Dictionary = g.lines[li]
			l["owner"] = ci; l.colour = co.colour; l.name = "%s: let %s – %s" % [co.name, g.towns[a].name, g.towns[b].name]
			if not g.add_bus(li):
				l.alive = false; return false
			_say(g, "Konkurence: %s zahájila lety %s – %s." % [co.name, g.towns[a].name, g.towns[b].name])
			return true
	return false

## ---------------------------------------------------------------- town hall games
static func _politics(g: Game, ci: int, co: Dictionary) -> void:
	var cost := int(450000 * g.cost_index())
	var chance: float = {"dravý": 0.5, "opatrný": 0.1, "kopírák": 0.3}.get(co.style, 0.2)
	if g.money < cost * 4 or g.rng.randf() > chance: return
	# a town where both the rival and the player have stops
	var both: Array = []
	for ti in g.towns.size():
		var me := false; var pl := false
		for s in g.stops:
			if not s.alive or g.town_of(s.tile) != ti: continue
			if int(s.get("owner", 0)) == ci: me = true
			elif int(s.get("owner", 0)) == 0: pl = true
		if me and pl: both.append(ti)
	if both.is_empty(): return
	var ti: int = both[g.rng.randi() % both.size()]
	var t: Dictionary = g.towns[ti]
	TownHall.ensure(t)
	g.charge(cost, "other")
	if g.rng.randf() < 0.3:
		g.charge(cost * 2, "other")
		g.rating = maxf(5.0, g.rating - 12.0)
		_say(g, "Skandál: firma %s chtěla uplatit radnici města %s. Dostala pokutu a propadla se na burze." % [co.name, t.name])
	else:
		t.rating = maxf(-1000.0, float(t.rating) - 150.0)
		_say(g, "Radnice města %s si náhle oblíbila firmu %s. Tvoje hodnocení ve městě kleslo. Pomůže reklama nebo lepší obsluha." % [t.name, co.name])
