extends SceneTree
func _aabb(n: Node, xf: Transform3D, acc: Array) -> void:
	if n is Node3D: xf = xf * n.transform
	if n is MeshInstance3D:
		var a: AABB = xf * n.mesh.get_aabb()
		acc[0] = a if acc[0] == null else acc[0].merge(a)
	for c in n.get_children(): _aabb(c, xf, acc)
func _init():
	for k in ["commercial", "suburban", "industrial"]:
		for f in DirAccess.get_files_at("res://assets/" + k):
			if not f.ends_with(".glb"): continue
			var ps: PackedScene = load("res://assets/%s/%s" % [k, f])
			var n := ps.instantiate()
			var acc := [null]
			_aabb(n, Transform3D(), acc)
			var a: AABB = acc[0]
			print("M %s/%s pos=(%.2f,%.2f,%.2f) size=(%.2f,%.2f,%.2f)" % [k, f, a.position.x, a.position.y, a.position.z, a.size.x, a.size.y, a.size.z])
	quit()
