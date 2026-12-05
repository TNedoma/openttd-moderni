class_name Industry
extends RefCounted
## Industries, cargo types and the accounting ledger.

const CARGO := {
	"grain": ["Obilí", 34], "livestock": ["Dobytek", 40], "wood": ["Dřevo", 30], "coal": ["Uhlí", 30], "ore": ["Železná ruda", 30],
	"oil": ["Ropa", 34], "fish": ["Ryby", 50], "steel": ["Ocel", 55], "goods": ["Zboží", 75], "food": ["Potraviny", 65], "mail": ["Pošta", 60],
}
## out: tonnes per day; inp: accepted cargo; make: [output cargo, ratio]; site: where it can stand
const TYPES := {
	"farm": {"name": "Farma", "out": {"grain": 12, "livestock": 7}, "inp": [], "site": "field", "w": 5},
	"forest": {"name": "Lesní závod", "out": {"wood": 14}, "inp": [], "site": "forest", "w": 4},
	"coal": {"name": "Uhelný důl", "out": {"coal": 24}, "inp": [], "site": "any", "w": 3},
	"ore": {"name": "Rudný důl", "out": {"ore": 16}, "inp": [], "site": "hill", "w": 2},
	"oil": {"name": "Ropný vrt", "out": {"oil": 14}, "inp": [], "site": "any", "w": 2},
	"fish": {"name": "Rybářský přístav", "out": {"fish": 9}, "inp": [], "site": "coast", "w": 2},
	"power": {"name": "Elektrárna", "out": {}, "inp": ["coal"], "site": "town", "w": 2},
	"sawmill": {"name": "Pila", "out": {}, "inp": ["wood"], "make": ["goods", 0.5], "site": "town", "w": 2},
	"steel": {"name": "Ocelárna", "out": {}, "inp": ["ore", "coal"], "make": ["steel", 0.5], "site": "town", "w": 2},
	"factory": {"name": "Továrna", "out": {}, "inp": ["steel"], "make": ["goods", 1.0], "site": "town", "w": 2},
	"refinery": {"name": "Rafinerie", "out": {}, "inp": ["oil"], "make": ["goods", 0.45], "site": "town", "w": 2},
	"food": {"name": "Potravinárna", "out": {}, "inp": ["grain", "livestock", "fish"], "make": ["food", 0.8], "site": "town", "w": 3},
}

static func cargo_name(c: String) -> String:
	return "Cestující" if c == "pass" else CARGO[c][0]

static func _site_ok(g: Game, kind: String, x: int, z: int) -> bool:
	var w := g.world
	for dz in 2:
		for dx in 2:
			if not w.can_build_lot(x + dx, z + dz) or w.tile_max(x + dx, z + dz) - w.tile_min(x + dx, z + dz) > 3.0:
				return false
	var site: String = TYPES[kind].site
	match site:
		"field": return w.field_id(x, z) >= 0 or w.field_id(x + 2, z) >= 0 or w.field_id(x, z + 2) >= 0
		"forest": return w.forest_density(x, z) > 0.55
		"hill": return w.tile_h(x, z) > 14.0
		"coast":
			for d in [[3, 0], [-2, 0], [0, 3], [0, -2], [3, 3], [-2, -2]]:
				if w.inside(x + d[0], z + d[1]) and w.is_water(x + d[0], z + d[1]): return true
			return false
		"town":
			var ti := g.town_of(Vector2i(x, z))
			if ti < 0: return false
			var d2: float = (g.towns[ti].center - Vector2i(x, z)).length()
			return d2 > 5.0 + sqrt(float(g.towns[ti].pop)) / 2.2 and d2 < 16.0 + sqrt(float(g.towns[ti].pop)) / 2.0
	for t in g.towns:
		if (t.center - Vector2i(x, z)).length() < 9.0: return false
	return true

static func generate(g: Game) -> void:
	var total := maxi(8, int(World.NX * World.NZ / 2300.0))
	var kinds: Array = []
	for k in TYPES:
		for i in int(TYPES[k].w): kinds.append(k)
	var tries := 0
	var placed := 0
	# make sure at least one of each exists, then fill by weight
	var order: Array = TYPES.keys()
	while placed < total and tries < total * 400:
		tries += 1
		var kind: String = order[placed] if placed < order.size() else kinds[g.rng.randi() % kinds.size()]
		var x := g.rng.randi_range(4, World.NX - 6); var z := g.rng.randi_range(4, World.NZ - 6)
		if not _site_ok(g, kind, x, z):
			if placed < order.size() and tries % 3000 == 2999:
				order.remove_at(placed)       # this map has no place for it
			continue
		var close := false
		for ind in g.industries:
			if (ind.tile - Vector2i(x, z)).length() < 7.0: close = true
		if close: continue
		add(g, kind, Vector2i(x, z))
		placed += 1

static func add(g: Game, kind: String, t: Vector2i) -> int:
	var w := g.world
	var h := maxf(w.tile_h(t.x, t.y), World.SEA + 0.8)
	for cz in range(t.y, t.y + 3):
		for cx in range(t.x, t.x + 3):
			w.set_corner(cx, cz, h)
	var ii := g.industries.size()
	for dz in 2:
		for dx in 2:
			w.industry[w.idx(t.x + dx, t.y + dz)] = ii
	var ti := g.town_of(t)
	var ind := {"kind": kind, "tile": t, "name": "%s %s" % [TYPES[kind].name, g.towns[ti].name if ti >= 0 else ""], "stock": {}, "nstops": 0, "node": null, "delivered": 0, "produced": 0}
	g.industries.append(ind)
	if not g.headless:
		ind.node = make_node(g, ind)
		g.obj_root.add_child(ind.node)
	return ii

static func make_node(g: Game, ind: Dictionary) -> Node3D:
	var root := Node3D.new()
	var t: Vector2i = ind.tile
	root.position = Vector3((t.x + 1) * World.TS, g.world.corner(t.x, t.y), (t.y + 1) * World.TS)
	var b := MeshBuilder.new()
	var kind: String = ind.kind
	var pad: String = {"farm": "plain:0.45,0.36,0.22", "forest": "photo:drevo_hromada:8", "fish": "sidewalk", "coal": "photo:uhli_hromada:10", "power": "photo:prumysl_dvur:12", "steel": "photo:prumysl_dvur:12", "factory": "photo:prumysl_dvur:12", "refinery": "photo:prumysl_dvur:12", "sawmill": "photo:prumysl_dvur:12", "food": "photo:prumysl_dvur:12", "ore": "photo:skala:12", "oil": "photo:prumysl_dvur:12"}.get(kind, "gravel")
	b.box(pad, pad, -9.8, 9.8, -1.2, 0.1, -9.8, 9.8)
	match kind:
		"farm":
			b.box("facade:0.75,0.25,0.2:old", "", -8, 0, 0.1, 5, -7, 0, 3.0, 5.0, 0.1); b.gable_x("roof_dark", "plain:0.75,0.25,0.2", -8, 0, 5, -7, 0, 3.2)
			b.box("facade:0.9,0.88,0.8:old", "", 2, 8, 0.1, 3.5, 2, 8, 3.0, 3.4, 0.1); b.gable_x("roof_tile", "plain:0.9,0.88,0.8", 2, 8, 3.5, 2, 8, 2.4)
			b.tube("metal", Vector3(4.5, 0.1, -5), Vector3(4.5, 9, -5), 1.8, 1.8, 14); b.tube("metal", Vector3(4.5, 9, -5), Vector3(4.5, 10.5, -5), 1.8, 0.2, 14)
			b.tube("metal", Vector3(8, 0.1, -5), Vector3(8, 7, -5), 1.4, 1.4, 14); b.tube("metal", Vector3(8, 7, -5), Vector3(8, 8.2, -5), 1.4, 0.2, 14)
			for i in 5: b.tube("plain:0.8,0.7,0.3", Vector3(-7 + i * 1.6, 0.8, 5), Vector3(-7 + i * 1.6, 0.8, 6.3), 0.75)
		"forest":
			b.box("facade:0.45,0.32,0.2:old", "", -8, -1, 0.1, 4, -8, -3, 3.0, 3.9, 0.1); b.gable_x("roof_dark", "plain:0.45,0.32,0.2", -8, -1, 4, -8, -3, 2.2)
			for r in 3:
				for i in 6 - r: b.tube("plain:0.5,0.35,0.2", Vector3(-6, 0.5 + r * 0.8, 2 + i * 0.9 + r * 0.45), Vector3(6, 0.5 + r * 0.8, 2 + i * 0.9 + r * 0.45), 0.42, 0.42, 8)
		"coal", "ore":
			var cc := "plain:0.08,0.08,0.08" if kind == "coal" else "plain:0.5,0.25,0.15"
			b.box("facade:0.55,0.5,0.45:normal", "roof_flat", -8, 0, 0.1, 7, -8, -1, 3.0, 3.0, 0.1)
			for s in [-1.0, 1.0]:
				b.tube("metal", Vector3(3 + s * 2.2, 0.1, -6 ), Vector3(3 + s * 0.8, 14, -6), 0.2)
				b.tube("metal", Vector3(3 + s * 2.2, 0.1, -3), Vector3(3 + s * 0.8, 14, -3), 0.2)
			b.box("metal", "metal", 1.8, 4.2, 13.6, 14.6, -6.5, -2.5)
			b.tube("tyre", Vector3(3, 15.3, -5.2), Vector3(3, 15.3, -3.8), 1.3, 1.3, 14, )
			b.tube(cc, Vector3(-4, 0.1, 5), Vector3(-4, 4.5, 5), 4.5, 0.3, 14); b.tube(cc, Vector3(4, 0.1, 5.5), Vector3(4, 3.2, 5.5), 3.4, 0.3, 14)
		"oil":
			for px in [-5.0, 4.0]:
				b.box("plain:0.2,0.2,0.22", "", px - 1, px + 1, 0.1, 0.6, -5, 3)
				b.tube("metal", Vector3(px, 0.6, 0), Vector3(px, 5, 0), 0.25)
				b.box("paint:0.1,0.3,0.6", "paint:0.1,0.3,0.6", px - 0.25, px + 0.25, 4.8, 5.4, -4.5, 3.5)
				b.box("paint:0.8,0.2,0.1", "paint:0.8,0.2,0.1", px - 0.4, px + 0.4, 3.2, 5.6, -5.2, -4.4)
			b.tube("metal", Vector3(0, 0.1, 6.5), Vector3(0, 4, 6.5), 2.6, 2.6, 16)
		"fish":
			b.box("facade:0.85,0.85,0.8:old", "", -8, -1, 0.1, 4, -8, -2, 3.0, 3.9, 0.1); b.gable_x("roof_tile", "plain:0.85,0.85,0.8", -8, -1, 4, -8, -2, 2.4)
			for i in 4: b.box("plain:%s" % ["0.2,0.4,0.7", "0.8,0.3,0.2", "0.9,0.8,0.3", "0.3,0.6,0.4"][i], "", 1 + i * 2.0, 2.6 + i * 2.0, 0.1, 1.6, -7, -4.4)
			b.box("plain:0.45,0.33,0.2", "plain:0.45,0.33,0.2", -8, 8, 0.1, 0.5, 3, 9)
		"power":
			b.box("facade:0.7,0.7,0.72:normal", "roof_flat", -8, 1, 0.1, 9, -8, 0, 3.0, 3.0, 0.1)
			for cx in [-4.5, 4.5]:
				b.tube("plain:0.8,0.8,0.8", Vector3(cx * 0.9 + 1, 0.1, 5), Vector3(cx * 0.9 + 1, 7, 5), 3.6, 2.4, 18); b.tube("plain:0.8,0.8,0.8", Vector3(cx * 0.9 + 1, 7, 5), Vector3(cx * 0.9 + 1, 12, 5), 2.4, 2.9, 18)
			b.tube("plain:0.75,0.4,0.35", Vector3(5.5, 0.1, -5), Vector3(5.5, 22, -5), 1.0, 0.7, 12)
		_:
			var colr: String = {"sawmill": "0.6,0.45,0.3", "steel": "0.45,0.45,0.5", "factory": "0.75,0.6,0.5", "refinery": "0.7,0.72,0.75", "food": "0.9,0.85,0.7"}.get(kind, "0.7,0.7,0.7")
			b.box("facade:%s:normal" % colr, "roof_flat", -8.5, 2, 0.1, 8, -8.5, 1, 3.0, 3.0, 0.1)
			b.box("facade:%s:wide" % colr, "roof_flat", -8.5, 8.5, 0.1, 5, 2.5, 8.5, 3.0, 3.0, 0.1)
			b.tube("plain:0.7,0.35,0.3", Vector3(6, 0.1, -5), Vector3(6, 17, -5), 0.9, 0.6, 12)
			if kind == "refinery" or kind == "food":
				for i in 3: b.tube("metal", Vector3(4.5 + (i % 2) * 2.6, 0.1, -1.5 + i * 0.1 - (i / 2) * 2.5), Vector3(4.5 + (i % 2) * 2.6, 6, -1.5 - (i / 2) * 2.5), 1.2, 1.2, 12)
			if kind == "sawmill":
				for i in 5: b.tube("plain:0.5,0.35,0.2", Vector3(3.5, 0.5, -7.5 + i * 0.9), Vector3(8.5, 0.5, -7.5 + i * 0.9), 0.42, 0.42, 8)
	var mi := MeshInstance3D.new(); mi.mesh = b.commit()
	root.add_child(mi)
	var lbl := Label3D.new()
	lbl.text = ind.name; lbl.position = Vector3(0, 16, 0); lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 44; lbl.pixel_size = 0.02; lbl.outline_size = 12; lbl.no_depth_test = true
	lbl.modulate = Color(1, 0.92, 0.7)
	root.add_child(lbl)
	ind.label = lbl
	return root

## Industries whose 2x2 footprint is within r tiles of tile t.
static func near(g: Game, t: Vector2i, r: int) -> Array:
	var out: Array = []
	for i in g.industries.size():
		var it: Vector2i = g.industries[i].tile
		if t.x >= it.x - r and t.x <= it.x + 1 + r and t.y >= it.y - r and t.y <= it.y + 1 + r:
			out.append(i)
	return out

## Daily production into stops in range.
static func produce(g: Game) -> void:
	for ind in g.industries:
		ind.nstops = 0
		if int(ind.get("halt_days", 0)) > 0: ind["halt_days"] = int(ind.halt_days) - 1
	for s in g.stops:
		if s.alive:
			for i in s.inds: g.industries[i].nstops += 1
	for s in g.stops:
		if not s.alive: continue
		for i in s.inds:
			var ind: Dictionary = g.industries[i]
			if ind.get("closed", false) or int(ind.get("halt_days", 0)) > 0: continue
			var outs: Dictionary = TYPES[ind.kind].out.duplicate()
			var rate := float(ind.get("rate", 1.0))
			if rate != 1.0:
				for c0 in outs: outs[c0] = float(outs[c0]) * rate
			for c in ind.stock:          # processed goods waiting to leave
				outs[c] = outs.get(c, 0) + ind.stock[c]
			for c in outs:
				var amt := int(ceil(float(outs[c]) / ind.nstops * TownHall.supply_factor(s)))
				s.cargo[c] = mini(int(s.cargo.get(c, 0)) + amt, 500)
	for ind in g.industries:
		if ind.nstops > 0:
			ind.stock.clear()
	# towns post letters and parcels
	for s in g.stops:
		if s.alive and int(s.catchment) >= 40 and int(s.served_days) < 60:
			s.cargo["mail"] = mini(int(s.cargo.get("mail", 0)) + maxi(1, int(s.catchment) / 250), 200)

## Does stop si accept cargo c? Returns the industry index, -2 for a town, -1 for no.
static func accepts(g: Game, si: int, c: String) -> int:
	var s: Dictionary = g.stops[si]
	for i in s.inds:
		if c in TYPES[g.industries[i].kind].inp:
			return i
	if (c == "goods" or c == "food") and int(s.catchment) >= 60:
		return -2
	if c == "mail" and int(s.catchment) >= 40:
		return -2
	return -1
