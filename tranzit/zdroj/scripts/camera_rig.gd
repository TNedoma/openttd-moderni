class_name CameraRig
extends Node3D
## Camera: arrows pan, wheel zoom, right drag pan, middle drag rotate.
## Letter keys are left free for the OpenTTD shortcuts. In OpenTTD view the projection is orthographic
## at a fixed 30 degree angle and rotation snaps to the four diagonal directions.

var cam := Camera3D.new()
var yaw := deg_to_rad(35.0)
var pitch := deg_to_rad(52.0)
var dist := 260.0
var target := Vector3.ZERO
var game: Game
var _rot_drag := false
var _pan_drag := false

func _ready() -> void:
	cam.far = 6000.0; cam.near = 0.5; cam.fov = 50.0
	add_child(cam)
	_apply()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			dist = maxf(18.0, dist * 0.88); _apply()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			dist = minf(2600.0, dist * 1.13); _apply()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			_pan_drag = e.pressed
		elif e.button_index == MOUSE_BUTTON_MIDDLE:
			_rot_drag = e.pressed
			if not e.pressed and Settings.view_ottd:
				yaw = round((yaw - PI / 4.0) / (PI / 2.0)) * (PI / 2.0) + PI / 4.0
				_apply()
	elif e is InputEventMouseMotion:
		if _rot_drag:
			yaw -= e.relative.x * 0.005
			if not Settings.view_ottd:
				pitch = clampf(pitch + e.relative.y * 0.004, deg_to_rad(12), deg_to_rad(88))
			_apply()
		elif _pan_drag:
			var k := dist * 0.0016
			_pan(Vector2(-e.relative.x * k, -e.relative.y * k))

func _process(delta: float) -> void:
	if get_parent().get("menu") != null:
		return
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_UP): v.y -= 1
	if Input.is_key_pressed(KEY_DOWN): v.y += 1
	if Input.is_key_pressed(KEY_LEFT): v.x -= 1
	if Input.is_key_pressed(KEY_RIGHT): v.x += 1
	if v != Vector2.ZERO:
		_pan(v.normalized() * dist * 1.2 * delta)

func _pan(v: Vector2) -> void:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	target += right * v.x - fwd * v.y
	target.x = clampf(target.x, 0, World.NX * World.TS); target.z = clampf(target.z, 0, World.NZ * World.TS)
	_apply()

func _apply() -> void:
	if game != null and game.world != null:
		target.y = maxf(game.world.height_at(target.x, target.z), World.SEA)
	var p := pitch
	var d := dist
	if Settings.view_ottd:
		p = deg_to_rad(30.0)
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = dist * 0.93
		d = 250.0 + dist * 0.5
		cam.near = 1.0; cam.far = d + 5000.0
	else:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.near = 0.5; cam.far = 6000.0
	var off := Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p)) * d
	cam.global_position = target + off
	cam.look_at(target, Vector3.UP)

## Distance from the camera to the point it looks at (for shadows and fog).
func cam_distance() -> float:
	return 250.0 + dist * 0.5 if Settings.view_ottd else dist

func zoom(f: float) -> void:
	dist = clampf(dist * f, 18.0, 2600.0)
	_apply()

func set_view_mode() -> void:
	if Settings.view_ottd:
		yaw = round((yaw - PI / 4.0) / (PI / 2.0)) * (PI / 2.0) + PI / 4.0
	_apply()

func look_at_point(p: Vector3, d := -1.0) -> void:
	target = p
	if d > 0: dist = d
	_apply()
