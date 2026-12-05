class_name Kit
extends RefCounted
## Kenney City Kit models (CC0) used for town buildings.

const HOUSES := "abcdefghijklmnopqrstu"
const SHOPS := ["a", "b", "c", "d", "h"]
const APARTMENTS := ["f", "g", "i", "l", "m"]
const TOWERS := ["a", "b", "c", "d", "e"]
static var _scenes := {}
static var _sizes := {}

static func _path(kind: String, variant: int) -> String:
	match kind:
		"house": return "res://assets/suburban/building-type-%s.glb" % HOUSES[variant % HOUSES.length()]
		"shop": return "res://assets/commercial/building-%s.glb" % SHOPS[variant % SHOPS.size()]
		"apartment": return "res://assets/commercial/building-%s.glb" % APARTMENTS[variant % APARTMENTS.size()]
		"office": return "res://assets/commercial/building-skyscraper-%s.glb" % TOWERS[variant % TOWERS.size()]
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
		sy = maxf(s, (4.0 + floors * 3.6) / a.size.y)
	elif kind == "apartment":
		sy = maxf(s * 0.9, (floors * 3.0 + 1.4) / a.size.y)
	elif kind == "house":
		s = minf(s, 6.6); sy = s
	n.scale = Vector3(s, sy, s)
	# centre the footprint on the lot
	n.position = Vector3(-(a.position.x + a.size.x * 0.5) * s, 0, -(a.position.z + a.size.z * 0.5) * s)
	var root := Node3D.new()
	root.add_child(n)
	if kind != "house":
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
	return root
