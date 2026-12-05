class_name Fleet
extends RefCounted
## Fleet management after OpenTTD: reliability, breakdowns, servicing, autorenew, mass replacement,
## timetable spacing, cloning and refitting.

const LIFE := {"bus": 12, "truck": 12, "tram": 25, "metro": 35, "ship": 30, "train": 30, "air": 25}

## Vehicles of the acting company.
static func all(g: Game) -> Array:
	var out: Array = []
	for v in g.buses + g.trains + g.planes:
		if not (v is Car) and g.mine(v): out.append(v)
	return out

static func kind_of(g: Game, v) -> String:
	return g.lines[v.line_index].kind

static func vname(v) -> String:
	if v is Train:
		return "%d× %s + %d× %s" % [v.n_locos, v.loco.name, v.wagons.size(), v.wagon.name]
	return str(v.model.name)

static func age(g: Game, v) -> int:
	return g.year - int(v.bought)

## Daily: reliability falls, vehicles go for service, sometimes they break down.
static func day(g: Game) -> void:
	var mult: float = [0.0, 0.5, 1.0][Settings.breakdowns]
	for v in g.buses + g.trains:
		if v is Car: continue
		v.since_service += 1.0
		v.rel = maxf(0.25, v.rel - 0.0015 * (1.0 + age(g, v) / 15.0))
		if Settings.service_days > 0 and v.since_service > Settings.service_days and not v.need_fuel:
			v.need_fuel = true          # the depot trip also services the vehicle
		if mult > 0.0 and v.broken <= 0.0 and not v.stopped and g.rng.randf() < (1.0 - v.rel) * 0.02 * mult:
			v.broken = 2.0 + g.rng.randf() * 3.0
			v.rel = maxf(0.25, v.rel - 0.05)
			if v is Train and not g.headless:
				g.message.emit("Porucha: vlak linky %s stojí. Pravidelný servis poruchy omezí." % g.lines[v.line_index].name)

## Servicing at a depot: reliability back to new, small cost.
static func service(g: Game, v) -> void:
	v.rel = 0.95 - minf(0.25, age(g, v) * 0.01)
	v.since_service = 0.0
	var run: float = float(v.loco.run) * v.n_locos if v is Train else float(v.model.run)
	g.charge(int(run * 0.02 * g.cost_index()), "maintenance")

## Yearly: profits roll over, old vehicles are renewed (if switched on) or reported.
static func year(g: Game) -> void:
	var old := 0
	for v in all(g):
		v.profit_last = v.profit_year
		v.profit_year = 0
		var k := kind_of(g, v)
		if age(g, v) >= int(LIFE.get(k, 15)):
			if Settings.autorenew and renew(g, v):
				continue
			old += 1
	if old > 0:
		g.message.emit("%d vozidel je za hranicí životnosti a častěji se porouchají. Zapni autoobnovu v Nastavení, nebo je vyměň v okně Linky." % old)

## The newest model that can replace v.
static func successor(g: Game, v) -> Dictionary:
	var k := kind_of(g, v)
	if v is Train:
		var best: Dictionary = {}
		for m in Train.loco_models(g.year):
			if m.fuel == v.loco.fuel or (v.loco.fuel != "electric" and m.fuel == "diesel"):
				if best.is_empty() or float(m.power) > float(best.power): best = m
		return best
	var bestm: Dictionary = {}
	for m in g.current_models(k):
		if bool(m.get("freight", false)) != bool(v.model.get("freight", false)): continue
		if bool(m.get("heli", false)) != bool(v.model.get("heli", false)): continue
		if k == "air":
			var fits := true
			for sid in g.lines[v.line_index].stops:
				if not g.plane_fits(m, g.stops[sid]): fits = false
			if not fits: continue
		if bestm.is_empty() or int(m.cap) * float(m.speed) > int(bestm.cap) * float(bestm.speed): bestm = m
	return bestm

static func renew(g: Game, v, to: Dictionary = {}) -> bool:
	if to.is_empty(): to = successor(g, v)
	if to.is_empty(): return false
	var old_price: int = int(v.loco.price) * v.n_locos if v is Train else int(v.model.price)
	var new_price: int = int(to.price) * (v.n_locos if v is Train else 1)
	var cost := int((new_price - old_price * 0.3) * g.cost_index())
	if g.money < cost: return false
	g.charge(cost, "vehicles")
	if v is Train:
		v.loco = to
		if v.loco.fuel != "electric": v.fuel = float(v.loco.tank) * v.n_locos
		for i in mini(v.n_locos, v.cars.size()):
			v.cars[i].mesh = Vehicles.mesh(to.mesh, v.colour)
	else:
		v.model = to
		if v.mesh_node != null:
			v.mesh_node.mesh = Vehicles.mesh(to.mesh, g.lines[v.line_index].colour)
			v.mesh_node.scale = Vector3.ONE * float(to.get("scale", 1.0))
	v.bought = g.year
	if not (v is Aircraft): service(g, v)
	return true

## Replace every vehicle of line li by model m (OpenTTD autoreplace).
static func replace_line(g: Game, li: int, m: Dictionary) -> int:
	var n := 0
	for v in g.lines[li].buses:
		if (v is Train and v.loco.name == m.name) or (not (v is Train) and v.model.name == m.name): continue
		if renew(g, v, m): n += 1
	if n > 0: g.message.emit("Vyměněno vozidel: %d." % n)
	return n

## Buy a copy of vehicle v on the same line (shared orders).
static func clone(g: Game, v) -> bool:
	if v is Train:
		return g.add_train(v.line_index, v.loco, v.n_locos, v.wagon, v.wagons.size())
	return g.add_bus(v.line_index, v.model)

## Refit all wagons of train tr to wagon type w.
static func refit(g: Game, tr: Train, w: Dictionary) -> bool:
	if w.name == tr.wagon.name: return false
	if not g.spend(int(float(w.price) * 0.15 * tr.wagons.size() * g.cost_index()), "vehicles"): return false
	tr.wagon = w
	for wg in tr.wagons:
		wg.pass = []; wg.load = []
	for i in range(tr.n_locos, tr.cars.size()):
		tr.cars[i].mesh = Vehicles.mesh(w.mesh, tr.colour)
	g.message.emit("Vagony přestavěny na: %s." % w.name)
	return true

## Timetable spacing: how long a vehicle leaving the first stop must wait to keep the interval.
static func departure_wait(g: Game, l: Dictionary) -> float:
	var iv := float(l.get("interval", 0))
	if iv <= 0.0: return 0.0
	var now := float(g.abs_day()) + g.day_timer
	var next := float(l.get("last_dep", -1e9)) + iv
	var wait := maxf(0.0, next - now)
	l["last_dep"] = now + wait
	return wait

## Conditional orders: should the vehicle skip stop k on its way?
static func skip_stop(g: Game, l: Dictionary, k: int, load: float) -> bool:
	var o := g.order_at(l, k)
	if o & Game.ORD_SKIP_FULL and load >= 0.95: return true
	if o & Game.ORD_SKIP_EMPTY and load < 0.02: return true
	return false

## Order "visit the depot after this stop": called when a vehicle has finished at stop k.
static func depot_order(g: Game, v, k: int) -> void:
	if g.order_at(g.lines[v.line_index], k) & Game.ORD_DEPOT:
		if v is Aircraft: v.months_since_maint = float(Settings.air_maint) + 1.0
		else: v.need_fuel = true
