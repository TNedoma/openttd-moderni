extends Node3D
## Tranzit: scene setup, tools, input and UI.

enum Tool { INFO, ROAD, STOP, DEPOT, LINE, BULLDOZE, RAIL }

var game: Game
var rig: CameraRig
var tool := Tool.INFO
var drag_start := Vector2i(-1, -1)
var hover := Vector2i(-1, -1)
var line_draft: Array = []
var ghost := MeshInstance3D.new()
var ghost_mesh := ImmediateMesh.new()
var ui: CanvasLayer
var lbl_money: Label
var lbl_date: Label
var lbl_pop: Label
var lbl_hint: Label
var lbl_toast: Label
var info_panel: PanelContainer
var info_label: Label
var lines_panel: PanelContainer
var lines_box: VBoxContainer
var toast_time := 0.0
var tool_buttons := {}
var args: PackedStringArray

var env: Environment
var sun: DirectionalLight3D
var menu: Menu

func _ready() -> void:
	args = OS.get_cmdline_user_args()
	Settings.load_settings()
	_setup_environment()
	Settings.apply(get_viewport(), env, sun)
	var auto := "--test" in args or "--gallery" in args or "--shot" in args
	if auto:
		var seed_value := 7
		for a in args:
			if a.begins_with("--seed="):
				seed_value = int(a.substr(7))
		var gp := {"seed": seed_value, "year": 1990, "towns": 8, "money": 3000000}
		for a in args:
			if a.begins_with("--map="): gp["map"] = a.substr(6)
			if a.begins_with("--climate="): gp["climate"] = int(a.substr(10))
		_start_game(gp)
	else:
		_open_menu(false)
		if "--menushot" in args:
			_menushot()
		else:
			Updater.check(self)
	var ut := Timer.new()
	ut.wait_time = 3600.0; ut.autostart = not auto
	ut.timeout.connect(func(): Updater.check(self))
	add_child(ut)

func _menushot() -> void:
	var names := ["main", "settings", "newgame"]
	for i in 3:
		if i == 1: menu.show_settings()
		if i == 2: menu.show_new_game()
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/menu_%s.png" % names[i])
	menu._on_start()
	await get_tree().create_timer(6.0).timeout
	_open_menu(true)
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/menu_pause.png")
	menu.resume.emit()
	await get_tree().create_timer(1.0).timeout
	print("MENU resumed speed=", game.speed, " menu=", menu)
	get_tree().quit()

func _open_menu(ingame: bool) -> void:
	if menu != null:
		return
	menu = Menu.new(ingame)
	add_child(menu)
	menu.settings_changed.connect(func(): Settings.apply(get_viewport(), env, sun))
	menu.start_game.connect(func(p): _close_menu(); _start_game(p))
	menu.resume.connect(func(): _close_menu(); game.speed = _speed_before)
	menu.to_main_menu.connect(func(): get_tree().reload_current_scene())
	if ingame:
		_speed_before = game.speed
		game.speed = 0.0

var _speed_before := 1.0

func _close_menu() -> void:
	if menu != null:
		menu.queue_free()
		menu = null

func _start_game(p: Dictionary) -> void:
	game = Game.new()
	game.headless = DisplayServer.get_name() == "headless"
	game.traffic = Settings.traffic
	game.money = int(p.money)
	add_child(game)
	game.setup(int(p.seed), int(p.year), int(p.towns), p)
	rig = CameraRig.new(); rig.game = game
	add_child(rig)
	var c: Vector2i = game.towns[0].center if not game.towns.is_empty() else Vector2i(World.NX / 2, World.NZ / 2)
	for t in game.towns:
		if t.pop > game.towns[game.town_of(c)].pop: c = t.center
	rig.look_at_point(game.world.center(c.x, c.y), 240.0)
	ghost.mesh = ghost_mesh
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ghost)
	_build_ui()
	game.money_changed.connect(_update_top)
	game.message.connect(toast)
	_update_top()
	set_tool(Tool.INFO)
	if "--test" in args:
		var bot := preload("res://tests/bot.gd").new()
		add_child(bot)
		bot.run(self)
	elif "--gallery" in args:
		var gal := preload("res://tests/gallery.gd").new()
		add_child(gal)
		gal.run(self)
	elif "--shot" in args:
		_shot()

func _shot() -> void:
	# demo network for screenshots
	var bot := preload("res://tests/bot.gd").new()
	add_child(bot)
	bot.build_demo(self)
	for i in 400:
		game.step(0.05)
	game.refresh_chunks()
	var home: Dictionary = game.towns[0]
	for tt in game.towns:
		if tt.pop > home.pop: home = tt
	if not game.lines.is_empty() and game.world.preset_towns.is_empty():
		home = game.towns[game.town_of(game.stops[game.lines[0].stops[0]].tile)]
	var hc := game.world.center(home.center.x, home.center.y)
	ui.visible = false
	var views := [[hc, 230.0, 34.0, 30.0], [hc + Vector3(15, 0, 10), 70.0, 24.0, -50.0], [hc, 2400.0, 60.0, 0.0]]
	if "--few" in args: views = [[hc, 320.0, 36.0, 30.0], [hc, 2500.0, 62.0, 0.0]]
	if bot.rail_spot != Vector3.ZERO:
		views.append([bot.rail_spot, 60.0, 18.0, 25.0])
	if not game.buses.is_empty():
		views.append([game.buses[0].position, 40.0, 20.0, -40.0])
	views.append([game.world.center(World.NX / 2, World.NZ / 2), 1300.0, 55.0, 20.0])
	game.speed = 0.0
	for i in views.size():
		rig.yaw = deg_to_rad(views[i][3]); rig.pitch = deg_to_rad(views[i][2])
		rig.look_at_point(views[i][0], views[i][1])
		game.focus = rig.target; game.view_dist = rig.dist
		for w8 in 60:
			await get_tree().process_frame
			if game.pending.is_empty() and w8 > 8: break
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/tz_%d.png" % i)
	get_tree().quit()

func _setup_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.52, 0.78)
	sm.sky_horizon_color = Color(0.72, 0.8, 0.88)
	sm.ground_horizon_color = Color(0.72, 0.8, 0.88)
	sm.ground_bottom_color = Color(0.3, 0.35, 0.3)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.78, 0.88)
	env.fog_density = 0.00012
	env.fog_aerial_perspective = 0.15
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	var we := WorldEnvironment.new(); we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -40, 0)
	sun.light_energy = 1.12
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 700.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_blur = 1.5
	add_child(sun)

# ------------------------------------------------------------------ UI

func _panel_style(alpha := 0.82) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.14, alpha)
	sb.corner_radius_top_left = 8; sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8; sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 12; sb.content_margin_right = 12
	sb.content_margin_top = 8; sb.content_margin_bottom = 8
	return sb

func _build_ui() -> void:
	ui = CanvasLayer.new(); add_child(ui)
	var theme := Theme.new()
	theme.default_font_size = 16
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.theme = theme
	ui.add_child(root)
	# top bar
	var top := PanelContainer.new(); top.add_theme_stylebox_override("panel", _panel_style())
	top.set_anchors_preset(Control.PRESET_CENTER_TOP); top.position = Vector2(-560, 8); top.custom_minimum_size = Vector2(1120, 0)
	root.add_child(top)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 22); top.add_child(hb)
	lbl_money = Label.new(); lbl_date = Label.new(); lbl_pop = Label.new()
	for l in [lbl_money, lbl_date, lbl_pop]:
		hb.add_child(l)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(sp)
	for s in [["❚❚", 0.0], ["▶", 1.0], ["▶▶", 3.0], ["▶▶▶", 8.0]]:
		var b := Button.new(); b.text = s[0]; b.flat = false
		var v: float = s[1]
		b.pressed.connect(func(): game.speed = v)
		hb.add_child(b)
	var ub := Button.new(); ub.text = "Vyhledat aktualizaci"
	ub.tooltip_text = "Verze %s. Hra se sama ptá při spuštění a pak každou hodinu." % Updater.version()
	ub.pressed.connect(func(): toast("Hledám aktualizaci..."); Updater.check(self, true))
	hb.add_child(ub)
	var mb := Button.new(); mb.text = "Menu"
	mb.pressed.connect(func(): _open_menu(true))
	hb.add_child(mb)
	# bottom toolbar
	var bot := PanelContainer.new(); bot.add_theme_stylebox_override("panel", _panel_style())
	bot.set_anchors_preset(Control.PRESET_CENTER_BOTTOM); bot.position = Vector2(-430, -64)
	root.add_child(bot)
	var tb := HBoxContainer.new(); tb.add_theme_constant_override("separation", 8); bot.add_child(tb)
	for t in [[Tool.INFO, "Výběr (Esc)"], [Tool.ROAD, "Silnice (R)"], [Tool.RAIL, "Koleje (T)"], [Tool.STOP, "Zastávka (Z)"], [Tool.DEPOT, "Depo (P)"], [Tool.LINE, "Nová linka (L)"], [Tool.BULLDOZE, "Bourat (B)"]]:
		var b := Button.new(); b.text = t[1]; b.toggle_mode = true
		var tv: int = t[0]
		b.pressed.connect(func(): set_tool(tv))
		tb.add_child(b); tool_buttons[tv] = b
	var bl := Button.new(); bl.text = "Linky a autobusy (K)"
	bl.pressed.connect(func(): toggle_lines())
	tb.add_child(bl)
	# hint
	lbl_hint = Label.new(); lbl_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM); lbl_hint.position = Vector2(-430, -100)
	lbl_hint.add_theme_color_override("font_outline_color", Color.BLACK); lbl_hint.add_theme_constant_override("outline_size", 6)
	root.add_child(lbl_hint)
	# toast
	lbl_toast = Label.new(); lbl_toast.set_anchors_preset(Control.PRESET_CENTER_TOP); lbl_toast.position = Vector2(-300, 70)
	lbl_toast.custom_minimum_size = Vector2(600, 0); lbl_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_toast.add_theme_color_override("font_color", Color(1, 0.92, 0.6))
	lbl_toast.add_theme_color_override("font_outline_color", Color.BLACK); lbl_toast.add_theme_constant_override("outline_size", 7)
	lbl_toast.add_theme_font_size_override("font_size", 18)
	root.add_child(lbl_toast)
	# info panel
	info_panel = PanelContainer.new(); info_panel.add_theme_stylebox_override("panel", _panel_style())
	info_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT); info_panel.position = Vector2(-330, 70); info_panel.custom_minimum_size = Vector2(310, 0)
	info_label = Label.new(); info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_panel.add_child(info_label); info_panel.visible = false
	root.add_child(info_panel)
	# lines panel
	lines_panel = PanelContainer.new(); lines_panel.add_theme_stylebox_override("panel", _panel_style(0.9))
	lines_panel.set_anchors_preset(Control.PRESET_TOP_LEFT); lines_panel.position = Vector2(12, 70); lines_panel.custom_minimum_size = Vector2(430, 0)
	lines_box = VBoxContainer.new(); lines_panel.add_child(lines_box); lines_panel.visible = false
	root.add_child(lines_panel)

func _update_top() -> void:
	lbl_money.text = "Peníze: " + Game.fmt_money(game.money)
	lbl_date.text = game.date_string()
	lbl_pop.text = "Obyvatel: %d   Přepraveno: %d" % [game.total_pop(), game.delivered_total]

func toast(t: String) -> void:
	if lbl_toast == null:
		var dlg := AcceptDialog.new()
		dlg.title = "Tranzit"; dlg.dialog_text = t
		add_child(dlg); dlg.popup_centered()
		return
	lbl_toast.text = t; toast_time = 5.0

func set_tool(t: int) -> void:
	tool = t
	for k in tool_buttons:
		tool_buttons[k].button_pressed = (k == t)
	drag_start = Vector2i(-1, -1)
	if t != Tool.LINE:
		line_draft.clear()
	var hints := {
		Tool.INFO: "Esc = menu. Klikni na budovu nebo zastávku. Kamera: pravé tlačítko posun, prostřední tlačítko otáčení, kolečko zoom, WASD, Q/E.",
		Tool.ROAD: "Silnice: táhni levým tlačítkem z políčka na políčko (%s za políčko)." % Game.fmt_money(Game.ROAD_COST),
		Tool.STOP: "Zastávka: klikni na rovný úsek silnice (%s). Obsluhuje okolí 4 políček." % Game.fmt_money(Game.STOP_COST),
		Tool.DEPOT: "Depo: klikni na volný pozemek vedle silnice (%s)." % Game.fmt_money(Game.DEPOT_COST),
		Tool.LINE: "Nová linka: klikej na zastávky v pořadí, klávesa Enter linku vytvoří.",
		Tool.BULLDOZE: "Bourání: klikni na silnici, koleje, zastávku nebo budovu.",
		Tool.RAIL: "Koleje: táhni levým tlačítkem (%s za políčko). Vlaky přijdou v další verzi." % Game.fmt_money(Game.RAIL_COST),
	}
	lbl_hint.text = hints[t]

func toggle_lines() -> void:
	lines_panel.visible = not lines_panel.visible
	_refresh_lines()

func _refresh_lines() -> void:
	for c in lines_box.get_children():
		c.queue_free()
	var title := Label.new(); title.text = "Linky"; title.add_theme_font_size_override("font_size", 20)
	lines_box.add_child(title)
	var any := false
	for li in game.lines.size():
		var l: Dictionary = game.lines[li]
		if not l.alive:
			continue
		any = true
		var row := HBoxContainer.new()
		var sw := ColorRect.new(); sw.custom_minimum_size = Vector2(14, 14)
		var cc: PackedStringArray = l.colour.split(",")
		sw.color = Color(float(cc[0]), float(cc[1]), float(cc[2]))
		row.add_child(sw)
		var lb := Label.new()
		var profit := 0
		for b in l.buses:
			profit += b.profit_year
		lb.text = "%s: %d zast., %d bus., tržby %s" % [l.name, l.stops.size(), l.buses.size(), Game.fmt_money(profit)]
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lb)
		var add := Button.new(); add.text = "+ bus"
		var rem := Button.new(); rem.text = "− bus"
		var liv := li
		add.pressed.connect(func(): game.add_bus(liv); _refresh_lines())
		rem.pressed.connect(func(): game.remove_bus(liv); _refresh_lines())
		row.add_child(add); row.add_child(rem)
		lines_box.add_child(row)
	if not any:
		var e := Label.new(); e.text = "Zatím žádné linky. Postav zastávky a depo,\npak nástrojem Nová linka klikej na zastávky."
		lines_box.add_child(e)
	var m := game.best_model()
	var info := Label.new()
	info.text = "Nový autobus: %s, %d míst, %d km/h, %s" % [m.name, m.cap, int(m.speed), Game.fmt_money(m.price)]
	info.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	lines_box.add_child(info)

# ------------------------------------------------------------------ input

func _pick_tile(mp: Vector2) -> Vector2i:
	var cam := rig.cam
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	var t := 0.0
	var prev_above := true
	for i in 3000:
		var p := o + d * t
		var h := maxf(game.world.height_at(p.x, p.z), World.SEA)
		if p.y <= h:
			# refine
			var lo := t - 2.0; var hi := t
			for k in 12:
				var mid := (lo + hi) * 0.5
				var q := o + d * mid
				if q.y <= maxf(game.world.height_at(q.x, q.z), World.SEA): hi = mid
				else: lo = mid
			var hit := o + d * hi
			return Vector2i(int(floor(hit.x / World.TS)), int(floor(hit.z / World.TS)))
		t += 2.0
	return Vector2i(-1, -1)

func _unhandled_input(e: InputEvent) -> void:
	if game == null or menu != null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				if tool != Tool.INFO or info_panel.visible:
					set_tool(Tool.INFO); info_panel.visible = false
				else:
					_open_menu(true)
			KEY_R: set_tool(Tool.ROAD)
			KEY_Z: set_tool(Tool.STOP)
			KEY_T: set_tool(Tool.RAIL)
			KEY_P: set_tool(Tool.DEPOT)
			KEY_L: set_tool(Tool.LINE)
			KEY_B: set_tool(Tool.BULLDOZE)
			KEY_K: toggle_lines()
			KEY_ENTER, KEY_KP_ENTER: _finish_line()
			KEY_SPACE: game.speed = 0.0 if game.speed > 0.0 else 1.0
	if e is InputEventMouseMotion:
		hover = _pick_tile(e.position)
		_update_ghost()
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var t := _pick_tile(e.position)
		if e.pressed:
			_click(t)
		elif (tool == Tool.ROAD or tool == Tool.RAIL) and drag_start.x >= 0:
			if t.x >= 0:
				if tool == Tool.ROAD:
					game.build_road(drag_start, t)
				else:
					game.build_rail(drag_start, t)
			drag_start = Vector2i(-1, -1)
			_update_ghost()

func _click(t: Vector2i) -> void:
	if not game.world.inside(t.x, t.y):
		return
	match tool:
		Tool.ROAD, Tool.RAIL:
			drag_start = t
		Tool.STOP:
			if game.build_stop(t) >= 0:
				toast("Zastávka postavena.")
		Tool.DEPOT:
			if game.build_depot(t) >= 0:
				toast("Depo postaveno. Teď vytvoř linku a přidej autobusy.")
		Tool.BULLDOZE:
			game.bulldoze(t)
		Tool.LINE:
			var si := game.world.stop[game.world.idx(t.x, t.y)]
			if si < 0:
				toast("Klikni na zastávku.")
			elif line_draft.is_empty() or line_draft[line_draft.size() - 1] != si:
				line_draft.append(si)
				toast("Linka: %d zastávek. Další zastávka, nebo Enter pro dokončení." % line_draft.size())
		Tool.INFO:
			_show_info(t)
	_update_top()

func _finish_line() -> void:
	if tool != Tool.LINE:
		return
	var li := game.create_line(line_draft)
	if li >= 0:
		toast("%s vytvořena. Přidej autobusy v okně Linky (K)." % game.lines[li].name)
		if game.add_bus(li):
			toast("%s vytvořena a vyjel první autobus." % game.lines[li].name)
		lines_panel.visible = true
		_refresh_lines()
	line_draft.clear()

func _show_info(t: Vector2i) -> void:
	var w := game.world
	var i := w.idx(t.x, t.y)
	var txt := ""
	if w.stop[i] >= 0:
		var s: Dictionary = game.stops[w.stop[i]]
		txt = "%s\nČeká cestujících: %d\nObyvatel v dosahu: %d\n%s" % [s.name, s.waiting, s.catchment, "Přijímá cestující" if s.accepts else "Málo obyvatel, cestující tu nevystoupí"]
	elif w.building[i] >= 0:
		var b: Dictionary = w.buildings[w.building[i]]
		var tn: Dictionary = game.towns[b.town]
		const KN := {"house": "Rodinný dům", "apartment": "Bytový dům", "shop": "Obchody a byty", "office": "Kancelářská věž"}
		txt = "%s\n%s, %d podl.\nLidí: %d\n\nMěsto %s: %d obyvatel" % [tn.name, KN.get(b.kind, b.kind), b.floors, b.pop, tn.name, tn.pop]
	else:
		var ti := game.town_of(t)
		if ti >= 0:
			var tn: Dictionary = game.towns[ti]
			txt = "Nejbližší město: %s\nObyvatel: %d\nVýška terénu: %.1f m" % [tn.name, tn.pop, w.tile_h(t.x, t.y)]
	info_label.text = txt
	info_panel.visible = txt != ""

func _update_ghost() -> void:
	ghost_mesh.clear_surfaces()
	var tiles: Array = []
	var ok := true
	if tool == Tool.RAIL and drag_start.x >= 0 and hover.x >= 0:
		tiles = game.world.plan_road(drag_start, hover)
		ok = game.world.rail_path_ok(tiles)
		lbl_hint.text = "Koleje: %d políček" % tiles.size()
	elif tool == Tool.ROAD and drag_start.x >= 0 and hover.x >= 0:
		tiles = game.world.plan_road(drag_start, hover)
		ok = game.world.road_path_ok(tiles)
		lbl_hint.text = "Silnice: %d políček, cena %s" % [tiles.size(), Game.fmt_money(game.road_cost(drag_start, hover))]
	elif tool != Tool.INFO and hover.x >= 0 and game.world.inside(hover.x, hover.y):
		tiles = [hover]
	if tiles.is_empty():
		return
	ghost_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, Mats.get_mat("ghost_ok" if ok else "ghost_bad"))
	for p in tiles:
		var x0: float = p.x * World.TS + 0.4; var z0: float = p.y * World.TS + 0.4
		var x1: float = x0 + World.TS - 0.8; var z1: float = z0 + World.TS - 0.8
		var q := [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
		for k in 4:
			q[k].y = maxf(game.world.height_at(q[k].x, q[k].z), World.SEA) + 0.35
		for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
			ghost_mesh.surface_add_vertex(v)
	ghost_mesh.surface_end()

func _process(delta: float) -> void:
	if game == null:
		return
	game.focus = rig.target; game.view_dist = rig.dist
	if toast_time > 0.0:
		toast_time -= delta
		if toast_time <= 0.0:
			lbl_toast.text = ""
	if Engine.get_process_frames() % 15 == 0:
		_update_top()
		if lines_panel.visible and Engine.get_process_frames() % 120 == 0:
			_refresh_lines()
