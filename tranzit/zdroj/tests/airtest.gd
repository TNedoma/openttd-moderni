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
	var bot = preload("res://tests/bot.gd").new()
	main.ui.visible = false
	g.money += 2000000000
	var big: Array = g.towns.duplicate()
	big.sort_custom(func(a, b): return a.pop > b.pop)
	var apk := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--apkind="): apk = int(a.get_slice("=", 1))
	var sites := []
	for t in big:
		if sites.size() >= 2: break
		if int(t.get("merged", -1)) >= 0: continue
		if sites.size() == 1 and (Vector2(t.center) - Vector2(sites[0][1])).length() < 80.0: continue
		var a: Vector2i = bot._airport_site(g, t.center, apk)
		if a.x < 0: continue
		var s := g.build_airport(a, apk)
		if s >= 0: sites.append([s, t.center])
	if sites.size() < 2:
		print("AIR FAIL no airports"); get_tree().quit(); return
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
		g.planes.erase(pl); pl.queue_free()
	get_tree().quit()
