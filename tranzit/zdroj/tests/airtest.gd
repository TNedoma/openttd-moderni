extends Node3D
## Aircraft on the ground and in the air, as the player sees them: --airtest

func _snap(cam: Camera3D, pl: Aircraft, name: String, off: Vector3) -> void:
	# the camera rides with the machine: the game goes on while the picture is taken
	cam.get_parent().remove_child(cam)
	pl.add_child(cam)
	cam.position = off
	cam.look_at_from_position(pl.to_global(off), pl.global_position + Vector3(0, 2, 0))
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/air_%s.png" % name)
	pl.remove_child(cam)
	add_child(cam)

func run(main) -> void:
	var g: Game = main.game
	main.ui.visible = false
	var apk := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--apkind="): apk = int(a.get_slice("=", 1))
	g.money += 2000000000
	# two airports away from the towns (no noise limits there), on the flattest free ground
	var sites := []
	var ap: Dictionary = Game.AIRPORTS[apk]
	var msgs: Array = []
	g.message.connect(func(m: String): msgs.append(m))
	var w := g.world
	for z in range(4, World.NZ - int(ap.h) - 4, 3):
		if sites.size() >= 2: break
		for x in range(4, World.NX - int(ap.w) - 4, 3):
			if sites.size() >= 2: break
			var t := Vector2i(x, z)
			var c := t + Vector2i(int(ap.w) / 2, int(ap.h) / 2)
			if sites.size() == 1 and (Vector2(c) - Vector2(sites[0][1])).length() < 70.0: continue
			var far := true
			for tw in g.towns:
				if (Vector2(tw.center) - Vector2(c)).length() < 30.0 + Towns.radius(tw): far = false; break
			if not far: continue
			var ok := true
			var hmin := 1e9; var hmax := -1e9
			for q in g.airport_tiles(t, apk, 0):
				if not w.inside(q.x, q.y) or not w.is_free(q.x, q.y) or w.is_water(q.x, q.y) or w.stop[w.idx(q.x, q.y)] >= 0: ok = false; break
				hmin = minf(hmin, w.tile_min(q.x, q.y)); hmax = maxf(hmax, w.tile_max(q.x, q.y))
			if not ok or hmax - hmin > 6.0: continue
			var s := g.build_airport(t, apk)
			if s >= 0: sites.append([s, c])
	if sites.size() < 2:
		print("AIR FAIL no airports ", sites.size(), " ", msgs.slice(-2)); get_tree().quit(); return
	var li := g.create_line([sites[0][0], sites[1][0]], "air")
	var names := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--planes="): names = a.get_slice("=", 1).split(",")
	var cam := Camera3D.new(); cam.fov = 30.0; cam.far = 4000
	add_child(cam); cam.make_current()
	for nm in names:
		var model := {}
		for m in Game.PLANE_MODELS:
			if str(m.mesh).ends_with(nm): model = m
		if model.is_empty() or not g.add_plane(li, model):
			print("AIR FAIL cannot buy ", nm); continue
		var pl: Aircraft = g.planes[g.planes.size() - 1]
		g.refresh_chunks()
		for i in 4000:
			g.step(0.05)
			if not pl.in_hangar: break
		var L: float = Vehicles.dims(str(model.mesh)).x
		var a0: Array = []
		for sp in pl.spin: a0.append((sp[0] as Node3D).transform.basis)
		await _snap(cam, pl, nm + "_ground", Vector3(0.6, 0.35, 0.65).normalized() * (L * 1.6 + 8.0))
		var flew := false
		for i in 30000:
			g.step(0.05)
			if not g.planes.has(pl): break
			if pl.flying and pl.position.y > 25.0 and pl.dist_flown > 60.0: flew = true; break
		var turned := 0
		for k in pl.spin.size():
			if not (pl.spin[k][0] as Node3D).transform.basis.is_equal_approx(a0[k]): turned += 1
		print("AIR %s: spinners %d, turned %d, flew %s, tilt %.3f, mesh pitch %.3f" % [nm, pl.spin.size(), turned, flew, pl.tilt, pl.mesh_node.rotation.z])
		if flew: await _snap(cam, pl, nm + "_air", Vector3(0.6, 0.2, 0.7).normalized() * (L * 1.6 + 8.0))
		var landed := false
		for i in 60000:
			g.step(0.05)
			if not g.planes.has(pl): break
			if not pl.flying and pl.dwell > 0.0: landed = true; break
		print("AIR %s: landed %s" % [nm, landed])
		if landed: await _snap(cam, pl, nm + "_arr", Vector3(-0.2, 0.55, 0.8).normalized() * (L * 1.7 + 10.0))
		g.planes.erase(pl); pl.queue_free()
	get_tree().quit()
