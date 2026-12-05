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
		"heights": w.heights, "road": w.road, "rail": w.rail, "signals": w.signals, "tree_ovr": w.tree_ovr, "owned": w.owned, "objects": w.objects, "signs": g.signs, "links": w.links, "subsidies": g.subsidies, "history": g.history, "news": g.news, "cheated": g.cheated, "goals": g.goals_done, "rules": g.rules, "debt_years": g.debt_years, "editor": [g.editor, g.editor_money, g.editor_rivals], "companies": g.companies, "tram": w.tram, "metro": w.metro, "road_type": w.road_type, "rail_el": w.rail_el, "oneway": w.oneway, "canal": w.canal, "towns": [], "buildings": [], "stops": [], "depots": [], "industries": [], "lines": []}
	for t in g.towns:
		var td := {"name": t.name, "center": t.center, "served": t.served, "target": t.get("target", 0)}
		for k in ["rating", "ad_days", "roadworks_days", "fund_days", "exclusive_days", "ban_days", "statue", "merged", "districts", "goods", "demand", "interval"]:
			if t.has(k): td[k] = t[k]
		d.towns.append(td)
	for b in w.buildings:
		if b.kind != "":
			d.buildings.append([b.kind, b.floors, b.variant, b.tile, b.town, b.dir, b.get("year", g.year), b.get("w", 0), b.get("h", 0), b.pop])
	for s in g.stops:
		d.stops.append({"tagged": s.get("tagged", {}), "group": s.get("group", -1), "station_name": s.get("station_name", ""), "owner": s.get("owner", 0), "metro": s.get("metro", false), "tile": s.tile, "waiting": s.waiting, "name": s.name, "alive": s.alive, "cargo": s.cargo, "served_days": s.served_days, "rail": s.get("rail", false), "tiles": s.get("tiles", []), "skind": s.get("skind", "both"), "bay": s.get("bay", false), "waypoint": s.get("waypoint", false), "dock": s.get("dock", false), "buoy": s.get("buoy", false), "berth": s.get("berth", s.tile), "airport": s.get("airport", false), "akind": s.get("akind", 0), "rot": s.get("rot", 0), "hangar": s.get("hangar", false), "h": s.get("h", 0.0), "rating": s.get("rating", 50.0), "last_speed": s.get("last_speed", 0.0), "last_year": s.get("last_year", 0)})
	for dp in g.depots:
		d.depots.append([dp.tile, dp.entrance, dp.get("face", 0), dp.get("rail", false), dp.get("ship", false), dp.get("dead", false), dp.get("owner", 0)])
	for ind in g.industries:
		d.industries.append({"rate": ind.get("rate", 1.0), "closed": ind.get("closed", false), "built": ind.get("built", g.start_year), "kind": ind.kind, "tile": ind.tile, "name": ind.name, "stock": ind.stock, "delivered": ind.delivered})
	for l in g.lines:
		var vs: Array = []
		for b in l.buses:
			if b is Aircraft:
				vs.append({"air": true, "model": b.model.name, "at": b.at_stop, "riders": b.riders, "mail": b.mail, "bought": b.bought, "profit": b.profit_year, "months": b.months_since_maint})
				continue
			if b is Train:
				vs.append({"train": true, "loco": b.loco.name, "nl": b.n_locos, "wagon": b.wagon.name, "wagons": b.wagons, "bought": b.bought, "profit": b.profit_year, "target": b.target, "tile": b.tile, "fuel": b.fuel})
				continue
			vs.append({"fuel": b.fuel, "model": b.model.name, "bought": b.bought, "profit": b.profit_year, "target": b.target, "tile": b.tile, "riders": b.riders, "load": b.load})
		d.lines.append({"name": l.name, "colour": l.colour, "stops": l.stops, "kind": l.kind, "alive": l.alive, "buses": vs, "orders": l.get("orders", []), "owner": l.get("owner", 0), "interval": l.get("interval", 0), "group": l.get("group", "")})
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
	g.subsidies = d.get("subsidies", [])
	g.companies = d.get("companies", []); g.company = 0; g.ensure_companies()
	g.goals_done = d.get("goals", {})
	g.rules = d.get("rules", {}); g.debt_years = int(d.get("debt_years", 0)); Game.no_expire = bool(g.rule("never_expire"))
	var ed: Array = d.get("editor", [false, 3000000, 0])
	g.editor = bool(ed[0]); g.editor_money = int(ed[1]); g.editor_rivals = int(ed[2])
	g.history = d.get("history", []); g.news = d.get("news", []); g.cheated = bool(d.get("cheated", false))
	if d.has("tram"): w.tram = d.tram
	if d.has("metro"): w.metro = d.metro
	if d.has("road_type"): w.road_type = d.road_type
	w.oneway = d.get("oneway", {})
	if d.has("canal"): w.canal = d.canal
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
		var tn := {"name": t.name, "center": t.center, "pop": 0, "served": t.served, "grow_timer": 0.0, "buildings": [], "target": t.target}
		for k in ["rating", "ad_days", "roadworks_days", "fund_days", "exclusive_days", "ban_days", "statue", "merged", "districts", "goods", "demand", "interval"]:
			if t.has(k): tn[k] = t[k]
		g.towns.append(tn)
	for b in d.buildings:
		var bd := {"kind": b[0], "floors": b[1], "variant": b[2], "tile": b[3], "town": b[4], "dir": b[5], "pop": g._pop_of(b[0], b[1]), "node": null}
		if b.size() > 6: bd["year"] = b[6]
		if b.size() > 8 and int(b[7]) > 0:
			bd["w"] = b[7]; bd["h"] = b[8]; bd.pop = b[9]
		var bi := w.buildings.size()
		w.buildings.append(bd)
		for ft in Towns.footprint(bd): w.building[w.idx(ft.x, ft.y)] = bi
		g.towns[bd.town].pop += bd.pop
		g.towns[bd.town].buildings.append(bi)
		if not g.headless: g._make_building_node(bi)
	for ind in d.industries:
		var ii := g.industries.size()
		var nd := {"kind": ind.kind, "tile": ind.tile, "name": ind.name, "stock": ind.stock, "nstops": 0, "node": null, "delivered": ind.delivered, "produced": 0}
		if float(ind.get("rate", 1.0)) != 1.0: nd["rate"] = float(ind.rate)
		if ind.get("closed", false): nd["closed"] = true
		nd["built"] = int(ind.get("built", g.start_year))
		g.industries.append(nd)
		for dz in 2:
			for dx in 2:
				w.industry[w.idx(nd.tile.x + dx, nd.tile.y + dz)] = ii
		if not g.headless:
			nd.node = Industry.make_node(g, nd); g.obj_root.add_child(nd.node)
	for s in d.stops:
		var si := g.stops.size()
		var sdict := {"tile": s.tile, "waiting": s.waiting, "name": s.name, "node": null, "accepts": false, "served_days": s.served_days, "alive": s.alive, "cargo": s.cargo, "inds": [], "catchment": 0, "skind": s.get("skind", "both"), "bay": s.get("bay", false), "waypoint": s.get("waypoint", false), "dock": s.get("dock", false), "buoy": s.get("buoy", false), "berth": s.get("berth", s.tile), "airport": s.get("airport", false), "akind": s.get("akind", 0), "rot": s.get("rot", 0), "hangar": s.get("hangar", false), "rating": s.get("rating", 50.0), "last_speed": s.get("last_speed", 0.0), "last_year": s.get("last_year", 0)}
		if s.get("rail", false):
			sdict["rail"] = true; sdict["tiles"] = s.tiles
		if s.get("airport", false):
			sdict["tiles"] = s.tiles
			g._airport_geometry(sdict, float(s.h))
		if int(s.get("owner", 0)) != 0: sdict["owner"] = int(s.owner)
		if not s.get("tagged", {}).is_empty(): sdict["tagged"] = s.tagged
		if int(s.get("group", -1)) >= 0:
			sdict["group"] = int(s.group); sdict["station_name"] = str(s.get("station_name", ""))
		g.stops.append(sdict)
		if s.get("metro", false):
			sdict["metro"] = true; sdict["skind"] = "metro"
			if s.alive:
				w.mstop[s.tile] = si
				g._make_metro_node(si); g._update_acceptance(si)
		elif s.alive:
			for stt in sdict.get("tiles", [s.tile]):
				w.stop[w.idx(stt.x, stt.y)] = si
			if not g.headless:
				if sdict.airport: g._make_airport_node(si)
				elif sdict.dock or sdict.buoy: g._make_dock_node(si)
				else: g._make_stop_node(si)
			g._update_acceptance(si)
	for dp in d.depots:
		var di := g.depots.size()
		var is_rail: bool = dp.size() > 3 and dp[3]
		var is_ship: bool = dp.size() > 4 and dp[4]
		var dead: bool = dp.size() > 5 and dp[5]
		if not is_rail and not dead: w.depot[w.idx(dp[0].x, dp[0].y)] = di
		g.depots.append({"tile": dp[0], "entrance": dp[1], "face": dp[2], "rail": is_rail, "ship": is_ship, "dead": dead, "node": null, "owner": dp[6] if dp.size() > 6 else 0})
		if not g.headless and not dead: g._make_depot_node(di)
	for l in d.lines:
		var li := g.lines.size()
		g.lines.append({"name": l.name, "colour": l.colour, "stops": l.stops, "buses": [], "alive": l.alive, "kind": l.kind, "orders": l.get("orders", []), "owner": int(l.get("owner", 0)), "interval": l.get("interval", 0), "group": str(l.get("group", ""))})
		for v in l.buses:
			if v.get("air", false):
				var pm := {}
				for m in Game.PLANE_MODELS:
					if m.name == v.model: pm = m
				if pm.is_empty(): continue
				var pl := Aircraft.new()
				g.lines[li].buses.append(pl)
				pl.setup(g, li, pm, int(v.at), l.colour)
				pl.riders = v.riders; pl.mail = v.mail; pl.bought = v.bought; pl.profit_year = v.profit; pl.months_since_maint = v.months
				g.veh_root.add_child(pl); g.planes.append(pl)
				continue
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
			var bus: Bus = Ship.new() if model.get("kind", "") == "ship" else Bus.new()
			if model.get("kind", "") == "ship": bus.layer = "water"
			bus.target = v.target; bus.riders = v.riders; bus.load = v.load
			bus.setup(g, li, model, v.tile, l.colour)
			bus.bought = v.bought; bus.profit_year = v.profit; bus.fuel = v.get("fuel", bus.fuel)
			g.veh_root.add_child(bus)
			if bus.layer == "metro": g.style_metro(bus, l.colour)
			g.buses.append(bus); g.lines[li].buses.append(bus)
	w.dirty_chunks.clear()
	if not g.headless:
		g.refresh_metro()
		for st in w.signals: g._make_signal_node(st)
		for ot in w.objects: g._make_object_node(ot)
		for ot in w.owned: g._make_object_node(ot)
		for sn in g.signs: g._make_sign_node(sn)
		for li in w.links.size(): g._make_link_node(li)
		g._build_lod()
		g.make_town_labels()
		if g.traffic: g.spawn_traffic()
