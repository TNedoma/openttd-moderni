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
		["car1@auto_1965", "car0@auto_1930", "car2@auto_2020", "van@dodavka", "truck_box@nakl_10t", "truck_flat@nakl_1900_povoz"],
		["bus1@bus_1975", "bus0@bus_1900_omnibus", "tram_old@tram_t3", "tram_horse@tram_1900_konka"],
		["loco_steam@loko_parni", "loco_electric@loko_el_2015", "wagon_hopper@vuz_vysypny_uhli", "wagon_hopper@vuz_klanicovy_prazdny", "wagon_tank@vuz_cisterna"],
		["heli@vrt_mi8", "heli@vrt_h145", "plane_prop@let_dc3", "ship_cargo@lod_clun_prazdny"],
		["plane_jet@let_a320", "plane_jet@let_concorde"],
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
		var deep: float = 46.0 if str(r[0]).begins_with("plane") else 14.0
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
	var cam := Camera3D.new(); cam.fov = 28.0; cam.far = 3000
	add_child(cam); cam.make_current()
	for i in spots.size():
		var t := Vector3(0, Y + 2.0, spots[i][0])
		cam.position = t + Vector3(-0.6, 0.5, 0.62).normalized() * (float(spots[i][1]) * 1.15 + 10.0)
		cam.look_at(t)
		await get_tree().create_timer(2.5).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/gal_%d.png" % i)
	get_tree().quit()
