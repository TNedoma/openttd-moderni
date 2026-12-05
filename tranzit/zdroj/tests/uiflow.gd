extends Node
## Plays the first minutes of a new game the way a player does: through the tools of the main UI.

var fails := 0
func check(ok: bool, what: String) -> void:
	print("UI %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok: fails += 1

func run(main) -> void:
	var g: Game = main.game
	var w := g.world
	g.message.connect(func(m: String): print("UI MSG: ", m))
	print("UI year ", g.year, " money ", g.money, " companies ", g.companies.size())
	# let some time pass like in a real game
	for i in 400: g.step(0.1)
	var big: Dictionary = g.towns[0]
	for t in g.towns:
		if t.pop > big.pop: big = t
	# two straight road tiles in the biggest town
	var spots: Array = []
	for r in range(0, 14):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r: continue
				var p: Vector2i = big.center + Vector2i(dx, dz)
				if not w.inside(p.x, p.y): continue
				var m: int = w.road[w.idx(p.x, p.y)]
				if (m == 5 or m == 10) and w.stop[w.idx(p.x, p.y)] < 0:
					var far := true
					for q in spots:
						if (Vector2(q) - Vector2(p)).length() < 5.0: far = false
					if far: spots.append(p)
	check(spots.size() >= 2, "found straight road tiles: %d" % spots.size())
	if spots.size() < 2: return
	main._pick_cat("road")
	main._set_param(main.Tool.STOP, "bus"); main.set_tool(main.Tool.STOP)
	main._click(spots[0]); main._click(spots[spots.size() - 1])
	var s1: int = w.stop[w.idx(spots[0].x, spots[0].y)]; var s2: int = w.stop[w.idx(spots[spots.size() - 1].x, spots[spots.size() - 1].y)]
	check(s1 >= 0 and s2 >= 0, "two bus stops built with the stop tool")
	# depot on a free lot beside a road
	var dep := Rival._depot_site(g, spots[0])
	main.set_tool(main.Tool.DEPOT); main._click(dep)
	check(w.depot[w.idx(dep.x, dep.y)] >= 0, "depot built with the depot tool")
	main._set_param(main.Tool.LINE, "bus"); main.set_tool(main.Tool.LINE)
	main._click(spots[0]); main._click(spots[spots.size() - 1])
	check(main.line_draft.size() == 2, "line draft has two stops (%d)" % main.line_draft.size())
	var n0 := g.lines.size()
	main._finish_line()
	check(g.lines.size() == n0 + 1, "bus line created with Enter")
	if g.lines.size() == n0 + 1:
		var li := g.lines.size() - 1
		check(not g.lines[li].buses.is_empty(), "first bus bought automatically")
		check(g.add_bus(li), "second bus bought")
		main.toggle_lines(); main._refresh_lines()
	# railway: station, depot, line, train
	var flat := Vector2i(-1, -1)
	for z in range(6, World.NZ - 6, 3):
		for x in range(6, World.NX - 30, 3):
			var ok := true
			for dx in 24:
				if not w.can_build_lot(x + dx, z) or not w.can_build_lot(x + dx, z + 1) or absf(w.tile_h(x + dx, z) - w.tile_h(x, z)) > 2.0: ok = false; break
			if ok: flat = Vector2i(x, z); break
		if flat.x >= 0: break
	check(flat.x >= 0, "flat land for a railway found")
	if flat.x < 0: return
	main._pick_cat("rail")
	check(g.build_rail(flat, flat + Vector2i(22, 0)), "rail built")
	var st1 := g.build_station(flat, flat + Vector2i(3, 0)); var st2 := g.build_station(flat + Vector2i(18, 0), flat + Vector2i(21, 0))
	check(st1 >= 0 and st2 >= 0, "two stations built")
	var rd := g.build_rail_depot(flat + Vector2i(10, 0))
	check(rd >= 0, "rail depot built")
	var li2 := g.create_line([st1, st2], "train")
	check(li2 >= 0, "train line created")
	var locos := Train.loco_models(g.year)
	check(not locos.is_empty(), "locomotives available in %d: %d" % [g.year, locos.size()])
	if li2 >= 0 and not locos.is_empty():
		main._train_dialog(li2)
		check(g.add_train(li2, locos[0], 1, Train.WAGONS[0], 3), "train bought")
	g.money += 50000000
	main._show_info(dep)
	check(main.win != null, "clicking a depot opens the buy window")
	var bm: Dictionary = g.current_models("bus")[0]
	Windows.pick_line(main, "bus", bm, "Depo", ["bus", "truck", "tram"])
	Windows._new_line(main, "bus", bm)
	check(main.tool == main.Tool.LINE and main.pending_model == bm, "new line started from the depot with a chosen bus")
	var nl := g.lines.size()
	main._click(spots[spots.size() - 1]); main._click(spots[0]); main._click(spots[0])
	check(g.lines.size() == nl + 1 and g.lines[nl].buses.size() == 1 and g.lines[nl].buses[0].model == bm, "line finished by clicking the last stop again, chosen bus bought")
	main._show_info(flat + Vector2i(10, 0))
	check(main.win != null, "clicking the rail depot opens the train window")
	Windows._new_line(main, "train", {})
	check(main.line_kind == "train" and main.tool == main.Tool.LINE, "new train line from the depot uses the train line tool")
	Windows._new_line(main, "bus", bm)
	check(main.line_kind == "bus", "new bus line from the depot switches back to bus lines")
	main.set_tool(main.Tool.INFO)
	Windows.buy_window(main, "Hangár", ["air"])
	# signals follow the track round a bend
	var c2 := flat + Vector2i(22, 0)
	g.build_rail(c2, c2 + Vector2i(6, 6)); g.build_rail(c2 + Vector2i(6, 6), c2 + Vector2i(6, 14))
	var ns := g.build_signals_along(flat + Vector2i(22, 0), c2 + Vector2i(6, 14), 1, 4, true)
	check(ns >= 3, "signals placed along a bending track: %d" % ns)
	# a bus stop right beside the railway station joins it
	if g.build_road(flat + Vector2i(-1, 1), flat + Vector2i(6, 1)):
		var bs := g.build_stop(flat + Vector2i(2, 1), "bus")
		check(bs >= 0 and g.group_of(bs) == g.group_of(st1) and g.stops[bs].has("group"), "bus stop beside the station joined it")
		g.stops[st1].waiting = 40; g.stops[bs].waiting = 5
		g.gather_station(bs)
		check(g.stops[bs].waiting == 45 and g.stops[st1].waiting == 0, "passengers of a joined station are shared")
		var far := g.build_stop(flat + Vector2i(5, 1), "bus")
		check(far >= 0 and not g.stops[far].has("group"), "a stop two tiles away stays separate")
		check(g.reach_preview([flat], Game.COVER) >= 0, "reach preview works")
	main._set_param(main.Tool.STOP, "bus"); main.set_tool(main.Tool.STOP); main.hover = spots[0]; main._update_ghost()
	# a 3 x 5 station built first, track built afterwards up to the platform end must connect
	var gs := Vector2i(-1, -1)
	for z in range(6, World.NZ - 10, 4):
		for x in range(6, World.NX - 20, 4):
			var okg := true
			for dz in 4:
				for dx in 14:
					if not w.can_build_lot(x + dx, z + dz) or absf(w.tile_h(x + dx, z + dz) - w.tile_h(x, z)) > 1.5: okg = false
			if okg and (Vector2(x, z) - Vector2(flat)).length() > 30.0: gs = Vector2i(x, z); break
		if gs.x >= 0: break
	if gs.x >= 0:
		var g1 := g.build_station_grid(gs, gs + Vector2i(4, 0), 3)
		var parts := 0
		for sx in g.stops:
			if sx.alive and sx.get("rail", false) and g.group_of(g.stops.find(sx)) == g.group_of(g1): parts += 1
		check(g1 >= 0 and g.stops[g1].tiles.size() == 15, "station with 3 platforms built as one station (%d tiles)" % g.stops[g1].tiles.size())
		check(g.build_rail(gs + Vector2i(5, 1), gs + Vector2i(12, 1)), "track built after the station")
		check(w.rail[w.idx(gs.x + 4, gs.y + 1)] & World.DIR_E != 0 and w.rail[w.idx(gs.x + 5, gs.y + 1)] & World.DIR_W != 0, "track joins the platform end")
		main.set_tool(main.Tool.STATION); main.st_tracks = 3; main.hover = gs + Vector2i(0, 5); main._update_ghost(); main.set_tool(main.Tool.INFO)
	# the user's case: big stations, track joined to the SECOND platform only, line made with the line tool
	var gs2 := Vector2i(-1, -1)
	for z in range(6, World.NZ - 10, 4):
		for x in range(6, World.NX - 40, 4):
			var okg2 := true
			for dz in 4:
				for dx in 34:
					if not w.can_build_lot(x + dx, z + dz) or absf(w.tile_h(x + dx, z + dz) - w.tile_h(x, z)) > 1.5: okg2 = false
			if okg2 and (Vector2(x, z) - Vector2(flat)).length() > 30.0 and (gs.x < 0 or (Vector2(x, z) - Vector2(gs)).length() > 40.0): gs2 = Vector2i(x, z); break
		if gs2.x >= 0: break
	if gs2.x >= 0:
		var a1 := g.build_station_grid(gs2, gs2 + Vector2i(5, 0), 3)
		var b1 := g.build_station_grid(gs2 + Vector2i(26, 0), gs2 + Vector2i(31, 0), 3)
		check(a1 >= 0 and b1 >= 0, "two 3-track stations built")
		check(g.build_rail(gs2 + Vector2i(6, 1), gs2 + Vector2i(25, 1)), "track between the middle platforms")
		main._pick_cat("rail"); main._set_param(main.Tool.LINE, "train"); main.set_tool(main.Tool.LINE)
		main._click(gs2 + Vector2i(2, 0)); main._click(gs2 + Vector2i(28, 2))
		var nl2 := g.lines.size()
		main._finish_line()
		check(g.lines.size() == nl2 + 1, "train line created by clicking any platform of each station")
		check(main.train_dlg != null, "train purchase dialog opens after the line is made")
		if g.lines.size() == nl2 + 1:
			check(g.add_train(nl2, Train.loco_models(g.year)[0], 1, Train.WAGONS[0], 3), "train bought")
			var trn: Train = g.lines[nl2].buses[0]
			check(trn.tile.y == gs2.y + 1, "train starts on the connected platform")
			g.stops[a1].waiting = 80; g.stops[b1].waiting = 80
			var reached_b := false; var back_a := false
			for i in 5000:
				g.step(0.1)
				if trn.tile.x >= gs2.x + 26: reached_b = true
				if reached_b and trn.tile.x <= gs2.x + 5: back_a = true; break
			check(not trn.lost and reached_b and back_a, "train runs to the far station and back")
	# order list editing
	var el := -1
	for lq in g.lines.size():
		if g.lines[lq].alive and g.lines[lq].kind == "bus" and int(g.lines[lq].get("owner", 0)) == 0: el = lq
	if el >= 0 and spots.size() >= 3:
		main._set_param(main.Tool.STOP, "bus"); main.set_tool(main.Tool.STOP); main._click(spots[1])
		var s3: int = w.stop[w.idx(spots[1].x, spots[1].y)]
		var n_before: int = g.lines[el].stops.size()
		main.line_kind = "bus"; main.set_tool(main.Tool.LINE); main.append_li = el
		main._click(spots[1])
		check(s3 >= 0 and g.lines[el].stops.size() == n_before + 1 and g.lines.size() > el, "stop added to an existing line with the line tool")
		main._finish_line()
		var first: int = g.lines[el].stops[0]
		check(g.line_move_stop(el, 0, 1) and g.lines[el].stops[1] == first, "stop moved later in the order")
		check(g.line_remove_stop(el, 1) and g.lines[el].stops.size() == n_before, "stop removed from the line")
		g.set_order(el, 0, Game.ORD_DEPOT, true)
		main.toggle_lines(); main._refresh_lines()
		Windows.station(main, s3); Windows.cargo_rates(main); main.veh_group = ""; Windows.vehicles(main)
		for i in 600: g.step(0.1)
		check(not g.lines[el].buses.is_empty() and not g.lines[el].buses[0].lost, "vehicles keep running after the order list changed")
	# passengers with destinations on a line with three stops
	if el >= 0 and g.lines[el].stops.size() >= 2:
		var l3: Dictionary = g.lines[el]
		for q in spots:
			if l3.stops.size() >= 3: break
			var sq: int = w.stop[w.idx(q.x, q.y)]
			if sq < 0: sq = g.build_stop(q, "bus")
			if sq >= 0 and not l3.stops.has(sq): g.line_add_stop(el, sq)
		if l3.stops.size() >= 3:
			var grp: Array = g.board(l3, l3.stops[0], 60)
			var tot := 0; var dset := {}
			for r in grp:
				tot += int(r[0]); dset[int(r[3])] = true
			check(tot == 60 and not dset.has(l3.stops[0]) and not dset.has(-1), "boarding passengers choose destinations on the line (%d groups)" % grp.size())
			var res: Array = g.alight(l3.stops[1], grp, l3)
			var stay := 0
			for r in res[1]: stay += int(r[0])
			check(stay < 60 and stay >= 0 and (grp.size() < 2 or stay > 0), "only passengers for this stop get off (%d stay on board)" % stay)
			# a second line that meets the first at one stop: passengers travel with a change
			var far_stop := -1
			for q in spots:
				var sq2: int = w.stop[w.idx(q.x, q.y)]
				if sq2 < 0: sq2 = g.build_stop(q, "bus")
				if sq2 >= 0 and not l3.stops.has(sq2): far_stop = sq2; break
			if far_stop >= 0:
				var l2i := g.create_line([l3.stops[2], far_stop], "bus")
				if l2i >= 0 and g.add_bus(l2i):
					var grp2: Array = g.board(l3, l3.stops[0], 200)
					var chg := 0
					for r in grp2:
						if int(r[3]) == far_stop and int(r[4]) == l3.stops[2]: chg += int(r[0])
					check(chg > 0, "some passengers plan a trip with a change to another line (%d of 200)" % chg)
					var m1 := g.money
					var res2: Array = g.alight(l3.stops[2], grp2, l3)
					check(g.transfer_count(l3.stops[2]) == chg and g.money > m1, "they get off at the interchange, pay for the first leg and wait (%d)" % g.transfer_count(l3.stops[2]))
					var tb: Array = g.board_transfers(g.lines[l2i], l3.stops[2], 500)
					var tsum := 0
					for r in tb: tsum += int(r[0])
					check(tsum == chg and g.transfer_count(l3.stops[2]) == 0, "the connecting line takes them on to their destination")
			g.rules["destinations"] = false
			check(g.board(l3, l3.stops[0], 10)[0][3] == -1, "destinations can be switched off in the settings")
			g.rules.erase("destinations")
	print("UI RESULT %s (%d)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit()
