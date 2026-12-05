class_name Train
extends Node3D
## A train: locomotives and wagons with mass, tractive effort, braking, fuel and cargo.

const G := 9.81
const TIME_SCALE := 6.0          # accelerations are sped up to fit the scale of the map
const KM_PER_M := 0.05           # one 10 m tile stands for half a kilometre
const PASSENGER_KG := 80.0

## kind: steam / diesel / electric. mass t, power kW, vmax km/h, tank (l or kg), use per km at 500 t, fuel price Kč per unit
const LOCOS := [
	{"name": "Parní lokomotiva 423", "from": 1800, "to": 1962, "fuel": "coal", "mass": 95.0, "power": 750.0, "vmax": 70.0, "tank": 8000.0, "use": 14.0, "fprice": 4.0, "price": 900000, "run": 90000, "mesh": "loco_steam@loko_parni", "len": 16.0},
	{"name": "Dieselová lokomotiva 751", "from": 1955, "to": 9999, "fuel": "diesel", "mass": 75.0, "power": 1100.0, "vmax": 100.0, "tank": 4000.0, "use": 2.6, "fprice": 38.0, "price": 2600000, "run": 110000, "mesh": "loco_diesel@loko_diesel_1965", "len": 17.0},
	{"name": "Dieselová lokomotiva 754", "from": 1978, "to": 9999, "fuel": "diesel", "mass": 74.0, "power": 1460.0, "vmax": 120.0, "tank": 4000.0, "use": 3.0, "fprice": 38.0, "price": 3800000, "run": 120000, "mesh": "loco_diesel@loko_diesel_1980", "len": 17.0},
	{"name": "Elektrická lokomotiva 163", "from": 1965, "to": 9999, "fuel": "electric", "mass": 85.0, "power": 3060.0, "vmax": 120.0, "tank": 0.0, "use": 14.0, "fprice": 5.5, "price": 4600000, "run": 100000, "mesh": "loco_electric@loko_el_1970", "len": 17.0},
	{"name": "Elektrická lokomotiva 380", "from": 2010, "to": 9999, "fuel": "electric", "mass": 86.0, "power": 6400.0, "vmax": 200.0, "tank": 0.0, "use": 16.0, "fprice": 5.5, "price": 9800000, "run": 130000, "mesh": "loco_electric@loko_el_2015", "len": 17.0},
]
## tare t, cap (seats or tonnes), cargo list, vmax
const WAGONS := [
	{"name": "Osobní vůz", "tare": 42.0, "cap": 80, "cargo": ["pass"], "vmax": 160.0, "price": 420000, "mesh": "coach@vuz_osobni", "len": 24.0},
	{"name": "Poštovní vůz", "tare": 38.0, "cap": 20, "cargo": ["mail"], "vmax": 160.0, "price": 380000, "mesh": "coach@vuz_postovni", "len": 24.0},
	{"name": "Krytý vůz (zboží, potraviny)", "tare": 14.0, "cap": 26, "cargo": ["goods", "food"], "vmax": 100.0, "price": 160000, "mesh": "wagon_box@vuz_kryty", "len": 14.0},
	{"name": "Chladicí vůz (ryby)", "tare": 20.0, "cap": 20, "cargo": ["fish"], "vmax": 100.0, "price": 220000, "mesh": "wagon_box@vuz_chladici", "len": 14.0},
	{"name": "Vůz na dobytek", "tare": 13.0, "cap": 12, "cargo": ["livestock"], "vmax": 90.0, "price": 150000, "mesh": "wagon_box@vuz_dobytek", "len": 14.0},
	{"name": "Výsypný vůz (uhlí, ruda)", "tare": 25.0, "cap": 55, "cargo": ["coal", "ore"], "vmax": 100.0, "price": 210000, "mesh": "wagon_hopper@vuz_vysypny_uhli", "len": 14.0},
	{"name": "Vůz na obilí", "tare": 22.0, "cap": 58, "cargo": ["grain"], "vmax": 100.0, "price": 230000, "mesh": "wagon_hopper@vuz_obili", "len": 14.0},
	{"name": "Klanicový vůz (dřevo, ocel)", "tare": 24.0, "cap": 56, "cargo": ["wood", "steel"], "vmax": 100.0, "price": 190000, "mesh": "wagon_hopper@vuz_klanicovy", "len": 14.0},
	{"name": "Cisternový vůz (ropa)", "tare": 23.0, "cap": 57, "cargo": ["oil"], "vmax": 100.0, "price": 240000, "mesh": "wagon_tank@vuz_cisterna", "len": 14.0},
]

var game: Game
var line_index := 0
var loco: Dictionary
var n_locos := 1
var wagon: Dictionary
var wagons: Array = []          # per wagon: {"pass": riders array} or {"load": [cargo, amount, from, day]}
var tile := Vector2i.ZERO
var heading := -1
var path_tiles: Array = []
var tile_end: PackedInt32Array = PackedInt32Array()   # index in pts where each path tile ends
var res_end := 0                # path_tiles reserved up to this index
var held_extra: Array = []      # block behind a block signal
var ext_timer := 0.0
var pts: PackedVector3Array = PackedVector3Array()
var seg := 0
var seg_pos := 0.0
var speed := 0.0                # m/s
var target := 0
var dwell := 0.0
var retry := 0.0
var waiting_days := 0.0
var fuel := 0.0
var need_fuel := false
var to_depot := false
var stranded := 0.0
var bought := 0
var profit_year := 0
var lost := false
var stopped := false
var rel := 0.95
var since_service := 0.0
var broken := 0.0
var profit_last := 0
var loading := false          # waiting at a station for a full load
var trail: Array = []           # past head positions, newest first
var cars: Array = []            # MeshInstance3D per vehicle
var occupied: Array = []
var colour := "0.1,0.35,0.7"

static func loco_models(year: int) -> Array:
	return LOCOS.filter(func(m): return year >= m.from and (year <= m.to or Game.no_expire))

func setup(g: Game, li: int, lm: Dictionary, nl: int, wm: Dictionary, nw: int, start: Vector2i, col: String) -> void:
	game = g; line_index = li; loco = lm; n_locos = nl; wagon = wm; tile = start; colour = col
	bought = g.year
	fuel = float(lm.tank) * nl
	for i in nw:
		wagons.append({"pass": [], "load": []})
	position = game.world.center(start.x, start.y) + Vector3(0, 0.55, 0)
	if not g.headless:
		for i in nl + nw:
			var mi := MeshInstance3D.new()
			mi.mesh = Vehicles.mesh(lm.mesh if i < nl else wm.mesh, col)
			mi.top_level = true
			add_child(mi); cars.append(mi)
	_occupy([start])

func line() -> Dictionary:
	return game.lines[line_index]

func price() -> int:
	return int(loco.price) * n_locos + int(wagon.price) * wagons.size()

# ------------------------------------------------------------------ mass and physics

func cargo_mass_t() -> float:
	var t := 0.0
	for w in wagons:
		for r in w.pass: t += int(r[0]) * PASSENGER_KG / 1000.0
		if not w.load.is_empty(): t += float(w.load[1])
	return t

func empty_mass_t() -> float:
	return float(loco.mass) * n_locos + float(wagon.tare) * wagons.size()

func mass_t() -> float:
	return empty_mass_t() + cargo_mass_t()

func load_fraction() -> float:
	var cap := 0.0
	for w in wagons:
		cap += float(wagon.cap) * (PASSENGER_KG / 1000.0 if wagon.cargo[0] == "pass" else 1.0)
	return clampf(cargo_mass_t() / maxf(cap, 0.001), 0.0, 1.0)

func vmax() -> float:
	return minf(float(loco.vmax), float(wagon.vmax) if not wagons.is_empty() else 999.0) / 3.6

## Acceleration in m/s2 at speed v on a gradient (rise over run). More locomotives pull harder.
func acceleration(v: float, grade := 0.0) -> float:
	var m := mass_t() * 1000.0
	var f_adh := 0.28 * float(loco.mass) * n_locos * 1000.0 * G
	var f := minf(f_adh, float(loco.power) * n_locos * 1000.0 / maxf(v, 1.0))
	var r := m * G * (0.0025 + grade) + (8.0 + 0.6 * (n_locos + wagons.size())) * v * v
	return (f - r) / m * TIME_SCALE

## Braking deceleration: every vehicle brakes, so extra locomotives do not shorten the braking distance;
## a loaded train brakes worse than an empty one.
func braking() -> float:
	return clampf(0.9 - 0.35 * load_fraction(), 0.5, 0.9) * TIME_SCALE

func length_m() -> float:
	return Vehicles.length(str(loco.mesh)) * n_locos + Vehicles.length(str(wagon.mesh)) * wagons.size() + 0.8 * (n_locos + wagons.size())

## Fuel (litres, kg of coal or kWh) used per metre travelled at the current mass.
func fuel_per_m() -> float:
	return float(loco.use) * n_locos * (0.45 + 0.55 * mass_t() / 500.0) * KM_PER_M

# ------------------------------------------------------------------ route

func _goal_tiles() -> Dictionary:
	var goals := {}
	if to_depot:
		var best := -1; var bd := 1 << 30
		for di in game.depots.size():
			var dp: Dictionary = game.depots[di]
			if not dp.get("rail", false): continue
			var d: int = absi(dp.tile.x - tile.x) + absi(dp.tile.y - tile.y)
			if d < bd: bd = d; best = di
		if best >= 0: goals[game.depots[best].tile] = true
		return goals
	var l := line()
	if l.stops.is_empty(): return goals
	var s: Dictionary = game.stops[l.stops[target % l.stops.size()]]
	for t in s.get("tiles", [s.tile]):
		if not game.rail_res.has(t) or game.rail_res[t] == self:
			goals[t] = true
	return goals

func _avoid() -> Dictionary:
	var av := {}
	for t in game.rail_res:
		if game.rail_res[t] != self: av[t] = true
	return av

## Route from the current tile to the next station, passing through any waypoints of the line on the way.
## Returns [path, index of the station] or [].
func _route(avoid: Dictionary, h: int) -> Array:
	var el: bool = loco.fuel == "electric"
	if to_depot:
		var pd := game.world.find_rail_path(tile, _goal_tiles(), avoid, h, el)
		return [] if pd.is_empty() else [pd, target]
	var l := line()
	var n: int = l.stops.size()
	var t: int = target % n
	for i in n:
		if not Fleet.skip_stop(game, l, t, load_fraction()): break
		t = (t + 1) % n
	var cur := tile; var hd := h
	var full: Array = []
	for guard in n + 1:
		var s: Dictionary = game.stops[l.stops[t]]
		var goals := {}
		for gt in s.get("tiles", [s.tile]):
			if not game.rail_res.has(gt) or game.rail_res[gt] == self: goals[gt] = true
		if goals.is_empty(): return []
		var p := game.world.find_rail_path(cur, goals, avoid, hd, el)
		if p.is_empty():
			# a waypoint that cannot be reached from here (it lies behind the train, for example after a depot visit) is skipped
			if s.get("waypoint", false) and full.is_empty():
				t = (t + 1) % n; continue
			return []
		if full.is_empty(): full = p
		else: full += p.slice(1)
		if not s.get("waypoint", false):
			return [full, t]
		cur = p[p.size() - 1]
		hd = World.DIRS8.find(_unit(p[p.size() - 1] - p[p.size() - 2])) if p.size() > 1 else hd
		t = (t + 1) % n
	return []

func _plan() -> void:
	var goals := _goal_tiles()
	if goals.has(tile) and not to_depot and not game.stops[line().stops[target % line().stops.size()]].get("waypoint", false):
		_arrive(); return
	if not to_depot and game.stops[line().stops[target % line().stops.size()]].get("waypoint", false) and goals.has(tile):
		target = (target + 1) % line().stops.size()
	var av := _avoid()
	var r := _route(av, heading)
	var rev := false
	if r.is_empty() and heading >= 0:
		# reverse: the locomotive runs round and the train leaves the way it came
		r = _route(av, World.OPP8[heading]); rev = not r.is_empty()
	if r.is_empty() and not game.world.signals.is_empty():
		# behind signals a train may follow another one on the same track
		r = _route({}, heading)
		if r.is_empty() and heading >= 0:
			r = _route({}, World.OPP8[heading]); rev = not r.is_empty()
	var p: Array = [] if r.is_empty() else r[0]
	if not p.is_empty():
		var save_h := heading
		if rev: heading = World.OPP8[heading]
		path_tiles = p; res_end = 0; held_extra = []
		if not _extend():
			heading = save_h
			path_tiles = []; p = []
		else:
			target = int(r[1])
			if rev:
				heading = save_h; _reverse()
	if p.is_empty():
		retry = 1.0; waiting_days += 1.0
		if to_depot and waiting_days > 3.0:
			to_depot = false
		if waiting_days == 15.0:
			game.message.emit("Vlak linky %s čeká na volnou kolej. Pomůže druhá kolej, výhybna nebo návěstidla." % line().name)
		return
	waiting_days = 0.0
	if not game.headless and position.distance_to(game.focus) < 200.0: game.sfx.emit("horn")
	pts = _center_points(p)
	seg = 0; seg_pos = 0.0
	_hold()

## Heading of the train when it is on path tile i.
func _heading_at(i: int) -> int:
	if i <= 0: return heading
	return World.DIRS8.find(path_tiles[i] - path_tiles[i - 1])

## Reserve the next section of the path: up to the next signal that faces the train, or to the end.
func _extend() -> bool:
	var n := path_tiles.size()
	if res_end >= n - 1 and n > 0 and not path_tiles.is_empty() and res_end > 0:
		return true
	var w := game.world
	var j := res_end
	var extra: Array = []
	while j < n - 1:
		j += 1
		var t: Vector2i = path_tiles[j]
		var h = game.rail_res.get(t)
		if h != null and h != self:
			return false
		if game.world.jumps.has(t) and maxi(absi(t.x - path_tiles[j - 1].x), absi(t.y - path_tiles[j - 1].y)) > 1:
			var hs = game.rail_res.get(Vector2i(-1000 - int(game.world.jumps[t][2]), 0))
			if hs != null and hs != self: return false
		if w.signal_stops(t, _heading_at(j)) and j < n - 1:
			if int(w.signals[t][0]) == World.SIG_BLOCK:
				# a block signal: the whole block behind it must be empty
				for bt in w.signal_block(path_tiles[j + 1]):
					var bh = game.rail_res.get(bt)
					if bh != null and bh != self:
						return false
					extra.append(bt)
			break
	res_end = j
	held_extra = extra
	return true

func _hold() -> void:
	var ahead: Array = []
	var idx := path_tiles.find(tile)
	if idx >= 0 and not path_tiles.is_empty(): ahead = path_tiles.slice(idx, maxi(idx, res_end) + 1)
	for i in range(1, ahead.size()):
		if game.world.jumps.has(ahead[i]) and maxi(absi(ahead[i].x - ahead[i - 1].x), absi(ahead[i].y - ahead[i - 1].y)) > 1:
			ahead.append(Vector2i(-1000 - int(game.world.jumps[ahead[i]][2]), 0))
	_occupy(_car_tiles() + ahead + held_extra)

func _reverse() -> void:
	if trail.size() > 1:
		var L := length_m()
		var tail: Array = _trail_point(L)
		position = tail[0]
		trail.reverse()
		tile = Vector2i(int(position.x / World.TS), int(position.z / World.TS))
	heading = World.OPP8[heading]

var pt_lim := PackedFloat32Array()   # speed limit in m/s on the segment ending at each point (0 = none)

static func _unit(d: Vector2i) -> Vector2i:
	return Vector2i(signi(d.x), signi(d.y))

func _center_points(p: Array) -> PackedVector3Array:
	var w := game.world
	var out := PackedVector3Array()
	var fy := PackedFloat32Array()        # fixed height or NAN
	var lim := PackedFloat32Array()
	var ends := PackedInt32Array()
	var TS := World.TS
	for i in p.size():
		var t: Vector2i = p[i]
		var c := Vector3((t.x + 0.5) * TS, 0, (t.y + 0.5) * TS)
		var din: Vector2i = _unit(t - p[i - 1]) if i > 0 else (_unit(p[1] - t) if p.size() > 1 else Vector2i(1, 0))
		var dout: Vector2i = _unit(p[i + 1] - t) if i + 1 < p.size() else din
		var jin: bool = i > 0 and maxi(absi(t.x - p[i - 1].x), absi(t.y - p[i - 1].y)) > 1
		var jout: bool = i + 1 < p.size() and maxi(absi(p[i + 1].x - t.x), absi(p[i + 1].y - t.y)) > 1
		var a := c - Vector3(din.x, 0, din.y) * TS * 0.5
		var b := c + Vector3(dout.x, 0, dout.y) * TS * 0.5
		if i == 0: a = c
		if i + 1 == p.size(): b = c
		if jin:
			# arriving over a bridge or through a tunnel: the far edge first, then down the ramp
			var li: int = int(w.jumps[t][2])
			var sp := w.link_speed(li) / 3.6
			out.append(a); fy.append(w.link_edge_y(li, t)); lim.append(sp)
			out.append(c); fy.append(w.link_edge_y(li, t) if w.links[li].kind == "tunnel" else NAN); lim.append(sp)
			out.append(b); fy.append(NAN); lim.append(0.0)
			ends.append(out.size() - 1)
			continue
		var n := 1 if din == dout else 5
		if i == 0: out.append(a); fy.append(NAN); lim.append(0.0)
		for k in range(1, n + 1):
			var s := float(k) / n
			out.append(a.lerp(c, s).lerp(c.lerp(b, s), s) if n > 1 else a.lerp(b, s))
			fy.append(NAN); lim.append(0.0)
		if jout:
			var lo: int = int(w.jumps[t][2])
			fy[fy.size() - 1] = w.link_edge_y(lo, t)
			lim[lim.size() - 1] = w.link_speed(lo) / 3.6
		ends.append(out.size() - 1)
	tile_end = ends
	pt_lim = lim
	for i in out.size():
		out[i].y = (fy[i] if not is_nan(fy[i]) else w.height_at(out[i].x, out[i].z)) + 0.55
	# vertical curves: no sudden change of grade
	for pass_i in 3:
		var ys := PackedFloat32Array()
		for i in out.size(): ys.append(out[i].y)
		for i in range(1, out.size() - 1):
			if not is_nan(fy[i]): continue
			out[i].y = (ys[i - 1] + 2.0 * ys[i] + ys[i + 1]) * 0.25
	return out

func _occupy(tiles: Array) -> void:
	for t in occupied:
		if game.rail_res.get(t) == self and not tiles.has(t):
			game.rail_res.erase(t)
	for t in tiles:
		game.rail_res[t] = self
	occupied = tiles.duplicate()

func release_all() -> void:
	_occupy([])

func _trail_point(dist: float) -> Array:
	# returns [position, direction] at dist metres behind the head along the travelled path
	var prev := position
	var acc := 0.0
	for p in trail:
		var d: float = prev.distance_to(p)
		if acc + d >= dist and d > 0.001:
			return [prev.lerp(p, (dist - acc) / d), (prev - p).normalized()]
		acc += d; prev = p
	return [prev, Vector3.ZERO]

func _car_tiles() -> Array:
	var out: Array = [tile]
	var L := length_m()
	var d := 0.0
	while d <= L + 5.0:
		var p: Vector3 = _trail_point(d)[0]
		var t := Vector2i(int(p.x / World.TS), int(p.z / World.TS))
		if game.world.spans.has(t) and absf(p.y - 0.55 - game.world.height_at(p.x, p.z)) > 2.0:
			t = Vector2i(-1000 - int(game.world.spans[t]), 0)
		if not out.has(t): out.append(t)
		d += 5.0
	return out

func _stop_pt() -> int:
	if tile_end.is_empty() or res_end >= tile_end.size(): return pts.size() - 1
	return mini(tile_end[res_end], pts.size() - 1)

func _remaining_dist() -> float:
	var d := -seg_pos
	for i in range(seg, _stop_pt()):
		d += pts[i].distance_to(pts[i + 1])
	return maxf(d, 0.0)

# ------------------------------------------------------------------ simulation

func advance(dt: float) -> void:
	if stopped: return
	if broken > 0.0:
		broken -= dt; speed = 0.0; return
	if stranded > 0.0:
		stranded -= dt
		if stranded <= 0.0: _refuel(4.0)
		return
	if retry > 0.0:
		retry -= dt
		if retry <= 0.0: _plan()
		return
	if dwell > 0.0:
		dwell -= dt
		if dwell <= 0.0: _plan()
		return
	if pts.size() < 2:
		_plan(); return
	var rem := _remaining_dist()
	var b := braking()
	if res_end < path_tiles.size() - 1:
		ext_timer -= dt
		if ext_timer <= 0.0 and rem < speed * speed / (2.0 * b) + 25.0:
			ext_timer = 0.3
			if _extend():
				_hold(); rem = _remaining_dist()
		if rem < 0.3 and speed < 0.7:
			speed = 0.0
			waiting_days += dt
			if waiting_days >= 20.0 and not lost:
				lost = true
				game.message.emit("Vlak linky %s stojí před návěstidlem déle než 20 dní." % line().name)
			_place_cars()
			return
	var grade := 0.0
	if seg < pts.size() - 1:
		var sv: Vector3 = pts[seg + 1] - pts[seg]
		grade = sv.y / maxf(Vector2(sv.x, sv.z).length(), 0.1)
	var vlim := vmax()
	if seg + 1 < pt_lim.size() and pt_lim[seg + 1] > 0.0: vlim = minf(vlim, pt_lim[seg + 1])
	elif seg + 2 < pt_lim.size() and pt_lim[seg + 2] > 0.0: vlim = minf(vlim, maxf(pt_lim[seg + 2], 8.0))
	var v_allowed := minf(vlim, sqrt(2.0 * b * maxf(rem - 0.5, 0.0)) + 0.6)
	if speed > v_allowed:
		speed = maxf(v_allowed, speed - b * dt)
	else:
		speed = minf(v_allowed, maxf(0.5, speed + acceleration(speed, grade) * dt))
	var dist := speed * dt
	if loco.fuel != "electric":
		fuel -= fuel_per_m() * dist
		if fuel <= 0.0:
			fuel = 0.0; speed = 0.0; stranded = 8.0
			game.message.emit("Vlaku linky %s došlo palivo. Nouzový dovoz je čtyřikrát dražší." % line().name)
			return
		if fuel < 0.15 * float(loco.tank) * n_locos: need_fuel = true
	else:
		game.charge(int(fuel_per_m() * dist * float(loco.fprice) * game.cost_index() + game.rng.randf()), "running")
	lost = false
	var lim := _stop_pt()
	while dist > 0.0 and seg < lim:
		var L := pts[seg].distance_to(pts[seg + 1])
		var left := L - seg_pos
		if dist < left:
			seg_pos += dist; dist = 0.0
		else:
			dist -= left; seg += 1; seg_pos = 0.0
	var done := seg >= pts.size() - 1
	var np: Vector3 = pts[pts.size() - 1] if done else pts[seg].lerp(pts[seg + 1], seg_pos / maxf(pts[seg].distance_to(pts[seg + 1]), 0.001))
	if trail.is_empty() or trail[0].distance_to(np) > 1.5:
		trail.push_front(position)
		if trail.size() > int(length_m() / 1.5) + 12: trail.pop_back()
	position = np
	var nt := Vector2i(int(np.x / World.TS), int(np.z / World.TS))
	if nt != tile and not path_tiles.has(nt) and game.world.spans.has(nt):
		nt = tile          # on a bridge or in a tunnel: still counts as the tile it came from
	if nt != tile:
		var k := World.DIRS8.find(_unit(nt - tile))
		if k >= 0: heading = k
		tile = nt
		_hold()
	_place_cars()
	if done:
		speed = 0.0
		pts = PackedVector3Array()
		tile = path_tiles[path_tiles.size() - 1]
		held_extra = []
		_occupy(_car_tiles())
		_arrive()

var car_state: PackedInt32Array = PackedInt32Array()

## Open wagons show their load: empty, part loaded, full.
func _update_wagon_looks() -> void:
	if car_state.size() != wagons.size():
		car_state.resize(wagons.size()); car_state.fill(2)
	if wagon.cargo[0] == "pass" or wagon.cargo[0] == "mail": return
	for i in wagons.size():
		var w: Dictionary = wagons[i]
		var frac: float = 0.0 if w.load.is_empty() else float(w.load[1]) / maxf(float(wagon.cap), 1.0)
		var st := 0 if frac < 0.05 else (1 if frac < 0.7 else 2)
		if st != car_state[i] and n_locos + i < cars.size():
			car_state[i] = st
			cars[n_locos + i].mesh = Vehicles.mesh(Vehicles.load_variant(wagon.mesh, frac), colour)

func _place_cars() -> void:
	if cars.is_empty(): return
	_update_wagon_looks()
	var d := 0.0
	for i in cars.size():
		var L: float = Vehicles.length(str(loco.mesh)) if i < n_locos else Vehicles.length(str(wagon.mesh))
		var a: Array = _trail_point(d + L * 0.5)
		var front: Array = _trail_point(d)
		var dir: Vector3 = front[0] - a[0]
		cars[i].global_position = a[0]
		if dir.length() > 0.05:
			cars[i].global_rotation = Vector3(0, atan2(-dir.z, dir.x), atan2(dir.y, Vector2(dir.x, dir.z).length()))
		d += L + 0.8

func _refuel(mult: float) -> void:
	var cap := float(loco.tank) * n_locos
	game.charge(int((cap - fuel) * float(loco.fprice) * mult * game.cost_index()), "running")
	fuel = cap; need_fuel = false
	if mult <= 1.0: Fleet.service(game, self)

func _arrive() -> void:
	if to_depot:
		to_depot = false
		_refuel(1.0)
		dwell = 2.0
		return
	var l := line()
	if not l.stops.is_empty(): game.gather_station(l.stops[target % l.stops.size()])
	if l.stops.is_empty(): return
	var k: int = target % l.stops.size()
	var si: int = l.stops[k]
	var s: Dictionary = game.stops[si]
	var ord: int = game.order_at(l, k)
	var can_load := not (ord & (Game.ORD_NO_LOAD | Game.ORD_TRANSFER))
	var moved := 0
	for w in wagons:
		var n := 0
		for r in w.pass: n += int(r[0])
		if not loading:
			if ord & Game.ORD_TRANSFER:
				for r in w.pass:
					profit_year += game.transfer_cargo(si, "pass", int(r[0]), r[1], int(r[2]))
				moved += n; w.pass = []; n = 0
				if not w.load.is_empty():
					profit_year += game.transfer_cargo(si, w.load[0], int(w.load[1]), w.load[2], int(w.load[3]))
					moved += int(w.load[1]); w.load = []
			elif not (ord & Game.ORD_NO_UNLOAD):
				if n > 0:
					var al: Array = game.alight(si, w.pass, l)
					profit_year += int(al[0]); w.pass = al[1]
					var left := 0
					for rr in w.pass: left += int(rr[0])
					moved += n - left; n = left
				if not w.load.is_empty():
					var inc := game.deliver_cargo(si, w.load)
					if inc >= 0:
						profit_year += inc; moved += int(w.load[1]); w.load = []
		if not can_load:
			continue
		if wagon.cargo[0] == "pass":
			var take := mini(int(wagon.cap) - n, int(s.waiting))
			if take > 0:
				s.waiting -= take; moved += take
				w.pass.append_array(game.board(l, si, take))
			var cnt := 0
			for rr2 in w.pass: cnt += int(rr2[0])
			var tr2: Array = game.board_transfers(l, si, int(wagon.cap) - cnt)
			for rr3 in tr2: moved += int(rr3[0])
			w.pass.append_array(tr2)
		elif w.load.is_empty():
			for c in wagon.cargo:
				var have := int(s.cargo.get(c, 0))
				if have <= 0 or not game.line_wants(l, k, c): continue
				var take2 := mini(int(wagon.cap), have)
				s.cargo[c] = have - take2; moved += take2
				w.load = [c, take2, s.tile, game.abs_day()]
				break
		else:
			var more := mini(int(wagon.cap) - int(w.load[1]), int(s.cargo.get(w.load[0], 0)))
			if more > 0:
				s.cargo[w.load[0]] = int(s.cargo[w.load[0]]) - more
				w.load[1] = int(w.load[1]) + more; moved += more
	TownHall.served(game, s, minf(float(loco.vmax), float(wagon.vmax)), bought)
	# loading takes the same time in every era: people do not move any faster
	dwell = 2.0 + moved / 150.0
	if k == 0: dwell += Fleet.departure_wait(game, l)
	if can_load and ord & Game.ORD_FULL and load_fraction() < 0.999:
		loading = true
		return
	loading = false
	Fleet.depot_order(game, self, target % l.stops.size())
	target = (target + 1) % l.stops.size()
	if need_fuel:
		for dp in game.depots:
			if dp.get("rail", false): to_depot = true
