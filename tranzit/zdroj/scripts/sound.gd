class_name Sound
extends Node
## Sound effects: interface, construction, vehicles near the camera and ambience.

static var inst: Sound
static var volume := 0.8
var _loops := {}
var _pool: Array = []
var _veh: Array = []            # players for the nearest vehicles
var _amb := {}
var game: Game
var _timer := 0.0

func _ready() -> void:
	inst = self
	for i in 6:
		var p := AudioStreamPlayer.new(); add_child(p); _pool.append(p)
	for i in 5:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 14.0; p3.max_distance = 260.0; p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3); _veh.append(p3)
	for n in ["nature", "city", "water"]:
		var a := AudioStreamPlayer.new(); a.stream = _stream("loop_" + n, true); a.volume_db = -60.0
		add_child(a); a.play(); _amb[n] = a

func _stream(name: String, loop := false) -> AudioStream:
	if _loops.has(name):
		return _loops[name]
	var path := "res://assets/sfx/%s.wav" % name
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStreamWAV = load(path)
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0; s.loop_end = int(s.get_length() * s.mix_rate)
	_loops[name] = s
	return s

## Play a short effect: click, build, rail, demolish, cash, error, horn, doors, crash, news.
static func play(name: String, vol_db := -6.0) -> void:
	if inst == null or volume <= 0.01:
		return
	for p in inst._pool:
		if not p.playing:
			p.stream = inst._stream(name)
			p.volume_db = vol_db + linear_to_db(volume)
			p.play()
			return

func _process(delta: float) -> void:
	if game == null:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var f := game.focus
	var zoom := clampf(1.0 - (game.view_dist - 60.0) / 900.0, 0.0, 1.0)
	# ambience: city near buildings, water near the sea, nature elsewhere
	var tx := int(f.x / World.TS); var tz := int(f.z / World.TS)
	var bcount := 0; var wcount := 0
	for dz in range(-6, 7, 2):
		for dx in range(-6, 7, 2):
			if game.world.inside(tx + dx, tz + dz):
				if game.world.building[game.world.idx(tx + dx, tz + dz)] >= 0: bcount += 1
				if game.world.is_water(tx + dx, tz + dz): wcount += 1
	var city := clampf(bcount / 14.0, 0.0, 1.0); var water := clampf(wcount / 16.0, 0.0, 1.0)
	var paused := game.speed <= 0.0
	_set_amb("city", city * zoom * (0.0 if paused else 1.0)); _set_amb("water", water * zoom)
	_set_amb("nature", (1.0 - city) * (0.35 + 0.65 * zoom))
	# engine sounds follow the vehicles nearest to the camera target
	var cands: Array = []
	if not paused and volume > 0.01:
		for v in game.buses + game.trains + game.cars:
			var d: float = v.position.distance_to(f)
			if d < 220.0:
				cands.append([d, v])
		cands.sort_custom(func(a, b): return a[0] < b[0])
	for i in _veh.size():
		var p: AudioStreamPlayer3D = _veh[i]
		if i < cands.size():
			var v: Node3D = cands[i][1]
			var name := "loop_car"
			if v is Train:
				name = {"coal": "loop_steam", "diesel": "loop_train", "electric": "loop_electric"}[v.loco.fuel]
			elif v is Car: name = "loop_car"
			elif game.lines[v.line_index].kind == "truck": name = "loop_truck"
			else: name = "loop_bus"
			var st := _stream(name, true)
			if p.stream != st:
				p.stream = st; p.play()
			elif not p.playing:
				p.play()
			p.global_position = v.position
			var moving: bool = (v.speed > 0.5) if v is Train else (v.dwell <= 0.0 and v.retry <= 0.0)
			p.volume_db = linear_to_db(volume) + (-4.0 if moving else -16.0) + (3.0 if v is Train else 0.0)
			p.pitch_scale = (0.8 + 0.5 * clampf(v.speed / 30.0, 0.0, 1.0)) if v is Train else (1.0 if moving else 0.7)
		elif p.playing:
			p.stop()

func _set_amb(n: String, level: float) -> void:
	var a: AudioStreamPlayer = _amb[n]
	var target := -60.0 if level * volume < 0.02 else linear_to_db(level * volume) - 12.0
	a.volume_db = lerpf(a.volume_db, target, 0.25)
