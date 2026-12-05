extends Node3D
## Vehicle showroom for screenshots: --gallery

const Y := 400.0

func run(main) -> void:
	var ground := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(400, 1, 300)
	ground.mesh = bm; ground.position = Vector3(0, Y - 0.5, 0)
	ground.material_override = Mats.get_mat("asphalt")
	add_child(ground)
	var rows := [["car1@auto_1965", "van@dodavka", "bus1@bus_1975", "truck_box@nakl_10t", "semi@tahac_naves"], ["tram_old@tram_t3", "tram_old@tram_1910", "metro@metro_vuz", "bus2@bus_kloubovy"], ["loco_steam@loko_parni", "coach@vuz_osobni", "wagon_box@vuz_kryty", "wagon_hopper@vuz_vysypny_uhli_prazdny"], ["heli@vrt_mi8", "heli@vrt_h145", "plane_jet@let_a320"]]
	var cols := ["0.8,0.15,0.12", "0.1,0.4,0.8", "0.1,0.55,0.3", "0.9,0.6,0.05", "0.5,0.2,0.65", "0.05,0.6,0.65"]
	main.ui.visible = false
	var z := -60.0
	var k := 0
	var spots := []
	for r in rows:
		var total := 0.0
		for n in r: total += Vehicles.length(n) + 3.0
		var x := -total * 0.5
		var deep: float = 60.0 if (str(r[0]).begins_with("plane") or str(r[0]).begins_with("heli")) else (24.0 if str(r[0]).begins_with("ship") else 12.0)
		z += deep * 0.5
		for n in r:
			var L: float = Vehicles.length(n)
			var mi := MeshInstance3D.new()
			mi.mesh = Vehicles.mesh(n, cols[k % cols.size()]); k += 1
			mi.position = Vector3(x + L * 0.5, Y, z)
			add_child(mi)
			x += L + 3.0
		spots.append([z, total])
		z += deep * 0.5
	var cam := Camera3D.new(); cam.fov = 24.0; cam.far = 3000
	add_child(cam); cam.make_current()
	for i in spots.size():
		var t := Vector3(0, Y + 2.0, spots[i][0])
		cam.position = t + Vector3(0.62, 0.5, 0.6).normalized() * (float(spots[i][1]) * 1.0 + 8.0)
		cam.look_at(t)
		await get_tree().create_timer(2.5).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/gal_%d.png" % i)
	get_tree().quit()
