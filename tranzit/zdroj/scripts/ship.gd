class_name Ship
extends Bus
## A ship: sails from dock to dock over water tiles; buoys are passed without stopping.

func _ready() -> void:
	layer = "water"

func _freight() -> bool:
	return bool(model.get("freight", false))

## The water tile where the ship moors for stop s.
func berth(s: Dictionary) -> Vector2i:
	return s.get("berth", s.tile)

func _at_stop(s: Dictionary) -> bool:
	return tile == berth(s)

func _plan() -> void:
	var l := line()
	if l.stops.is_empty():
		return
	target = target % l.stops.size()
	for i in l.stops.size():
		if not Fleet.skip_stop(game, l, target, load_fraction()): break
		target = (target + 1) % l.stops.size()
	var goal: Vector2i = berth(game.stops[l.stops[target]])
	if goal == tile:
		_arrive(); return
	var p := game.world.find_water_path(tile, {goal: true})
	if p.is_empty():
		if not lost:
			lost = true
			game.message.emit("Loď linky %s nenašla cestu po vodě k %s." % [l.name, game.stops[l.stops[target]].name])
		retry = 3.0
		pts = PackedVector3Array()
		return
	lost = false
	path_tiles = p
	pts = _lane_points(p)
	seg = 0; seg_pos = 0.0

## Smooth course through the tile centres, at the water level of each tile.
func _lane_points(p: Array) -> PackedVector3Array:
	var w := game.world
	var raw: Array = []
	for i in p.size():
		var t: Vector2i = p[i]
		var c := Vector3((t.x + 0.5) * World.TS, 0, (t.y + 0.5) * World.TS)
		if i > 0 and w.jumps.has(t) and maxi(absi(t.x - p[i - 1].x), absi(t.y - p[i - 1].y)) > 1:
			# over an aqueduct: the water deck of the bridge
			var li: int = int(w.jumps[t][2])
			var prev: Vector3 = raw[raw.size() - 1]
			var d := (c - Vector3(prev.x, 0, prev.z)).normalized()
			raw[raw.size() - 1] = Vector3(prev.x, w.link_edge_y(li, p[i - 1]) + 0.2, prev.z) + d * World.TS * 0.5
			raw.append(c - d * World.TS * 0.5 + Vector3(0, w.link_edge_y(li, t) + 0.2, 0))
		c.y = w.water_y(t)
		raw.append(c)
	var out := PackedVector3Array()
	pt_lim = PackedFloat32Array()
	for i in raw.size():
		var a: Vector3 = raw[i]
		out.append(a)
		pt_lim.append(999.0)
		if i + 1 < raw.size():
			var b: Vector3 = raw[i + 1]
			var m := (a + b) * 0.5
			out.append(m); pt_lim.append(999.0)
	# round off the corners
	for pass_i in 2:
		var src := out.duplicate()
		for i in range(1, out.size() - 1):
			var v: Vector3 = (src[i - 1] + src[i] * 2.0 + src[i + 1]) * 0.25
			out[i] = Vector3(v.x, src[i].y, v.z)
	return out

func _arrive() -> void:
	var l := line()
	if l.stops.is_empty(): return
	game.gather_station(l.stops[target % l.stops.size()])
	var s: Dictionary = game.stops[l.stops[target % l.stops.size()]]
	if s.get("buoy", false) and tile == s.tile:
		target = (target + 1) % l.stops.size()
		pts = PackedVector3Array(); path_tiles = [tile]
		_plan()
		return
	super._arrive()
