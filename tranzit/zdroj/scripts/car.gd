class_name Car
extends Bus
## Ambient town traffic: drives between random road tiles of its home town.

var home := Vector2i.ZERO
const KINDS := ["car0", "car1", "car2", "car0", "car1", "van", "truck_box", "car2"]
const COLS := ["0.75,0.1,0.1", "0.9,0.9,0.92", "0.1,0.1,0.12", "0.55,0.57,0.6", "0.1,0.25,0.55", "0.2,0.45,0.25", "0.8,0.7,0.2", "0.35,0.36,0.4", "0.5,0.1,0.15"]

func setup_car(g: Game, town_center: Vector2i, start: Vector2i, seed_value: int) -> void:
	game = g; home = town_center; tile = start
	var kind: String = KINDS[seed_value % KINDS.size()]
	model = {"speed": 38.0 + (seed_value % 5) * 4.0}
	if kind == "truck_box": model.speed = 34.0
	mesh_node = MeshInstance3D.new()
	mesh_node.mesh = Vehicles.mesh(kind, COLS[(seed_value / 7) % COLS.size()])
	add_child(mesh_node)
	position = game.world.center(start.x, start.y)
	_plan()

func _plan() -> void:
	var w := game.world
	for attempt in 8:
		var t := home + Vector2i(game.rng.randi_range(-9, 9), game.rng.randi_range(-9, 9))
		if not w.inside(t.x, t.y) or w.road[w.idx(t.x, t.y)] == 0 or t == tile:
			continue
		var p := w.find_path(tile, t)
		if p.size() < 2:
			continue
		path_tiles = p
		pts = _lane_points(p)
		seg = 0; seg_pos = 0.0
		return
	retry = 2.0
	pts = PackedVector3Array()

func _arrive() -> void:
	pts = PackedVector3Array()
	path_tiles = [tile]
	dwell = 0.4 + game.rng.randf() * 2.0
