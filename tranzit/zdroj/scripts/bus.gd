class_name Bus
extends Node3D
## A bus following a line of stops over the road network.

const LANE := 1.7

var game: Game
var line_index := 0
var model: Dictionary
var tile := Vector2i.ZERO
var prev_tile := Vector2i(-999, -999)
var path_tiles: Array = []
var pts: PackedVector3Array = PackedVector3Array()
var seg := 0
var seg_pos := 0.0
var target := 0                 # index in line stops
var riders: Array = []          # [count, from_tile, day]
var load: Array = []            # truck: [cargo, amount, from_tile, day]
var bought := 0
var fuel := 0.0
var need_fuel := false
var to_depot := false
var depot_goal := Vector2i(-1, -1)
var stranded := 0.0
var dwell := 0.0
var retry := 0.0
var lost := false
var stopped := false
var rel := 0.95
var since_service := 0.0
var broken := 0.0
var profit_last := 0
var loading := false          # waiting at a stop for a full load
var profit_year := 0
var mesh_node: MeshInstance3D
var layer := "road"            # road or tram
var pt_lim := PackedFloat32Array()
var look_state := 2
var heading := Vector3.ZERO      # unit direction of travel
var half_len := 2.2
var blocked_time := 0.0

## Traffic: do not drive into the vehicle ahead in the same lane, and give way at junctions.
## A vehicle stuck for a long time squeezes past, so the streets never lock up for good.
func _blocked_ahead(dt: float) -> bool:
	if heading == Vector3.ZERO: return false
	var grid: Dictionary = game.road_grid
	var here := Vector2i(int(floor(position.x / World.TS)), int(floor(position.z / World.TS)))
	var ahead_p := position + heading * (half_len + 6.0)
	var ahead := Vector2i(int(floor(ahead_p.x / World.TS)), int(floor(ahead_p.z / World.TS)))
	for cell in ([here] if ahead == here else [here, ahead]):
		if not grid.has(cell): continue
		for o in grid[cell]:
			if o == self: continue
			var d: Vector3 = o.position - position
			var fwd := d.x * heading.x + d.z * heading.z
			if fwd <= 0.0: continue
			var lat := absf(d.x * heading.z - d.z * heading.x)
			var same: float = o.heading.x * heading.x + o.heading.z * heading.z
			var hit := false
			if same > 0.3 or o.heading == Vector3.ZERO:
				hit = lat < 1.5 and fwd < half_len + o.half_len + 2.5
			elif same > -0.5:
				# crossing traffic: the older vehicle goes first
				hit = lat < 3.0 and fwd < half_len + 4.5 and o.get_instance_id() < get_instance_id()
			if hit:
				blocked_time += dt
				if blocked_time > 10.0:
					if blocked_time > 14.0: blocked_time = 0.0
					return false
				return true
	blocked_time = maxf(0.0, blocked_time - dt * 2.0)
	return false

## Carts, trucks and barges show whether they carry anything.
func _update_look() -> void:
	if mesh_node == null or not model.has("mesh") or load.is_empty() and look_state == 0: return
	if not (_freight() or bool(model.get("freight", false))): return
	var frac := load_fraction()
	var st := 0 if frac < 0.05 else (1 if frac < 0.7 else 2)
	if st == look_state: return
	look_state = st
	mesh_node.mesh = Vehicles.mesh(Vehicles.load_variant(str(model.mesh), frac), line().colour)

func setup(g: Game, li: int, m: Dictionary, start: Vector2i, colour: String) -> void:
	game = g; line_index = li; model = m; tile = start
	if str(m.get("kind", "")) == "tram": layer = "tram"
	if str(m.get("kind", "")) == "metro": layer = "metro"
	mesh_node = MeshInstance3D.new()
	mesh_node.mesh = Vehicles.mesh(m.mesh, colour)
	mesh_node.scale = Vector3.ONE * float(m.get("scale", 1.0))
	bought = g.year
	half_len = Vehicles.length(str(m.mesh)) * float(m.get("scale", 1.0)) * 0.5
	fuel = float(m.get("fuel", [0, 0])[0])
	add_child(mesh_node)
	position = game.world.center(start.x, start.y)
	_plan()

func _freight() -> bool:
	return line().get("kind", "bus") == "truck"

func _at_stop(s: Dictionary) -> bool:
	return s.tile == tile

func load_count() -> int:
	var n := 0
	for r in riders:
		n += r[0]
	return n

func line() -> Dictionary:
	return game.lines[line_index]

func uses_tile(t: Vector2i) -> bool:
	return path_tiles.has(t) or tile == t

func load_fraction() -> float:
	var n := load_count()
	if not load.is_empty(): n = int(load[1])
	return clampf(float(n) / maxf(float(model.cap), 1.0), 0.0, 1.0)

func _refuel(mult: float) -> void:
	var tank: float = float(model.get("fuel", [0, 0])[0])
	game.charge(int((tank - fuel) * 38.0 * mult * game.cost_index()), "running")
	fuel = tank; need_fuel = false
	if mult <= 1.0 and not (self is Car): Fleet.service(game, self)

func _plan() -> void:
	var l := line()
	if l.stops.is_empty():
		return
	target = target % l.stops.size()
	for i in l.stops.size():
		if not Fleet.skip_stop(game, l, target, load_fraction()): break
		target = (target + 1) % l.stops.size()
	var goal: Vector2i = game.stops[l.stops[target]].tile
	if to_depot and layer == "metro":
		# metro trains are serviced in the tunnels behind the terminus
		Fleet.service(game, self); to_depot = false; need_fuel = false
	if to_depot:
		# nearest road depot that can be reached
		var bestp: Array = []
		for dp in game.depots:
			if dp.get("rail", false): continue
			var pp := game.world.find_path(tile, dp.entrance, layer)
			if not pp.is_empty() and (bestp.is_empty() or pp.size() < bestp.size()):
				bestp = pp
		if bestp.is_empty():
			to_depot = false
		elif bestp.size() == 1:
			_refuel(1.0); to_depot = false; dwell = 1.5
			return
		else:
			depot_goal = bestp[bestp.size() - 1]
			path_tiles = bestp
			pts = _lane_points(bestp)
			seg = 0; seg_pos = 0.0
			return
	var p := game.world.find_path(tile, goal, layer)
	if p.is_empty():
		if not lost:
			lost = true
			game.message.emit("Autobus linky %s nenašel cestu k zastávce %s." % [l.name, game.stops[l.stops[target]].name])
		retry = 3.0
		pts = PackedVector3Array()
		return
	lost = false
	path_tiles = p
	pts = _lane_points(p)
	seg = 0; seg_pos = 0.0

func _right(d: Vector2i) -> Vector3:
	return Vector3(-d.y, 0, d.x).normalized()

func _lane_points(p: Array) -> PackedVector3Array:
	var w := game.world
	var out := PackedVector3Array()
	var fy := PackedFloat32Array()
	var lim := PackedFloat32Array()
	var TS := World.TS
	for i in p.size():
		var t: Vector2i = p[i]
		var tlim: float = 999.0 if layer != "road" else w.road_speed(t, Ways.is_urban(w, t.x, t.y))
		while lim.size() < out.size(): lim.append(tlim)
		var c := Vector3((t.x + 0.5) * TS, 0, (t.y + 0.5) * TS)
		var din: Vector2i
		if i > 0:
			din = Train._unit(t - p[i - 1])
		elif prev_tile.x > -900 and maxi(absi(t.x - prev_tile.x), absi(t.y - prev_tile.y)) == 1:
			din = t - prev_tile
		else:
			din = Train._unit(p[1] - t) if p.size() > 1 else Vector2i(1, 0)
		var dout: Vector2i = Train._unit(p[i + 1] - t) if i + 1 < p.size() else din
		var jin: bool = i > 0 and maxi(absi(t.x - p[i - 1].x), absi(t.y - p[i - 1].y)) > 1
		var jout: bool = i + 1 < p.size() and maxi(absi(p[i + 1].x - t.x), absi(p[i + 1].y - t.y)) > 1
		var rin := _right(din); var rout := _right(dout)
		var entry := c - Vector3(din.x, 0, din.y) * TS * 0.5 + rin * LANE
		var exitp := c + Vector3(dout.x, 0, dout.y) * TS * 0.5 + rout * LANE
		if i == 0:
			entry = c + rout * LANE
		if i + 1 == p.size():
			exitp = c + rin * LANE
		if jin:
			var li: int = int(w.jumps[t][2])
			out.append(entry); fy.append(w.link_edge_y(li, t))
			out.append(c + rin * LANE); fy.append(w.link_edge_y(li, t) if w.links[li].kind == "tunnel" else NAN)
			out.append(exitp); fy.append(NAN)
			continue
		var dotr := rin.dot(rout)
		var ctrl := c
		if dotr > -0.9:
			ctrl = c + (rin + rout) * LANE / (1.0 + dotr)
		var n := 1 if din == dout else 6
		if i == 0:
			out.append(entry); fy.append(NAN)
		for k in range(1, n + 1):
			var s := float(k) / n
			out.append(entry.lerp(ctrl, s).lerp(ctrl.lerp(exitp, s), s)); fy.append(NAN)
		if jout:
			fy[fy.size() - 1] = w.link_edge_y(int(w.jumps[t][2]), t)
	while lim.size() < out.size(): lim.append(999.0)
	pt_lim = lim
	for i in out.size():
		out[i].y = (fy[i] if not is_nan(fy[i]) else w.height_at(out[i].x, out[i].z)) + 0.06
	# vertical curves: no sudden change of grade
	for pass_i in 3:
		var ys := PackedFloat32Array()
		for i in out.size(): ys.append(out[i].y)
		for i in range(1, out.size() - 1):
			if not is_nan(fy[i]): continue
			out[i].y = (ys[i - 1] + 2.0 * ys[i] + ys[i + 1]) * 0.25
	return out

func advance(dt: float) -> void:
	_update_look()
	if stopped: return
	if broken > 0.0:
		broken -= dt; return
	if stranded > 0.0:
		stranded -= dt
		if stranded <= 0.0: _refuel(4.0)
		return
	if retry > 0.0:
		retry -= dt
		if retry <= 0.0:
			_plan()
		return
	if dwell > 0.0:
		dwell -= dt
		if dwell <= 0.0:
			_plan()
		return
	if pts.size() < 2:
		_arrive()
		return
	# level crossing ahead closed: wait in front of the gates
	var ci := path_tiles.find(tile)
	if ci >= 0 and ci + 1 < path_tiles.size():
		var nt: Vector2i = path_tiles[ci + 1]
		var wi := game.world.idx(nt.x, nt.y)
		if layer != "metro" and game.world.rail[wi] != 0 and (game.world.road[wi] != 0 or game.world.tram[wi] != 0) and game.crossing_closed(nt) and seg_pos >= 0.0:
			var to_edge := position.distance_to(Vector3((tile.x + 0.5) * World.TS, position.y, (tile.y + 0.5) * World.TS))
			if to_edge > 2.0 or ci == 0:
				return
	if (layer == "road" or layer == "tram") and _blocked_ahead(dt): return
	var vmax: float = model.speed
	if seg + 1 < pt_lim.size(): vmax = minf(vmax, pt_lim[seg + 1])
	var dist: float = vmax / 3.6 * dt
	var fu: Array = model.get("fuel", [0, 0])
	if float(fu[0]) > 0.0:
		fuel -= float(fu[1]) * Train.KM_PER_M * dist * (0.7 + 0.6 * load_fraction())
		if fuel <= 0.0:
			fuel = 0.0; stranded = 8.0
			game.message.emit("Vozidlu linky %s došlo palivo. Nouzový dovoz je čtyřikrát dražší." % line().name)
			return
		if fuel < 0.15 * float(fu[0]): need_fuel = true
	while dist > 0.0 and seg < pts.size() - 1:
		var a := pts[seg]; var b := pts[seg + 1]
		var L := a.distance_to(b)
		var left := L - seg_pos
		if dist < left:
			seg_pos += dist; dist = 0.0
		else:
			dist -= left; seg += 1; seg_pos = 0.0
	if seg >= pts.size() - 1:
		position = pts[pts.size() - 1]
		_update_tile_from_path(true)
		_arrive()
		return
	var a2 := pts[seg]; var b2 := pts[seg + 1]
	var L2 := a2.distance_to(b2)
	var pos := a2.lerp(b2, seg_pos / maxf(L2, 0.001))
	var dir := b2 - a2
	if dir.length_squared() > 0.0001:
		heading = Vector3(dir.x, 0, dir.z).normalized()
		var look := pos + dir.normalized()
		look.y = pos.y + dir.normalized().y
		position = pos
		# mesh length is along +x
		rotation = Vector3(0, atan2(-dir.z, dir.x), atan2(dir.y, Vector2(dir.x, dir.z).length()))
	_update_tile_from_path(false)

func _update_tile_from_path(at_end: bool) -> void:
	var t := Vector2i(int(position.x / World.TS), int(position.z / World.TS))
	if t != tile and path_tiles.has(t):
		prev_tile = tile
		tile = t
	if at_end and not path_tiles.is_empty():
		var last: Vector2i = path_tiles[path_tiles.size() - 1]
		if last != tile:
			prev_tile = path_tiles[path_tiles.size() - 2] if path_tiles.size() > 1 else tile
			tile = last

func _arrive() -> void:
	var l := line()
	if l.stops.is_empty():
		return
	game.gather_station(l.stops[target % l.stops.size()])
	if to_depot:
		if tile == depot_goal:
			_refuel(1.0); dwell = 1.5
		to_depot = false
		pts = PackedVector3Array(); path_tiles = [tile]
		if dwell <= 0.0: _plan()
		return
	var k: int = target % l.stops.size()
	var si: int = l.stops[k]
	var s: Dictionary = game.stops[si]
	var ord: int = game.order_at(l, k)
	if s.alive and _at_stop(s):
		var is_truck: bool = _freight()
		if not loading:
			if ord & Game.ORD_TRANSFER:
				if not load.is_empty():
					profit_year += game.transfer_cargo(si, load[0], int(load[1]), load[2], int(load[3]))
					load = []
				for r in riders:
					profit_year += game.transfer_cargo(si, "pass", int(r[0]), r[1], int(r[2]))
				riders.clear()
			elif not (ord & Game.ORD_NO_UNLOAD):
				if is_truck and not load.is_empty():
					var inc2 := game.deliver_cargo(si, load)
					if inc2 >= 0:
						profit_year += inc2
						load = []
				elif not is_truck:
					var al: Array = game.alight(si, riders, l)
					profit_year += int(al[0]); riders = al[1]
		var can_load := not (ord & (Game.ORD_NO_LOAD | Game.ORD_TRANSFER))
		if can_load and is_truck:
			if load.is_empty():
				# take the cargo with the most waiting that another stop of this line takes
				var best := ""; var bw := 0
				for c in s.cargo:
					if int(s.cargo[c]) > bw and game.line_wants(l, k, c):
						best = c; bw = int(s.cargo[c])
				if best != "":
					var take2 := mini(int(model.cap), bw)
					s.cargo[best] = bw - take2
					load = [best, take2, s.tile, game.abs_day()]
			else:
				var more := mini(int(model.cap) - int(load[1]), int(s.cargo.get(load[0], 0)))
				if more > 0:
					s.cargo[load[0]] = int(s.cargo[load[0]]) - more
					load[1] = int(load[1]) + more
		elif can_load:
			var take := mini(int(model.cap) - load_count(), int(s.waiting))
			if take > 0:
				s.waiting -= take
				riders.append_array(game.board(l, si, take))
			riders.append_array(game.board_transfers(l, si, int(model.cap) - load_count()))
		TownHall.served(game, s, float(model.speed), bought)
		dwell = 1.5
		if k == 0: dwell += Fleet.departure_wait(game, l)
		if can_load and ord & Game.ORD_FULL and load_fraction() < 0.999:
			loading = true
			pts = PackedVector3Array(); path_tiles = [tile]
			return
		loading = false
	else:
		retry = 0.5
	Fleet.depot_order(game, self, target % l.stops.size())
	target = (target + 1) % l.stops.size()
	if need_fuel: to_depot = true
	pts = PackedVector3Array()
	path_tiles = [tile]
	if dwell <= 0.0 and retry <= 0.0:
		_plan()
