class_name Blueprint
extends RefCounted
## Copy and paste of constructions: roads (with their type), rails (with catenary), tram tracks and signals.
## A blueprint is {w, h, runs: [[layer, a, b, extra]], signals: [[tile, type, mask]]} with tiles relative to its corner.

const LAYERS := ["road", "rail", "tram"]

static func _mask(w: World, layer: String, t: Vector2i) -> int:
	var i := w.idx(t.x, t.y)
	return w.road[i] if layer == "road" else (w.rail[i] if layer == "rail" else w.tram[i])

static func copy(g: Game, a: Vector2i, b: Vector2i) -> Dictionary:
	var w := g.world
	var lo := Vector2i(mini(a.x, b.x), mini(a.y, b.y)); var hi := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	var bp := {"w": hi.x - lo.x + 1, "h": hi.y - lo.y + 1, "runs": [], "signals": []}
	var inside := func(t: Vector2i) -> bool: return t.x >= lo.x and t.y >= lo.y and t.x <= hi.x and t.y <= hi.y
	for layer in LAYERS:
		for k in [1, 2, 4, 5]:          # east, south, north-east, south-east: every connection once
			var d: Vector2i = World.DIRS8[k]
			for z in range(lo.y, hi.y + 1):
				for x in range(lo.x, hi.x + 1):
					var t := Vector2i(x, z)
					if w.jumps.has(t) or _mask(w, layer, t) & World.BITS8[k] == 0 or not inside.call(t + d): continue
					var p := t - d
					if inside.call(p) and not w.jumps.has(p) and _mask(w, layer, p) & World.BITS8[k] != 0: continue   # not the start of the run
					var e := t
					while inside.call(e + d) and not w.jumps.has(e) and _mask(w, layer, e) & World.BITS8[k] != 0: e += d
					var extra := 0
					if layer == "road": extra = w.road_type[w.idx(t.x, t.y)]
					elif layer == "rail": extra = 1 if w.rail_el[w.idx(t.x, t.y)] != 0 else 0
					bp.runs.append([layer, t - lo, e - lo, extra])
	for t in w.signals:
		if inside.call(t): bp.signals.append([t - lo, int(w.signals[t][0]), int(w.signals[t][1])])
	return bp

static func is_empty(bp: Dictionary) -> bool:
	return bp.is_empty() or bp.runs.is_empty()

## Turn the blueprint a quarter clockwise.
static func rotated(bp: Dictionary) -> Dictionary:
	var h: int = bp.h
	var rot := func(p: Vector2i) -> Vector2i: return Vector2i(h - 1 - p.y, p.x)
	var out := {"w": bp.h, "h": bp.w, "runs": [], "signals": []}
	for r in bp.runs: out.runs.append([r[0], rot.call(r[1]), rot.call(r[2]), r[3]])
	for s in bp.signals:
		var m := 0
		for k in 8:
			if int(s[2]) & World.BITS8[k]:
				var d: Vector2i = World.DIRS8[k]
				m |= World.BITS8[World.DIRS8.find(Vector2i(-d.y, d.x))]
		out.signals.append([rot.call(s[0]), s[1], m])
	return out

static func cost(g: Game, bp: Dictionary) -> int:
	var c := 0.0
	for r in bp.runs:
		var n: int = maxi(absi(r[2].x - r[1].x), absi(r[2].y - r[1].y)) + 1
		match r[0]:
			"road": c += n * float(World.ROAD_TYPES[r[3]].cost)
			"rail": c += n * (Game.RAIL_COST + (Game.ELECTRIFY_COST if r[3] == 1 else 0))
			"tram": c += n * Game.TRAM_COST
	c += bp.signals.size() * Game.SIGNAL_COST
	return int(c * g.cost_index())

## Build the blueprint with its corner at origin. Returns how many runs were built.
static func paste(g: Game, bp: Dictionary, origin: Vector2i) -> int:
	var built := 0
	var failed := 0
	for r in bp.runs:
		var a: Vector2i = origin + r[1]; var b: Vector2i = origin + r[2]
		var ok := false
		match r[0]:
			"road": ok = g.build_road(a, b, int(r[3]) if g.year >= int(World.ROAD_TYPES[r[3]].from) else 0)
			"rail":
				ok = g.build_rail(a, b)
				if ok and r[3] == 1: g.electrify(a, b, true)
			"tram": ok = g.build_tram(a, b)
		if ok: built += 1
		else: failed += 1
	var sig := 0
	for s in bp.signals:
		var t: Vector2i = origin + s[0]
		if g.world.signals.has(t) or not g.world.inside(t.x, t.y) or g.world.rail[g.world.idx(t.x, t.y)] == 0: continue
		if g.build_signal(t, int(s[1]), -1, true):
			var ax := g.world.straight_axis(t)
			var both: int = World.BITS8[ax[0]] | World.BITS8[ax[1]]
			if int(s[2]) & both == int(s[2]) and int(s[2]) != 0:
				g.world.signals[t] = [int(s[1]), int(s[2])]
				g._make_signal_node(t)
			sig += 1
	g.message.emit("Vloženo: %d úseků, %d návěstidel%s." % [built, sig, (", %d úseků se nevešlo" % failed) if failed > 0 else ""])
	return built

## ---------------------------------------------------------------- saved sections
const DIR := "user://sekce"

static func _file(name: String) -> String:
	return "%s/%s.json" % [DIR, name.validate_filename().strip_edges()]

static func saved() -> Array:
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null: return out
	for f in d.get_files():
		if f.ends_with(".json"): out.append(f.trim_suffix(".json"))
	out.sort()
	return out

static func save(bp: Dictionary, name: String) -> bool:
	if is_empty(bp) or name.strip_edges() == "": return false
	DirAccess.make_dir_recursive_absolute(DIR)
	var runs: Array = []
	for r in bp.runs: runs.append([r[0], r[1].x, r[1].y, r[2].x, r[2].y, r[3]])
	var sigs: Array = []
	for s in bp.signals: sigs.append([s[0].x, s[0].y, s[1], s[2]])
	var f := FileAccess.open(_file(name), FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify({"w": bp.w, "h": bp.h, "runs": runs, "signals": sigs}))
	return true

static func load_saved(name: String) -> Dictionary:
	if not FileAccess.file_exists(_file(name)): return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(_file(name)))
	if not (d is Dictionary) or not d.has("runs"): return {}
	var bp := {"w": int(d.w), "h": int(d.h), "runs": [], "signals": []}
	for r in d.runs: bp.runs.append([str(r[0]), Vector2i(int(r[1]), int(r[2])), Vector2i(int(r[3]), int(r[4])), int(r[5])])
	for s in d.get("signals", []): bp.signals.append([Vector2i(int(s[0]), int(s[1])), int(s[2]), int(s[3])])
	return bp

static func delete_saved(name: String) -> void:
	if FileAccess.file_exists(_file(name)): DirAccess.remove_absolute(_file(name))
