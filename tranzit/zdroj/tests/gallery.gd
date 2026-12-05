extends Node3D
## Vehicle showroom for screenshots: --gallery

const Y := 400.0

func run(main) -> void:
	var ground := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(400, 1, 300)
	ground.mesh = bm; ground.position = Vector3(0, Y - 0.5, 0)
	ground.material_override = Mats.get_mat("asphalt")
	add_child(ground)
	var rows := [
		["bus0", "bus1", "bus3", "bus2", "car0", "car1", "car2", "van", "truck_box", "truck_tank", "truck_flat"],
		["tram_old", "tram_modern", "metro"],
		["loco_steam", "loco_diesel", "loco_electric", "coach", "wagon_box", "wagon_tank", "wagon_hopper"],
		["emu_head", "emu_mid", "plane_prop"],
		["ship_ferry", "ship_cargo", "plane_jet"],
	]
	var cols := ["0.8,0.15,0.12", "0.1,0.4,0.8", "0.1,0.55,0.3", "0.9,0.6,0.05", "0.5,0.2,0.65", "0.05,0.6,0.65"]
	main.ui.visible = false
	var z := -60.0
	var k := 0
	var spots := []
	for r in rows:
		var total := 0.0
		for n in r: total += Vehicles.length(n) + 3.0
		var x := -total * 0.5
		var deep: float = 30.0 if r.has("ship_cargo") else 14.0
		z += deep * 0.5
		for n in r:
			var L: float = Vehicles.length(n)
			var mi := MeshInstance3D.new()
			mi.mesh = Vehicles.mesh(n, cols[k % cols.size()]); k += 1
			mi.position = Vector3(x + L * 0.5, Y + (1.6 if n.begins_with("ship") else 0.0), z)
			add_child(mi)
			x += L + 3.0
		spots.append([z, total])
		z += deep * 0.5
	var cam := Camera3D.new(); cam.fov = 28.0; cam.far = 3000
	add_child(cam); cam.make_current()
	for i in spots.size():
		var t := Vector3(0, Y + 2.0, spots[i][0])
		cam.position = t + Vector3(-0.35, 0.33, 0.85).normalized() * (float(spots[i][1]) * 1.25 + 12.0)
		cam.look_at(t)
		await get_tree().create_timer(2.5).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/gal_%d.png" % i)
	get_tree().quit()
