extends Node3D
## Vehicle showroom for screenshots: --gallery

const Y := 400.0

func run(main) -> void:
	var ground := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(900, 1, 6000)
	ground.mesh = bm; ground.position = Vector3(0, Y - 0.5, 2400)
	ground.material_override = Mats.get_mat("asphalt")
	add_child(ground)
	var rows := [["car0@auto_1930", "car1@auto_1965", "car2@auto_1995", "car0@auto_2020", "car1@auto_2045", "van@dodavka"], ["truck_flat@nakl_1900_povoz", "truck_box@nakl_1935", "truck_box@nakl_1935_prazdny", "truck_box@nakl_10t", "semi@tahac_naves"], ["bus0@bus_1900_omnibus", "bus0@bus_1930", "bus1@bus_1975", "bus3@bus_2025_elektro"], ["bus2@bus_kloubovy", "icbus@bus_dalkovy", "icbus2@bus_patrovy"], ["tram_horse@tram_1900_konka", "tram_old@tram_1910", "tram_old@tram_t3", "metro@metro_vuz"], ["tram_modern@tram_2015", "loco_steam@loko_parni"], ["loco_diesel@loko_diesel_1965", "loco_diesel@loko_diesel_1980", "loco_electric@loko_el_1970", "loco_electric@loko_el_2015"], ["coach@vuz_osobni", "coach@vuz_postovni"], ["wagon_box@vuz_kryty", "wagon_box@vuz_chladici", "wagon_box@vuz_dobytek", "wagon_hopper@vuz_obili", "wagon_tank@vuz_cisterna"], ["wagon_hopper@vuz_vysypny_uhli_prazdny", "wagon_hopper@vuz_vysypny_uhli_pul", "wagon_hopper@vuz_vysypny_uhli"], ["wagon_hopper@vuz_klanicovy_prazdny", "wagon_hopper@vuz_klanicovy_pul", "wagon_hopper@vuz_klanicovy"], ["ship_ferry@lod_parnik", "ship_ferry@lod_osobni"], ["ship_cargo@lod_clun_prazdny", "ship_cargo@lod_clun"], ["ship_cargo@lod_nakladni", "ship_ferry@lod_katamaran"], ["heli@vrt_mi8", "heli@vrt_h145", "plane_prop@let_l410", "plane_prop@let_dc3"], ["plane_jet@let_tu134", "plane_jet@let_a320"], ["plane_jet@let_concorde", "plane_jet@let_b787"], ["plane_jet@let_a380"]]
	var cols := ["0.8,0.15,0.12", "0.1,0.4,0.8", "0.1,0.55,0.3", "0.9,0.6,0.05", "0.5,0.2,0.65", "0.05,0.6,0.65"]
	main.ui.visible = false
	var z := -60.0
	var k := 0
	var spots := []
	for r in rows:
		var total := 0.0
		for n in r: total += Vehicles.length(n) + 3.0
		var x := -total * 0.5
		var deep: float = 260.0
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
		cam.position = t + Vector3(0.62, 0.5, 0.6).normalized() * (float(spots[i][1]) * 0.9 + 9.0)
		cam.look_at(t)
		await get_tree().create_timer(2.5).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/gal_%d.png" % i)
	get_tree().quit()
