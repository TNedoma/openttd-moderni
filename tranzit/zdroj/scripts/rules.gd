class_name Rules
extends RefCounted
## Game settings after OpenTTD (difficulty, economy, vehicles, towns, disasters) and the yearly
## events that depend on them: industry changes, new models, old vehicles, disasters, bankruptcy, score.

## [key, label, options (Array) or "bool", default, section]
const DEFS := [
	["inflation", "Inflace (ceny i jízdné rostou)", "bool", true, "Ekonomika"],
	["build_cost", "Stavební náklady", ["nízké", "střední", "vysoké"], 1, "Ekonomika"],
	["run_cost", "Provozní náklady vozidel", ["nízké", "střední", "vysoké"], 1, "Ekonomika"],
	["max_loan", "Nejvyšší úvěr", ["poloviční", "běžný", "dvojnásobný", "bez úvěru"], 1, "Ekonomika"],
	["subsidy", "Násobek dotací", ["1,5×", "2×", "3×", "4×"], 1, "Ekonomika"],
	["destinations", "Cestující mají cíl cesty (vystoupí až tam, kam jedou)", "bool", true, "Ekonomika"],
	["economy", "Průmysl se mění (růst, pokles, zánik, nové podniky)", "bool", true, "Ekonomika"],
	["bankrupt", "Firma může zkrachovat", "bool", true, "Ekonomika"],
	["never_expire", "Vozidla se nepřestanou vyrábět", "bool", false, "Vozidla"],
	["plane_crash", "Letecké nehody", ["žádné", "omezené", "běžné"], 1, "Vozidla"],
	["road_crash", "Nehody na silnici a železnici", "bool", true, "Vozidla"],
	["max_road", "Nejvíc silničních vozidel", ["50", "200", "500", "bez omezení"], 3, "Vozidla"],
	["max_train", "Nejvíc vlaků", ["20", "100", "500", "bez omezení"], 3, "Vozidla"],
	["max_air", "Nejvíc letadel", ["10", "50", "200", "bez omezení"], 3, "Vozidla"],
	["max_ship", "Nejvíc lodí", ["10", "50", "200", "bez omezení"], 3, "Vozidla"],
	["model_news", "Zprávy o nových a končících modelech", "bool", true, "Vozidla"],
	["town_growth", "Rychlost růstu měst", ["žádný", "pomalý", "běžný", "rychlý", "velmi rychlý"], 2, "Města"],
	["town_roads", "Města si sama staví silnice", "bool", true, "Města"],
	["bribes", "Povolit úplatky radnici", "bool", true, "Města"],
	["exclusive", "Povolit výhradní dopravní práva", "bool", true, "Města"],
	["spread", "Největší rozlehlost stanice", ["8 políček", "12 políček", "20 políček", "32 políček"], 1, "Stanice"],
	["disasters", "Katastrofy", "bool", true, "Katastrofy"],
	["autosave", "Automatické ukládání", ["vypnuto", "každý rok", "každé čtvrtletí", "každý měsíc"], 1, "Rozhraní"],
]

static func defaults() -> Dictionary:
	var d := {}
	for r in DEFS: d[r[0]] = r[3]
	return d

static func factor(g: Game, key: String) -> float:
	match key:
		"build_cost": return [0.75, 1.0, 1.5][int(g.rule("build_cost"))]
		"run_cost": return [0.75, 1.0, 1.5][int(g.rule("run_cost"))]
		"max_loan": return [0.5, 1.0, 2.0, 0.0][int(g.rule("max_loan"))]
		"subsidy": return [1.5, 2.0, 3.0, 4.0][int(g.rule("subsidy"))] / 2.0
		"town_growth": return [0.0, 0.5, 1.0, 2.0, 3.5][int(g.rule("town_growth"))]
		"plane_crash": return [0.0, 0.4, 1.0][int(g.rule("plane_crash"))]
	return 1.0

static func spread(g: Game) -> int:
	return [8, 12, 20, 32][int(g.rule("spread"))]

static func vehicle_limit(g: Game, kind: String) -> int:
	var key: String = {"bus": "max_road", "truck": "max_road", "tram": "max_road", "metro": "max_train", "train": "max_train", "air": "max_air", "ship": "max_ship"}.get(kind, "max_road")
	var lim: Array = {"max_road": [50, 200, 500, 1 << 30], "max_train": [20, 100, 500, 1 << 30], "max_air": [10, 50, 200, 1 << 30], "max_ship": [10, 50, 200, 1 << 30]}[key]
	return lim[int(g.rule(key))]

static func count_kind(g: Game, kind: String) -> int:
	var group: Array = {"bus": ["bus", "truck", "tram"], "truck": ["bus", "truck", "tram"], "tram": ["bus", "truck", "tram"], "metro": ["train", "metro"], "train": ["train", "metro"], "air": ["air"], "ship": ["ship"]}.get(kind, [kind])
	var n := 0
	for l in g.lines:
		if int(l.get("owner", 0)) == g.company and l.kind in group: n += l.buses.size()
	return n

## Can the acting company buy one more vehicle of this kind?
static func can_buy(g: Game, kind: String) -> bool:
	if count_kind(g, kind) < vehicle_limit(g, kind): return true
	g.message.emit("Dosáhl jsi nejvyššího počtu vozidel tohoto druhu (%d). Limit změníš v Nastavení hry." % vehicle_limit(g, kind))
	return false

## ---------------------------------------------------------------- yearly events
static func new_year(g: Game) -> void:
	if g.rule("model_news"): _model_news(g)
	if g.rule("economy"): _economy(g)
	_bankruptcy(g)

static func _model_news(g: Game) -> void:
	var fresh: Array = []; var ending: Array = []
	for m in Game.BUS_MODELS + Game.PLANE_MODELS + Train.LOCOS:
		if int(m.from) == g.year: fresh.append(str(m.name))
		if int(m.to) == g.year and not g.rule("never_expire"): ending.append(str(m.name))
	if not fresh.is_empty(): g.message.emit("Nové modely v roce %d: %s. Koupíš je v depu." % [g.year, ", ".join(fresh)])
	if not ending.is_empty(): g.message.emit("Letos se přestává vyrábět: %s." % ", ".join(ending))

## Industries react to service like in OpenTTD: well served ones grow, ignored ones decline and may close;
## now and then a new one opens.
static func _economy(g: Game) -> void:
	for i in g.industries.size():
		var ind: Dictionary = g.industries[i]
		if ind.get("closed", false) or not Industry.TYPES.has(ind.kind): continue
		var rate := float(ind.get("rate", 1.0))
		var served: bool = int(ind.get("nstops", 0)) > 0
		var roll := g.rng.randf()
		if served and roll < 0.30 and rate < 2.0:
			ind["rate"] = minf(2.0, rate * 1.25)
			g.message.emit("%s zvyšuje výrobu o čtvrtinu." % ind.name)
		elif roll > (0.93 if served else 0.80) and rate > 0.4:
			ind["rate"] = maxf(0.4, rate * 0.75)
			g.message.emit("%s omezuje výrobu o čtvrtinu." % ind.name)
		elif not served and rate <= 0.45 and g.year - int(ind.get("built", g.start_year)) > 8 and g.rng.randf() < 0.25:
			ind["closed"] = true
			g.message.emit("%s končí. Nikdo od něj nevozil a výroba se nevyplácela." % ind.name)
	if g.rng.randf() < 0.35 and not g.towns.is_empty():
		var kinds: Array = Industry.TYPES.keys()
		var kind: String = kinds[g.rng.randi() % kinds.size()]
		var t: Dictionary = g.towns[g.rng.randi() % g.towns.size()]
		var n0 := g.industries.size()
		var saved := g.money
		g.money = 1 << 40
		var prev_block := g.is_blocking_signals()
		g.set_block_signals(true)
		g.fund_industry(kind, t.center)
		g.set_block_signals(prev_block)
		g.money = saved
		if g.industries.size() > n0:
			g.industries[n0]["built"] = g.year
			g.message.emit("Nový podnik: %s. Hledá dopravce." % g.industries[n0].name)

## The player's company goes bankrupt after three years deep in debt (warnings first).
static func _bankruptcy(g: Game) -> void:
	if not g.rule("bankrupt") or g.editor: return
	if g.money < 0 and g.loan >= g.loan_limit():
		g.debt_years += 1
		if g.debt_years >= 3:
			g.game_over = true
			g.speed = 0.0
			g.message.emit("Firma zkrachovala. Tři roky po sobě jsi byl v dluzích bez možnosti dalšího úvěru. Hra skončila.")
		else:
			g.message.emit("Varování: firma je v dluzích a banka už nepůjčí. Když to potrvá %d další rok(y), zkrachuješ. Prodej ztrátová vozidla." % (3 - g.debt_years))
	else:
		g.debt_years = 0

## ---------------------------------------------------------------- disasters (monthly chance)
static func month(g: Game) -> void:
	if not g.rule("disasters") or g.editor or g.rng.randf() > 0.03: return
	match g.rng.randi() % 3:
		0:
			# explosion: an industry stands still for half a year
			var open: Array = []
			for ind in g.industries:
				if not ind.get("closed", false): open.append(ind)
			if open.is_empty(): return
			var ind: Dictionary = open[g.rng.randi() % open.size()]
			ind["halt_days"] = 180
			g.message.emit("Katastrofa: výbuch v podniku %s. Půl roku nebude vyrábět." % ind.name)
		1:
			# a UFO lands on a road vehicle of the player
			var mine: Array = []
			for b in g.buses:
				if not (b is Car) and g.owner_of(b) == 0 and b.layer == "road": mine.append(b)
			if mine.is_empty(): return
			var v = mine[g.rng.randi() % mine.size()]
			g.message.emit("Katastrofa: na silnici přistálo UFO a zničilo vozidlo linky %s." % g.lines[v.line_index].name)
			g.lines[v.line_index].buses.erase(v); g.buses.erase(v); v.queue_free()
		2:
			# flood: a low town loses some houses' inhabitants
			if g.towns.is_empty(): return
			var t: Dictionary = g.towns[g.rng.randi() % g.towns.size()]
			if not Towns.active(t) or g.world.tile_h(t.center.x, t.center.y) > World.SEA + 6.0: return
			t["demand"] = 0.1
			g.message.emit("Katastrofa: povodeň ve městě %s. Město se bude nějaký čas vzpamatovávat." % t.name)

## ---------------------------------------------------------------- performance rating (0..1000) like OpenTTD
static func score(g: Game) -> Array:
	var rows: Array = []
	var veh := g.fleet_count()
	var st := 0
	for s in g.stops:
		if s.alive and int(s.get("owner", 0)) == g.company and int(s.served_days) < 60: st += 1
	var minp := 1 << 40; var n := 0
	for v in Fleet.all(g):
		if Fleet.age(g, v) >= 2:
			minp = mini(minp, int(v.profit_last)); n += 1
	if n == 0: minp = 0
	var inc: int = int(g.ledger_last.get("income", 0))
	var kinds := {}
	for l in g.lines:
		if l.alive and int(l.get("owner", 0)) == g.company and not l.buses.is_empty(): kinds[l.kind] = true
	var ci := g.cost_index()
	var add := func(name: String, val: float, need: float, pts: int, shown: String) -> void:
		rows.append([name, int(clampf(val / need, 0.0, 1.0) * pts), pts, shown])
	add.call("Vozidla (aspoň 120)", veh, 120.0, 100, str(veh))
	add.call("Obsluhované stanice (aspoň 80)", st, 80.0, 100, str(st))
	add.call("Nejhorší zisk vozidla staršího 2 let", maxf(0.0, minp), 100000.0 * ci, 100, Game.fmt_money(minp))
	add.call("Tržby loni", inc, 30000000.0 * ci, 150, Game.fmt_money(inc))
	add.call("Přepraveno cestujících", g.delivered_total, 400000.0, 200, str(g.delivered_total))
	add.call("Přepraveno nákladu (t)", g.delivered_cargo, 200000.0, 100, str(g.delivered_cargo))
	add.call("Druhy dopravy (aspoň 5)", kinds.size(), 5.0, 50, str(kinds.size()))
	add.call("Peníze na účtu", maxf(0.0, g.money), 100000000.0 * ci, 100, Game.fmt_money(g.money))
	add.call("Bez úvěru", 1.0 if g.loan == 0 else 0.0, 1.0, 100, Game.fmt_money(g.loan))
	var total := 0
	for r in rows: total += int(r[1])
	return [total, rows]

static func score_name(total: int) -> String:
	var names := ["Začátečník", "Dopravce", "Podnikatel", "Průmyslník", "Kapitalista", "Magnát", "Dopravní magnát století"]
	return names[clampi(total / 150, 0, names.size() - 1)]
