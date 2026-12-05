class_name Game
extends Node3D
## Game state, simulation and the 3D scene of the world.

signal money_changed
signal message(text: String)
signal sfx(name: String)

const ROAD_COST := 4000
const STOP_COST := 15000
const DEPOT_COST := 60000
const DEMOLISH_ROAD := 1500
const RAIL_COST := 9000
const COVER := 4                      # stop catchment radius in tiles
## Aircraft. size: smallest airport the type can use (0 small .. 4 intercontinental); heli lands on heliports too.
## fuel_l_km: litres of fuel per kilometre (DC-3 about 380 l/h at 270 km/h, A320 about 3 000 l/h at 830 km/h).
const PLANE_MODELS := [
	{"name": "Douglas DC-3", "range": 2400, "runway": 1000, "kind": "air", "from": 1936, "to": 1975, "cap": 28, "mail": 1, "speed": 300.0, "size": 0, "price": 18000000, "run": 900000, "fuel_l_km": 1.4, "mesh": "plane_prop@let_dc3", "scale": 0.8},
	{"name": "L-410 Turbolet", "range": 1400, "runway": 600, "kind": "air", "from": 1971, "to": 9999, "cap": 19, "mail": 1, "speed": 300.0, "size": 0, "price": 25000000, "run": 1100000, "fuel_l_km": 1.3, "mesh": "plane_prop@let_l410", "scale": 0.75},
	{"name": "Tupolev Tu-134", "range": 3000, "runway": 2200, "kind": "air", "from": 1967, "to": 2000, "cap": 80, "mail": 3, "speed": 850.0, "size": 2, "price": 90000000, "run": 4200000, "fuel_l_km": 4.2, "mesh": "plane_jet@let_tu134", "scale": 0.8},
	{"name": "Concorde", "range": 7200, "runway": 3600, "noise": 6, "kind": "air", "from": 1976, "to": 2003, "cap": 100, "mail": 1, "speed": 2150.0, "size": 4, "price": 1200000000, "run": 60000000, "fuel_l_km": 11.9, "mesh": "plane_jet@let_concorde", "scale": 1.6},
	{"name": "Airbus A320", "range": 6100, "runway": 2100, "kind": "air", "from": 1988, "to": 9999, "cap": 180, "mail": 5, "speed": 830.0, "size": 2, "price": 180000000, "run": 7000000, "fuel_l_km": 3.4, "mesh": "plane_jet@let_a320", "scale": 1.0},
	{"name": "Boeing 787", "range": 14000, "runway": 2800, "kind": "air", "from": 2011, "to": 9999, "cap": 290, "mail": 10, "speed": 900.0, "size": 3, "price": 420000000, "run": 14000000, "fuel_l_km": 7.0, "mesh": "plane_jet@let_b787", "scale": 1.25},
	{"name": "Airbus A380", "range": 15000, "runway": 3000, "kind": "air", "from": 2007, "to": 9999, "cap": 520, "mail": 15, "speed": 900.0, "size": 4, "price": 900000000, "run": 26000000, "fuel_l_km": 14.0, "mesh": "plane_jet@let_a380", "scale": 1.6},
	{"name": "Mil Mi-8 (vrtulník)", "range": 600, "runway": 0, "kind": "air", "heli": true, "from": 1967, "to": 9999, "cap": 24, "mail": 1, "speed": 230.0, "size": 0, "price": 22000000, "run": 1300000, "fuel_l_km": 3.8, "mesh": "heli@vrt_mi8", "scale": 1.0},
	{"name": "Airbus H145 (vrtulník)", "range": 650, "runway": 0, "kind": "air", "heli": true, "from": 2014, "to": 9999, "cap": 9, "mail": 0, "speed": 240.0, "size": 0, "price": 30000000, "run": 1200000, "fuel_l_km": 1.3, "mesh": "heli@vrt_h145", "scale": 0.8},
]
## Airports: w x h tiles with the runway along h. size: largest aircraft class; noise for town limits.
const AIRPORTS := [
	{"name": "Malé letiště", "runway": 800, "w": 4, "h": 6, "size": 0, "noise": 3, "from": 1920, "price": 3000000, "hangar": true},
	{"name": "Městské letiště", "runway": 1500, "w": 6, "h": 9, "size": 1, "noise": 4, "from": 1950, "price": 12000000, "hangar": true},
	{"name": "Metropolitní letiště", "runway": 2500, "w": 8, "h": 12, "size": 2, "noise": 6, "from": 1970, "price": 40000000, "hangar": true},
	{"name": "Mezinárodní letiště", "runway": 3200, "w": 10, "h": 15, "size": 3, "noise": 8, "from": 1990, "price": 120000000, "hangar": true},
	{"name": "Mezikontinentální letiště", "runway": 4000, "w": 12, "h": 20, "size": 4, "noise": 10, "from": 2005, "price": 300000000, "hangar": true},
	{"name": "Heliport", "runway": 0, "w": 1, "h": 1, "size": -1, "noise": 1, "from": 1960, "price": 1500000, "hangar": false},
	{"name": "Helidepo", "runway": 0, "w": 2, "h": 1, "size": -1, "noise": 1, "from": 1965, "price": 3500000, "hangar": true},
	{"name": "Heliport na střeše", "runway": 0, "w": 1, "h": 1, "size": -1, "noise": 1, "from": 1975, "price": 2500000, "hangar": false},
]
const BUS_MODELS := [
	{"name": "Koňský omnibus", "kind": "bus", "from": 1800, "to": 1929, "cap": 14, "speed": 14.0, "price": 30000, "run": 9000, "mesh": "bus0@bus_1900_omnibus", "fuel": [0, 0]},
	{"name": "Klasik 30", "kind": "bus", "from": 1925, "to": 1978, "cap": 35, "speed": 55.0, "price": 180000, "run": 22000, "mesh": "bus0@bus_1930", "fuel": [180, 0.28]},
	{"name": "Městský 80", "kind": "bus", "from": 1972, "to": 2018, "cap": 70, "speed": 70.0, "price": 360000, "run": 30000, "mesh": "bus1@bus_1975", "fuel": [250, 0.3]},
	{"name": "Kloubový 18", "kind": "bus", "from": 1990, "to": 2060, "cap": 120, "speed": 70.0, "price": 620000, "run": 42000, "mesh": "bus2@bus_kloubovy", "fuel": [300, 0.38]},
	{"name": "eBus Aero", "kind": "bus", "from": 2020, "to": 9999, "cap": 95, "speed": 85.0, "price": 720000, "run": 26000, "mesh": "bus3@bus_2025_elektro", "fuel": [0, 0]},
	{"name": "Dálkový autobus", "kind": "bus", "from": 1958, "to": 9999, "cap": 45, "speed": 100.0, "price": 520000, "run": 34000, "mesh": "icbus@bus_dalkovy", "fuel": [400, 0.27]},
	{"name": "Patrový dálkový autobus", "kind": "bus", "from": 2005, "to": 9999, "cap": 80, "speed": 100.0, "price": 950000, "run": 46000, "mesh": "icbus2@bus_patrovy", "fuel": [500, 0.33]},
	{"name": "Koňka", "kind": "tram", "from": 1800, "to": 1925, "cap": 30, "speed": 12.0, "price": 40000, "run": 9000, "mesh": "tram_horse@tram_1900_konka", "fuel": [0, 0]},
	{"name": "Elektrická tramvaj", "kind": "tram", "from": 1897, "to": 1965, "cap": 45, "speed": 35.0, "price": 160000, "run": 16000, "mesh": "tram_old@tram_1910", "fuel": [0, 0]},
	{"name": "Podzemní dráha 1900", "kind": "metro", "from": 1900, "to": 1955, "cap": 240, "speed": 45.0, "price": 2600000, "run": 110000, "mesh": "metro@metro_vuz", "fuel": [0, 0]},
	{"name": "Metro Ečs", "kind": "metro", "from": 1950, "to": 1995, "cap": 520, "speed": 80.0, "price": 6500000, "run": 180000, "mesh": "metro@metro_vuz", "fuel": [0, 0]},
	{"name": "Metro 81-71", "kind": "metro", "from": 1978, "to": 2025, "cap": 760, "speed": 80.0, "price": 9500000, "run": 210000, "mesh": "metro@metro_vuz", "fuel": [0, 0]},
	{"name": "Metro M1", "kind": "metro", "from": 2000, "to": 9999, "cap": 1000, "speed": 90.0, "price": 16000000, "run": 240000, "mesh": "metro@metro_vuz", "fuel": [0, 0]},
	{"name": "Automatické metro bez řidiče", "kind": "metro", "from": 2032, "to": 9999, "cap": 1100, "speed": 100.0, "price": 21000000, "run": 170000, "mesh": "metro@metro_vuz", "fuel": [0, 0]},
	{"name": "Tatra T3", "kind": "tram", "from": 1962, "to": 2020, "cap": 110, "speed": 55.0, "price": 420000, "run": 26000, "mesh": "tram_old@tram_t3", "fuel": [0, 0]},
	{"name": "Škoda 15T", "kind": "tram", "from": 2009, "to": 9999, "cap": 220, "speed": 60.0, "price": 1400000, "run": 38000, "mesh": "tram_modern@tram_2015", "fuel": [0, 0]},
	{"name": "Parník", "kind": "ship", "from": 1800, "to": 1960, "cap": 120, "speed": 18.0, "price": 1200000, "run": 90000, "mesh": "ship_ferry@lod_parnik", "scale": 0.35, "fuel": [0, 0]},
	{"name": "Nákladní člun", "kind": "ship", "freight": true, "from": 1800, "to": 9999, "cap": 150, "speed": 12.0, "price": 700000, "run": 50000, "mesh": "ship_cargo@lod_clun", "scale": 0.25, "fuel": [0, 0]},
	{"name": "Motorová nákladní loď", "kind": "ship", "freight": true, "from": 1930, "to": 9999, "cap": 300, "speed": 20.0, "price": 2600000, "run": 140000, "mesh": "ship_cargo@lod_nakladni", "scale": 0.4, "fuel": [0, 0]},
	{"name": "Osobní loď", "kind": "ship", "from": 1950, "to": 9999, "cap": 250, "speed": 28.0, "price": 3400000, "run": 160000, "mesh": "ship_ferry@lod_osobni", "scale": 0.45, "fuel": [0, 0]},
	{"name": "Rychlý katamarán", "kind": "ship", "from": 1995, "to": 9999, "cap": 300, "speed": 55.0, "price": 9000000, "run": 300000, "mesh": "ship_ferry@lod_katamaran", "scale": 0.5, "fuel": [0, 0]},
	{"name": "Koňský povoz (2 t)", "kind": "truck", "from": 1800, "to": 1930, "cap": 2, "speed": 10.0, "price": 12000, "run": 6000, "mesh": "truck_flat@nakl_1900_povoz", "fuel": [0, 0]},
	{"name": "Dodávka 3,5 t", "kind": "truck", "from": 1922, "to": 9999, "cap": 2, "speed": 80.0, "price": 140000, "run": 14000, "mesh": "van@dodavka", "fuel": [70, 0.1]},
	{"name": "Nákladní auto 10 t", "kind": "truck", "from": 1932, "to": 9999, "cap": 6, "speed": 75.0, "price": 380000, "run": 26000, "mesh": "truck_box@nakl_10t", "fuel": [300, 0.24]},
	{"name": "Tahač s návěsem 40 t", "kind": "truck", "from": 1962, "to": 9999, "cap": 25, "speed": 80.0, "price": 1150000, "run": 52000, "mesh": "semi@tahac_naves", "fuel": [800, 0.3]},
]
const LINE_COLOURS := ["0.85,0.2,0.15", "0.1,0.45,0.85", "0.1,0.6,0.3", "0.95,0.6,0.05", "0.55,0.25,0.75", "0.05,0.65,0.7", "0.85,0.3,0.6"]

var world: World
var towns: Array = []          # {name, center, pop, served, grow_timer, buildings}
var stops: Array = []          # {tile, waiting, name, node, accepts, served_days}
var depots: Array = []         # {tile, entrance, node}
var industries: Array = []     # see Industry
var ledger := {}               # this year's accounts
var ledger_last := {}
var history: Array = []          # one record a month for the graphs
var news: Array = []             # [date, text], newest last
var cheated := false
## Companies: [0] is the player, the others are rivals run by Rival (ai.gd). The finance variables
## (money, loan, ledger…) always belong to the acting company; act_as() swaps them.
var companies: Array = []
var company := 0
var pending_news: Array = []
var road_grid := {}              # tile -> road vehicles on it this step (for collisions)
var goals_done := {}             # goal id -> year reached
var rules := {}                  # game settings, see Rules.DEFS
var debt_years := 0
var game_over := false
static var no_expire := false

func rule(k: String):
	if rules.has(k): return rules[k]
	for r in Rules.DEFS:
		if r[0] == k: return r[3]
	return 0
## Scenario editor: building is free and time stands still until the player starts the game.
var editor := false
var editor_money := 3000000
var editor_rivals := 0

## Company goals: [id, text, reward in Kč (before inflation)]. Checked every month for the player.
const GOALS := [
	["pass1", "Přepravit 5 000 cestujících", 300000],
	["pass2", "Přepravit 100 000 cestujících", 3000000],
	["pass3", "Přepravit 1 000 000 cestujících", 20000000],
	["cargo1", "Přepravit 2 000 tun nákladu", 500000],
	["cargo2", "Přepravit 100 000 tun nákladu", 8000000],
	["fleet1", "Mít 10 vozidel", 400000],
	["fleet2", "Mít 100 vozidel", 6000000],
	["kinds", "Provozovat aspoň 4 druhy dopravy", 5000000],
	["towns", "Mít zastávku v 8 městech", 2500000],
	["value1", "Hodnota firmy 50 milionů", 2000000],
	["value2", "Hodnota firmy 1 miliarda", 40000000],
	["rating", "Hodnocení na burze 90", 5000000],
	["debt", "Splatit všechny úvěry a mít 20 milionů na účtu", 3000000],
	["first", "Být první v žebříčku firem (s konkurencí)", 10000000],
]

func goal_progress(id: String) -> Array:
	var kinds := {}; var tw := {}
	if id == "kinds" or id == "towns":
		for l in lines:
			if l.alive and int(l.get("owner", 0)) == 0 and not l.buses.is_empty(): kinds[l.kind] = true
		for s in stops:
			if s.alive and int(s.get("owner", 0)) == 0:
				var ti := town_of(s.tile)
				if ti >= 0: tw[ti] = true
	match id:
		"pass1": return [delivered_total, 5000]
		"pass2": return [delivered_total, 100000]
		"pass3": return [delivered_total, 1000000]
		"cargo1": return [delivered_cargo, 2000]
		"cargo2": return [delivered_cargo, 100000]
		"fleet1": return [fleet_count(), 10]
		"fleet2": return [fleet_count(), 100]
		"kinds": return [kinds.size(), 4]
		"towns": return [tw.size(), 8]
		"value1": return [company_value(), 50000000]
		"value2": return [company_value(), 1000000000]
		"rating": return [int(rating), 90]
		"debt": return [money if loan == 0 else 0, 20000000]
		"first":
			if companies.size() < 2: return [0, 1]
			var mine_v := company_value()
			for ci in range(1, companies.size()):
				if not companies[ci].get("dead", false) and value_of(ci) >= mine_v: return [0, 1]
			return [1, 1]
	return [0, 1]

func check_goals() -> void:
	for gl in GOALS:
		if goals_done.has(gl[0]): continue
		var pr := goal_progress(gl[0])
		if pr[0] >= pr[1]:
			goals_done[gl[0]] = year
			var reward := int(int(gl[2]) * cost_index())
			money += reward
			message.emit("Cíl splněn: %s. Odměna %s." % [gl[1], fmt_money(reward)])
			sfx.emit("cash")
			money_changed.emit()
const CO_FIELDS := ["money", "loan", "ledger", "ledger_last", "tax_due", "loss_carry", "assets", "rating", "accidents", "player_tiles", "income_month", "history", "_hist_income", "_hist_pass", "delivered_total"]
var _hist_income := 0
var _hist_pass := 0
var loss_carry: Array = []     # losses of up to 5 past years
var assets: Array = []         # [cost, year, life] for depreciation
var tax_due := 0
var start_year := 1990
var player_tiles := 0
var lines: Array = []          # {name, colour, stops: [stop ids], buses: []}
var buses: Array = []          # Bus nodes
var cars: Array = []           # ambient traffic
var trains: Array = []
var planes: Array = []
var subsidies: Array = []
var rail_res := {}             # rail tile -> Train that holds it
var rating := 60.0             # stock market rating 5..100
var loan := 0
var accidents := 0
const STATION_COST := 45000
## Orders at a stop of a line (bit flags), like the order flags in OpenTTD.
const ORD_FULL := 1
const ORD_NO_UNLOAD := 2
const ORD_NO_LOAD := 4
const ORD_TRANSFER := 8
const ORD_SKIP_FULL := 16
const ORD_SKIP_EMPTY := 32
const ORDER_NAMES := [[1, "Čekat na plné naložení"], [2, "Nevykládat"], [4, "Nenakládat"], [64, "Po této zastávce zajet do depa na servis"], [8, "Překládka: vyložit sem a odjet prázdný"], [16, "Podmínka: přeskočit, když je vůz plný"], [32, "Podmínka: přeskočit, když je vůz prázdný"]]
const ORDER_SHORT := {1: "plně naložit", 2: "nevykládat", 4: "nenakládat", 8: "překládka", 16: "přeskočit plný", 32: "přeskočit prázdný"}
const RAIL_DEPOT_COST := 120000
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
var generating := false
var _grow_extra := false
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
		generating = true
		_place_towns(n_towns)
		generating = false
		for i in 260:
			for t in towns.size():
				if i < 50 + (t * 5 % 8) * 30:
					_grow_town(t)
	else:
		for pt in world.preset_towns:
			_found_town(Vector2i(int(pt.x), int(pt.z)), pt.name, int(pt.pop))
	# towns on a river start with a bridge or two
	for pass_i in 2:
		for ti in towns.size():
			if int(towns[ti].pop) >= 300 * (pass_i * 6 + 1): Towns.try_bridge(self, ti)
	Industry.generate(self)
	_reset_ledger()
	world.dirty_chunks.clear()
	if not headless:
		_build_lod()
		make_town_labels()
		if traffic:
			spawn_traffic()

## Town names floating above the towns, readable at any zoom.
func make_town_labels() -> void:
	for t in towns:
		if int(t.get("merged", -1)) >= 0 or t.has("label"): continue
		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.fixed_size = true; lbl.pixel_size = 0.0008; lbl.font_size = 36; lbl.outline_size = 12
		lbl.no_depth_test = true; lbl.render_priority = 5
		lbl.modulate = Color(1, 1, 1); lbl.outline_modulate = Color(0.05, 0.08, 0.12)
		var c := world.center(t.center.x, t.center.y)
		lbl.position = Vector3(c.x, c.y + 45.0 + sqrt(float(t.pop)) * 0.8, c.z)
		obj_root.add_child(lbl)
		t["label"] = lbl
	update_town_labels()

func update_town_labels() -> void:
	for t in towns:
		if t.has("label") and is_instance_valid(t.label):
			t.label.text = "%s\n%d obyv." % [t.name, t.pop]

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
	var hmax := World.SEA + 5.0
	var hs := world.heights
	for i in range(0, hs.size(), 7): hmax = maxf(hmax, hs[i])
	if not headless: Mats.set_terrain_range(World.SEA, hmax)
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
	Mats.era = year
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
		_make_gates(k, r)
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
	var wm := Meshes.water_chunk(world, k.x, k.y)
	if wm != null:
		var wmi := MeshInstance3D.new(); wmi.mesh = wm
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.add_child(wmi)
	var veg := Node3D.new()
	for mmesh in Meshes.trees_chunk(world, k.x, k.y):
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mmesh
		veg.add_child(mmi)
	veg.visible = not hide_trees
	add_child(veg); tree_nodes[k] = veg

# ------------------------------------------------------------------ landscape tools (OpenTTD block E)

const TERRA_COST := 3500          # per corner and metre
const TREE_COST := 1800           # planting, per tile
const CLEAR_TREES := 900          # clearing trees, per tile
const LAND_COST := 40000          # buying a tile
const SIGN_COST := 0
const OBJECTS := {
	"vysilac": {"name": "Vysílač", "price": 900000},
	"majak": {"name": "Maják", "price": 600000},
	"sidlo": {"name": "Sídlo firmy", "price": 1500000},
}
var signs := {}                   # tile -> text
var sign_nodes := {}
var object_nodes := {}

func _rebuild_lod_at(t: Vector2i) -> void:
	if headless: return
	var span := SUPER * World.CH
	var k := Vector2i(t.x / span, t.y / span)
	if lod_nodes.has(k):
		lod_nodes[k].mesh = Meshes.terrain_lod(world, k.x * span, k.y * span, span, 4)

## Raise (dir 1) or lower (dir -1) every corner in the rectangle a..b (corner coordinates) by one metre.
func terraform(a: Vector2i, b: Vector2i, dir: int) -> bool:
	var cs: Array = []
	for z in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var c := Vector2i(x, z)
			if world.corner_movable(c): cs.append(c)
	if cs.is_empty():
		message.emit("Tady terén upravit nejde: stojí tu stavba nebo je to okraj mapy.")
		sfx.emit("error")
		return false
	if not spend(int(cs.size() * TERRA_COST * cost_index()), "infra"):
		return false
	for c in cs:
		world.set_corner(c.x, c.y, world.corner(c.x, c.y) + dir)
	refresh_chunks()
	_rebuild_lod_at(cs[0]); _rebuild_lod_at(cs[cs.size() - 1])
	return true

func terraform_cost(a: Vector2i, b: Vector2i) -> int:
	var n := 0
	for z in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			if world.corner_movable(Vector2i(x, z)): n += 1
	return int(n * TERRA_COST * cost_index())

## Level the tiles a..b (tile coordinates) to the height of the first corner. Corners next to buildings stay.
func level_land(a: Vector2i, b: Vector2i, dry := false) -> int:
	var h: float = round(world.corner(a.x, a.y))
	var cost := 0.0
	var todo: Array = []
	for z in range(mini(a.y, b.y), maxi(a.y, b.y) + 2):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 2):
			var c := Vector2i(x, z)
			var dh := absf(world.corner(x, z) - h)
			if dh < 0.001 or not world.corner_movable(c): continue
			cost += dh * TERRA_COST
			todo.append(c)
	var total := int(cost * cost_index())
	if dry or todo.is_empty(): return total
	if not spend(total, "infra"): return -1
	for c in todo:
		world.set_corner(c.x, c.y, h)
	refresh_chunks()
	_rebuild_lod_at(a); _rebuild_lod_at(b)
	return total

func _rect(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = []
	for z in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			if world.inside(x, z): out.append(Vector2i(x, z))
	return out

func plant_trees(a: Vector2i, b: Vector2i) -> int:
	var tiles: Array = []
	for t in _rect(a, b):
		if world.is_free(t.x, t.y) and not world.is_water(t.x, t.y) and world.stop[world.idx(t.x, t.y)] < 0 and world.tree_ovr[world.idx(t.x, t.y)] < 6:
			tiles.append(t)
	if tiles.is_empty():
		message.emit("Sem stromy zasadit nejde.")
		return 0
	if not spend(int(tiles.size() * TREE_COST * cost_index()), "other"): return 0
	TownHall.tree_bonus(self, tiles[0], tiles.size())
	for t in tiles:
		var i := world.idx(t.x, t.y)
		var o: int = world.tree_ovr[i]
		world.tree_ovr[i] = 3 if o == 0 or o == World.TREES_CLEARED else mini(o + 1, 6)
		world.mark_dirty(t.x, t.y)
	refresh_chunks()
	return tiles.size()

func buy_land(t: Vector2i) -> bool:
	if not world.inside(t.x, t.y) or world.owned.has(t) or not world.is_free(t.x, t.y) or world.stop[world.idx(t.x, t.y)] >= 0 or world.is_water(t.x, t.y):
		message.emit("Koupit jde jen volný pozemek, který ještě nevlastníš.")
		return false
	if not spend(int(LAND_COST * cost_index()), "infra"): return false
	world.owned[t] = true
	world.tree_ovr[world.idx(t.x, t.y)] = World.TREES_CLEARED
	world.mark_dirty(t.x, t.y)
	refresh_chunks()
	_make_object_node(t)
	return true

func place_sign(t: Vector2i, text: String) -> void:
	if text.strip_edges() == "":
		remove_sign(t); return
	signs[t] = text.strip_edges()
	_make_sign_node(t)

func remove_sign(t: Vector2i) -> bool:
	if not signs.has(t): return false
	signs.erase(t)
	if sign_nodes.has(t): sign_nodes[t].queue_free(); sign_nodes.erase(t)
	return true

func _make_sign_node(t: Vector2i) -> void:
	if headless: return
	if sign_nodes.has(t): sign_nodes[t].queue_free()
	var lbl := Label3D.new()
	lbl.text = signs[t]
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.fixed_size = true; lbl.pixel_size = 0.0007; lbl.font_size = 30; lbl.outline_size = 10
	lbl.modulate = Color(1.0, 0.95, 0.6); lbl.no_depth_test = true
	var c := world.center(t.x, t.y)
	lbl.position = Vector3(c.x, world.tile_h(t.x, t.y) + 6.0, c.z)
	obj_root.add_child(lbl)
	sign_nodes[t] = lbl

func place_object(t: Vector2i, kind: String) -> bool:
	if not world.is_free(t.x, t.y) or world.stop[world.idx(t.x, t.y)] >= 0 or world.is_water(t.x, t.y) or world.tile_max(t.x, t.y) - world.tile_min(t.x, t.y) > 2.0:
		message.emit("%s potřebuje volné a rovné políčko." % OBJECTS[kind].name)
		return false
	if kind == "sidlo":
		for o in world.objects:
			if world.objects[o] == "sidlo":
				message.emit("Sídlo firmy už stojí. Nejdřív ho zbourej."); return false
	if not spend(int(OBJECTS[kind].price * cost_index()), "infra"): return false
	world.objects[t] = kind
	world.owned.erase(t)
	world.tree_ovr[world.idx(t.x, t.y)] = World.TREES_CLEARED
	world.flatten(t.x, t.y)
	refresh_chunks()
	_make_object_node(t)
	return true

func _make_object_node(t: Vector2i) -> void:
	if headless: return
	if object_nodes.has(t): object_nodes[t].queue_free(); object_nodes.erase(t)
	var kind: String = world.objects.get(t, "pozemek" if world.owned.has(t) else "")
	if kind == "": return
	var c := world.center(t.x, t.y)
	var y := world.tile_h(t.x, t.y)
	var b := MeshBuilder.new()
	match kind:
		"pozemek":
			# corner posts with a little flag, as the bought-land marker in OpenTTD
			for k in 4:
				var p := Vector3(c.x + (-4.0 if k % 2 == 0 else 4.0), 0, c.z + (-4.0 if k < 2 else 4.0))
				p.y = world.height_at(p.x, p.z)
				b.box("wood", "wood", p.x - 0.12, p.x + 0.12, p.y, p.y + 1.4, p.z - 0.12, p.z + 0.12)
			b.box("flag", "flag", c.x - 4.0, c.x - 2.8, y + 1.0, y + 1.4, c.z - 4.05, c.z - 3.95)
		"vysilac":
			for k in 8:
				var r0 := 2.2 * (1.0 - k / 8.0) + 0.25; var r1 := 2.2 * (1.0 - (k + 1) / 8.0) + 0.25
				var col := "mast_red" if k % 2 == 0 else "mast_white"
				b.box(col, col, c.x - r0, c.x + r0, y + k * 6.0, y + (k + 1) * 6.0, c.z - r1, c.z + r1)
			b.box("concrete", "concrete", c.x - 4, c.x + 4, y, y + 2.5, c.z - 4, c.z + 4)
		"majak":
			for k in 6:
				var col2 := "mast_red" if k % 2 == 0 else "mast_white"
				var rr := 2.4 - k * 0.2
				b.box(col2, col2, c.x - rr, c.x + rr, y + k * 3.5, y + (k + 1) * 3.5, c.z - rr, c.z + rr)
			b.box("glass_lamp", "roof_dark", c.x - 1.6, c.x + 1.6, y + 21.0, y + 24.0, c.z - 1.6, c.z + 1.6)
		"socha":
			b.box("concrete", "concrete", c.x - 2.2, c.x + 2.2, y, y + 2.2, c.z - 2.2, c.z + 2.2)
			b.box("plain:0.55,0.45,0.25", "plain:0.55,0.45,0.25", c.x - 0.7, c.x + 0.7, y + 2.2, y + 6.4, c.z - 0.6, c.z + 0.6)
			b.box("plain:0.55,0.45,0.25", "plain:0.55,0.45,0.25", c.x - 0.45, c.x + 0.45, y + 6.4, y + 7.3, c.z - 0.45, c.z + 0.45)
		"sidlo":
			b.box("facade:0.75,0.78,0.82:office", "roof_flat", c.x - 4.2, c.x + 4.2, y, y + 22.0, c.z - 4.2, c.z + 4.2, 3.0, 3.0, y)
			b.box("flag", "flag", c.x - 0.6, c.x + 0.6, y + 22.0, y + 26.0, c.z - 0.6, c.z + 0.6)
	var mi := MeshInstance3D.new(); mi.mesh = b.commit()
	obj_root.add_child(mi)
	object_nodes[t] = mi

func remove_object(t: Vector2i) -> bool:
	if world.objects.has(t):
		world.objects.erase(t)
	elif world.owned.has(t):
		world.owned.erase(t)
	else:
		return false
	if object_nodes.has(t): object_nodes[t].queue_free(); object_nodes.erase(t)
	return true

## Demolish everything in the rectangle a..b, like dynamite dragged in OpenTTD.
func bulldoze_area(a: Vector2i, b: Vector2i) -> int:
	var n := 0
	for t in _rect(a, b):
		var m0 := money
		bulldoze(t, true)
		if money != m0: n += 1
	if n == 0: message.emit("Nebylo co zbourat.")
	return n

# ------------------------------------------------------------------ water transport (OpenTTD block C)

const CANAL_COST := 30000
const RIVER_COST := 15000
const LOCK_COST := 160000
const DOCK_COST := 250000
const SHIP_DEPOT_COST := 300000
const BUOY_COST := 20000

## Dig a canal or a river along the drag. Sloping tiles become locks (canals only).
func build_canal(a: Vector2i, b: Vector2i, kind := World.CANAL) -> int:
	var path := world.plan_road(a, b)
	var todo: Array = []
	var cost := 0
	for t in path:
		if world.navigable(t): continue
		if not world.can_have_canal(t):
			message.emit("Tady %s vést nemůže (stavba, svah nebo okraj mapy)." % ("kanál" if kind == World.CANAL else "řeka")); return 0
		var sl := world.tile_max(t.x, t.y) - world.tile_min(t.x, t.y)
		var k := kind
		if sl > 0.8:
			if kind == World.RIVER and sl > 2.0:
				message.emit("Řeka nemůže téct po tak prudkém svahu."); return 0
			if kind == World.CANAL: k = World.LOCK
		todo.append([t, k])
		cost += {World.CANAL: CANAL_COST, World.RIVER: RIVER_COST, World.LOCK: LOCK_COST}[k]
	if todo.is_empty(): message.emit("Tudy už voda vede."); return 0
	if not spend(int(cost * cost_index())): return 0
	for e in todo:
		var t: Vector2i = e[0]
		# the channel is cut below the tile (see Meshes.terrain_chunk); a flat canal levels its tile first
		if e[1] != World.LOCK:
			var lo := maxf(world.tile_min(t.x, t.y), World.SEA + 0.6)
			for c in [t, t + Vector2i(1, 0), t + Vector2i(0, 1), t + Vector2i(1, 1)]:
				world.set_corner(c.x, c.y, lo)
		world.canal[world.idx(t.x, t.y)] = e[1]
		world.tree_ovr[world.idx(t.x, t.y)] = World.TREES_CLEARED
	player_tiles += todo.size()
	refresh_chunks()
	for e in todo: _rebuild_lod_at(e[0])
	return todo.size()

func build_dock(t: Vector2i) -> int:
	if not world.inside(t.x, t.y) or world.navigable(t) or not world.is_free(t.x, t.y) or world.stop[world.idx(t.x, t.y)] >= 0 or world.tile_max(t.x, t.y) - world.tile_min(t.x, t.y) > 5.0:
		message.emit("Přístav patří na volný břeh."); return -1
	var berth := Vector2i(-1, -1)
	for k in 4:
		var n: Vector2i = t + World.DIRS[k]
		if world.navigable(n) and world.stop[world.idx(n.x, n.y)] < 0: berth = n; break
	if berth.x < 0:
		message.emit("Přístav musí stát u vody (moře, jezero, kanál nebo řeka)."); return -1
	if not spend(int(DOCK_COST * cost_index())): return -1
	world.tree_ovr[world.idx(t.x, t.y)] = World.TREES_CLEARED
	var ti := town_of(t)
	var si := stops.size()
	stops.append({"tile": t, "berth": berth, "dock": true, "waiting": 0, "name": "%s přístav" % (towns[ti].name if ti >= 0 else "Nový"), "node": null, "accepts": false, "served_days": 999, "alive": true, "cargo": {}, "inds": [], "catchment": 0})
	world.stop[world.idx(t.x, t.y)] = si
	refresh_chunks()
	if not headless: _make_dock_node(si)
	_update_acceptance(si)
	_auto_join(si)
	return si

func build_buoy(t: Vector2i) -> int:
	if not world.navigable(t) or world.stop[world.idx(t.x, t.y)] >= 0 or world.depot[world.idx(t.x, t.y)] >= 0:
		message.emit("Bóje patří na vodu."); return -1
	if not spend(int(BUOY_COST * cost_index())): return -1
	var n := 1
	for s in stops:
		if s.get("buoy", false): n += 1
	var si := stops.size()
	stops.append({"tile": t, "berth": t, "buoy": true, "waiting": 0, "name": "Bóje %d" % n, "node": null, "accepts": false, "served_days": 999, "alive": true, "cargo": {}, "inds": [], "catchment": 0})
	world.stop[world.idx(t.x, t.y)] = si
	if not headless: _make_dock_node(si)
	return si

func build_ship_depot(t: Vector2i) -> int:
	if not world.navigable(t) or world.stop[world.idx(t.x, t.y)] >= 0 or world.depot[world.idx(t.x, t.y)] >= 0:
		message.emit("Lodní depo patří na vodu."); return -1
	if not spend(int(SHIP_DEPOT_COST * cost_index())): return -1
	var di := depots.size()
	world.depot[world.idx(t.x, t.y)] = di
	depots.append({"tile": t, "entrance": t, "face": 0, "ship": true, "node": null})
	if not headless: _make_depot_node(di)
	return di

func _make_dock_node(si: int) -> void:
	var s: Dictionary = stops[si]
	if s.node != null: s.node.queue_free()
	var root := Node3D.new()
	var b := MeshBuilder.new()
	if s.get("buoy", false):
		var c := world.center(s.tile.x, s.tile.y); c.y = world.water_y(s.tile)
		b.box("mast_red", "mast_red", c.x - 0.6, c.x + 0.6, c.y - 0.3, c.y + 1.2, c.z - 0.6, c.z + 0.6)
		b.box("mast_white", "mast_white", c.x - 0.3, c.x + 0.3, c.y + 1.2, c.y + 2.4, c.z - 0.3, c.z + 0.3)
	else:
		var c := world.center(s.tile.x, s.tile.y)
		var y := world.tile_h(s.tile.x, s.tile.y)
		var bc := world.center(s.berth.x, s.berth.y)
		var d := (bc - c).normalized()
		var r := Vector3(-d.z, 0, d.x)
		var wy := world.water_y(s.berth)
		# quay wall into the water, a warehouse and a crane
		var q0 := c + d * 3.0; var q1 := c + d * 8.5
		var qa := Vector3(minf(q0.x, q1.x) - absf(r.x) * 4.8, 0, minf(q0.z, q1.z) - absf(r.z) * 4.8)
		var qb := Vector3(maxf(q0.x, q1.x) + absf(r.x) * 4.8, 0, maxf(q0.z, q1.z) + absf(r.z) * 4.8)
		b.box("concrete", "concrete", qa.x, qb.x, wy - 2.0, y + 0.4, qa.z, qb.z)
		var wh := c - d * 1.5
		b.box("facade:0.7,0.55,0.4:wide", "roof_dark", wh.x - 3.2, wh.x + 3.2, y, y + 5.0, wh.z - 3.2, wh.z + 3.2, 3.0, 3.0, y)
		var cr := c + d * 6.5 + r * 3.0
		b.box("mast_white", "mast_white", cr.x - 0.35, cr.x + 0.35, y, y + 11.0, cr.z - 0.35, cr.z + 0.35)
		var jib := cr + d * 6.0
		b.box("plain:0.95,0.6,0.1", "plain:0.95,0.6,0.1", minf(cr.x, jib.x) - 0.3, maxf(cr.x, jib.x) + 0.3, y + 10.5, y + 11.3, minf(cr.z, jib.z) - 0.3, maxf(cr.z, jib.z) + 0.3)
		var lbl := Label3D.new()
		lbl.text = s.name; lbl.position = c + Vector3(0, y - c.y + 9.0, 0); lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 48; lbl.pixel_size = 0.02; lbl.outline_size = 12; lbl.no_depth_test = true
		root.add_child(lbl); s.label = lbl
	var mi := MeshInstance3D.new(); mi.mesh = b.commit(); root.add_child(mi)
	obj_root.add_child(root)
	s.node = root

# ------------------------------------------------------------------ air transport (OpenTTD block D)

## Tiles of an airport of type kind with its top-left corner at t; rot 1 turns the runway east-west.
func airport_tiles(t: Vector2i, kind: int, rot: int) -> Array:
	var ap: Dictionary = AIRPORTS[kind]
	var W: int = ap.w if rot == 0 else ap.h
	var H: int = ap.h if rot == 0 else ap.w
	var out: Array = []
	for z in H:
		for x in W:
			out.append(t + Vector2i(x, z))
	return out

## Noise: towns accept only so much airport noise within 40 tiles (like the noise setting in OpenTTD).
func airport_noise_ok(center: Vector2i, noise: int) -> String:
	for ti in towns.size():
		var tw: Dictionary = towns[ti]
		if int(tw.get("merged", -1)) >= 0 or (Vector2(tw.center) - Vector2(center)).length() > 14.0 + Towns.radius(tw): continue
		var used := noise
		for s in stops:
			if s.alive and s.get("airport", false) and (Vector2(s.tile) - Vector2(tw.center)).length() <= 14.0 + Towns.radius(tw):
				used += int(AIRPORTS[int(s.akind)].noise)
		var allowed := 3 + int(tw.pop / 1500)
		if used > allowed:
			return "Město %s nedovolí tolik hluku (%d z povolených %d). Postav letiště dál nebo počkej, až město vyroste." % [tw.name, used, allowed]
	return ""

func build_airport(t: Vector2i, kind: int, rot := 0) -> int:
	var ap: Dictionary = AIRPORTS[kind]
	if year < int(ap.from):
		message.emit("%s se staví až od roku %d." % [ap.name, ap.from]); return -1
	var tiles: Array = []
	if kind == 7:
		# heliport on the roof of a tall building
		var bi := world.building[world.idx(t.x, t.y)] if world.inside(t.x, t.y) else -1
		if bi < 0 or int(world.buildings[bi].floors) < 4 or world.stop[world.idx(t.x, t.y)] >= 0:
			message.emit("Heliport na střeše patří na budovu s aspoň 4 patry."); return -1
		tiles = [t]
	else:
		tiles = airport_tiles(t, kind, rot)
		var hmin := 1e9; var hmax := -1e9
		for q in tiles:
			if not world.inside(q.x, q.y) or not world.is_free(q.x, q.y) or world.is_water(q.x, q.y) or world.stop[world.idx(q.x, q.y)] >= 0 or world.spans.has(q):
				message.emit("%s potřebuje volnou plochu %d × %d políček bez staveb a vody." % [ap.name, ap.w, ap.h]); return -1
			hmin = minf(hmin, world.tile_min(q.x, q.y)); hmax = maxf(hmax, world.tile_max(q.x, q.y))
		if hmax - hmin > 6.0:
			message.emit("Terén je pro letiště moc kopcovitý (převýšení %d m, nejvýš 6 m)." % int(hmax - hmin)); return -1
	var center: Vector2i = tiles[tiles.size() / 2]
	var err := airport_noise_ok(center, int(ap.noise))
	if err != "":
		message.emit(err); sfx.emit("error"); return -1
	if not spend(int(ap.price * cost_index()), "infra"): return -1
	var h := 0.0
	if kind != 7:
		for q in tiles: h += world.tile_h(q.x, q.y)
		h /= tiles.size()
		for q in tiles:
			for c in [q, q + Vector2i(1, 0), q + Vector2i(0, 1), q + Vector2i(1, 1)]:
				world.set_corner(c.x, c.y, h)
			world.tree_ovr[world.idx(q.x, q.y)] = World.TREES_CLEARED
	else:
		var b: Dictionary = world.buildings[world.building[world.idx(t.x, t.y)]]
		h = world.tile_h(t.x, t.y) + int(b.floors) * 3.3 + 0.6
	var ti := town_of(center)
	var si := stops.size()
	var s := {"tile": center, "tiles": tiles, "airport": true, "akind": kind, "rot": rot, "hangar": bool(ap.hangar), "waiting": 0,
		"name": "%s %s" % [towns[ti].name if ti >= 0 else "Nové", "letiště" if kind < 5 else "heliport"], "node": null, "accepts": false, "served_days": 999, "alive": true, "cargo": {}, "inds": [], "catchment": 0}
	_airport_geometry(s, h)
	stops.append(s)
	for q in tiles: world.stop[world.idx(q.x, q.y)] = si
	refresh_chunks()
	for q in [tiles[0], tiles[tiles.size() - 1]]: _rebuild_lod_at(q)
	if not headless: _make_airport_node(si)
	_update_acceptance(si)
	_auto_join(si)
	return si

## Runway ends, gate and hangar positions in the world.
func _airport_geometry(s: Dictionary, h: float) -> void:
	var tiles: Array = s.tiles
	var a: Vector2i = tiles[0]; var b: Vector2i = tiles[tiles.size() - 1]
	var x0 := a.x * World.TS; var z0 := a.y * World.TS
	var x1 := (b.x + 1) * World.TS; var z1 := (b.y + 1) * World.TS
	s["h"] = h
	if int(s.akind) >= 5:
		var c := Vector3((x0 + x1) * 0.5, h, (z0 + z1) * 0.5)
		if int(s.akind) == 6: c.x = x0 + World.TS * 0.5
		s["gate"] = c; s["rw_a"] = c; s["rw_b"] = c
		return
	if int(s.rot) == 0:
		var rx := x0 + World.TS * 1.0
		s["rw_a"] = Vector3(rx, h, z0 + 8.0); s["rw_b"] = Vector3(rx, h, z1 - 8.0)
		s["gate"] = Vector3(x1 - World.TS * 1.6, h, (z0 + z1) * 0.5)
	else:
		var rz := z0 + World.TS * 1.0
		s["rw_a"] = Vector3(x0 + 8.0, h, rz); s["rw_b"] = Vector3(x1 - 8.0, h, rz)
		s["gate"] = Vector3((x0 + x1) * 0.5, h, z1 - World.TS * 1.6)

func _make_airport_node(si: int) -> void:
	var s: Dictionary = stops[si]
	if s.node != null: s.node.queue_free()
	var b := MeshBuilder.new()
	var tiles: Array = s.tiles
	var a: Vector2i = tiles[0]; var e: Vector2i = tiles[tiles.size() - 1]
	var x0 := a.x * World.TS; var z0 := a.y * World.TS
	var x1 := (e.x + 1) * World.TS; var z1 := (e.y + 1) * World.TS
	var h: float = s.h
	var kind := int(s.akind)
	if kind >= 5:
		# helipad: a concrete square with a yellow circle and a white H
		var c: Vector3 = s.gate
		if kind == 7: b.box("concrete", "concrete", c.x - 4.6, c.x + 4.6, c.y - 0.6, c.y, c.z - 4.6, c.z + 4.6)
		else: b.box("concrete", "concrete", x0 + 0.3, x1 - 0.3, h - 0.3, h + 0.1, z0 + 0.3, z1 - 0.3)
		for k in 16:
			var an := TAU * k / 16.0
			var p := c + Vector3(cos(an), 0, sin(an)) * 3.4
			b.box("plain:0.95,0.8,0.1", "plain:0.95,0.8,0.1", p.x - 0.5, p.x + 0.5, c.y + 0.1, c.y + 0.16, p.z - 0.5, p.z + 0.5)
		b.box("marking", "marking", c.x - 1.3, c.x - 0.8, c.y + 0.1, c.y + 0.17, c.z - 1.6, c.z + 1.6)
		b.box("marking", "marking", c.x + 0.8, c.x + 1.3, c.y + 0.1, c.y + 0.17, c.z - 1.6, c.z + 1.6)
		b.box("marking", "marking", c.x - 0.8, c.x + 0.8, c.y + 0.1, c.y + 0.17, c.z - 0.25, c.z + 0.25)
		if kind == 6:
			var hx := x0 + World.TS * 1.5
			b.box("facade:0.6,0.65,0.7:wide", "roof_dark", hx - 4.5, hx + 4.5, h, h + 7.0, z0 + 1.0, z1 - 1.0, 3.0, 3.0, h)
	else:
		b.box("plain:0.55,0.56,0.55", "plain:0.55,0.56,0.55", x0 + 0.2, x1 - 0.2, h - 0.5, h + 0.04, z0 + 0.2, z1 - 0.2)
		var ra: Vector3 = s.rw_a; var rb: Vector3 = s.rw_b
		var along := (rb - ra).normalized()
		var side := Vector3(-along.z, 0, along.x)
		var hw := 4.2
		var p0 := ra - along * 6.0; var p1 := rb + along * 6.0
		b.quad("asphalt_dark", p0 - side * hw + Vector3(0, 0.08, 0), p1 - side * hw + Vector3(0, 0.08, 0), p1 + side * hw + Vector3(0, 0.08, 0), p0 + side * hw + Vector3(0, 0.08, 0))
		b.quad("asphalt_dark", p0 + side * hw + Vector3(0, 0.08, 0), p1 + side * hw + Vector3(0, 0.08, 0), p1 - side * hw + Vector3(0, 0.08, 0), p0 - side * hw + Vector3(0, 0.08, 0))
		var L := p0.distance_to(p1)
		var n := int(L / 9.0)
		for i in n:
			if i % 2 == 1: continue
			var q0 := p0.lerp(p1, (i + 0.2) / n); var q1 := p0.lerp(p1, (i + 0.8) / n)
			b.quad("marking", q0 - side * 0.25 + Vector3(0, 0.12, 0), q1 - side * 0.25 + Vector3(0, 0.12, 0), q1 + side * 0.25 + Vector3(0, 0.12, 0), q0 + side * 0.25 + Vector3(0, 0.12, 0))
		for end in [[p0, along], [p1, -along]]:
			var ep: Vector3 = end[0] + end[1] * 2.0
			for k2 in 6:
				var off := -hw + 0.8 + k2 * (2.0 * hw - 1.6) / 5.0
				var q2: Vector3 = ep + side * off
				b.quad("marking", q2 - side * 0.25 + Vector3(0, 0.12, 0), q2 + end[1] * 5.0 - side * 0.25 + Vector3(0, 0.12, 0), q2 + end[1] * 5.0 + side * 0.25 + Vector3(0, 0.12, 0), q2 + side * 0.25 + Vector3(0, 0.12, 0))
		# terminal with glass, control tower and a hangar
		var g: Vector3 = s.gate
		var tdir := side if (g - ra).dot(side) > 0 else -side
		var tc := g + tdir * World.TS * 0.9
		var tl := World.TS * (1.0 + kind * 0.8)
		var tx0 := minf(tc.x - along.x * tl - tdir.x * 4.0, tc.x + along.x * tl + tdir.x * 4.0)
		var tx1 := maxf(tc.x - along.x * tl - tdir.x * 4.0, tc.x + along.x * tl + tdir.x * 4.0)
		var tz0 := minf(tc.z - along.z * tl - tdir.z * 4.0, tc.z + along.z * tl + tdir.z * 4.0)
		var tz1 := maxf(tc.z - along.z * tl - tdir.z * 4.0, tc.z + along.z * tl + tdir.z * 4.0)
		b.box("facade:0.75,0.82,0.88:office", "roof_flat", tx0, tx1, h, h + 6.0 + kind * 1.5, tz0, tz1, 3.0, 3.0, h)
		var tw := tc + along * (tl + 6.0)
		b.box("concrete", "concrete", tw.x - 1.2, tw.x + 1.2, h, h + 16.0 + kind * 3.0, tw.z - 1.2, tw.z + 1.2)
		b.box("glass_lamp", "roof_dark", tw.x - 2.4, tw.x + 2.4, h + 16.0 + kind * 3.0, h + 19.0 + kind * 3.0, tw.z - 2.4, tw.z + 2.4)
		var hg := tc - along * (tl + 9.0)
		b.box("facade:0.6,0.62,0.66:wide", "roof_dark", hg.x - 6.0, hg.x + 6.0, h, h + 9.0, hg.z - 6.0, hg.z + 6.0, 3.0, 3.0, h)
	var root := Node3D.new()
	var mi := MeshInstance3D.new(); mi.mesh = b.commit(); root.add_child(mi)
	var lbl := Label3D.new(); lbl.text = s.name; lbl.position = s.gate + Vector3(0, 14, 0); lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 48; lbl.pixel_size = 0.02; lbl.outline_size = 12; lbl.no_depth_test = true
	root.add_child(lbl)
	obj_root.add_child(root)
	s.node = root; s.label = lbl

func plane_fits(m: Dictionary, s: Dictionary) -> bool:
	if not s.get("airport", false): return false
	var k := int(s.akind)
	if m.get("heli", false): return true
	return k < 5 and int(m.get("runway", 0)) <= int(AIRPORTS[k].runway)

func add_plane(li: int, m: Dictionary) -> bool:
	var line: Dictionary = lines[li]
	for k in line.stops.size():
		var sa: Dictionary = stops[line.stops[k]]
		if not plane_fits(m, sa):
			message.emit("%s nemůže přistát na %s: potřebuje dráhu %d m, letiště má %d m." % [m.name, sa.name, int(m.runway), int(AIRPORTS[int(sa.akind)].runway)]); return false
		var sb: Dictionary = stops[line.stops[(k + 1) % line.stops.size()]]
		var km := (Vector2(sa.tile) - Vector2(sb.tile)).length() * World.TS * Train.KM_PER_M
		if km > float(m.range) * 0.9:
			message.emit("%s nedoletí z %s do %s: je to %d km, dolet s rezervou paliva je %d km." % [m.name, sa.name, sb.name, int(km), int(float(m.range) * 0.9)]); return false
		if int(m.get("noise", 0)) > 0:
			var why := airport_noise_ok(sa.tile, int(m.noise))
			if why != "":
				message.emit("%s je příliš hlučný pro %s. %s" % [m.name, sa.name, why]); return false
	if not spend(int(m.price * cost_index()), "vehicles"): return false
	var pl := Aircraft.new()
	pl.setup(self, li, m, 0, line.colour)
	pl.dwell = 1.0 + rng.randf() * 2.0
	veh_root.add_child(pl)
	planes.append(pl); line.buses.append(pl)
	return true

# ------------------------------------------------------------------ bridges and tunnels

var link_nodes := {}

func bridge_types(n: int) -> Array:
	var out: Array = []
	for i in World.BRIDGE_TYPES.size():
		var bt: Dictionary = World.BRIDGE_TYPES[i]
		if year >= int(bt.from) and year <= int(bt.to) and n - 1 <= int(bt.max): out.append(i)
	return out

func link_cost(l: Dictionary) -> int:
	var per: int = World.TUNNEL_PRICE if l.kind == "tunnel" else int(World.BRIDGE_TYPES[int(l.type)].price)
	if l.way == "road": per = int(per * 0.8)
	return int((int(l.n) - 1) * per * cost_index())

func build_link(a: Vector2i, b: Vector2i, kind: String, way: String, type := 0) -> int:
	var l := world.plan_link(a, b, kind, way)
	if l.is_empty():
		message.emit(world.link_error); sfx.emit("error"); return -1
	l.type = type
	if kind == "bridge" and int(l.n) - 1 > int(World.BRIDGE_TYPES[type].max):
		message.emit("%s je nejvýš %d políček dlouhý." % [World.BRIDGE_TYPES[type].name, World.BRIDGE_TYPES[type].max]); return -1
	if not spend(link_cost(l), "infra"): return -1
	# the ends get their straight piece of track or road
	for e in ([] if way == "water" else [a, b]):
		if way == "rail": world.rail[world.idx(e.x, e.y)] |= (World.BITS8[l.k] | World.BITS8[World.OPP8[l.k]])
		else: world.road[world.idx(e.x, e.y)] |= (World.BITS8[l.k] | World.BITS8[World.OPP8[l.k]])
	# but the outer arm only joins existing way behind the end
	for e in ([] if way == "water" else [a, b]):
		var outk: int = World.OPP8[l.k] if e == a else l.k
		var nb: Vector2i = e + World.DIRS8[outk]
		var arr: PackedByteArray = world.rail if way == "rail" else world.road
		if not world.inside(nb.x, nb.y) or arr[world.idx(nb.x, nb.y)] == 0:
			arr[world.idx(e.x, e.y)] &= ~World.BITS8[outk]
		else:
			arr[world.idx(nb.x, nb.y)] |= World.BITS8[World.OPP8[outk]]
		if way == "rail": world.rail = arr
		else: world.road = arr
	var li := world.add_link(l)
	player_tiles += int(l.n) + 1
	assets.append([link_cost(l), year, 30])
	sfx.emit("build")
	refresh_chunks()
	_make_link_node(li)
	return li

func remove_link_at(t: Vector2i) -> bool:
	if not world.jumps.has(t): return false
	var li: int = int(world.jumps[t][2])
	if rail_res.has(Vector2i(-1000 - li, 0)) or rail_res.has(world.links[li].a) or rail_res.has(world.links[li].b):
		message.emit("Po mostě nebo tunelem právě jede vlak."); return false
	for bus in buses:
		if bus.uses_tile(world.links[li].a) or bus.uses_tile(world.links[li].b):
			message.emit("Po mostě nebo tunelem právě jede vozidlo."); return false
	if not spend(int(link_cost(world.links[li]) * 0.1), "other"): return false
	world.remove_link(li)
	if link_nodes.has(li): link_nodes[li].queue_free(); link_nodes.erase(li)
	refresh_chunks()
	return true

func _make_link_node(li: int) -> void:
	if headless: return
	if link_nodes.has(li): link_nodes[li].queue_free(); link_nodes.erase(li)
	var l: Dictionary = world.links[li]
	if l.is_empty(): return
	var TS := World.TS
	var d: Vector2i = World.DIRS8[l.k]
	var f := Vector3(d.x, 0, d.y)
	var r := Vector3(-f.z, 0, f.x)
	var ca := world.center(l.a.x, l.a.y); var cb := world.center(l.b.x, l.b.y)
	var b := MeshBuilder.new()
	var hw := 3.0 if l.way == "rail" else 4.6
	if l.kind == "tunnel":
		for e in [[l.a, 1.0, float(l.ha)], [l.b, -1.0, float(l.hb)]]:
			var c: Vector3 = world.center(e[0].x, e[0].y) + f * float(e[1]) * TS * 0.5
			var y: float = e[2]
			var o: Vector3 = f * float(e[1])
			# portal: two walls, a lintel and a dark mouth
			for sgn in [-1.0, 1.0]:
				var p0: Vector3 = c + r * sgn * (hw + 0.8)
				b.quad("portal", p0 - r * 0.8 + Vector3(0, y - 1, 0), p0 + r * 0.8 + Vector3(0, y - 1, 0), p0 + r * 0.8 + Vector3(0, y + 8.5, 0), p0 - r * 0.8 + Vector3(0, y + 8.5, 0))
			var top := c + Vector3(0, y + 7.0, 0)
			b.quad("portal", top - r * (hw + 1.6) - o * 0.2, top + r * (hw + 1.6) - o * 0.2, top + r * (hw + 1.6) + Vector3(0, 2.2, 0) - o * 0.2, top - r * (hw + 1.6) + Vector3(0, 2.2, 0) - o * 0.2)
			b.quad("tunnel_dark", c - r * hw + Vector3(0, y - 0.5, 0) + o * 0.3, c + r * hw + Vector3(0, y - 0.5, 0) + o * 0.3, c + r * hw + Vector3(0, y + 7.0, 0) + o * 0.3, c - r * hw + Vector3(0, y + 7.0, 0) + o * 0.3)
	else:
		var deck := float(l.deck)
		var ea := ca + f * TS * 0.5; var eb := cb - f * TS * 0.5
		var ty: int = int(l.type)
		var deck_mat := "bridge_wood" if ty == 0 else ("asphalt" if l.way == "road" else ("canal_water" if l.way == "water" else "bridge_concrete"))
		# ramps from the end tile centres up to the deck, and the deck itself
		var oa := ca - f * TS * 0.5; var ob := cb + f * TS * 0.5
		var segs := [[oa, world.height_at(oa.x, oa.z), ea, deck], [ea, deck, eb, deck], [eb, deck, ob, world.height_at(ob.x, ob.z)]]
		for sg in segs:
			var p0: Vector3 = sg[0]; var p1: Vector3 = sg[2]
			p0.y = float(sg[1]) + 0.05; p1.y = float(sg[3]) + 0.05
			b.quad(deck_mat, p0 - r * hw, p1 - r * hw, p1 + r * hw, p0 + r * hw)
			b.quad("bridge_side", p0 - r * hw, p0 - r * hw - Vector3(0, 1.2, 0), p1 - r * hw - Vector3(0, 1.2, 0), p1 - r * hw)
			b.quad("bridge_side", p1 + r * hw, p1 + r * hw - Vector3(0, 1.2, 0), p0 + r * hw - Vector3(0, 1.2, 0), p0 + r * hw)
			if l.way == "rail":
				for rs in [-0.72, 0.72]:
					b.quad("rail_steel", p0 + r * (rs - 0.08) + Vector3(0, 0.25, 0), p1 + r * (rs - 0.08) + Vector3(0, 0.25, 0), p1 + r * (rs + 0.08) + Vector3(0, 0.25, 0), p0 + r * (rs + 0.08) + Vector3(0, 0.25, 0))
			# railings
			for rs2 in [-hw, hw]:
				b.quad("bridge_rail", p0 + r * rs2 + Vector3(0, 1.1, 0), p1 + r * rs2 + Vector3(0, 1.1, 0), p1 + r * rs2 + Vector3(0, 1.25, 0), p0 + r * rs2 + Vector3(0, 1.25, 0))
		var L := ea.distance_to(eb)
		var step: float = [TS, TS * 1.5, TS * 2.5, TS * 2.0][ty]
		var nsup := maxi(1, int(L / step))
		for i in range(1, nsup):
			var p := ea.lerp(eb, float(i) / nsup)
			var g := maxf(world.height_at(p.x, p.z), World.SEA - 3.0)
			var pw: float = [0.5, 0.7, 1.4, 1.2][ty]
			var pm := "bridge_wood" if ty == 0 else ("bridge_steel" if ty == 1 else "bridge_concrete")
			if ty == 3 and i != 1 and i != nsup - 1: continue
			var top2 := deck + (14.0 if ty == 3 else -1.2)
			for sgn2 in ([-1.0, 1.0] if ty != 2 else [0.0]):
				var q: Vector3 = p + r * sgn2 * (hw - 0.4)
				b.box(pm, pm, q.x - pw, q.x + pw, g - 1.0, top2, q.z - pw, q.z + pw)
		if ty == 1:
			# steel truss: top chords and posts
			for rs3 in [-hw, hw]:
				var n2 := maxi(2, int(L / 5.0))
				for i in n2 + 1:
					var q2: Vector3 = ea.lerp(eb, float(i) / n2) + r * rs3
					b.box("bridge_steel", "bridge_steel", q2.x - 0.18, q2.x + 0.18, deck, deck + 5.0, q2.z - 0.18, q2.z + 0.18)
				var t0: Vector3 = ea + r * rs3; var t1: Vector3 = eb + r * rs3
				b.quad("bridge_steel", t0 + Vector3(0, 4.8, 0), t1 + Vector3(0, 4.8, 0), t1 + Vector3(0, 5.3, 0), t0 + Vector3(0, 5.3, 0))
				b.quad("bridge_steel", t0 + Vector3(0, 5.3, 0), t1 + Vector3(0, 5.3, 0), t1 + Vector3(0, 4.8, 0), t0 + Vector3(0, 4.8, 0))
		if ty == 3:
			# suspension cables from tower tops down to the deck
			var t1p := ea.lerp(eb, 1.0 / nsup); var t2p := ea.lerp(eb, float(nsup - 1) / nsup)
			for rs4 in [-hw + 0.4, hw - 0.4]:
				var pts := [ea, t1p, t2p, eb]
				var hs := [deck + 1.0, deck + 14.0, deck + 14.0, deck + 1.0]
				for i in 3:
					var A: Vector3 = pts[i] + r * rs4; var B: Vector3 = pts[i + 1] + r * rs4
					var m := 8
					for k in m:
						var s0 := float(k) / m; var s1 := float(k + 1) / m
						var y0: float = lerpf(hs[i], hs[i + 1], s0) - (4.0 * s0 * (1.0 - s0) * 9.0 if i == 1 else 0.0)
						var y1: float = lerpf(hs[i], hs[i + 1], s1) - (4.0 * s1 * (1.0 - s1) * 9.0 if i == 1 else 0.0)
						var P0 := A.lerp(B, s0); var P1 := A.lerp(B, s1)
						P0.y = y0; P1.y = y1
						b.quad("bridge_steel", P0, P1, P1 + Vector3(0, 0.25, 0), P0 + Vector3(0, 0.25, 0))
						b.quad("bridge_steel", P0 + Vector3(0, 0.25, 0), P1 + Vector3(0, 0.25, 0), P1, P0)
	var mi := MeshInstance3D.new(); mi.mesh = b.commit()
	obj_root.add_child(mi)
	link_nodes[li] = mi

# ------------------------------------------------------------------ towns

const FOUND_TOWN_COST := 2500000
## Found a new town on free land (OpenTTD: fund a new town).
func found_town(t: Vector2i, size := 300) -> int:
	if not world.can_build_lot(t.x, t.y) or world.is_water(t.x, t.y):
		message.emit("Nové město potřebuje volnou zem."); return -1
	for tw in towns:
		if (Vector2(tw.center) - Vector2(t)).length() < 16.0:
			message.emit("Příliš blízko města %s." % tw.name); return -1
	if not spend(int(FOUND_TOWN_COST * (size / 300.0) * cost_index()), "other"): return -1
	var n := towns.size()
	_found_town(t, _town_name(), size)
	if towns.size() == n: message.emit("Tady město založit nejde."); return -1
	refresh_chunks()
	if not headless: make_town_labels()
	message.emit("Bylo založeno město %s." % towns[n].name)
	return n

## Fund a new industry of a kind near tile t; mines and wells need prospecting, which may fail.
func fund_industry(kind: String, near: Vector2i) -> int:
	var ty: Dictionary = Industry.TYPES[kind]
	var primary: bool = ty.inp.is_empty()
	var cost := int((900000 if primary else 1500000) * cost_index())
	if not spend(cost, "other"): return -1
	if primary and kind in ["coal", "ore", "oil"] and rng.randf() < 0.35:
		message.emit("Průzkum ložiska nic nenašel. Peníze jsou pryč."); return -1
	for attempt in 3000:
		var r := 10 + attempt / 60
		var x := near.x + rng.randi_range(-r, r); var z := near.y + rng.randi_range(-r, r)
		if x < 4 or z < 4 or x > World.NX - 6 or z > World.NZ - 6: continue
		if not Industry._site_ok(self, kind, x, z): continue
		var close := false
		for ind in industries:
			if (ind.tile - Vector2i(x, z)).length() < 7.0: close = true
		if close: continue
		var ii := Industry.add(self, kind, Vector2i(x, z))
		refresh_chunks()
		message.emit("Nový závod: %s." % industries[ii].name)
		return ii
	charge(-cost, "other")
	message.emit("Pro %s se tu nenašlo vhodné místo. Peníze vráceny." % ty.name)
	return -1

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
		if int(towns[i].get("merged", -1)) >= 0: continue
		var d := float((towns[i].center - tile).length())
		if d < bd:
			bd = d; best = i
	return best

func _on_grid(t: Dictionary, p: Vector2i) -> bool:
	var d: Vector2i = p - t.center
	return posmod(d.x, 4) == 0 or posmod(d.y, 4) == 0

func _grow_town(ti: int) -> void:
	Towns.grow(self, ti)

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
	var built := year
	if generating:
		# towns on a new map are old: the centre older, the edge newer
		var dist := (Vector2(lot) - Vector2(towns[ti].center)).length()
		built = year - int(rng.randf() * 110.0 * clampf(1.2 - dist / 25.0, 0.15, 1.0))
	var b := {"kind": kf[0], "floors": kf[1], "variant": rng.randi() % 840, "tile": lot, "town": ti, "dir": face_dir, "pop": _pop_of(kf[0], kf[1]), "node": null, "year": built}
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
	b["year"] = year
	towns[b.town].pop += b.pop
	if b.node != null:
		b.node.queue_free()
	_make_building_node(bi)

func _make_building_node(bi: int) -> void:
	var b: Dictionary = world.buildings[bi]
	if b.has("w"):
		if headless: return
		var lm := MeshInstance3D.new()
		Mats.era = int(b.get("year", year))
		lm.mesh = Landmarks.mesh(b)
		Mats.era = year
		var o: Vector2i = b.tile
		lm.position = Vector3((o.x + int(b.w) * 0.5) * World.TS, world.corner(o.x, o.y), (o.y + int(b.h) * 0.5) * World.TS)
		bld_root.add_child(lm)
		b.node = lm
		return
	var mi: Node3D = null
	if not (Mats.photo_ok() and Settings.realistic_buildings):
		mi = Kit.building(b.kind, b.floors, b.variant)
	if mi == null:
		var m := MeshInstance3D.new()
		Mats.era = int(b.get("year", year))
		m.mesh = Meshes.building_mesh(b.kind, b.floors, b.variant)
		Mats.era = year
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
	for ft in Towns.footprint(b):
		world.building[world.idx(ft.x, ft.y)] = -1
		world.mark_dirty(ft.x, ft.y)
	if b.node != null:
		b.node.queue_free()
	b.node = null; b.kind = ""; b.pop = 0

# ------------------------------------------------------------------ player construction

## Leave the scenario editor: the clock starts, money and rivals are set as chosen in the menu.
func start_scenario() -> void:
	if not editor: return
	editor = false
	money = editor_money; loan = 0
	_reset_ledger(); assets.clear(); player_tiles = 0; history.clear()
	Rival.create(self, editor_rivals, editor_money)
	message.emit("Scénář spuštěn. Hodně štěstí.")
	money_changed.emit()

func ensure_companies() -> void:
	if companies.is_empty():
		companies.append({"name": "Moje firma", "colour": "0.1,0.35,0.7", "ai": false, "state": {}})

## Add a rival company with the same starting money as the player.
func add_rival(name: String, colour: String, style: String, start_money: int) -> int:
	ensure_companies()
	var st := {"money": start_money, "loan": 0, "ledger": {"income": 0, "running": 0, "maintenance": 0, "infra": 0, "vehicles": 0, "other": 0, "tax": 0}, "ledger_last": {}, "tax_due": 0, "loss_carry": [], "assets": [],
		"rating": 60.0, "accidents": 0, "player_tiles": 0, "income_month": 0, "history": [], "_hist_income": 0, "_hist_pass": 0, "delivered_total": 0}
	companies.append({"name": name, "colour": colour, "ai": true, "style": style, "state": st, "mem": {}})
	return companies.size() - 1

## Switch the finance variables to company ci. Rivals act silently (no messages, no sounds).
func act_as(ci: int) -> void:
	if ci == company or ci >= companies.size(): return
	var cur: Dictionary = companies[company].state
	for f in CO_FIELDS: cur[f] = get(f)
	var nxt: Dictionary = companies[ci].state
	for f in CO_FIELDS: set(f, nxt[f])
	company = ci
	set_block_signals(ci != 0)

func owner_of(v) -> int:
	if v is Car: return 0
	return int(lines[v.line_index].get("owner", 0))

func mine(v) -> bool:
	return owner_of(v) == company

## Value of company ci without switching to it.
func value_of(ci: int) -> int:
	var prev := company
	act_as(ci)
	var val := company_value()
	act_as(prev)
	return val

func _reset_ledger() -> void:
	ledger = {"income": 0, "running": 0, "maintenance": 0, "infra": 0, "vehicles": 0, "other": 0, "tax": 0}
	_hist_income = 0

## cat: infra (roads, rails, stops, depots), vehicles, running, maintenance, other, tax
func spend(cost: int, cat := "infra") -> bool:
	if money < cost and not editor:
		message.emit("Nedostatek peněz (potřeba %s)." % fmt_money(cost))
		sfx.emit("error")
		return false
	charge(cost, cat)
	sfx.emit({"infra": "build", "vehicles": "cash", "other": "demolish"}.get(cat, "click"))
	return true

func charge(cost: int, cat: String) -> void:
	if editor: return
	if cat == "infra": cost = int(cost * Rules.factor(self, "build_cost"))
	elif cat == "running": cost = int(cost * Rules.factor(self, "run_cost"))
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
	return pow(1.025, year - start_year) if rule("inflation") else 1.0

func fare_index() -> float:
	return pow(1.015, year - start_year) if rule("inflation") else 1.0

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
	Fleet.year(self)
	ledger_last = ledger.duplicate()
	ledger_last["calc"] = tc
	ledger_last["year"] = year
	_reset_ledger()
	if tax_due > 0:
		message.emit("Daň z příjmů za rok %d: %s. Splatná 1. dubna." % [year, fmt_money(tax_due)])
		sfx.emit("news")

func build_road(a: Vector2i, b: Vector2i, rtype := 0) -> bool:
	var path := world.plan_road(a, b)
	if not world.road_path_ok(path):
		message.emit("Silnici tudy postavit nejde (voda, budova nebo příliš strmý svah).")
		return false
	if year < int(World.ROAD_TYPES[rtype].from):
		message.emit("%s se staví až od roku %d." % [World.ROAD_TYPES[rtype].name, World.ROAD_TYPES[rtype].from]); return false
	var newt: Array = []
	for p in path:
		if world.road[world.idx(p.x, p.y)] == 0:
			newt.append(p)
	if not spend(int(newt.size() * int(World.ROAD_TYPES[rtype].cost) * cost_index())):
		return false
	player_tiles += newt.size()
	world.build_road_path(path)
	world.earthwork(path)
	for p in newt: world.road_type[world.idx(p.x, p.y)] = rtype
	refresh_chunks()
	return true

## Convert the road under the drag a..b to type rtype (OpenTTD road type conversion).
func convert_road(a: Vector2i, b: Vector2i, rtype: int) -> int:
	if year < int(World.ROAD_TYPES[rtype].from):
		message.emit("%s se staví až od roku %d." % [World.ROAD_TYPES[rtype].name, World.ROAD_TYPES[rtype].from]); return 0
	var tiles: Array = []
	for p in world.plan_road(a, b):
		if world.road[world.idx(p.x, p.y)] != 0 and world.road_type[world.idx(p.x, p.y)] != rtype: tiles.append(p)
	if tiles.is_empty(): message.emit("Tady není silnice k přestavbě."); return 0
	if not spend(int(tiles.size() * int(World.ROAD_TYPES[rtype].cost) * 0.75 * cost_index())): return 0
	for p in tiles:
		world.road_type[world.idx(p.x, p.y)] = rtype; world.mark_dirty(p.x, p.y)
	refresh_chunks()
	return tiles.size()

const TRAM_COST := 7000
## A kilometre of metro costs about 18 times more than a kilometre of tram track; a station is a huge building site.
const METRO_COST := 126000
const METRO_STATION_COST := 2500000
var metro_view := false
var metro_node: MeshInstance3D

func build_metro(a: Vector2i, b: Vector2i) -> bool:
	if year < 1900:
		message.emit("Metro se staví až od roku 1900."); return false
	var path := world.plan_road(a, b)
	var cost := 0.0
	var newt := 0
	for p in path:
		if not world.inside(p.x, p.y):
			message.emit("Metro nejde vést mimo mapu."); return false
		if world.metro[world.idx(p.x, p.y)] == 0:
			newt += 1
			cost += METRO_COST * (1.6 if world.is_water(p.x, p.y) else 1.0)
	if not spend(int(cost * cost_index())): return false
	player_tiles += newt * 3
	world.build_metro_path(path)
	refresh_metro()
	return true

func build_metro_station(t: Vector2i) -> int:
	if not world.inside(t.x, t.y): return -1
	if world.mstop.has(t): return world.mstop[t]
	var m: int = world.metro[world.idx(t.x, t.y)]
	var straight := false
	for k in 8:
		if m == (World.BITS8[k] | World.BITS8[World.OPP8[k]]) or m == World.BITS8[k]: straight = true
	if m == 0 or not straight:
		message.emit("Stanice metra patří na rovný úsek tunelu nebo na jeho konec."); return -1
	if world.is_water(t.x, t.y):
		message.emit("Stanice metra nemůže být pod vodou. Nemá kde vyjít na povrch."); return -1
	if not spend(int(METRO_STATION_COST * cost_index())): return -1
	var ti := town_of(t)
	var si := stops.size()
	var s := {"tile": t, "waiting": 0, "name": "%s, metro %d" % [towns[ti].name if ti >= 0 else "Stanice", si + 1], "node": null, "accepts": false, "served_days": 999, "alive": true, "cargo": {}, "inds": [], "catchment": 0, "skind": "metro", "metro": true}
	stops.append(s)
	world.mstop[t] = si
	_make_metro_node(si)
	_update_acceptance(si)
	refresh_metro()
	_auto_join(si)
	return si

func _make_metro_node(si: int) -> void:
	if headless: return
	var s: Dictionary = stops[si]
	var root := Node3D.new()
	root.position = world.center(s.tile.x, s.tile.y)
	var pole := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(0.5, 7.0, 0.5); pole.mesh = bm; pole.position = Vector3(3.6, 3.5, 3.6)
	var pm := StandardMaterial3D.new(); pm.albedo_color = Color(0.25, 0.25, 0.28); pole.material_override = pm
	root.add_child(pole)
	var sign := Label3D.new(); sign.text = "M"; sign.font_size = 150; sign.pixel_size = 0.03; sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = Color(1, 1, 1); sign.outline_modulate = Color(0.75, 0.1, 0.1); sign.outline_size = 40; sign.position = Vector3(3.6, 8.6, 3.6)
	root.add_child(sign)
	var lb := Label3D.new(); lb.text = s.name; lb.font_size = 44; lb.pixel_size = 0.03; lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lb.no_depth_test = true
	lb.position = Vector3(0, 12.0, 0); lb.outline_size = 10
	root.add_child(lb)
	s["label"] = lb
	obj_root.add_child(root)
	s.node = root

## The underground map: tunnels and stations drawn over the terrain when the metro view is on.
func refresh_metro() -> void:
	if headless: return
	if metro_node == null:
		metro_node = MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.no_depth_test = true; mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.cull_mode = BaseMaterial3D.CULL_DISABLED; mat.render_priority = 5
		metro_node.material_override = mat
		metro_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(metro_node)
	metro_node.visible = metro_view
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var col := Color(0.85, 0.2, 0.75, 0.85)
	for z in World.NZ:
		for x in World.NX:
			var m: int = world.metro[world.idx(x, z)]
			if m == 0: continue
			any = true
			var c := world.center(x, z) + Vector3(0, 0.6, 0)
			for k in 8:
				if m & World.BITS8[k] == 0: continue
				var d: Vector2i = World.DIRS8[k]
				var e := world.center(x + d.x, z + d.y) + Vector3(0, 0.6, 0)
				var mid := (c + e) * 0.5
				var dir := Vector3(d.x, 0, d.y).normalized()
				var side := Vector3(-dir.z, 0, dir.x) * 1.6
				for v in [c - side, c + side, mid + side, c - side, mid + side, mid - side]:
					st.set_color(col); st.add_vertex(v)
			if world.mstop.has(Vector2i(x, z)):
				var r := 4.2
				for v in [Vector3(-r, 0.1, -r), Vector3(r, 0.1, -r), Vector3(r, 0.1, r), Vector3(-r, 0.1, -r), Vector3(r, 0.1, r), Vector3(-r, 0.1, r)]:
					st.set_color(Color(1, 1, 1, 0.9)); st.add_vertex(c + v)
	metro_node.mesh = st.commit() if any else null

## Metro trains are drawn over the terrain in the line colour and only in the underground view.
func style_metro(bus: Bus, colour: String) -> void:
	bus.visible = metro_view
	if bus.mesh_node == null: return
	var mm := StandardMaterial3D.new(); mm.no_depth_test = true; mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mm.render_priority = 6
	var pc: PackedStringArray = colour.split(",")
	mm.albedo_color = Color(float(pc[0]), float(pc[1]), float(pc[2])).lightened(0.3) if pc.size() == 3 else Color(1, 1, 1)
	bus.mesh_node.material_override = mm

func set_metro_view(on: bool) -> void:
	metro_view = on
	if metro_node != null: metro_node.visible = on
	elif on: refresh_metro()
	for b in buses:
		if not (b is Car) and b.layer == "metro": b.visible = on

## Remove a metro tunnel tile or station (used by the bulldozer while the metro view is on).
func remove_metro_at(t: Vector2i) -> bool:
	if world.mstop.has(t):
		var si: int = world.mstop[t]
		if int(stops[si].get("owner", 0)) != company: return false
		world.mstop.erase(t)
		remove_stop(si)
		refresh_metro(); message.emit("Stanice metra zrušena."); return true
	if world.metro[world.idx(t.x, t.y)] == 0: return false
	if not spend(int(METRO_COST * 0.2 * cost_index()), "other"): return false
	world.remove_metro(t.x, t.y)
	refresh_metro(); message.emit("Tunel metra zasypán."); return true
func build_tram(a: Vector2i, b: Vector2i) -> bool:
	var path := world.plan_road(a, b)
	if not world.tram_path_ok(path):
		message.emit("Tramvajovou trať tudy postavit nejde (voda, budova, svah nebo křižovatka s železnicí)."); return false
	var newt := 0
	for p in path:
		if world.tram[world.idx(p.x, p.y)] == 0: newt += 1
	if not spend(int(newt * TRAM_COST * cost_index())): return false
	player_tiles += newt
	world.build_tram_path(path)
	world.earthwork(path)
	refresh_chunks()
	return true

## One-way road: along the drag a..b in its direction; a click on one tile turns it: both -> one way -> other way -> both.
func set_oneway(a: Vector2i, b: Vector2i) -> int:
	var path := world.plan_road(a, b)
	var n := 0
	if path.size() == 1:
		var t: Vector2i = path[0]
		var m := world.road[world.idx(t.x, t.y)]
		var ax: Array = []
		for k in 8:
			if m & World.BITS8[k]: ax.append(k)
		if ax.size() != 2 or World.OPP8[ax[0]] != ax[1]:
			message.emit("Jednosměrka jde jen na rovný úsek silnice."); return 0
		if not world.oneway.has(t): world.oneway[t] = ax[0]
		elif int(world.oneway[t]) == ax[0]: world.oneway[t] = ax[1]
		else: world.oneway.erase(t)
		world.mark_dirty(t.x, t.y); refresh_chunks()
		return 1
	for i in path.size():
		var t2: Vector2i = path[i]
		var m2 := world.road[world.idx(t2.x, t2.y)]
		var k2 := World.DIRS8.find(Train._unit((path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)])))
		if k2 < 0 or m2 != (World.BITS8[k2] | World.BITS8[World.OPP8[k2]]): continue
		world.oneway[t2] = k2; world.mark_dirty(t2.x, t2.y); n += 1
	if n == 0: message.emit("Táhni po rovné silnici.")
	refresh_chunks()
	return n

const ELECTRIFY_COST := 25000
## Electrify (on) or remove the overhead line (off) from the track along the drag.
func electrify(a: Vector2i, b: Vector2i, on := true) -> int:
	var tiles: Array = []
	var seen := {}
	for p in world.plan_road(a, b):
		if world.rail[world.idx(p.x, p.y)] != 0 and (world.rail_el[world.idx(p.x, p.y)] == 1) != on:
			tiles.append(p); seen[p] = true
		# stations: the whole platform
		var si := world.stop[world.idx(p.x, p.y)]
		if si >= 0 and stops[si].get("rail", false):
			for st in stops[si].tiles:
				if not seen.has(st) and (world.rail_el[world.idx(st.x, st.y)] == 1) != on: tiles.append(st); seen[st] = true
	for p in tiles.duplicate():
		if world.jumps.has(p):
			var l: Dictionary = world.links[int(world.jumps[p][2])]
			for e in [l.a, l.b]:
				if not seen.has(e): tiles.append(e); seen[e] = true
	if tiles.is_empty(): message.emit("Tady není trať k přestavbě."); return 0
	if on and year < 1900: message.emit("Elektrizace je možná od roku 1900."); return 0
	if not spend(int(tiles.size() * (ELECTRIFY_COST if on else 3000) * cost_index())): return 0
	for p in tiles:
		world.rail_el[world.idx(p.x, p.y)] = 1 if on else 0; world.mark_dirty(p.x, p.y)
	refresh_chunks()
	return tiles.size()

## A waypoint on straight track: trains of a line pass through it without stopping.
func build_waypoint(t: Vector2i) -> int:
	if world.straight_axis(t).is_empty() or world.stop[world.idx(t.x, t.y)] >= 0 or world.road[world.idx(t.x, t.y)] != 0:
		message.emit("Průjezdný bod patří na rovnou kolej mimo nádraží a přejezd."); return -1
	if not spend(int(20000 * cost_index())): return -1
	var ti := town_of(t)
	var n := 1
	for s in stops:
		if s.get("waypoint", false): n += 1
	var si := stops.size()
	stops.append({"tile": t, "tiles": [t], "rail": true, "waypoint": true, "waiting": 0, "name": "Bod %d%s" % [n, (" u " + towns[ti].name) if ti >= 0 else ""], "node": null, "accepts": false, "served_days": 999, "alive": true, "cargo": {}, "inds": [], "catchment": 0})
	world.stop[world.idx(t.x, t.y)] = si
	world.signals.erase(t)
	if not headless: _make_waypoint_node(si)
	return si

func _make_waypoint_node(si: int) -> void:
	var s: Dictionary = stops[si]
	var ax := world.straight_axis(s.tile)
	var d: Vector2i = World.DIRS8[ax[0]] if not ax.is_empty() else Vector2i(1, 0)
	var r := Vector3(-d.y, 0, d.x).normalized()
	var c := world.center(s.tile.x, s.tile.y)
	var b := MeshBuilder.new()
	for sg in [-1.0, 1.0]:
		var p: Vector3 = c + r * sg * 2.4
		var y := world.height_at(p.x, p.z)
		b.box("mast_white", "mast_white", p.x - 0.15, p.x + 0.15, y, y + 2.6, p.z - 0.15, p.z + 0.15)
		b.box("mast_red", "mast_red", p.x - 0.5, p.x + 0.5, y + 2.6, y + 3.2, p.z - 0.5, p.z + 0.5)
	var root := Node3D.new()
	var mi := MeshInstance3D.new(); mi.mesh = b.commit(); root.add_child(mi)
	var lbl := Label3D.new(); lbl.text = s.name; lbl.position = c + Vector3(0, 5, 0); lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 40; lbl.pixel_size = 0.02; lbl.outline_size = 10; lbl.no_depth_test = true; lbl.modulate = Color(1, 0.85, 0.85)
	root.add_child(lbl)
	obj_root.add_child(root)
	s.node = root; s.label = lbl

func build_rail(a: Vector2i, b: Vector2i, el := false) -> bool:
	var path := world.plan_road(a, b)
	if not world.rail_path_ok(path):
		message.emit(world.rail_error if world.rail_error != "" else "Koleje tudy postavit nejdou (voda, budova, svah nebo šikmé křížení se silnicí).")
		return false
	var newt := 0
	for p in path:
		if world.rail[world.idx(p.x, p.y)] == 0:
			newt += 1
	if not spend(int(newt * RAIL_COST * cost_index())):
		return false
	player_tiles += newt
	var fresh: Array = []
	for p in path:
		if world.rail[world.idx(p.x, p.y)] == 0: fresh.append(p)
	world.build_rail_path(path)
	world.earthwork(path)
	if el:
		for p in fresh: world.rail_el[world.idx(p.x, p.y)] = 1
	# track that ends right in front of a platform joins it, whichever was built first
	for e in [[path[0], path[0] - (path[1] - path[0]) if path.size() > 1 else path[0]], [path[path.size() - 1], path[path.size() - 1] + (path[path.size() - 1] - path[path.size() - 2]) if path.size() > 1 else path[0]]]:
		var et: Vector2i = e[0]; var nt: Vector2i = e[1]
		var d: Vector2i = nt - et
		if (d.x != 0 and d.y != 0) or d == Vector2i.ZERO or not world.inside(nt.x, nt.y): continue
		var ni := world.idx(nt.x, nt.y)
		if world.stop[ni] < 0 or not stops[world.stop[ni]].get("rail", false): continue
		var k := World.DIRS8.find(d)
		var axis: int = World.BITS8[k] | World.BITS8[World.OPP8[k]]
		if world.rail[ni] & ~axis != 0: continue
		world.rail[world.idx(et.x, et.y)] |= World.BITS8[k]
		world.rail[ni] |= World.BITS8[World.OPP8[k]]
		world.mark_dirty(et.x, et.y); world.mark_dirty(nt.x, nt.y)
	sfx.emit("rail")
	refresh_chunks()
	return true

func road_cost(a: Vector2i, b: Vector2i) -> int:
	var n := 0
	for p in world.plan_road(a, b):
		if world.road[world.idx(p.x, p.y)] == 0:
			n += 1
	return n * ROAD_COST

## Road stop. skind: "bus", "truck" or "both" (old games). A bay stop sits on a free tile next to the road.
func build_stop(t: Vector2i, skind := "both", bay := false) -> int:
	if not world.inside(t.x, t.y):
		return -1
	if world.stop[world.idx(t.x, t.y)] >= 0:
		return world.stop[world.idx(t.x, t.y)]
	var i := world.idx(t.x, t.y)
	if bay:
		if not world.can_build_lot(t.x, t.y):
			message.emit("Zálivová zastávka potřebuje volné políčko vedle silnice."); return -1
		var nb := Vector2i(-1, -1)
		for k in 4:
			var n: Vector2i = t + World.DIRS[k]
			if world.inside(n.x, n.y) and world.road[world.idx(n.x, n.y)] != 0 and world.stop[world.idx(n.x, n.y)] < 0: nb = n; break
		if nb.x < 0:
			message.emit("Zálivová zastávka musí sousedit se silnicí."); return -1
		if not spend(int(STOP_COST * 1.3 * cost_index())): return -1
		world.flatten(t.x, t.y)
		world.connect_tiles(nb, t)
		world.tree_ovr[i] = World.TREES_CLEARED
		refresh_chunks()
	else:
		var m := world.road[i]
		var tm := world.tram[i]
		var straight := func(v: int) -> bool: return v == (World.DIR_N | World.DIR_S) or v == (World.DIR_E | World.DIR_W)
		if m == 0 and tm == 0:
			message.emit("Zastávka musí stát na silnici nebo tramvajové trati."); return -1
		if (m != 0 and not straight.call(m)) or (m == 0 and not straight.call(tm)):
			message.emit("Zastávku postav na rovný úsek (ne na křižovatku nebo konec)."); return -1
		if not spend(int(STOP_COST * cost_index())): return -1
	var ti := town_of(t)
	var label: String = {"bus": "zastávka", "truck": "nákladní rampa", "both": "zastávka"}[skind]
	if world.road[i] == 0 and world.tram[i] != 0: label = "tramvajová zastávka"
	var s := {"tile": t, "waiting": 0, "name": "%s, %s %d" % [towns[ti].name if ti >= 0 else "Zastávka", label, stops.size() + 1], "node": null, "accepts": false, "served_days": 999, "alive": true, "cargo": {}, "inds": [], "catchment": 0, "skind": skind, "bay": bay}
	var si := stops.size()
	stops.append(s)
	world.stop[i] = si
	_make_stop_node(si)
	_update_acceptance(si)
	_auto_join(si)
	return si

## Can vehicles of a line kind use stop si?
func stop_serves(si: int, kind: String) -> bool:
	var s: Dictionary = stops[si]
	if kind == "ship": return s.get("dock", false) or s.get("buoy", false)
	if kind == "air": return s.get("airport", false)
	if kind == "metro": return s.get("metro", false)
	if s.get("metro", false): return false
	if s.get("dock", false) or s.get("buoy", false) or s.get("airport", false): return false
	if kind == "train": return s.get("rail", false)
	if s.get("rail", false): return false
	var tl: Vector2i = s.tile
	if kind == "tram": return world.tram[world.idx(tl.x, tl.y)] != 0
	var sk: String = s.get("skind", "both")
	if world.road[world.idx(tl.x, tl.y)] == 0: return false
	return sk == "both" or sk == kind

func _make_stop_node(si: int) -> void:
	var s: Dictionary = stops[si]
	if s.get("rail", false):
		_make_station_node(si)
		return
	var root := Node3D.new()
	var c := world.center(s.tile.x, s.tile.y)
	root.position = c
	if s.get("waypoint", false):
		_make_waypoint_node(si); return
	var m := world.road[world.idx(s.tile.x, s.tile.y)]
	if m == 0: m = world.tram[world.idx(s.tile.x, s.tile.y)]
	root.rotation.y = 0.0 if (m & (World.DIR_E | World.DIR_W)) != 0 else PI * 0.5
	var sides: Array = [-1.0, 1.0]
	if s.get("bay", false): sides = [1.0]
	for side in sides:
		var mi := MeshInstance3D.new(); mi.mesh = Meshes.stop_mesh()
		mi.position = Vector3(0, 0.16, side * 4.0)
		mi.rotation.y = PI if side > 0 else 0.0
		if s.get("skind", "both") == "truck":
			mi.mesh = Meshes.ramp_mesh()
		root.add_child(mi)
	var lbl := Label3D.new()
	lbl.text = s.name; lbl.position = Vector3(0, 5, 0); lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 48; lbl.pixel_size = 0.02; lbl.outline_size = 12; lbl.no_depth_test = true
	root.add_child(lbl)
	obj_root.add_child(root)
	s.node = root
	s.label = lbl

func _make_station_node(si: int) -> void:
	var s: Dictionary = stops[si]
	if s.node != null: s.node.queue_free()
	var root := Node3D.new()
	var b := MeshBuilder.new()
	var cx := 0.0; var cz := 0.0
	for t in s.tiles:
		var c := world.center(t.x, t.y)
		cx += c.x; cz += c.z
		var ns := (world.rail[world.idx(t.x, t.y)] & (World.DIR_N | World.DIR_S)) != 0
		for sg in [-1.0, 1.0]:
			var ox: float = sg * 3.6 if ns else 0.0; var oz: float = 0.0 if ns else sg * 3.6
			var hx: float = 1.3 if ns else 5.0; var hz: float = 5.0 if ns else 1.3
			b.box("photo:nastupiste:5", "photo:nastupiste:5", c.x + ox - hx, c.x + ox + hx, c.y - 0.5, c.y + 0.75, c.z + oz - hz, c.z + oz + hz)
			if (t.x + t.y) % 2 == 0:
				b.tube("lamp_pole", Vector3(c.x + ox, c.y + 0.75, c.z + oz), Vector3(c.x + ox, c.y + 4.6, c.z + oz), 0.12, 0.12, 8)
				b.box("stop_roof", "stop_roof", c.x + ox - hx, c.x + ox + hx, c.y + 4.6, c.y + 4.8, c.z + oz - hz, c.z + oz + hz)
	var mi := MeshInstance3D.new(); mi.mesh = b.commit()
	root.add_child(mi)
	var lbl := Label3D.new()
	var n: int = s.tiles.size()
	lbl.text = s.name; lbl.position = Vector3(cx / n, world.center(s.tiles[0].x, s.tiles[0].y).y + 9.0, cz / n); lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 48; lbl.pixel_size = 0.02; lbl.outline_size = 12; lbl.no_depth_test = true
	root.add_child(lbl)
	obj_root.add_child(root)
	s.node = root
	s.label = lbl

## ---------------------------------------------------------------- joined stations (station spread)
## Stops, stations, docks and airports built next to each other form one station: passengers and
## cargo waiting at any part can board at any other part. A station may spread over STATION_SPREAD tiles.
const STATION_SPREAD := 12
var join_far := false            # Ctrl held: join the nearest own station within the spread, not only an adjacent one

## Catchment radius in tiles by the kind of stop (like OpenTTD: bus 3, station 4, airport bigger).
func cover_of(s: Dictionary) -> int:
	if s.get("airport", false): return COVER + 3
	if s.get("metro", false): return COVER + 2
	if s.get("rail", false) or s.get("dock", false): return COVER + 1
	return COVER

## How many people live within reach of a stop of this kind built on these tiles (for the build preview).
func reach_preview(tiles: Array, cov: int) -> int:
	var seen := {}
	var pop := 0
	for st in tiles:
		for dz in range(-cov, cov + 1):
			for dx in range(-cov, cov + 1):
				var p: Vector2i = st + Vector2i(dx, dz)
				if world.inside(p.x, p.y) and not seen.has(p):
					seen[p] = true
					var bi := world.building[world.idx(p.x, p.y)]
					if bi >= 0: pop += int(world.buildings[bi].pop)
	return pop

func group_of(si: int) -> int:
	return int(stops[si].get("group", si))

func group_members(root: int) -> Array:
	var out: Array = []
	for j in stops.size():
		if stops[j].alive and group_of(j) == root: out.append(j)
	return out

func _stop_tiles(si: int) -> Array:
	return stops[si].get("tiles", [stops[si].tile])

func _auto_join(si: int) -> void:
	var s: Dictionary = stops[si]
	var mine_t: Array = _stop_tiles(si)
	var best := -1; var bd := 1e9
	for j in stops.size():
		var o: Dictionary = stops[j]
		if j == si or not o.alive or int(o.get("owner", 0)) != company or o.get("waypoint", false) or o.get("buoy", false): continue
		var d := 1e9
		for a in mine_t:
			for b in _stop_tiles(j):
				d = minf(d, float(maxi(absi(a.x - b.x), absi(a.y - b.y))))
		if d < bd: bd = d; best = j
	var spread_max := Rules.spread(self)
	if best < 0 or (bd > 1.0 and not join_far) or bd > spread_max: return
	var root := group_of(best)
	# the whole station must fit into the spread
	var lo := Vector2i(1 << 30, 1 << 30); var hi := Vector2i(-(1 << 30), -(1 << 30))
	for j in group_members(root) + [si]:
		for t in _stop_tiles(j):
			lo = Vector2i(mini(lo.x, t.x), mini(lo.y, t.y)); hi = Vector2i(maxi(hi.x, t.x), maxi(hi.y, t.y))
	if hi.x - lo.x >= spread_max or hi.y - lo.y >= spread_max:
		message.emit("Stanice by byla moc rozlehlá (nejvýš %d políček). Vznikla samostatná." % spread_max); return
	s["group"] = root
	stops[root]["group"] = root
	var base: String = str(stops[root].name)
	if base.contains(","): base = base.get_slice(",", 0)
	if not stops[root].has("station_name"): stops[root]["station_name"] = base
	s["station_name"] = stops[root].station_name
	for j in group_members(root): _update_acceptance(j)
	message.emit("Připojeno ke stanici %s. Cestující i náklad jsou pro všechny její části společné." % stops[root].station_name)

## Bring everything waiting at the other parts of the station to part si (a vehicle is loading there).
func gather_station(si: int) -> void:
	var s: Dictionary = stops[si]
	if not s.has("group"): return
	var root := int(s.group)
	if root < stops.size(): stops[root].served_days = 0
	for j in stops.size():
		if j == si or not stops[j].alive or group_of(j) != root: continue
		var o: Dictionary = stops[j]
		s.waiting = int(s.waiting) + int(o.waiting); o.waiting = 0
		for c in o.cargo:
			if int(o.cargo[c]) > 0:
				s.cargo[c] = int(s.cargo.get(c, 0)) + int(o.cargo[c]); o.cargo[c] = 0

func _update_acceptance(si: int) -> void:
	var s: Dictionary = stops[si]
	if s.get("waypoint", false) or s.get("buoy", false): return
	var pop := 0
	var seen := {}
	var inds := {}
	var cov := cover_of(s)
	var all_tiles: Array = []
	if s.has("group"):
		for j in group_members(int(s.group)):
			var cj := cover_of(stops[j])
			for t in _stop_tiles(j): all_tiles.append([t, cj])
	else:
		for t in s.get("tiles", [s.tile]): all_tiles.append([t, cov])
	for pair in all_tiles:
		var st: Vector2i = pair[0]; cov = pair[1]
		for dz in range(-cov, cov + 1):
			for dx in range(-cov, cov + 1):
				var p: Vector2i = st + Vector2i(dx, dz)
				if world.inside(p.x, p.y) and not seen.has(p):
					seen[p] = true
					var bi := world.building[world.idx(p.x, p.y)]
					if bi >= 0:
						pop += world.buildings[bi].pop
		for ii in Industry.near(self, st, cov): inds[ii] = true
	s.catchment = pop
	s.accepts = pop >= 10
	s.inds = inds.keys()

func remove_stop(si: int) -> void:
	var s: Dictionary = stops[si]
	if not s.alive:
		return
	if s.get("metro", false): world.mstop.erase(s.tile)
	else:
		for st in s.get("tiles", [s.tile]):
			world.stop[world.idx(st.x, st.y)] = -1
	if s.node != null: s.node.queue_free()
	s.alive = false
	for l in lines:
		l.stops.erase(si)

func build_depot(t: Vector2i) -> int:
	if not world.can_build_lot(t.x, t.y):
		message.emit("Depo potřebuje volný pozemek.")
		return -1
	var ent := Vector2i(-1, -1); var face := -1
	for k in 4:
		var n: Vector2i = t + World.DIRS[k]
		if world.inside(n.x, n.y) and (world.road[world.idx(n.x, n.y)] != 0 or world.tram[world.idx(n.x, n.y)] != 0):
			ent = n; face = k; break
	if face < 0:
		message.emit("Depo musí sousedit se silnicí nebo tramvajovou tratí.")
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
	if dp.get("ship", false):
		var sb := MeshBuilder.new()
		var sc := world.center(dp.tile.x, dp.tile.y); var wy := world.water_y(dp.tile)
		sb.box("facade:0.55,0.6,0.65:wide", "roof_dark", sc.x - 4.5, sc.x + 4.5, wy - 0.5, wy + 7.0, sc.z - 4.5, sc.z - 1.5, 3.0, 3.0, wy)
		sb.box("facade:0.55,0.6,0.65:wide", "roof_dark", sc.x - 4.5, sc.x + 4.5, wy - 0.5, wy + 7.0, sc.z + 1.5, sc.z + 4.5, 3.0, 3.0, wy)
		sb.box("roof_dark", "roof_dark", sc.x - 4.8, sc.x + 4.8, wy + 7.0, wy + 7.5, sc.z - 4.8, sc.z + 4.8)
		var smi := MeshInstance3D.new(); smi.mesh = sb.commit()
		obj_root.add_child(smi); dp.node = smi
		return
	if dp.get("rail", false):
		var rb := MeshBuilder.new()
		var rc := world.center(dp.tile.x, dp.tile.y)
		var ns := (world.rail[world.idx(dp.tile.x, dp.tile.y)] & (World.DIR_N | World.DIR_S)) != 0
		for sg in [-1.0, 1.0]:
			var ox: float = sg * 3.4 if ns else 0.0; var oz: float = 0.0 if ns else sg * 3.4
			rb.box("facade:0.6,0.3,0.25:old", "", rc.x + ox - (0.4 if ns else 5.0), rc.x + ox + (0.4 if ns else 5.0), rc.y - 0.5, rc.y + 6.5, rc.z + oz - (5.0 if ns else 0.4), rc.z + oz + (5.0 if ns else 0.4), 3.0, 3.0, rc.y)
		rb.box("roof_dark", "roof_dark", rc.x - (3.9 if ns else 5.2), rc.x + (3.9 if ns else 5.2), rc.y + 6.5, rc.y + 7.0, rc.z - (5.2 if ns else 3.9), rc.z + (5.2 if ns else 3.9))
		var rmi := MeshInstance3D.new(); rmi.mesh = rb.commit()
		obj_root.add_child(rmi)
		dp.node = rmi
		return
	var mi := MeshInstance3D.new(); mi.mesh = Meshes.depot_mesh()
	var c := world.center(dp.tile.x, dp.tile.y)
	mi.position = Vector3(c.x, world.tile_h(dp.tile.x, dp.tile.y), c.z)
	var d: Vector2i = World.DIRS[dp.face]
	mi.rotation.y = atan2(float(d.x), float(d.y))
	obj_root.add_child(mi)
	dp.node = mi

func bulldoze(t: Vector2i, quiet := false) -> void:
	if not world.inside(t.x, t.y):
		return
	var i := world.idx(t.x, t.y)
	if signs.has(t):
		remove_sign(t)
		if quiet == false: return
	if world.objects.has(t):
		if spend(int(80000 * cost_index()), "other"): remove_object(t)
		return
	if world.stop[i] >= 0:
		if int(stops[world.stop[i]].get("owner", 0)) != company:
			message.emit("Tahle zastávka patří jiné firmě (%s)." % companies[int(stops[world.stop[i]].owner)].name); return
		remove_stop(world.stop[i]); message.emit("Zastávka zbourána."); return
	if world.depot[i] >= 0 and depots[world.depot[i]].get("ship", false):
		var dpi := world.depot[i]
		if depots[dpi].node != null: depots[dpi].node.queue_free()
		world.depot[i] = -1
		depots[dpi] = {"tile": Vector2i(-1, -1), "entrance": Vector2i(-1, -1), "face": 0, "ship": true, "node": null, "dead": true}
		message.emit("Lodní depo zbouráno."); return
	if world.signals.has(t):
		if spend(int(DEMOLISH_ROAD * 0.5), "other"): remove_signal(t); message.emit("Návěstidlo odstraněno.")
		return
	if world.jumps.has(t):
		if remove_link_at(t): message.emit("Most nebo tunel zbořen.")
		return
	if world.canal[i] != 0 and world.stop[i] < 0 and world.depot[i] < 0:
		for bus in buses:
			if bus.uses_tile(t): message.emit("Kanálem právě pluje loď."); return
		if spend(int(CANAL_COST * 0.5 * cost_index()), "other"):
			world.canal[i] = 0
			world.mark_dirty(t.x, t.y)
			refresh_chunks(); _rebuild_lod_at(t)
		return
	if world.rail[i] != 0:
		if rail_res.has(t):
			message.emit("Na koleji stojí nebo jede vlak."); return
		if spend(DEMOLISH_ROAD, "other") and world.remove_rail(t.x, t.y):
			refresh_chunks()
		return
	if world.tram[i] != 0 and world.stop[i] < 0:
		for bus in buses:
			if bus.uses_tile(t):
				message.emit("Trať právě používá tramvaj."); return
		if spend(DEMOLISH_ROAD, "other") and world.remove_tram(t.x, t.y):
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
		if not TownHall.demolish_ok(self, t, 35.0): return
		if spend(25000, "other"):
			remove_building(world.building[i]); refresh_chunks()
		return
	if world.depot[i] >= 0 or world.industry[i] >= 0:
		return
	if world.owned.has(t):
		remove_object(t); message.emit("Pozemek prodán.") if not quiet else null
		return
	# bare land: clear the trees
	if world.tree_ovr[i] != World.TREES_CLEARED and not world.is_water(t.x, t.y):
		if not TownHall.demolish_ok(self, t, 4.0): return
		if spend(int(CLEAR_TREES * cost_index()), "other"):
			world.tree_ovr[i] = World.TREES_CLEARED
			world.mark_dirty(t.x, t.y); refresh_chunks()

# ------------------------------------------------------------------ lines and buses

func current_models(kind := "bus") -> Array:
	var out: Array = []
	for m in (PLANE_MODELS if kind == "air" else BUS_MODELS):
		if m.kind == kind and year >= m.from and (year <= m.to or no_expire):
			out.append(m)
	return out

func best_model(kind := "bus") -> Dictionary:
	var ms := current_models(kind)
	if ms.is_empty():
		return {}
	var best: Dictionary = ms[0]
	for m in ms:
		if m.cap * m.speed > best.cap * best.speed and (kind == "truck" or not str(m.mesh).begins_with("icbus")):
			best = m
	return best

func create_line(stop_ids: Array, kind := "bus") -> int:
	if stop_ids.size() < 2:
		message.emit("Linka potřebuje aspoň dvě zastávky.")
		return -1
	for sid in stop_ids:
		if int(stops[sid].get("owner", 0)) != company:
			message.emit("Zastávka %s patří jiné firmě." % stops[sid].name); return -1
	for i in stop_ids.size():
		var a: Vector2i = stops[stop_ids[i]].tile
		var b: Vector2i = stops[stop_ids[(i + 1) % stop_ids.size()]].tile
		if not stop_serves(stop_ids[i], kind):
			message.emit({"train": "Vlaková linka vede přes nádraží a průjezdné body.", "bus": "Autobusová linka potřebuje autobusové zastávky.", "truck": "Nákladní linka potřebuje nákladní rampy.", "tram": "Tramvajová linka potřebuje zastávky na tramvajové trati.", "metro": "Linka metra vede přes stanice metra.", "ship": "Lodní linka vede přes přístavy a bóje.", "air": "Letecká linka vede přes letiště a heliporty."}[kind] + " (%s)" % stops[stop_ids[i]].name)
			return -1
		if kind == "train":
			if station_start(stop_ids[i], stop_ids[(i + 1) % stop_ids.size()]).x < 0:
				message.emit("Nádraží %s a %s nejsou propojená kolejí (pozor na ostré oblouky)." % [stops[stop_ids[i]].name, stops[stop_ids[(i + 1) % stop_ids.size()]].name])
				return -1
		elif kind == "air":
			pass
		elif kind == "ship":
			var ba: Vector2i = stops[stop_ids[i]].get("berth", a); var bb: Vector2i = stops[stop_ids[(i + 1) % stop_ids.size()]].get("berth", b)
			if ba != bb and world.find_water_path(ba, {bb: true}).is_empty():
				message.emit("Přístavy %s a %s nejsou spojené vodou." % [stops[stop_ids[i]].name, stops[stop_ids[(i + 1) % stop_ids.size()]].name])
				return -1
		elif world.find_path(a, b, kind if kind in ["tram", "metro"] else "road").is_empty():
			message.emit(("Zastávky %s a %s nejsou propojené " + ("tunelem metra." if kind == "metro" else "silnicí.")) % [stops[stop_ids[i]].name, stops[stop_ids[(i + 1) % stop_ids.size()]].name])
			return -1
	var li := lines.size()
	var nreal := 0
	for sid in stop_ids:
		if not stops[sid].get("waypoint", false) and not stops[sid].get("buoy", false): nreal += 1
	if nreal < 2:
		message.emit("Linka potřebuje aspoň dvě nádraží, průjezdné body se nepočítají."); return -1
	lines.append({"name": {"bus": "Linka %d", "truck": "Nákladní linka %d", "train": "Vlaková linka %d", "tram": "Tramvajová linka %d", "metro": "Linka metra %d", "ship": "Lodní linka %d", "air": "Letecká linka %d"}[kind] % (li + 1), "colour": LINE_COLOURS[li % LINE_COLOURS.size()], "stops": stop_ids.duplicate(), "buses": [], "alive": true, "kind": kind, "orders": []})
	return li

func add_bus(li: int, model: Dictionary = {}) -> bool:
	var line: Dictionary = lines[li]
	if not Rules.can_buy(self, str(line.kind)): return false
	if line.kind == "air":
		if model.is_empty():
			for m in current_models("air"):
				var fits := true
				for sid in line.stops:
					if not plane_fits(m, stops[sid]): fits = false
				var better: bool = model.is_empty() or (bool(model.get("heli", false)) and not m.get("heli", false)) or (bool(model.get("heli", false)) == bool(m.get("heli", false)) and int(m.price) < int(model.price))
				if fits and better: model = m
		if model.is_empty():
			message.emit("Pro letiště této linky teď není vhodné letadlo."); return false
		return add_plane(li, model)
	if line.stops.is_empty():
		return false
	var first: Vector2i = stops[line.stops[0]].tile
	var best := -1; var bl := 1 << 30
	var layer := "tram" if line.kind == "tram" else ("water" if line.kind == "ship" else ("metro" if line.kind == "metro" else "road"))
	if layer == "water": first = stops[line.stops[0]].get("berth", first)
	for di in depots.size():
		if layer == "metro": break
		if depots[di].get("rail", false) or depots[di].get("ship", false) != (layer == "water"): continue
		var p: Array
		if layer == "water": p = [first] if depots[di].tile == first else world.find_water_path(depots[di].tile, {first: true})
		else: p = world.find_path(depots[di].entrance, first, layer)
		if not p.is_empty() and p.size() < bl:
			bl = p.size(); best = di
	if best < 0 and layer != "metro":
		message.emit("Postav depo připojené k %s linky." % {"tram": "tramvajové trati", "road": "silniční síti", "water": "vodní cestě (lodní depo)"}[layer])
		return false
	if model.is_empty():
		model = best_model(line.kind)
	if model.is_empty():
		message.emit("V tomto roce není k dispozici žádné vozidlo.")
		return false
	if not spend(int(model.price * cost_index()), "vehicles"):
		return false
	var bus: Bus = Ship.new() if layer == "water" else Bus.new()
	if layer == "water": bus.layer = "water"
	bus.setup(self, li, model, first if layer == "metro" else depots[best].entrance, line.colour)
	if layer == "metro": style_metro(bus, line.colour)
	veh_root.add_child(bus)
	buses.append(bus)
	line.buses.append(bus)
	return true

func remove_bus(li: int) -> void:
	var line: Dictionary = lines[li]
	if line.buses.is_empty():
		return
	if line.kind == "air":
		var pl: Aircraft = line.buses.pop_back()
		planes.erase(pl); earn(int(float(pl.model.price) * 0.3)); pl.queue_free()
		return
	if line.kind == "train":
		var tr: Train = line.buses.pop_back()
		earn(int(tr.price() * 0.3))
		_drop_train(tr)
		return
	var bus: Bus = line.buses.pop_back()
	buses.erase(bus)
	earn(int(bus.model.price * 0.3))
	bus.queue_free()

## Sell one particular vehicle for 30 % of its price.
func sell_vehicle(v) -> void:
	var l: Dictionary = lines[v.line_index]
	l.buses.erase(v)
	if v is Train:
		earn(int(v.price() * 0.3)); _drop_train(v); return
	earn(int(float(v.model.price) * 0.3))
	if v is Aircraft: planes.erase(v)
	else: buses.erase(v)
	v.queue_free()

func company_value() -> int:
	var val := float(money - loan)
	for bus in buses:
		if mine(bus): val += float(bus.model.price) * maxf(0.2, 1.0 - (year - int(bus.bought)) / 12.0)
	for tr in trains:
		if mine(tr): val += float(tr.price()) * maxf(0.2, 1.0 - (year - int(tr.bought)) / 25.0)
	for pl in planes:
		if mine(pl): val += float(pl.model.price) * maxf(0.2, 1.0 - (year - int(pl.bought)) / 25.0)
	return int(val)

func _record_history() -> void:
	history.append({"y": year, "m": clampi(day_of_year / 30, 1, 12), "money": money, "income": int(ledger.income) - _hist_income, "value": company_value(),
		"pass": delivered_total - _hist_pass, "rating": int(rating), "fleet": fleet_count()})
	_hist_income = int(ledger.income); _hist_pass = delivered_total
	if history.size() > 600: history = history.slice(history.size() - 600)

func fleet_count() -> int:
	var n := 0
	for v in buses + trains + planes:
		if not (v is Car) and mine(v): n += 1
	return n

func add_news(text: String) -> void:
	news.append(["%d. %d. %d" % [day_of_year % 30 + 1, mini(12, day_of_year / 30 + 1), year], text])
	if news.size() > 80: news = news.slice(news.size() - 80)

func _drop_train(tr: Train) -> void:
	tr.release_all()
	trains.erase(tr)
	tr.queue_free()

## Buy a train for a line: nl locomotives and nw wagons. It starts at the first station.
## A tile of station a from which a train can reach station b by rail (any platform), or (-1, -1).
## With free_only the tile must not be held by another train.
func station_start(a: int, b: int, electric := false, free_only := false) -> Vector2i:
	var goals := {}
	for gt in stops[b].get("tiles", [stops[b].tile]): goals[gt] = true
	for t in stops[a].get("tiles", [stops[a].tile]):
		if free_only and rail_res.has(t): continue
		var p: Array = world.find_rail_path(t, goals, {}, -1, true) if electric else world.find_rail_path(t, goals)
		if not p.is_empty(): return t
	return Vector2i(-1, -1)

func add_train(li: int, lm: Dictionary, nl: int, wm: Dictionary, nw: int) -> bool:
	if not Rules.can_buy(self, "train"): return false
	var line: Dictionary = lines[li]
	var st: Dictionary = stops[line.stops[0]]
	# the train starts on a platform that really leads to the next station
	var spot := station_start(line.stops[0], line.stops[1 % line.stops.size()], false, true)
	if spot.x < 0:
		for t in st.tiles:
			if not rail_res.has(t): spot = t; break
	if spot.x < 0:
		message.emit("Na nádraží %s není volná kolej pro nový vlak." % st.name)
		return false
	if lm.fuel == "electric":
		for i in line.stops.size():
			var g2 := {}
			for gt in stops[line.stops[(i + 1) % line.stops.size()]].tiles: g2[gt] = true
			if station_start(line.stops[i], line.stops[(i + 1) % line.stops.size()], true).x < 0:
				message.emit("Elektrická lokomotiva potřebuje elektrizovanou trať mezi %s a %s." % [stops[line.stops[i]].name, stops[line.stops[(i + 1) % line.stops.size()]].name])
				return false
	var cost := int((int(lm.price) * nl + int(wm.price) * nw) * cost_index())
	if not spend(cost, "vehicles"):
		return false
	var tr := Train.new()
	tr.setup(self, li, lm, nl, wm, nw, spot, line.colour)
	tr.target = 1 % line.stops.size()
	veh_root.add_child(tr)
	trains.append(tr); line.buses.append(tr)
	return true

## Station on straight track from a to b (same row or column). Returns the stop index or -1.
## A station with several platforms side by side: the row a..b repeated "tracks" times. The rows join into one station.
func build_station_grid(a: Vector2i, b: Vector2i, tracks: int) -> int:
	var along: Vector2i = Vector2i(signi(b.x - a.x), signi(b.y - a.y))
	if along == Vector2i.ZERO: along = Vector2i(1, 0)
	var side := Vector2i(0, 1) if along.x != 0 else Vector2i(1, 0)
	var first := -1
	var built := 0
	for r in tracks:
		var si := build_station(a + side * r, b + side * r)
		if si < 0: break
		if first < 0: first = si
		built += 1
	if built > 1: message.emit("Nádraží má %d kolejí. Vlak zastaví na té, kterou dáš do linky." % built)
	return first

func build_station(a: Vector2i, b: Vector2i) -> int:
	if a.x != b.x and a.y != b.y:
		message.emit("Nádraží musí být v jedné řadě na rovné koleji.")
		return -1
	var tiles: Array = []
	var p := a
	while true:
		tiles.append(p)
		if p == b: break
		p += Vector2i(signi(b.x - p.x), signi(b.y - p.y))
	# the station brings its own track: empty tiles get straight rails along the platform
	var need: int = (World.DIR_E | World.DIR_W) if a.y == b.y and a != b else 0
	if a == b:
		var m0 := world.rail[world.idx(a.x, a.y)]
		need = (World.DIR_N | World.DIR_S) if (m0 == (World.DIR_N | World.DIR_S) or (m0 == 0 and (_rail_at(a + Vector2i(0, -1)) or _rail_at(a + Vector2i(0, 1))) and not (_rail_at(a + Vector2i(1, 0)) or _rail_at(a + Vector2i(-1, 0))))) else (World.DIR_E | World.DIR_W)
	elif need == 0:
		need = World.DIR_N | World.DIR_S
	var new_rail: Array = []
	for t in tiles:
		var ti2 := world.idx(t.x, t.y)
		var m := world.rail[ti2]
		if world.stop[ti2] >= 0 or world.road[ti2] != 0:
			message.emit("Nádraží nejde postavit na silnici, přejezd ani jiné nádraží.")
			return -1
		if m == 0:
			if not world.can_have_rail(t.x, t.y) or world.tile_max(t.x, t.y) - world.tile_min(t.x, t.y) > 1.6:
				message.emit("Tady nádraží nejde postavit (voda, budova nebo moc velký svah).")
				return -1
			new_rail.append(t)
		elif (m & ~need) != 0:
			message.emit("Nádraží musí ležet podél rovné koleje bez výhybek.")
			return -1
	var rail_cost := int(new_rail.size() * RAIL_COST * cost_index())
	if money < int(tiles.size() * STATION_COST * cost_index()) + rail_cost:
		message.emit("Nedostatek peněz (potřeba %s)." % fmt_money(int(tiles.size() * STATION_COST * cost_index()) + rail_cost))
		sfx.emit("error")
		return -1
	if not new_rail.is_empty():
		charge(rail_cost, "infra")
		player_tiles += new_rail.size()
		var dirs: Array = [1, 3] if need == (World.DIR_E | World.DIR_W) else [0, 2]
		for t in new_rail:
			world.rail[world.idx(t.x, t.y)] = need
			world.signals.erase(t)
			world.mark_dirty(t.x, t.y)
			for k in dirs:
				# join track that already runs up to the platform end
				var nb: Vector2i = t + World.DIRS8[k]
				if tiles.has(nb) or not world.inside(nb.x, nb.y): continue
				var nm := world.rail[world.idx(nb.x, nb.y)]
				if nm != 0 and World.rail_arm_ok(nm, World.OPP8[k]):
					world.rail[world.idx(nb.x, nb.y)] = nm | World.BITS8[World.OPP8[k]]
					world.mark_dirty(nb.x, nb.y)
		refresh_chunks()
	for t in tiles: world.signals.erase(t)
	if not spend(int(tiles.size() * STATION_COST * cost_index())):
		return -1
	# a parallel platform next to an existing station joins it
	var side := Vector2i(1, 0) if need == (World.DIR_N | World.DIR_S) else Vector2i(0, 1)
	var si := -1
	for t in tiles:
		for sg in [-1, 1]:
			var n: Vector2i = t + side * sg
			if world.inside(n.x, n.y) and world.stop[world.idx(n.x, n.y)] >= 0 and stops[world.stop[world.idx(n.x, n.y)]].get("rail", false):
				si = world.stop[world.idx(n.x, n.y)]
	if si < 0:
		var ti := town_of(tiles[0])
		si = stops.size()
		stops.append({"tile": tiles[0], "tiles": [], "rail": true, "waiting": 0, "name": "%s nádraží" % (towns[ti].name if ti >= 0 else "Nové"), "node": null, "accepts": false, "served_days": 999, "alive": true, "cargo": {}, "inds": [], "catchment": 0})
	for t in tiles:
		stops[si].tiles.append(t)
		world.stop[world.idx(t.x, t.y)] = si
	if not headless:
		_make_stop_node(si)
	_update_acceptance(si)
	_auto_join(si)
	return si

func _rail_at(t: Vector2i) -> bool:
	return world.inside(t.x, t.y) and world.rail[world.idx(t.x, t.y)] != 0

const SIGNAL_COST := 12000
const SIGNAL_NAMES := ["Blokové návěstidlo", "Cestové návěstidlo", "Jednosměrné cestové návěstidlo"]
var signal_nodes := {}          # tile -> Node3D

## Place a signal of type ty on tile t. Clicking an existing signal of the same type turns it:
## one direction -> the other direction -> both directions -> back.
func build_signal(t: Vector2i, ty: int, fwd := -1, quiet := false) -> bool:
	var ax := world.straight_axis(t)
	var i := world.idx(t.x, t.y) if world.inside(t.x, t.y) else -1
	if ax.is_empty() or world.stop[i] >= 0 or world.road[i] != 0:
		if not quiet: message.emit("Návěstidlo patří na rovnou kolej mimo nádraží, výhybku a přejezd.")
		return false
	for dp in depots:
		if dp.get("rail", false) and dp.tile == t:
			if not quiet: message.emit("Návěstidlo nejde postavit do depa.")
			return false
	var both: int = World.BITS8[ax[0]] | World.BITS8[ax[1]]
	if world.signals.has(t):
		var cur: Array = world.signals[t]
		if int(cur[0]) == ty:
			var d: int = int(cur[1])
			var nd: int = World.BITS8[ax[1]] if d == World.BITS8[ax[0]] else (World.BITS8[ax[0]] if d == both or ty == World.SIG_ONEWAY else both)
			world.signals[t] = [ty, nd]
		else:
			world.signals[t] = [ty, int(cur[1])]
		_make_signal_node(t)
		sfx.emit("click")
		return true
	if not spend(int(SIGNAL_COST * cost_index())):
		return false
	# like OpenTTD a new signal faces one way: the direction of the drag
	var dirs: int = World.BITS8[fwd] if fwd >= 0 and ax.has(fwd) else World.BITS8[ax[0]]
	world.signals[t] = [ty, dirs]
	_make_signal_node(t)
	return true

## Signals along track dragged from a to b, every `every` tiles.
func build_signals(path: Array, ty: int, every := 4) -> int:
	var n := 0
	for i in path.size():
		if i % every != 0: continue
		var fwd := -1
		if path.size() > 1:
			var j: int = mini(i + 1, path.size() - 1); var j0: int = j - 1
			fwd = World.DIRS8.find(path[j] - path[j0])
		if world.signals.has(path[i]) and path.size() > 1: continue
		if build_signal(path[i], ty, fwd, path.size() > 1): n += 1
	return n

## Signals along the track like Ctrl+drag in OpenTTD: from tile a follow the rails towards b
## (to_end: up to the next junction, station or end of track) and put a signal on every "every"-th tile.
func build_signals_along(a: Vector2i, b: Vector2i, ty: int, every := 4, to_end := false) -> int:
	if not world.inside(a.x, a.y) or world.rail[world.idx(a.x, a.y)] == 0: return 0
	# first step: the neighbour of a that lies closest to b
	var m: int = world.rail[world.idx(a.x, a.y)]
	var k0 := -1; var bd := 1e9
	for k in 8:
		if m & World.BITS8[k]:
			var d := (Vector2(a + World.DIRS8[k]) - Vector2(b)).length()
			if d < bd: bd = d; k0 = k
	if k0 < 0: return 0
	var path: Array = [a]
	var cur: Vector2i = a; var k := k0
	var best := (Vector2(a) - Vector2(b)).length()
	for step in 3000:
		var n: Vector2i = cur + World.DIRS8[k]
		if not world.inside(n.x, n.y): break
		var ni := world.idx(n.x, n.y)
		var nm: int = world.rail[ni]
		var back: int = World.BITS8[World.OPP8[k]]
		if nm & back == 0 or world.stop[ni] >= 0 or path.has(n): break
		var outs: Array = []
		for q in 8:
			if nm & World.BITS8[q] and World.BITS8[q] != back: outs.append(q)
		if outs.size() != 1: break                      # junction or end of track
		path.append(n)
		var dn := (Vector2(n) - Vector2(b)).length()
		if not to_end:
			if n == b: break
			if dn > best + 1.5: 
				path.pop_back(); break
			best = minf(best, dn)
		cur = n; k = outs[0]
	var built := 0
	var since := every
	for i in path.size():
		var t: Vector2i = path[i]
		since += 1
		if since < every or world.signals.has(t) or world.straight_axis(t).is_empty(): continue
		var fwd := -1
		if i + 1 < path.size(): fwd = World.DIRS8.find(path[i + 1] - t)
		elif i > 0: fwd = World.DIRS8.find(t - path[i - 1])
		if build_signal(t, ty, fwd, true):
			built += 1; since = 0
	return built

func remove_signal(t: Vector2i) -> bool:
	if not world.signals.has(t): return false
	world.signals.erase(t)
	if signal_nodes.has(t):
		signal_nodes[t].queue_free(); signal_nodes.erase(t)
	return true

func _make_signal_node(t: Vector2i) -> void:
	if headless: return
	if signal_nodes.has(t):
		signal_nodes[t].queue_free(); signal_nodes.erase(t)
	if not world.signals.has(t): return
	var root := Node3D.new()
	var c := world.center(t.x, t.y)
	var sg: Array = world.signals[t]
	var pole_mat := Mats.get_mat("signal_pole")
	var heads: Array = []
	for k in 8:
		if (int(sg[1]) & World.BITS8[k]) == 0: continue
		var d: Vector2i = World.DIRS8[k]
		var fwd := Vector3(d.x, 0, d.y).normalized()
		var right := Vector3(-fwd.z, 0, fwd.x)
		var base := c + right * 2.6 + fwd * 2.0
		base.y = world.height_at(base.x, base.z)
		var pole := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.09; pm.bottom_radius = 0.11; pm.height = 4.2
		pole.mesh = pm; pole.material_override = pole_mat; pole.position = base + Vector3(0, 2.1, 0); root.add_child(pole)
		var head := MeshInstance3D.new(); var hm := BoxMesh.new(); hm.size = Vector3(0.5, 1.1, 0.35)
		head.mesh = hm; head.material_override = pole_mat; head.position = base + Vector3(0, 4.3, 0)
		head.rotation.y = atan2(-fwd.z, fwd.x) + PI / 2.0
		root.add_child(head)
		var lamp := MeshInstance3D.new(); var lm := SphereMesh.new(); lm.radius = 0.17; lm.height = 0.34
		lamp.mesh = lm; lamp.position = base + Vector3(0, 4.45, 0) - fwd * 0.2
		root.add_child(lamp)
		if int(sg[0]) == World.SIG_ONEWAY or int(sg[0]) == World.SIG_PATH:
			# a white plate tells path signals apart
			var plate := MeshInstance3D.new(); var plm := BoxMesh.new(); plm.size = Vector3(0.42, 0.14, 0.38)
			plate.mesh = plm; plate.material_override = Mats.get_mat("signal_plate"); plate.position = base + Vector3(0, 3.62, 0)
			if int(sg[0]) == World.SIG_ONEWAY: plm.size = Vector3(0.42, 0.3, 0.38)
			root.add_child(plate)
		heads.append([k, lamp])
	root.set_meta("heads", heads)
	obj_root.add_child(root)
	signal_nodes[t] = root
	update_signal_lights(t)

## Red when the track behind the signal is held by another train, green when a train has reserved through it.
func signal_green(t: Vector2i, k: int) -> bool:
	var nxt: Vector2i = t + World.DIRS8[k]
	var h = rail_res.get(nxt)
	var me = rail_res.get(t)
	if h != null:
		return me == h
	var sg: Array = world.signals[t]
	if int(sg[0]) == World.SIG_BLOCK:
		for bt in world.signal_block(nxt, 120):
			if rail_res.has(bt): return false
		return true
	return false

func update_signal_lights(only := Vector2i(-99999, 0)) -> void:
	for t in signal_nodes:
		if only.x != -99999 and t != only: continue
		if not world.signals.has(t): continue
		for hd in signal_nodes[t].get_meta("heads"):
			hd[1].material_override = Mats.get_mat("lamp_green" if signal_green(t, int(hd[0])) else "lamp_red")

func build_rail_depot(t: Vector2i) -> int:
	if not world.inside(t.x, t.y) or world.rail[world.idx(t.x, t.y)] == 0 or world.stop[world.idx(t.x, t.y)] >= 0 or world.road[world.idx(t.x, t.y)] != 0:
		message.emit("Vlakové depo postav na kolej mimo nádraží a přejezd.")
		return -1
	if not spend(int(RAIL_DEPOT_COST * cost_index())):
		return -1
	var di := depots.size()
	depots.append({"tile": t, "entrance": t, "face": 0, "rail": true, "node": null})
	if not headless:
		_make_depot_node(di)
	return di

## A vehicle is lost in an accident: the stock market punishes the company.
func accident(v, what: String, hit: float) -> void:
	accidents += 1
	sfx.emit("crash")
	rating = maxf(5.0, rating - hit)
	message.emit("Nehoda: %s linky %s je zničen. Hodnocení firmy na burze kleslo na %d." % [what, lines[v.line_index].name, int(rating)])
	lines[v.line_index].buses.erase(v)
	if v is Train:
		_drop_train(v)
	elif v is Aircraft:
		planes.erase(v); v.queue_free()
		message.emit("Letecká nehoda vyvolala vyšetřování. Pojistné i úvěry zdraží.")
	else:
		buses.erase(v); v.queue_free()

## Insurance factor: a badly rated company pays up to 3.7 times more than a top rated one.
func insurance_factor() -> float:
	return 2.2 - 1.6 * rating / 100.0

func loan_rate() -> float:
	return 0.035 + (100.0 - rating) * 0.001

func loan_limit() -> int:
	return int((2000000 + rating * 100000.0) * cost_index() * Rules.factor(self, "max_loan"))

func take_loan(amount: int) -> void:
	if loan + amount > loan_limit():
		message.emit("Banka víc nepůjčí. Limit %s závisí na hodnocení firmy." % fmt_money(loan_limit()))
		return
	loan += amount; money += amount
	money_changed.emit()

func repay_loan(amount: int) -> void:
	amount = mini(amount, mini(loan, money))
	loan -= amount; money -= amount
	money_changed.emit()

func share_price() -> int:
	return int((40.0 + rating * 2.4) * cost_index())

## A bus arrived at stop si carrying riders [count, from_tile, day]. Returns income.
func order_at(l: Dictionary, k: int) -> int:
	var o: Array = l.get("orders", [])
	return int(o[k]) if k < o.size() else 0

func set_order(li: int, k: int, flag: int, on: bool) -> void:
	var l: Dictionary = lines[li]
	var o: Array = l.get("orders", [])
	while o.size() < l.stops.size(): o.append(0)
	o[k] = (int(o[k]) | flag) if on else (int(o[k]) & ~flag)
	if on and flag == ORD_TRANSFER: o[k] = int(o[k]) & ~(ORD_FULL | ORD_NO_UNLOAD)
	if on and flag == ORD_FULL: o[k] = int(o[k]) & ~(ORD_TRANSFER | ORD_NO_LOAD)
	if on and flag == ORD_NO_LOAD: o[k] = int(o[k]) & ~ORD_FULL
	if on and flag == ORD_NO_UNLOAD: o[k] = int(o[k]) & ~ORD_TRANSFER
	l["orders"] = o

## ---------------------------------------------------------------- editing the order list of a line
const ORD_DEPOT := 64

func _vehicles_replan(li: int) -> void:
	var n: int = lines[li].stops.size()
	for v in lines[li].buses:
		v.target = v.target % maxi(n, 1)

## Move stop k of line li one place earlier (d = -1) or later (d = 1).
func line_move_stop(li: int, k: int, d: int) -> bool:
	var l: Dictionary = lines[li]
	var j := k + d
	if j < 0 or j >= l.stops.size(): return false
	var o: Array = l.get("orders", [])
	while o.size() < l.stops.size(): o.append(0)
	var t = l.stops[k]; l.stops[k] = l.stops[j]; l.stops[j] = t
	var t2 = o[k]; o[k] = o[j]; o[j] = t2
	l["orders"] = o
	_vehicles_replan(li)
	return true

func line_remove_stop(li: int, k: int) -> bool:
	var l: Dictionary = lines[li]
	if l.stops.size() <= 2:
		message.emit("Linka musí mít aspoň dvě zastávky."); return false
	var o: Array = l.get("orders", [])
	while o.size() < l.stops.size(): o.append(0)
	l.stops.remove_at(k); o.remove_at(k)
	l["orders"] = o
	_vehicles_replan(li)
	return true

## Add stop si at the end of line li (the same checks as for a new line).
func line_add_stop(li: int, si: int) -> bool:
	var l: Dictionary = lines[li]
	if l.stops.has(si) and l.stops[l.stops.size() - 1] == si:
		message.emit("Tahle zastávka už je na konci linky."); return false
	var probe: Array = [l.stops[l.stops.size() - 1], si]
	var n0 := lines.size()
	var test := create_line(probe, str(l.kind))
	if test < 0: return false
	lines.remove_at(n0)          # the probe line was only a connectivity check
	l.stops.append(si)
	var o: Array = l.get("orders", [])
	while o.size() < l.stops.size(): o.append(0)
	l["orders"] = o
	message.emit("Zastávka %s přidána na linku %s." % [stops[si].name, l.name])
	return true

func orders_text(l: Dictionary, k: int) -> String:
	var parts: Array = []
	for f in ORDER_NAMES:
		if order_at(l, k) & int(f[0]): parts.append(str(ORDER_SHORT.get(f[0], "depo")))
	return ", ".join(parts)

## Is there another stop on the line where cargo c can be unloaded (accepted or transferred)?
func line_wants(l: Dictionary, k: int, c: String) -> bool:
	for j in l.stops.size():
		if j == k: continue
		var o := order_at(l, j)
		if o & ORD_NO_UNLOAD: continue
		if o & ORD_TRANSFER or Industry.accepts(self, l.stops[j], c) != -1:
			return true
	return false

## Cargo left at a stop for another vehicle. The carrier is paid 80 % of the fare for its leg.
func transfer_cargo(si: int, c: String, amount: int, from: Vector2i, day: int) -> int:
	var s: Dictionary = stops[si]
	var dist: int = absi(from.x - s.tile.x) + absi(from.y - s.tile.y)
	var days: float = float(abs_day() - day)
	var fac := clampf(1.6 - days / (dist * 0.5 + 16.0), 0.4, 1.0)
	var rate := 45 if c == "pass" else int(Industry.CARGO[c][1])
	if c == "pass": s.waiting += amount
	else: s.cargo[c] = int(s.cargo.get(c, 0)) + amount
	var income := int(amount * dist * rate * fac * 0.8 * fare_index())
	earn(income)
	return income

## Passengers have a destination (like cargo distribution in OpenTTD): when they board they choose one of
## the other stops of the line, more often the ones where more people live, and they get off only there.
## Returns rider groups [count, from tile, day, destination stop].
func board(l: Dictionary, from_si: int, count: int) -> Array:
	var day := abs_day()
	var from_tile: Vector2i = stops[from_si].tile
	if count <= 0: return []
	if not rule("destinations") or l.stops.size() <= 2: return [[count, from_tile, day, -1]]
	var dests: Array = []; var weights: Array = []; var vias: Array = []; var total := 0.0
	var owner := int(l.get("owner", 0))
	for sj in l.stops:
		var o: Dictionary = stops[sj]
		if sj == from_si or dests.has(sj) or not o.alive or o.get("waypoint", false) or o.get("buoy", false) or group_of(sj) == group_of(from_si): continue
		var wt := maxf(float(o.catchment), 40.0)
		dests.append(sj); weights.append(wt); vias.append(-1); total += wt
	# destinations one change away: stops of other lines of the same company that meet this line at a station
	for l2 in lines:
		if l2 == l or not l2.alive or int(l2.get("owner", 0)) != owner or l2.buses.is_empty(): continue
		var via := -1
		for sv in l.stops:
			if sv == from_si or group_of(sv) == group_of(from_si): continue
			for s2 in l2.stops:
				if s2 == sv or group_of(s2) == group_of(sv):
					via = sv; break
			if via >= 0: break
		if via < 0: continue
		for sd in l2.stops:
			var o2: Dictionary = stops[sd]
			if dests.has(sd) or l.stops.has(sd) or not o2.alive or o2.get("waypoint", false) or o2.get("buoy", false) or group_of(sd) == group_of(via) or group_of(sd) == group_of(from_si): continue
			var wt2 := maxf(float(o2.catchment), 40.0) * 0.5
			dests.append(sd); weights.append(wt2); vias.append(via); total += wt2
	if dests.is_empty(): return [[count, from_tile, day, -1]]
	var out: Array = []
	var left := count
	for i in dests.size():
		var n: int = left if i == dests.size() - 1 else mini(left, int(round(count * weights[i] / total)))
		if n > 0:
			out.append([n, from_tile, day, dests[i], vias[i]]); left -= n
	return out

## Passengers changing here for stop d wait in the station's transfer hall until a vehicle going there comes.
func board_transfers(l: Dictionary, si: int, room: int) -> Array:
	var out: Array = []
	if room <= 0: return out
	var root := group_of(si)
	for j in stops.size():
		if not stops[j].alive or group_of(j) != root or not stops[j].has("tagged"): continue
		var tg: Dictionary = stops[j].tagged
		for d in tg.keys():
			if room <= 0: break
			if not l.stops.has(int(d)): continue
			var n: int = mini(room, int(tg[d]))
			if n <= 0: continue
			out.append([n, stops[si].tile, abs_day(), int(d), -1])
			room -= n
			tg[d] = int(tg[d]) - n
			if int(tg[d]) <= 0: tg.erase(d)
	return out

func transfer_count(si: int) -> int:
	var n := 0
	for d in stops[si].get("tagged", {}): n += int(stops[si].tagged[d])
	return n

## Riders who have arrived get off and pay; those changing lines here pay for this leg and wait for
## the next one; the others stay on board. Returns [income, riders staying].
func alight(si: int, riders: Array, l: Dictionary) -> Array:
	var off: Array = []; var stay: Array = []
	var income := 0
	for r in riders:
		var d: int = int(r[3]) if r.size() > 3 else -1
		var via: int = int(r[4]) if r.size() > 4 else -1
		if d < 0 or d >= stops.size() or not stops[d].alive or d == si or group_of(d) == group_of(si):
			off.append(r)
		elif l.stops.has(d):
			stay.append(r)
		elif via >= 0 and via < stops.size() and (via == si or group_of(via) == group_of(si)):
			# change here: fare for the leg so far, then wait for a line that goes to d
			var s: Dictionary = stops[si]
			var from: Vector2i = r[1]
			var dist: int = absi(from.x - s.tile.x) + absi(from.y - s.tile.y)
			var days: float = float(abs_day() - int(r[2]))
			var fac := clampf(1.6 - days / (dist * 0.5 + 12.0), 0.35, 1.0)
			var inc := int(int(r[0]) * dist * 45 * fac * fare_index())
			earn(inc); income += inc
			delivered_total += int(r[0])
			if not s.has("tagged"): s["tagged"] = {}
			s.tagged[d] = mini(int(s.tagged.get(d, 0)) + int(r[0]), 400)
		elif via >= 0 and l.stops.has(via):
			stay.append(r)
		else:
			off.append(r)
	if not off.is_empty(): income += deliver(si, off)
	return [income, stay]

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
		income += int(r[0] * dist * 45 * fac * TownHall.subsidy_factor(self, "pass", from, si, -1))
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
	var income := int(int(load[1]) * dist * int(Industry.CARGO[load[0]][1]) * fac * fare_index() * TownHall.subsidy_factor(self, load[0], from, si, acc))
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
			towns[ti]["goods"] = float(towns[ti].get("goods", 0.0)) + float(load[1])
	delivered_cargo += int(load[1])
	earn(income)
	return income

func abs_day() -> int:
	return year * 365 + day_of_year

# ------------------------------------------------------------------ simulation

## Level crossing t is closed when a train holding it is close.
func crossing_closed(t: Vector2i) -> bool:
	var h = rail_res.get(t)
	if h == null: return false
	return (h as Node3D).position.distance_to(world.center(t.x, t.y)) < 260.0

var gate_nodes := {}            # crossing tile -> [arm nodes]
func _make_gates(k: Vector2i, parent: Node3D) -> void:
	var x0 := k.x * World.CH; var z0 := k.y * World.CH
	for z in range(z0, mini(z0 + World.CH, World.NZ)):
		for x in range(x0, mini(x0 + World.CH, World.NX)):
			var i := world.idx(x, z)
			if world.rail[i] == 0 or world.road[i] == 0: continue
			var rm := world.road[i]
			var along := Vector2(0, 1) if rm == (World.DIR_N | World.DIR_S) else Vector2(1, 0)
			var side := Vector2(-along.y, along.x)
			var arms: Array = []
			for sgn in [-1.0, 1.0]:
				var gp: Vector2 = Vector2(5, 5) + along * 3.2 * sgn + side * 3.4 * sgn
				var gx := x * World.TS + gp.x; var gz := z * World.TS + gp.y; var gh := world.height_at(gx, gz) + 0.16
				var pivot := Node3D.new()
				pivot.position = Vector3(gx, gh + 1.1, gz)
				pivot.rotation.y = atan2(side.y * sgn, -side.x * sgn)
				var arm := MeshInstance3D.new()
				var bm := BoxMesh.new(); bm.size = Vector3(5.6, 0.14, 0.14)
				arm.mesh = bm; arm.position = Vector3(2.8, 0, 0)
				arm.material_override = Mats.get_mat("gate_arm")
				pivot.add_child(arm)
				pivot.rotation.z = deg_to_rad(80.0)
				parent.add_child(pivot)
				arms.append(pivot)
			gate_nodes[Vector2i(x, z)] = arms

func _update_gates(dt: float) -> void:
	for t in gate_nodes.keys():
		var arms: Array = gate_nodes[t]
		if arms.is_empty() or not is_instance_valid(arms[0]):
			gate_nodes.erase(t); continue
		var target := 0.0 if crossing_closed(t) else deg_to_rad(80.0)
		for a in arms:
			a.rotation.z = move_toward(a.rotation.z, target, dt * 1.4)

var _sig_timer := 0.0
func _process(delta: float) -> void:
	step(delta * speed)
	if not headless and not gate_nodes.is_empty(): _update_gates(delta * maxf(speed, 1.0))
	_sig_timer -= delta
	if _sig_timer <= 0.0 and not headless and not signal_nodes.is_empty():
		_sig_timer = 0.3
		update_signal_lights()
	if not headless:
		_stream(delta)
	if not world.dirty_chunks.is_empty():
		refresh_chunks()

func step(dt: float) -> void:
	if dt <= 0.0 or editor or game_over:
		return
	day_timer += dt
	while day_timer >= 1.0:
		day_timer -= 1.0
		_new_day()
	var multi := companies.size() > 1
	road_grid.clear()
	for v in buses + cars:
		if v.layer == "road" or v.layer == "tram":
			var cell := Vector2i(int(floor(v.position.x / World.TS)), int(floor(v.position.z / World.TS)))
			if road_grid.has(cell): road_grid[cell].append(v)
			else: road_grid[cell] = [v]
	for bus in buses:
		if multi: act_as(owner_of(bus))
		bus.advance(dt)
	if multi: act_as(0)
	for car in cars:
		car.advance(dt)
	for tr in trains:
		if multi: act_as(owner_of(tr))
		tr.advance(dt)
	for pl in planes.duplicate():
		if multi: act_as(owner_of(pl))
		pl.advance(dt)
	if multi: act_as(0)

func _new_day() -> void:
	day_of_year += 1
	if day_of_year % 30 == 0:
		_new_month()
	if day_of_year == 90:
		for ci in maxi(1, companies.size()):
			act_as(ci)
			if tax_due > 0:
				charge(tax_due, "tax")
				message.emit("Zaplacena daň z příjmů %s." % fmt_money(tax_due))
				tax_due = 0
		act_as(0)
	Industry.produce(self)
	if day_of_year >= 365:
		for ci in maxi(1, companies.size()):
			act_as(ci)
			_new_year_accounts()
		act_as(0)
		day_of_year = 0
		year += 1
		no_expire = bool(rule("never_expire"))
		Rules.new_year(self)
		if not headless and int(rule("autosave")) >= 1:
			SaveGame.save(self, "automaticke-ulozeni.tzs")
		message.emit("Nový rok %d." % year)
	# passengers appear at stops
	for si in stops.size():
		var s: Dictionary = stops[si]
		if not s.alive:
			continue
		TownHall.station_day(self, s)
		if s.served_days < 60:
			if not s.has("group") or int(s.group) == si or not stops[int(s.group)].alive:
				s.waiting = mini(s.waiting + int(round(s.catchment * 0.03 * TownHall.supply_factor(s))), 600)
		if float(s.get("rating", 50.0)) < 40.0 and s.waiting > 20:
			s.waiting = int(s.waiting * 0.97)
		s.served_days += 1
		if s.has("tagged"):
			# people who wait too long for a connection give up
			for dk in s.tagged.keys():
				s.tagged[dk] = int(int(s.tagged[dk]) * 0.98)
				if int(s.tagged[dk]) <= 0: s.tagged.erase(dk)
		if s.has("label"):
			var txt := "%s\n%d čeká" % [s.name, s.waiting]
			for c in s.cargo:
				if int(s.cargo[c]) > 0: txt += "\n%s %d t" % [Industry.cargo_name(c), s.cargo[c]]
			s.label.text = txt
	TownHall.town_day(self)
	Fleet.day(self)
	# town growth
	for ti in towns.size():
		var t: Dictionary = towns[ti]
		t.grow_timer += 1.0
		if int(t.get("merged", -1)) >= 0: continue
		var interval: float = float(t.get("interval", 14.0 if t.served < 20 else 4.0))
		if t.grow_timer >= interval:
			t.grow_timer = 0.0
			_grow_town(ti)
			for si in stops.size():
				if stops[si].alive and town_of(stops[si].tile) == ti:
					_update_acceptance(si)

func _new_month() -> void:
	for ci in maxi(1, companies.size()):
		act_as(ci)
		_company_month()
	act_as(0)
	for ci in range(1, companies.size()):
		act_as(ci)
		Rival.month(self, ci)
	act_as(0)
	check_goals()
	Rules.month(self)
	if not headless and (int(rule("autosave")) == 3 or (int(rule("autosave")) == 2 and (day_of_year / 30) % 3 == 0)):
		SaveGame.save(self, "automaticke-ulozeni.tzs")
	for n in pending_news: message.emit(n)
	pending_news.clear()
	TownHall.town_month(self)
	Towns.month(self)
	TownHall.subsidy_month(self)
	for t in towns:
		t.served = int(t.served * 0.5)
	update_town_labels()

## Monthly costs of the acting company.
func _company_month() -> void:
	_record_history()
	var running := 0.0
	var nbus := 0
	for bus in buses:
		if bus is Car or not mine(bus): continue
		nbus += 1
		var age: int = year - int(bus.bought)
		running += bus.model.run / 12.0 * (1.0 + maxf(0.0, age - 6.0) * 0.07)
	charge(int(running * cost_index()), "running")
	# upkeep grows faster than the network: a big company is expensive to run
	var alive_stops := 0
	for st in stops:
		if st.alive and int(st.get("owner", 0)) == company: alive_stops += 1
	var ndep := 0
	for dp in depots:
		if int(dp.get("owner", 0)) == company and not dp.get("dead", false): ndep += 1
	var upkeep := (player_tiles * 70.0 * (1.0 + player_tiles / 600.0) + alive_stops * 900.0 + ndep * 3500.0 + nbus * nbus * 40.0) * cost_index()
	charge(int(upkeep), "maintenance")
	# insurance depends on the value of the fleet and on the stock market rating
	var fleet := 0.0
	for bus in buses:
		if bus is Car or not mine(bus): continue
		fleet += float(bus.model.price) * maxf(0.2, 1.0 - (year - int(bus.bought)) / 12.0)
	for tr in trains:
		if mine(tr): fleet += float(tr.price()) * maxf(0.2, 1.0 - (year - int(tr.bought)) / 25.0)
	for pl in planes:
		if not mine(pl): continue
		fleet += float(pl.model.price) * maxf(0.2, 1.0 - (year - int(pl.bought)) / 25.0)
		running += float(pl.model.run) / 12.0
		charge(int(float(pl.model.run) / 12.0 * cost_index()), "running")
		pl.months_since_maint += 1.0
	charge(int(fleet * 0.004 * insurance_factor() * cost_index()), "maintenance")
	if loan > 0:
		charge(int(loan * loan_rate() / 12.0), "other")
	# accidents happen by chance; old vehicles crash more often
	for bus in (buses.duplicate() if rule("road_crash") else []):
		if bus is Car or not mine(bus): continue
		if rng.randf() < 0.0006 * (1.0 + (year - int(bus.bought)) / 8.0):
			accident(bus, "Nákladní auto" if lines[bus.line_index].kind == "truck" else "Autobus", 4.0)
	for tr in (trains.duplicate() if rule("road_crash") else []):
		if mine(tr) and rng.randf() < 0.00025 * (1.0 + (year - int(tr.bought)) / 15.0):
			accident(tr, "Vlak", 12.0)
	rating = clampf(rating + (0.6 if income_month * fare_index() > running + upkeep else -0.3), 5.0, 100.0)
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
