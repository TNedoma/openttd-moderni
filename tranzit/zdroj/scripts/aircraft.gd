class_name Aircraft
extends Node3D
## An aircraft or helicopter. Flies straight between airports: taxi, take-off run, climb, cruise,
## approach, landing roll, gate. After every landing it pays the landing fee with the after-flight
## inspection and buys the fuel it burnt; every few months it needs a full maintenance in a hangar.

const GATE_DAYS := 2.0
const MAINT_DAYS := 8.0
const TAXI := 12.0

var game: Game
var line_index := 0
var model: Dictionary
var target := 0                 # index in the line's stops: where the plane is going
var at_stop := 0                # index of the airport the plane stands at
var riders: Array = []          # [count, from_tile, day]
var mail: Array = []            # [cargo, amount, from, day] or []
var bought := 0
var profit_year := 0
var months_since_maint := 0.0
var flights := 0
var wps: Array = []             # [position, speed]
var speed := 0.0
var dwell := 1.0
var in_hangar := false
var flying := false
var dist_flown := 0.0
var lost := false
var stopped := false
var profit_last := 0
var rel := 0.95
var mesh_node: MeshInstance3D
var spin: Array = []
var tilt := 0.0   # a machine drawn standing on its tail wheel flies level
var half := 0.0   # half of the length of the machine, metres

func setup(g: Game, li: int, m: Dictionary, stop_index: int, colour: String) -> void:
	game = g; line_index = li; model = m; at_stop = stop_index; target = stop_index
	bought = g.year
	var dm := Vehicles.dims(str(m.mesh))
	half = (dm.x if dm.x > 0.0 and Settings.photo else Vehicles.length(str(m.mesh)) * float(m.get("scale", 1.0))) * 0.5
	if not g.headless:
		mesh_node = MeshInstance3D.new()
		mesh_node.mesh = Vehicles.mesh(m.mesh, colour)
		mesh_node.scale = Vector3.ONE * float(m.get("scale", 1.0))
		# photo models already come in their real size
		if str(m.mesh).contains("@") and Settings.photo and Vehicles.REAL_LEN.has(str(m.mesh).get_slice("@", 1)): mesh_node.scale = Vector3.ONE
		add_child(mesh_node)
		_make_rotor()
		if str(m.mesh).contains("@") and Settings.photo: tilt = float(Vehicles.sheet_meta(str(m.mesh).get_slice("@", 1)).get("tilt", 0.0))
	position = _gate(_stop(at_stop))
	var td := _terminal_dir(_stop(at_stop))
	if td != Vector3.ZERO: rotation.y = atan2(-td.z, td.x)

## Rotor of a helicopter and propellers: the body model has none, they are separate spinning parts.
func _make_rotor() -> void:
	for sp in Vehicles.spinners(str(model.mesh), heli(), float(model.get("scale", 1.0))):
		mesh_node.add_child(sp[0])
		spin.append(sp)

func line() -> Dictionary:
	return game.lines[line_index]

func heli() -> bool:
	return bool(model.get("heli", false))

func _stop(k: int) -> Dictionary:
	var l := line()
	return game.stops[l.stops[k % l.stops.size()]]

func uses_tile(_t: Vector2i) -> bool:
	return false

func load_count() -> int:
	var n := 0
	for r in riders: n += int(r[0])
	return n

func price() -> int:
	return int(model.price)

## Gate, runway ends and hangar of an airport stop (world positions on the ground).
func _gate(s: Dictionary) -> Vector3:
	var g: Vector3 = s.get("gate", game.world.center(s.tile.x, s.tile.y))
	# the stand: nose towards the terminal, a long machine stands further back so that it does not reach into the building
	return g - _terminal_dir(s) * (half * 1.15 if heli() else half)

## Direction from the runway to the terminal (zero at a heliport).
func _terminal_dir(s: Dictionary) -> Vector3:
	if not s.has("rw_a") or not s.has("gate"): return Vector3.ZERO
	var ra: Vector3 = s.rw_a; var rb: Vector3 = s.rw_b
	if ra.distance_to(rb) < 1.0: return Vector3.ZERO
	var along := (rb - ra).normalized()
	var side := Vector3(-along.z, 0, along.x)
	return side if ((s.gate as Vector3) - ra).dot(side) > 0 else -side

func _rw(s: Dictionary) -> Array:
	return [s.get("rw_a", _gate(s)), s.get("rw_b", _gate(s))]

func advance(dt: float) -> void:
	if tilt != 0.0 and mesh_node != null:
		mesh_node.rotation.z = lerpf(mesh_node.rotation.z, -tilt if flying else 0.0, clampf(dt * 1.5, 0.0, 1.0))
	if not spin.is_empty():
		var turn := dt * (22.0 if flying else (6.0 if not in_hangar else 0.0))
		for sp in spin: (sp[0] as Node3D).rotate_object_local(sp[1], turn if sp[1] == Vector3.UP else turn * 1.6)
	if stopped and not flying: return
	if dwell > 0.0:
		dwell -= dt
		if dwell <= 0.0:
			if in_hangar:
				in_hangar = false
				game.message.emit("%s linky %s prošlo kompletní údržbou." % [model.name, line().name])
			_depart()
		return
	if wps.is_empty():
		return
	var wp: Array = wps[0]
	var goal: Vector3 = wp[0]
	var vt: float = wp[1]
	var acc := (6.0 if heli() else 14.0) * Train.TIME_SCALE
	speed = move_toward(speed, vt, acc * dt)
	var to := goal - position
	var step := maxf(speed, 3.0) * dt
	if to.length() <= step:
		position = goal
		wps.pop_front()
		if flying: dist_flown += to.length()
		if wps.is_empty():
			_land()
		return
	var dir := to.normalized()
	position += dir * step
	if flying: dist_flown += step
	if mesh_node != null:
		var hd := Vector2(dir.x, dir.z)
		if hd.length() > 0.05:
			rotation = Vector3(0, atan2(-dir.z, dir.x), atan2(dir.y, hd.length()) * 0.6)
		else:
			rotation.z = 0.0

func _depart() -> void:
	var l := line()
	if l.stops.size() < 2:
		dwell = 5.0; return
	target = (at_stop + 1) % l.stops.size()
	var a := _stop(at_stop); var b := _stop(target)
	if not a.alive or not b.alive:
		dwell = 5.0
		if not lost:
			lost = true
			game.message.emit("%s linky %s nemá kam letět: letiště bylo zbořeno." % [model.name, l.name])
		return
	lost = false
	var cruise := float(model.speed) / 3.6
	var alt := 70.0 if heli() else 140.0
	wps.clear()
	flying = true
	if heli():
		var g0 := _gate(a); var g1 := _gate(b)
		var mid_a := g0 + Vector3(0, alt, 0); var mid_b := g1 + Vector3(0, alt, 0)
		wps = [[g0 + Vector3(0, 12.0, 0), 6.0], [mid_a + (mid_b - mid_a).normalized() * 60.0, cruise * 0.6], [mid_b - (mid_b - mid_a).normalized() * 80.0, cruise], [g1 + Vector3(0, 12.0, 0), 8.0], [g1, 3.0]]
		return
	var ra := _rw(a); var rb := _rw(b)
	var ga := _gate(a); var gb := _gate(b)
	var rot := cruise * 0.32
	var out_dir: Vector3 = (ra[1] - ra[0]).normalized()
	var in_dir: Vector3 = (rb[1] - rb[0]).normalized()
	var climb_out: Vector3 = ra[1] + out_dir * 700.0 + Vector3(0, alt * 0.6, 0)
	var appr: Vector3 = rb[0] - in_dir * 900.0 + Vector3(0, alt * 0.55, 0)
	var final_fix: Vector3 = rb[0] - in_dir * 350.0 + Vector3(0, 18.0, 0)
	var top: Vector3 = climb_out.lerp(appr, 0.5); top.y = maxf(climb_out.y, appr.y) + alt * 0.4
	wps = [[ra[0], TAXI], [ra[0].lerp(ra[1], 0.75), rot], [ra[1] + Vector3(0, 12.0, 0), rot * 1.1], [climb_out, cruise * 0.7], [top, cruise], [appr, cruise * 0.6], [final_fix, rot * 1.05], [rb[0] + Vector3(0, 0.5, 0), rot], [rb[0].lerp(rb[1], 0.7), TAXI], [gb - _terminal_dir(b) * 10.0, TAXI], [gb, TAXI * 0.6]]
	if (ga - ra[0]).length() > 1.0:
		wps.push_front([ga.lerp(ra[0], 0.5), TAXI])

func _land() -> void:
	flying = false
	speed = 0.0
	at_stop = target
	var l := line()
	var si: int = l.stops[at_stop % l.stops.size()]
	var s: Dictionary = game.stops[si]
	flights += 1
	# landing fee with the inspection after every flight, and the fuel that was burnt
	var km := dist_flown * Train.KM_PER_M
	dist_flown = 0.0
	var fuel_l := km * float(model.fuel_l_km)
	game.charge(int(fuel_l * 26.0 * game.cost_index()), "running")
	game.charge(int(float(model.price) * 0.0015 * game.cost_index()), "running")
	# passengers and mail
	if load_count() > 0:
		var al: Array = game.alight(si, riders, game.lines[line_index])
		profit_year += int(al[0]); riders = al[1]
	if not mail.is_empty():
		var inc := game.deliver_cargo(si, mail)
		if inc >= 0:
			profit_year += inc; mail = []
	game.gather_station(si)
	var take := mini(int(model.cap) - load_count(), int(s.waiting))
	if take > 0:
		s.waiting -= take
		riders.append_array(game.board(game.lines[line_index], si, take))
	riders.append_array(game.board_transfers(game.lines[line_index], si, int(model.cap) - load_count()))
	var mcap := int(model.get("mail", 0))
	var have := int(s.cargo.get("mail", 0))
	if mcap > 0 and have > 0 and mail.is_empty():
		var tm := mini(mcap, have)
		s.cargo["mail"] = have - tm
		mail = ["mail", tm, s.tile, game.abs_day()]
	TownHall.served(game, s, float(model.speed), bought)
	dwell = GATE_DAYS
	# crash risk grows with overdue maintenance and age
	var due := float(Settings.air_maint)
	var overdue := maxf(0.0, months_since_maint - due)
	if game.rng.randf() < Rules.factor(game, "plane_crash") * 0.0012 * (1.0 + overdue * 0.8) * (1.0 + (game.year - bought) / 20.0):
		game.accident(self, "Letadlo" if not heli() else "Vrtulník", 25.0)
		return
	if months_since_maint >= due and s.get("hangar", false):
		in_hangar = true
		months_since_maint = 0.0
		dwell = MAINT_DAYS
		game.charge(int(float(model.price) * 0.06 * game.cost_index()), "maintenance")
	elif months_since_maint >= due + 2.0 and not lost:
		game.message.emit("%s linky %s potřebuje údržbu, ale na lince není letiště s hangárem." % [model.name, l.name])
