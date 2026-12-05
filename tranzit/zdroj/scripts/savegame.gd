class_name SaveGame
extends RefCounted
## Saving and loading a game (user://save/*.tzs).

const DIR := "user://save"
const VERSION := 1

static func list() -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(DIR):
		return out
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".tzs"):
			out.append([FileAccess.get_modified_time(DIR + "/" + f), f])
	out.sort_custom(func(a, b): return a[0] > b[0])
	return out

static func save(g: Game, fname: String) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var w := g.world
	var d := {"v": VERSION, "opts": g.opts, "nx": World.NX, "nz": World.NZ, "climate": World.climate,
		"year": g.year, "day": g.day_of_year, "money": g.money, "start_year": g.start_year, "player_tiles": g.player_tiles,
		"delivered_total": g.delivered_total, "delivered_cargo": g.delivered_cargo, "ledger": g.ledger, "ledger_last": g.ledger_last,
		"loss_carry": g.loss_carry, "assets": g.assets, "tax_due": g.tax_due, "rng": g.rng.state, "rating": g.rating, "loan": g.loan, "accidents": g.accidents,
		"heights": w.heights, "road": w.road, "rail": w.rail, "signals": w.signals, "tree_ovr": w.tree_ovr, "owned": w.owned, "objects": w.objects, "signs": g.signs, "links": w.links, "tram": w.tram, "road_type": w.road_type, "rail_el": w.rail_el, "oneway": w.oneway, "towns": [], "buildings": [], "stops": [], "depots": [], "industries": [], "lines": []}
	for t in g.towns:
		d.towns.append({"name": t.name, "center": t.center, "served": t.served, "target": t.get("target", 0)})
	for b in w.buildings:
		if b.kind != "":
			d.buildings.append([b.kind, b.floors, b.variant, b.tile, b.town, b.dir])
	for s in g.stops:
		d.stops.append({"tile": s.tile, "waiting": s.waiting, "name": s.name, "alive": s.alive, "cargo": s.cargo, "served_days": s.served_days, "rail": s.get("rail", false), "tiles": s.get("tiles", []), "skind": s.get("skind", "both"), "bay": s.get("bay", false), "waypoint": s.get("waypoint", false)})
	for dp in g.depots:
		d.depots.append([dp.tile, dp.entrance, dp.get("face", 0), dp.get("rail", false)])
	for ind in g.industries:
		d.industries.append({"kind": ind.kind, "tile": ind.tile, "name": ind.name, "stock": ind.stock, "delivered": ind.delivered})
	for l in g.lines:
		var vs: Array = []
		for b in l.buses:
			if b is Train:
				vs.append({"train": true, "loco": b.loco.name, "nl": b.n_locos, "wagon": b.wagon.name, "wagons": b.wagons, "bought": b.bought, "profit": b.profit_year, "target": b.target, "tile": b.tile, "fuel": b.fuel})
				continue
			vs.append({"fuel": b.fuel, "model": b.model.name, "bought": b.bought, "profit": b.profit_year, "target": b.target, "tile": b.tile, "riders": b.riders, "load": b.load})
		d.lines.append({"name": l.name, "colour": l.colour, "stops": l.stops, "kind": l.kind, "alive": l.alive, "buses": vs, "orders": l.get("orders", [])})
	var f := FileAccess.open_compressed(DIR + "/" + fname, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	f.store_var(d)
	f.close()
	return true

static func read(fname: String) -> Dictionary:
	var f := FileAccess.open_compressed(DIR + "/" + fname, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var d = f.get_var()
	f.close()
	if typeof(d) != TYPE_DICTIONARY or int(d.get("v", 0)) != VERSION:
		return {}
	return d

## Rebuild a game from saved data. The Game node must already be in the tree.
static func restore(g: Game, d: Dictionary) -> void:
	g.opts = d.opts
	var o: Dictionary = d.opts.duplicate()
	o["nx"] = d.nx; o["nz"] = d.nz; o["climate"] = d.climate; o["skip_terrain"] = true
	g.world = World.new(int(o.get("seed", 1)), o)
	var w := g.world
	w.preset_towns = []
	w.heights = d.heights; w.road = d.road; w.rail = d.rail; w.signals = d.get("signals", {})
	if d.has("tree_ovr"): w.tree_ovr = d.tree_ovr
	w.owned = d.get("owned", {}); w.objects = d.get("objects", {}); g.signs = d.get("signs", {})
	w.links = d.get("links", []); w.reindex_links()
	if d.has("tram"): w.tram = d.tram
	if d.has("road_type"): w.road_type = d.road_type
	w.oneway = d.get("oneway", {})
	if d.has("rail_el"): w.rail_el = d.rail_el
	else:
		# games from before electrification: all existing track counts as electrified
		for i in w.rail.size():
			if w.rail[i] != 0: w.rail_el[i] = 1
	g.year = d.year; g.day_of_year = d.day; g.money = d.money; g.start_year = d.start_year; g.player_tiles = d.player_tiles
	g.delivered_total = d.delivered_total; g.delivered_cargo = d.delivered_cargo
	g.ledger = d.ledger; g.ledger_last = d.ledger_last; g.loss_carry = d.loss_carry; g.assets = d.assets; g.tax_due = d.tax_due
	g.rng.state = d.rng
	g.rating = d.get("rating", 60.0); g.loan = d.get("loan", 0); g.accidents = d.get("accidents", 0)
	g.add_child(g.bld_root); g.add_child(g.veh_root); g.add_child(g.obj_root)
	g._make_water()
	for t in d.towns:
		g.towns.append({"name": t.name, "center": t.center, "pop": 0, "served": t.served, "grow_timer": 0.0, "buildings": [], "target": t.target})
	for b in d.buildings:
		var bd := {"kind": b[0], "floors": b[1], "variant": b[2], "tile": b[3], "town": b[4], "dir": b[5], "pop": g._pop_of(b[0], b[1]), "node": null}
		var bi := w.buildings.size()
		w.buildings.append(bd)
		w.building[w.idx(bd.tile.x, bd.tile.y)] = bi
		g.towns[bd.town].pop += bd.pop
		g.towns[bd.town].buildings.append(bi)
		if not g.headless: g._make_building_node(bi)
	for ind in d.industries:
		var ii := g.industries.size()
		var nd := {"kind": ind.kind, "tile": ind.tile, "name": ind.name, "stock": ind.stock, "nstops": 0, "node": null, "delivered": ind.delivered, "produced": 0}
		g.industries.append(nd)
		for dz in 2:
			for dx in 2:
				w.industry[w.idx(nd.tile.x + dx, nd.tile.y + dz)] = ii
		if not g.headless:
			nd.node = Industry.make_node(g, nd); g.obj_root.add_child(nd.node)
	for s in d.stops:
		var si := g.stops.size()
		var sdict := {"tile": s.tile, "waiting": s.waiting, "name": s.name, "node": null, "accepts": false, "served_days": s.served_days, "alive": s.alive, "cargo": s.cargo, "inds": [], "catchment": 0, "skind": s.get("skind", "both"), "bay": s.get("bay", false), "waypoint": s.get("waypoint", false)}
		if s.get("rail", false):
			sdict["rail"] = true; sdict["tiles"] = s.tiles
		g.stops.append(sdict)
		if s.alive:
			for stt in sdict.get("tiles", [s.tile]):
				w.stop[w.idx(stt.x, stt.y)] = si
			if not g.headless: g._make_stop_node(si)
			g._update_acceptance(si)
	for dp in d.depots:
		var di := g.depots.size()
		var is_rail: bool = dp.size() > 3 and dp[3]
		if not is_rail: w.depot[w.idx(dp[0].x, dp[0].y)] = di
		g.depots.append({"tile": dp[0], "entrance": dp[1], "face": dp[2], "rail": is_rail, "node": null})
		if not g.headless: g._make_depot_node(di)
	for l in d.lines:
		var li := g.lines.size()
		g.lines.append({"name": l.name, "colour": l.colour, "stops": l.stops, "buses": [], "alive": l.alive, "kind": l.kind, "orders": l.get("orders", [])})
		for v in l.buses:
			if v.get("train", false):
				var lm := {}; var wm := {}
				for m in Train.LOCOS:
					if m.name == v.loco: lm = m
				for m in Train.WAGONS:
					if m.name == v.wagon: wm = m
				if lm.is_empty() or wm.is_empty(): continue
				var tr := Train.new()
				tr.setup(g, li, lm, int(v.nl), wm, v.wagons.size(), v.tile, l.colour)
				tr.wagons = v.wagons; tr.bought = v.bought; tr.profit_year = v.profit; tr.target = v.target; tr.fuel = v.fuel
				g.veh_root.add_child(tr)
				g.trains.append(tr); g.lines[li].buses.append(tr)
				continue
			var model := {}
			for m in Game.BUS_MODELS:
				if m.name == v.model: model = m
			if model.is_empty(): continue
			var bus := Bus.new()
			bus.target = v.target; bus.riders = v.riders; bus.load = v.load
			bus.setup(g, li, model, v.tile, l.colour)
			bus.bought = v.bought; bus.profit_year = v.profit; bus.fuel = v.get("fuel", bus.fuel)
			g.veh_root.add_child(bus)
			g.buses.append(bus); g.lines[li].buses.append(bus)
	w.dirty_chunks.clear()
	if not g.headless:
		for st in w.signals: g._make_signal_node(st)
		for ot in w.objects: g._make_object_node(ot)
		for ot in w.owned: g._make_object_node(ot)
		for sn in g.signs: g._make_sign_node(sn)
		for li in w.links.size(): g._make_link_node(li)
		g._build_lod()
		g.make_town_labels()
		if g.traffic: g.spawn_traffic()
