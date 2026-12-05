class_name Kit
extends RefCounted
## Kenney City Kit models (CC0) used for town buildings.

const HOUSES := "abcdefghijklmnopqrstu"
const SHOPS := ["a", "b", "c", "d", "h"]
const APARTMENTS := ["f", "g", "i", "l", "m"]
const TOWERS := ["a", "b", "c", "d", "e"]
const INDUSTRY := ["a", "b", "g", "k", "m", "p", "r", "s", "t"]
const TINTS := [Color(1, 1, 1), Color(1.0, 0.9, 0.76), Color(0.98, 0.8, 0.7), Color(0.84, 0.9, 0.8), Color(1.0, 0.95, 0.72), Color(0.82, 0.82, 0.88), Color(0.92, 0.86, 0.8), Color(1.0, 0.84, 0.62)]
static var _tinted := {}

static func _tint(n: Node, tint: Color) -> void:
	if n is MeshInstance3D:
		for i in n.mesh.get_surface_count():
			var m: Material = n.mesh.surface_get_material(i)
			if m is BaseMaterial3D:
				var key := "%d/%s" % [m.get_instance_id(), tint.to_html()]
				if not _tinted.has(key):
					var d: BaseMaterial3D = m.duplicate()
					d.albedo_color = tint
					_tinted[key] = d
				n.set_surface_override_material(i, _tinted[key])
	for c in n.get_children():
		_tint(c, tint)

static func _tree(root: Node3D, pos: Vector3, s: float, sp: int, tint: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Meshes.tree_meshes()[sp] if sp < 3 else Meshes.bush_mesh()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis().scaled(Vector3(s, s, s)), pos))
	mm.set_instance_color(0, tint)
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm
	root.add_child(mi)

static func _slab(root: Node3D, mat: String, size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.position = pos
	mi.material_override = Mats.get_mat(mat)
	root.add_child(mi)

static func park(variant: int) -> Node3D:
	var root := Node3D.new()
	_slab(root, "plain:0.3,0.5,0.2", Vector3(10, 1.2, 10), Vector3(0, -0.5, 0))
	_slab(root, "sidewalk", Vector3(10, 0.1, 1.6), Vector3(0, 0.11, 0))
	_slab(root, "sidewalk", Vector3(1.6, 0.1, 10), Vector3(0, 0.11, 0))
	if variant % 2 == 0:
		_slab(root, "curb", Vector3(3.0, 0.5, 3.0), Vector3(0, 0.3, 0))
		_slab(root, "water", Vector3(2.5, 0.1, 2.5), Vector3(0, 0.56, 0))
	for i in 4:
		var sx := -1.0 if i % 2 == 0 else 1.0; var sz := -1.0 if i < 2 else 1.0
		_tree(root, Vector3(sx * 3.0, 0.1, sz * 3.0), 0.8 + 0.1 * ((variant + i) % 3), (variant + i) % 3 if (variant + i) % 3 != 1 else 0, Meshes.LEAF_TINTS[(variant + i) % 5])
		_tree(root, Vector3(sx * 4.2, 0.1, sz * 1.3), 0.9, 3, Meshes.LEAF_TINTS[(variant + i + 2) % 5])
	return root

static var _scenes := {}
static var _sizes := {}

static func _path(kind: String, variant: int) -> String:
	match kind:
		"house": return "res://assets/suburban/building-type-%s.glb" % HOUSES[variant % HOUSES.length()]
		"shop": return "res://assets/commercial/building-%s.glb" % SHOPS[variant % SHOPS.size()]
		"apartment": return "res://assets/commercial/building-%s.glb" % APARTMENTS[variant % APARTMENTS.size()]
		"office": return "res://assets/commercial/building-skyscraper-%s.glb" % TOWERS[variant % TOWERS.size()]
		"industry": return "res://assets/industrial/building-%s.glb" % INDUSTRY[variant % INDUSTRY.size()]
	return ""

static func _aabb(n: Node, xf: Transform3D, acc: Array) -> void:
	if n is Node3D:
		xf = xf * n.transform
	if n is MeshInstance3D:
		var a: AABB = xf * n.mesh.get_aabb()
		acc[0] = a if acc[0] == null else acc[0].merge(a)
	for c in n.get_children():
		_aabb(c, xf, acc)

## Returns a Node3D with the model scaled to a 10 m lot, or null if the kit is missing.
static func building(kind: String, floors: int, variant: int) -> Node3D:
	if kind == "park":
		return park(variant)
	var p := _path(kind, variant)
	if p == "" or not ResourceLoader.exists(p):
		return null
	if not _scenes.has(p):
		_scenes[p] = load(p)
		var probe: Node = _scenes[p].instantiate()
		var acc := [null]
		_aabb(probe, Transform3D(), acc)
		_sizes[p] = acc[0]
		probe.free()
	var n: Node3D = _scenes[p].instantiate()
	var a: AABB = _sizes[p]
	var foot := maxf(a.size.x, a.size.z)
	var s := 8.8 / foot
	var sy := s
	if kind == "office":
		s = 9.3 / foot
		sy = clampf((4.0 + floors * 3.6) / a.size.y, s, s * 1.75)
	elif kind == "apartment":
		sy = maxf(s * 0.9, (floors * 3.0 + 1.4) / a.size.y)
	elif kind == "house":
		s = minf(s, 6.6); sy = s
	n.scale = Vector3(s, sy, s)
	# centre the footprint on the lot
	n.position = Vector3(-(a.position.x + a.size.x * 0.5) * s, 0, -(a.position.z + a.size.z * 0.5) * s)
	var root := Node3D.new()
	root.add_child(n)
	if kind != "industry":
		_tint(n, TINTS[(variant / 5) % TINTS.size()])
	if kind == "industry":
		s = 9.4 / foot
		n.scale = Vector3(s, s, s)
		n.position = Vector3(-(a.position.x + a.size.x * 0.5) * s, 0, -(a.position.z + a.size.z * 0.5) * s)
		_slab(root, "gravel", Vector3(10, 1.2, 10), Vector3(0, -0.52, 0))
	elif kind != "house":
		var pad := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(10, 1.2, 10)
		pad.mesh = bm; pad.position = Vector3(0, -0.45, 0)
		pad.material_override = Mats.get_mat("sidewalk")
		root.add_child(pad)
	else:
		var base := MeshInstance3D.new()
		var bm2 := BoxMesh.new(); bm2.size = Vector3(a.size.x * s, 1.5, a.size.z * s)
		base.mesh = bm2; base.position = Vector3(0, -0.76, 0)
		base.material_override = Mats.get_mat("plain:0.45,0.42,0.40")
		root.add_child(base)
		# garden: lawn, hedge at the back, a tree or two
		_slab(root, "plain:0.33,0.52,0.22", Vector3(9.6, 1.2, 9.6), Vector3(0, -0.55, 0))
		_slab(root, "plain:0.16,0.3,0.12", Vector3(9.4, 0.9, 0.5), Vector3(0, 0.45, -4.5))
		if variant % 3 != 0:
			_slab(root, "plain:0.16,0.3,0.12", Vector3(0.5, 0.9, 6.0), Vector3(4.5 if variant % 2 == 0 else -4.5, 0.45, -1.5))
		_slab(root, "sidewalk", Vector3(1.4, 0.08, 2.4), Vector3(0, 0.07, 3.9))
		var gx := 3.6 if variant % 2 == 0 else -3.6
		_tree(root, Vector3(gx, 0.05, 3.2), 0.55 + 0.1 * (variant % 3), [0, 2, 0, 1][variant % 4], Meshes.LEAF_TINTS[variant % 5])
		if variant % 4 == 1:
			_tree(root, Vector3(-gx, 0.05, -3.0), 0.9, 3, Meshes.LEAF_TINTS[(variant + 2) % 5])
	return root
