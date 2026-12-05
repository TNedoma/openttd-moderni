class_name TownHall
extends RefCounted
## Town ratings, local authority actions (including bribes), station ratings and subsidies,
## after OpenTTD.

const RATING_NAMES := [[-400, "Otřesné"], [-200, "Velmi špatné"], [0, "Špatné"], [200, "Průměrné"], [400, "Dobré"], [600, "Velmi dobré"], [800, "Výborné"], [100000, "Vynikající"]]

## id, name, base cost (Kč), description
const ACTIONS := [
	["ad_s", "Malá reklamní kampaň", 60000, "Na 2 měsíce zlepší hodnocení vašich stanic do 10 políček."],
	["ad_m", "Střední reklamní kampaň", 120000, "Na 2 měsíce zlepší hodnocení vašich stanic do 15 políček."],
	["ad_l", "Velká reklamní kampaň", 220000, "Na 2 měsíce zlepší hodnocení vašich stanic do 22 políček."],
	["roads", "Financovat opravu silnic", 300000, "Půl roku se ve městě jezdí nejvýš 15 km/h. Zdržuje všechny, i konkurenci."],
	["statue", "Postavit sochu majitele firmy", 900000, "Trvale zlepší hodnocení u města i stanic ve městě."],
	["fund", "Financovat nové budovy", 1200000, "Město 3 měsíce poroste mnohem rychleji."],
	["exclusive", "Koupit výhradní dopravní práva", 2000000, "Rok cestující a náklad ve městě dostáváte jen vy."],
	["bribe", "Podplatit místní samosprávu", 400000, "Hodnocení výrazně stoupne. Když vás chytí (asi 1 z 6), hodnocení klesne na Otřesné a půl roku nesmíte nic."],
]

static func rating_name(r: float) -> String:
	for e in RATING_NAMES:
		if r < float(e[0]): return e[1]
	return "Vynikající"

static func ensure(t: Dictionary) -> void:
	for k in ["rating", "ad_days", "roadworks_days", "fund_days", "exclusive_days", "ban_days"]:
		if not t.has(k): t[k] = 0.0
	if not t.has("statue"): t.statue = false

static func action_cost(g: Game, t: Dictionary, id: String) -> int:
	for a in ACTIONS:
		if a[0] == id:
			# bigger towns ask for more
			return int(float(a[2]) * g.cost_index() * (1.0 + float(t.pop) / 20000.0))
	return 0

static func can_do(t: Dictionary, id: String) -> String:
	ensure(t)
	if t.ban_days > 0.0: return "Samospráva s vámi %d dní nejedná (úplatek)." % int(t.ban_days)
	if id == "statue" and t.statue: return "Socha už stojí."
	if id == "roads" and t.roadworks_days > 0.0: return "Silnice se už opravují."
	if id == "exclusive" and t.exclusive_days > 0.0: return "Výhradní práva už máte."
	return ""

static func do_action(g: Game, ti: int, id: String) -> bool:
	var t: Dictionary = g.towns[ti]
	ensure(t)
	var why := can_do(t, id)
	if id == "bribe" and not g.rule("bribes"): why = "Úplatky jsou v nastavení hry vypnuté."
	if id == "exclusive" and not g.rule("exclusive"): why = "Výhradní práva jsou v nastavení hry vypnutá."
	if why != "":
		g.message.emit(why); return false
	if not g.spend(action_cost(g, t, id), "other"):
		return false
	match id:
		"ad_s", "ad_m", "ad_l":
			var r: float = {"ad_s": 10.0, "ad_m": 15.0, "ad_l": 22.0}[id]
			for s in g.stops:
				if s.alive and (Vector2(s.tile) - Vector2(t.center)).length() <= r:
					s["ad_days"] = 60.0
			t.rating = minf(1000.0, t.rating + {"ad_s": 15.0, "ad_m": 30.0, "ad_l": 50.0}[id])
			g.message.emit("Reklamní kampaň v %s běží." % t.name)
		"roads":
			t.roadworks_days = 180.0
			g.message.emit("V %s se opravují silnice, půl roku se tam pojede pomalu." % t.name)
		"statue":
			t.statue = true
			t.rating = minf(1000.0, t.rating + 150.0)
			_place_statue(g, ti)
			g.message.emit("V %s stojí socha majitele firmy." % t.name)
		"fund":
			t.fund_days = 90.0
			g.message.emit("%s začíná rychle stavět." % t.name)
		"exclusive":
			t.exclusive_days = 365.0
			g.message.emit("Máte na rok výhradní dopravní práva v %s." % t.name)
		"bribe":
			if g.rng.randf() < 0.16:
				t.rating = -1000.0
				t.ban_days = 180.0
				g.rating = maxf(5.0, g.rating - 8.0)
				g.message.emit("Úplatek v %s prasknul! Vyšetřování: hodnocení u města Otřesné, půl roku žádná jednání, akcie klesly." % t.name)
				g.sfx.emit("news")
			else:
				t.rating = minf(1000.0, maxf(t.rating, 0.0) + 300.0)
				g.message.emit("Samospráva v %s je teď velmi vstřícná." % t.name)
	return true

static func _place_statue(g: Game, ti: int) -> void:
	var t: Dictionary = g.towns[ti]
	for r in range(1, 10):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = t.center + Vector2i(dx, dz)
				if g.world.is_free(p.x, p.y) and not g.world.is_water(p.x, p.y) and g.world.stop[g.world.idx(p.x, p.y)] < 0:
					g.world.objects[p] = "socha"
					g.world.tree_ovr[g.world.idx(p.x, p.y)] = World.TREES_CLEARED
					g.world.mark_dirty(p.x, p.y); g.refresh_chunks()
					g._make_object_node(p)
					return

## Daily upkeep of towns: timers, faster growth while funded.
static func town_day(g: Game) -> void:
	g.world.slow_zones.clear()
	for ti in g.towns.size():
		var t: Dictionary = g.towns[ti]
		ensure(t)
		for k in ["ad_days", "roadworks_days", "fund_days", "exclusive_days", "ban_days"]:
			t[k] = maxf(0.0, float(t[k]) - 1.0)
		if t.fund_days > 0.0 and g.rng.randf() < 0.7:
			g._grow_town(ti)
		if t.roadworks_days > 0.0:
			g.world.slow_zones.append([t.center, 6.0 + sqrt(float(t.pop)) / 2.0])

## Monthly town rating: good service raises it, neglected stations lower it.
static func town_month(g: Game) -> void:
	for ti in g.towns.size():
		var t: Dictionary = g.towns[ti]
		ensure(t)
		var d := 0.0
		for s in g.stops:
			if not s.alive or s.get("buoy", false) or s.get("waypoint", false): continue
			if g.town_of(s.tile) != ti: continue
			var sr: float = s.get("rating", 50.0)
			if sr > 60.0: d += 12.0
			elif sr > 40.0: d += 5.0
			elif sr < 20.0: d -= 15.0
		if t.statue: d += 10.0
		# drift towards neutral
		d -= t.rating * 0.01
		t.rating = clampf(t.rating + d, -1000.0, 1000.0)

## Demolishing in a town costs rating; returns false when the town forbids it.
static func demolish_ok(g: Game, tile: Vector2i, penalty: float) -> bool:
	var ti := g.town_of(tile)
	if ti < 0: return true
	var t: Dictionary = g.towns[ti]
	ensure(t)
	if (Vector2(tile) - Vector2(t.center)).length() > 6.0 + sqrt(float(t.pop)) / 2.0: return true
	if t.rating < -200.0:
		g.message.emit("Samospráva %s nesouhlasí (hodnocení %s). Zlepši hodnocení, třeba sázením stromů nebo reklamou." % [t.name, rating_name(t.rating)])
		return false
	t.rating = maxf(-1000.0, t.rating - penalty)
	return true

static func tree_bonus(g: Game, tile: Vector2i, n: int) -> void:
	var ti := g.town_of(tile)
	if ti < 0: return
	ensure(g.towns[ti])
	g.towns[ti].rating = minf(1000.0, g.towns[ti].rating + 7.0 * n)

# ------------------------------------------------------------------ station rating

## A vehicle served stop s: remember its speed and age for the station rating.
static func served(g: Game, s: Dictionary, speed_kmh: float, bought: int) -> void:
	s.served_days = 0
	s["last_speed"] = speed_kmh
	s["last_year"] = bought

## Daily station rating 0..100 % (OpenTTD style): how often vehicles come, how fast and new
## they are, how much is waiting, statue and advertising.
static func station_day(g: Game, s: Dictionary) -> void:
	var target := 30.0
	var sd := int(s.served_days)
	target += 25.0 if sd < 7 else (18.0 if sd < 14 else (10.0 if sd < 30 else (3.0 if sd < 60 else -10.0)))
	var sp: float = s.get("last_speed", 0.0)
	target += 15.0 if sp > 85.0 else (10.0 if sp > 60.0 else (5.0 if sp > 40.0 else 0.0))
	var age: int = g.year - int(s.get("last_year", g.year))
	target += 12.0 if age < 2 else (8.0 if age < 5 else (3.0 if age < 10 else 0.0))
	var waiting := int(s.waiting)
	for c in s.cargo: waiting = maxi(waiting, int(s.cargo[c]))
	target += -15.0 if waiting > 500 else (-8.0 if waiting > 300 else (5.0 if waiting < 100 else 0.0))
	var ti := g.town_of(s.tile)
	if ti >= 0 and g.towns[ti].get("statue", false): target += 10.0
	if float(s.get("ad_days", 0.0)) > 0.0:
		s.ad_days = float(s.ad_days) - 1.0
		target += 12.0
	target = clampf(target, 0.0, 100.0)
	var r: float = s.get("rating", 50.0)
	s["rating"] = move_toward(r, target, 2.0)

## How much of the town's traffic and the industry output reaches stop s.
static func supply_factor(s: Dictionary) -> float:
	return 0.25 + float(s.get("rating", 50.0)) / 100.0 * 1.0

# ------------------------------------------------------------------ subsidies

static func subsidy_month(g: Game) -> void:
	var day := g.abs_day()
	for sub in g.subsidies.duplicate():
		if not sub.awarded and day > int(sub.offer_until):
			g.subsidies.erase(sub)
		elif sub.awarded and day > int(sub.until):
			g.subsidies.erase(sub)
			g.message.emit("Dotace na trase %s skončila." % sub.label)
	var open := 0
	for sub in g.subsidies:
		if not sub.awarded: open += 1
	if open >= 3 or g.rng.randf() > 0.35: return
	if g.rng.randf() < 0.55 and g.towns.size() >= 2:
		var a: int = g.rng.randi() % g.towns.size(); var b: int = g.rng.randi() % g.towns.size()
		var d := (Vector2(g.towns[a].center) - Vector2(g.towns[b].center)).length()
		if a == b or d < 15.0 or d > 120.0 or g.towns[a].pop < 300 or g.towns[b].pop < 300: return
		var label := "cestující %s → %s" % [g.towns[a].name, g.towns[b].name]
		g.subsidies.append({"cargo": "pass", "src": a, "dst": b, "awarded": false, "offer_until": day + 365, "until": 0, "label": label})
		g.message.emit("Nabídka dotace: %s. První, kdo spojení zajistí, dostane rok dvojnásobné tržby." % label)
	else:
		var pairs: Array = []
		for i in g.industries.size():
			var ia: Dictionary = g.industries[i]
			for c in Industry.TYPES[ia.kind].out:
				for j in g.industries.size():
					if i == j: continue
					var ib: Dictionary = g.industries[j]
					if Industry.TYPES[ib.kind].inp.has(c):
						var d2 := (Vector2(ia.tile) - Vector2(ib.tile)).length()
						if d2 > 12.0 and d2 < 140.0: pairs.append([i, j, c])
		if pairs.is_empty(): return
		var p: Array = pairs[g.rng.randi() % pairs.size()]
		var label2 := "%s: %s → %s" % [Industry.cargo_name(p[2]), g.industries[p[0]].name, g.industries[p[1]].name]
		g.subsidies.append({"cargo": p[2], "src": p[0], "dst": p[1], "awarded": false, "offer_until": day + 365, "until": 0, "label": label2})
		g.message.emit("Nabídka dotace: %s." % label2)
	g.sfx.emit("news")

## Income multiplier for a delivery; awards an offered subsidy to the first delivery.
static func subsidy_factor(g: Game, cargo: String, from: Vector2i, dest_si: int, dest_ind: int) -> float:
	for sub in g.subsidies:
		if sub.cargo != cargo: continue
		var ok := false
		if cargo == "pass":
			ok = g.town_of(from) == int(sub.src) and g.town_of(g.stops[dest_si].tile) == int(sub.dst)
		else:
			ok = (Vector2(g.industries[int(sub.src)].tile) - Vector2(from)).length() <= 7.0 and dest_ind == int(sub.dst)
		if not ok: continue
		if not sub.awarded:
			sub.awarded = true
			sub.until = g.abs_day() + 365
			g.message.emit("Dotace získána: %s. Rok dvojnásobné tržby!" % sub.label)
			g.sfx.emit("cash")
		return 2.0 * Rules.factor(g, "subsidy")
	return 1.0
