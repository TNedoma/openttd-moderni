extends Node3D
## Vehicle showroom for screenshots: --gallery (aircraft review: one machine per picture, three angles)

const Y := 400.0

func run(main) -> void:
	var ground := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(900, 1, 6000)
	ground.mesh = bm; ground.position = Vector3(0, Y - 0.5, 2400)
	ground.material_override = Mats.get_mat("asphalt")
	add_child(ground)
	var names := ["heli@vrt_mi8", "heli@vrt_h145", "plane_prop@let_l410", "plane_prop@let_dc3", "plane_jet@let_tu134", "plane_jet@let_a320", "plane_jet@let_concorde", "plane_jet@let_b787", "plane_jet@let_a380"]
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.get_slice("=", 1)
	main.ui.visible = false
	for lb in main.find_children("*", "Label3D", true, false): (lb as Node3D).visible = false
	var cam := Camera3D.new(); cam.fov = 24.0; cam.far = 3000
	add_child(cam); cam.make_current()
	var views := [Vector3(0.62, 0.42, 0.6), Vector3(-0.7, 0.36, 0.55), Vector3(0.75, -0.02, 0.45)]
	var k := 0
	for n in names:
		if only != "" and not n.contains(only): continue
		var L: float = Vehicles.dims(n).x
		var mi := MeshInstance3D.new()
		mi.mesh = Vehicles.mesh(n, "0.8,0.15,0.12")
		mi.position = Vector3(0, Y, 200.0 + k * 300.0)
		add_child(mi)
		for sp in Vehicles.spinners(n, n.begins_with("heli")):
			mi.add_child(sp[0]); (sp[0] as Node3D).rotate_object_local(sp[1], 0.4)
		var t: Vector3 = mi.position + Vector3(0, L * 0.1, 0)
		for vi in views.size():
			cam.position = t + (views[vi] as Vector3).normalized() * (L * 1.55 + 6.0)
			if vi == 2: cam.position.y = maxf(cam.position.y, Y + 0.6)
			cam.look_at(t)
			await get_tree().create_timer(1.2).timeout
			get_viewport().get_texture().get_image().save_png("/tmp/gal_%s_%d.png" % [n.get_slice("@", 1), vi])
		k += 1
	get_tree().quit()
