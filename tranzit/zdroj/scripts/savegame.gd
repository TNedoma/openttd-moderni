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
		"loss_carry": g.loss_carry, "assets": g.assets, "tax_due": g.tax_due, "rng": g.rng.state,
		"heights": w.heights, "road": w.road, "rail": w.rail, "towns": [], "buildings": [], "stops": [], "depots": [], "industries": [], "lines": []}
	for t in g.towns:
		d.towns.append({"name": t.name, "center": t.center, "served": t.served, "target": t.get("target", 0)})
	for b in w.buildings:
		if b.kind != "":
			d.buildings.append([b.kind, b.floors, b.variant, b.tile, b.town, b.dir])
	for s in g.stops:
		d.stops.append({"tile": s.tile, "waiting": s.waiting, "name": s.name, "alive": s.alive, "cargo": s.cargo, "served_days": s.served_days})
	for dp in g.depots:
		d.depots.append([dp.tile, dp.entrance, dp.get("face", 0)])
	for ind in g.industries:
		d.industries.append({"kind": ind.kind, "tile": ind.tile, "name": ind.name, "stock": ind.stock, "delivered": ind.delivered})
	for l in g.lines:
		var vs: Array = []
		for b in l.buses:
			vs.append({"model": b.model.name, "bought": b.bought, "profit": b.profit_year, "target": b.target, "tile": b.tile, "riders": b.riders, "load": b.load})
		d.lines.append({"name": l.name, "colour": l.colour, "stops": l.stops, "kind": l.kind, "alive": l.alive, "buses": vs})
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
	w.heights = d.heights; w.road = d.road; w.rail = d.rail
	g.year = d.year; g.day_of_year = d.day; g.money = d.money; g.start_year = d.start_year; g.player_tiles = d.player_tiles
	g.delivered_total = d.delivered_total; g.delivered_cargo = d.delivered_cargo
	g.ledger = d.ledger; g.ledger_last = d.ledger_last; g.loss_carry = d.loss_carry; g.assets = d.assets; g.tax_due = d.tax_due
	g.rng.state = d.rng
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
		g.stops.append({"tile": s.tile, "waiting": s.waiting, "name": s.name, "node": null, "accepts": false, "served_days": s.served_days, "alive": s.alive, "cargo": s.cargo, "inds": [], "catchment": 0})
		if s.alive:
			w.stop[w.idx(s.tile.x, s.tile.y)] = si
			if not g.headless: g._make_stop_node(si)
			g._update_acceptance(si)
	for dp in d.depots:
		var di := g.depots.size()
		w.depot[w.idx(dp[0].x, dp[0].y)] = di
		g.depots.append({"tile": dp[0], "entrance": dp[1], "face": dp[2], "node": null})
		if not g.headless: g._make_depot_node(di)
	for l in d.lines:
		var li := g.lines.size()
		g.lines.append({"name": l.name, "colour": l.colour, "stops": l.stops, "buses": [], "alive": l.alive, "kind": l.kind})
		for v in l.buses:
			var model := {}
			for m in Game.BUS_MODELS:
				if m.name == v.model: model = m
			if model.is_empty(): continue
			var bus := Bus.new()
			bus.target = v.target; bus.riders = v.riders; bus.load = v.load
			bus.setup(g, li, model, v.tile, l.colour)
			bus.bought = v.bought; bus.profit_year = v.profit
			g.veh_root.add_child(bus)
			g.buses.append(bus); g.lines[li].buses.append(bus)
	w.dirty_chunks.clear()
	if not g.headless:
		g._build_lod()
		if g.traffic: g.spawn_traffic()
