class_name CameraRig
extends Node3D
## City-builder camera: WASD/arrows pan, Q/E rotate, wheel zoom, right drag pan, middle drag rotate.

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
	elif e is InputEventMouseMotion:
		if _rot_drag:
			yaw -= e.relative.x * 0.005
			pitch = clampf(pitch + e.relative.y * 0.004, deg_to_rad(12), deg_to_rad(88))
			_apply()
		elif _pan_drag:
			var k := dist * 0.0016
			_pan(Vector2(-e.relative.x * k, -e.relative.y * k))

func _process(delta: float) -> void:
	if get_parent().get("menu") != null:
		return
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): v.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): v.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): v.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): v.x += 1
	if v != Vector2.ZERO:
		_pan(v.normalized() * dist * 1.2 * delta)
	var r := 0.0
	if Input.is_key_pressed(KEY_Q): r += 1
	if Input.is_key_pressed(KEY_E): r -= 1
	if r != 0.0:
		yaw += r * 1.6 * delta; _apply()

func _pan(v: Vector2) -> void:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	target += right * v.x - fwd * v.y
	target.x = clampf(target.x, 0, World.NX * World.TS); target.z = clampf(target.z, 0, World.NZ * World.TS)
	_apply()

func _apply() -> void:
	if game != null and game.world != null:
		target.y = maxf(game.world.height_at(target.x, target.z), World.SEA)
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.global_position = target + off
	cam.look_at(target, Vector3.UP)

func look_at_point(p: Vector3, d := -1.0) -> void:
	target = p
	if d > 0: dist = d
	_apply()
