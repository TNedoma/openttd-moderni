extends Node3D
## Tranzit: scene setup, tools, input and UI.

enum Tool { INFO, ROAD, STOP, DEPOT, LINE, BULLDOZE, RAIL, STATION, RDEPOT }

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
	if DisplayServer.get_name() != "headless":
		add_child(Sound.new())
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
	elif not pending_start.is_empty():
		var ps := pending_start
		pending_start = {}
		_start_game(ps)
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
	_pick_cat("road")
	for ind in game.industries:
		if ind.kind == "farm": rig.yaw = 0.6; rig.pitch = 0.6; rig.look_at_point(game.world.center(ind.tile.x + 1, ind.tile.y + 1), 70.0); break
	await get_tree().create_timer(6.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/menu_game.png")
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
	menu.start_game.connect(func(p): _close_menu(); _begin(p))
	menu.save_game.connect(func(n): toast("Hra uložena: %s" % n if SaveGame.save(game, n) else "Uložení se nepovedlo."))
	menu.resume.connect(func(): _close_menu(); game.speed = _speed_before)
	menu.to_main_menu.connect(func(): get_tree().reload_current_scene())
	if ingame:
		_speed_before = game.speed
		game.speed = 0.0

var _speed_before := 1.0
static var pending_start := {}

## Start a game; when one is already running, reload the scene first.
func _begin(p: Dictionary) -> void:
	if game == null:
		_start_game(p)
	else:
		pending_start = p
		get_tree().reload_current_scene()

func _close_menu() -> void:
	if menu != null:
		menu.queue_free()
		menu = null

func _start_game(p: Dictionary) -> void:
	game = Game.new()
	game.headless = DisplayServer.get_name() == "headless"
	game.traffic = Settings.traffic
	game.money = int(p.get("money", 3000000))
	add_child(game)
	if p.has("load"):
		SaveGame.restore(game, p.load)
	else:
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
	game.sfx.connect(func(n): Sound.play(n))
	if Sound.inst != null: Sound.inst.game = game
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
	if "--train" in args:
		bot._test_trains(game)
		for i in 900: game.step(0.05)
		if not game.trains.is_empty():
			var tv: Train = game.trains[0]
			views = [[tv.position, 75.0, 24.0, 35.0], [tv.position, 190.0, 40.0, -30.0]]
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

var cat_bar: HBoxContainer
var sub_bar: HBoxContainer
var sub_panel: PanelContainer
var fin_panel: PanelContainer
var fin_label: Label
var view_panel: PanelContainer
var line_kind := "bus"
var cur_cat := ""
## Categories of the top toolbar: [id, icon, tooltip, tools]; a tool is [Tool, icon, tooltip, line kind]
var CATS := [
	["select", "select", "Výběr a informace (Esc)", []],
	["road", "road", "Silniční doprava", [[Tool.ROAD, "road", "Silnice – táhni myší, i šikmo (R)", ""], [Tool.STOP, "stop", "Zastávka / nákladní rampa (Z)", ""], [Tool.DEPOT, "depot", "Depo (P)", ""], [Tool.LINE, "bus", "Nová autobusová linka (L)", "bus"], [Tool.LINE, "truck", "Nová nákladní linka (N)", "truck"]]],
	["rail", "train", "Železnice", [[Tool.RAIL, "rail", "Koleje – táhni myší, i šikmo (T)", ""], [Tool.STATION, "stop", "Nádraží – táhni po rovné koleji", ""], [Tool.RDEPOT, "depot", "Vlakové depo – klikni na kolej (doplňování paliva)", ""], [Tool.LINE, "train", "Nová vlaková linka – klikej na nádraží", "train"]]],
	["tram", "tram", "Tramvaje (připravuje se)", []],
	["metro", "metro", "Metro (připravuje se)", []],
	["ship", "ship", "Lodě (připravuje se)", []],
	["plane", "plane", "Letadla (připravuje se)", []],
	["bulldoze", "bulldoze", "Bourání (B)", []],
	["lines", "lines", "Linky a vozidla (K)", []],
	["money", "money", "Finance a daně (F)", []],
	["eye", "eye", "Průhlednost a zobrazení (V)", []],
	["menu", "menu", "Menu (Esc)", []],
]

func _pin_right(c: Control, width: float, top: float) -> void:
	c.anchor_left = 1.0; c.anchor_right = 1.0; c.anchor_top = 0.0; c.anchor_bottom = 0.0
	c.offset_left = -width - 8.0; c.offset_right = -8.0; c.offset_top = top
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN

func _icon_button(icon: String, tip: String, size := 46) -> Button:
	var b := Button.new()
	b.icon = Icons.tex(icon); b.expand_icon = true
	b.custom_minimum_size = Vector2(size, size)
	b.tooltip_text = tip
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	return b

func _build_ui() -> void:
	ui = CanvasLayer.new(); add_child(ui)
	var theme := Theme.new()
	theme.default_font_size = 16
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.theme = theme
	ui.add_child(root)
	# top toolbar with icons
	var top := PanelContainer.new(); top.add_theme_stylebox_override("panel", _panel_style())
	top.position = Vector2(8, 8)
	root.add_child(top)
	cat_bar = HBoxContainer.new(); cat_bar.add_theme_constant_override("separation", 4); top.add_child(cat_bar)
	for c in CATS:
		var b := _icon_button(c[1], c[2])
		var cid: String = c[0]
		b.pressed.connect(func(): _pick_cat(cid))
		cat_bar.add_child(b); tool_buttons[cid] = b
	# second row: tools of the chosen category
	sub_panel = PanelContainer.new(); sub_panel.add_theme_stylebox_override("panel", _panel_style())
	sub_panel.position = Vector2(8, 74); sub_panel.visible = false
	root.add_child(sub_panel)
	sub_bar = HBoxContainer.new(); sub_bar.add_theme_constant_override("separation", 4); sub_panel.add_child(sub_bar)
	# status: money, date, speed
	var st := PanelContainer.new(); st.add_theme_stylebox_override("panel", _panel_style())
	_pin_right(st, 470, 8)
	root.add_child(st)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 16); st.add_child(hb)
	lbl_money = Label.new(); lbl_date = Label.new(); lbl_pop = Label.new()
	lbl_money.add_theme_font_size_override("font_size", 19)
	for l in [lbl_money, lbl_date]:
		hb.add_child(l)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(sp)
	for sdef in [["❚❚", 0.0], ["▶", 1.0], ["▶▶", 3.0], ["▶▶▶", 8.0]]:
		var sb := Button.new(); sb.text = sdef[0]; sb.focus_mode = Control.FOCUS_NONE
		var v: float = sdef[1]
		sb.pressed.connect(func(): game.speed = v)
		hb.add_child(sb)
	_pin_right(lbl_pop, 470, 58)
	lbl_pop.add_theme_color_override("font_outline_color", Color.BLACK); lbl_pop.add_theme_constant_override("outline_size", 6)
	root.add_child(lbl_pop)
	# hint
	lbl_hint = Label.new(); lbl_hint.anchor_top = 1.0; lbl_hint.anchor_bottom = 1.0; lbl_hint.offset_left = 12; lbl_hint.offset_top = -34
	lbl_hint.add_theme_color_override("font_outline_color", Color.BLACK); lbl_hint.add_theme_constant_override("outline_size", 6)
	root.add_child(lbl_hint)
	# toast
	lbl_toast = Label.new(); lbl_toast.anchor_left = 0.5; lbl_toast.anchor_right = 0.5; lbl_toast.offset_left = -350; lbl_toast.offset_right = 350; lbl_toast.offset_top = 132; lbl_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_toast.add_theme_color_override("font_color", Color(1, 0.92, 0.6))
	lbl_toast.add_theme_color_override("font_outline_color", Color.BLACK); lbl_toast.add_theme_constant_override("outline_size", 7)
	lbl_toast.add_theme_font_size_override("font_size", 18)
	root.add_child(lbl_toast)
	# info panel
	info_panel = PanelContainer.new(); info_panel.add_theme_stylebox_override("panel", _panel_style())
	_pin_right(info_panel, 340, 90)
	info_label = Label.new(); info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_panel.add_child(info_label); info_panel.visible = false
	root.add_child(info_panel)
	# lines panel
	lines_panel = PanelContainer.new(); lines_panel.add_theme_stylebox_override("panel", _panel_style(0.92))
	lines_panel.position = Vector2(8, 140); lines_panel.custom_minimum_size = Vector2(560, 0)
	lines_box = VBoxContainer.new(); lines_panel.add_child(lines_box); lines_panel.visible = false
	root.add_child(lines_panel)
	# finance panel
	fin_panel = PanelContainer.new(); fin_panel.add_theme_stylebox_override("panel", _panel_style(0.94))
	fin_panel.anchor_left = 0.5; fin_panel.anchor_right = 0.5; fin_panel.offset_left = -300; fin_panel.offset_right = 300; fin_panel.offset_top = 150
	var fvb := VBoxContainer.new(); fin_panel.add_child(fvb)
	fin_label = Label.new(); fvb.add_child(fin_label); fin_panel.visible = false
	var fhb := HBoxContainer.new(); fvb.add_child(fhb)
	var bl1 := Button.new(); bl1.text = "Půjčit 500 000 Kč"; bl1.pressed.connect(func(): game.take_loan(500000); _refresh_fin())
	var bl2 := Button.new(); bl2.text = "Splatit 500 000 Kč"; bl2.pressed.connect(func(): game.repay_loan(500000); _refresh_fin())
	fhb.add_child(bl1); fhb.add_child(bl2)
	root.add_child(fin_panel)
	# view panel (transparency)
	view_panel = PanelContainer.new(); view_panel.add_theme_stylebox_override("panel", _panel_style(0.94))
	view_panel.position = Vector2(8, 140); view_panel.visible = false
	var vv := VBoxContainer.new(); view_panel.add_child(vv)
	var vt := Label.new(); vt.text = "Zobrazení"; vt.add_theme_font_size_override("font_size", 20); vv.add_child(vt)
	for o in [["Průhledné budovy", "bld"], ["Skrýt stromy", "trees"], ["Skrýt popisky", "labels"], ["Skrýt auta ve městech", "cars"]]:
		var cb := CheckButton.new(); cb.text = o[0]
		var key: String = o[1]
		cb.toggled.connect(func(on): _set_view(key, on))
		vv.add_child(cb)
	root.add_child(view_panel)

func _set_view(key: String, on: bool) -> void:
	match key:
		"bld": game.set_buildings_transparent(on)
		"trees": game.hide_trees = on; for k in game.tree_nodes: game.tree_nodes[k].visible = not on
		"cars": for c in game.cars: c.visible = not on
		"labels":
			for s in game.stops:
				if s.alive and s.has("label"): s.label.visible = not on
			for ind in game.industries:
				if ind.has("label"): ind.label.visible = not on
			for tw in game.towns:
				if tw.has("label"): tw.label.visible = not on

func _pick_cat(cid: String) -> void:
	Sound.play("click", -10.0)
	for k in tool_buttons:
		tool_buttons[k].button_pressed = false
	match cid:
		"select": set_tool(Tool.INFO); _show_sub("")
		"bulldoze": _show_sub(""); set_tool(Tool.BULLDOZE)
		"lines": toggle_lines()
		"money": _toggle_fin()
		"eye": view_panel.visible = not view_panel.visible; lines_panel.visible = false
		"menu": _open_menu(true)
		_:
			_show_sub(cid)
			if cur_cat == "": toast("Tento druh dopravy se připravuje.")
	if cur_cat != "" and tool_buttons.has(cur_cat): tool_buttons[cur_cat].button_pressed = true
	elif tool == Tool.BULLDOZE: tool_buttons["bulldoze"].button_pressed = true
	elif tool == Tool.INFO: tool_buttons["select"].button_pressed = true

func _show_sub(cid: String) -> void:
	for ch in sub_bar.get_children(): ch.queue_free()
	cur_cat = ""
	sub_panel.visible = false
	for c in CATS:
		if c[0] == cid and not c[3].is_empty():
			cur_cat = cid
			sub_panel.visible = true
			for t in c[3]:
				var b := _icon_button(t[1], t[2], 42)
				var tv: int = t[0]; var lk: String = t[3]
				b.toggle_mode = false
				b.pressed.connect(func():
					if lk != "": line_kind = lk
					set_tool(tv))
				sub_bar.add_child(b)

var train_dlg: PanelContainer

## Choose locomotives and wagons; shows weight, power and acceleration of the planned train.
func _train_dialog(li: int) -> void:
	if train_dlg != null: train_dlg.queue_free()
	train_dlg = PanelContainer.new(); train_dlg.add_theme_stylebox_override("panel", _panel_style(0.96))
	train_dlg.anchor_left = 0.5; train_dlg.anchor_right = 0.5; train_dlg.offset_left = -330; train_dlg.offset_right = 330; train_dlg.offset_top = 160
	lines_panel.get_parent().add_child(train_dlg)
	var vb := VBoxContainer.new(); train_dlg.add_child(vb)
	var title := Label.new(); title.text = "Nový vlak – %s" % game.lines[li].name; title.add_theme_font_size_override("font_size", 20); vb.add_child(title)
	var locos: Array = Train.loco_models(game.year)
	var lo := OptionButton.new()
	for m in locos: lo.add_item("%s – %d kW, %d t, %d km/h, %s" % [m.name, int(m.power), int(m.mass), int(m.vmax), Game.fmt_money(int(m.price * game.cost_index()))])
	var nl := SpinBox.new(); nl.min_value = 1; nl.max_value = 3; nl.value = 1; nl.prefix = "lokomotiv: "
	var wo := OptionButton.new()
	for wm in Train.WAGONS: wo.add_item("%s – prázdný %d t, pojme %d %s, %s" % [wm.name, int(wm.tare), wm.cap, "cestujících" if wm.cargo[0] == "pass" else "t", Game.fmt_money(int(wm.price * game.cost_index()))])
	var nw := SpinBox.new(); nw.min_value = 1; nw.max_value = 30; nw.value = 4; nw.prefix = "vagonů: "
	var info := Label.new()
	for c in [lo, nl, wo, nw, info]: vb.add_child(c)
	var upd := func():
		if locos.is_empty():
			info.text = "V tomto roce není dostupná žádná lokomotiva."; return
		var t := Train.new(); t.loco = locos[lo.selected]; t.n_locos = int(nl.value); t.wagon = Train.WAGONS[wo.selected]
		for i in int(nw.value): t.wagons.append({"pass": [], "load": []})
		var me := t.empty_mass_t(); var ae := t.acceleration(5.0) / Train.TIME_SCALE
		var full := float(t.wagon.cap) * (Train.PASSENGER_KG / 1000.0 if t.wagon.cargo[0] == "pass" else 1.0) * t.wagons.size()
		for wg in t.wagons:
			if t.wagon.cargo[0] == "pass": wg.pass = [[t.wagon.cap, Vector2i.ZERO, 0]]
			else: wg.load = [t.wagon.cargo[0], t.wagon.cap, Vector2i.ZERO, 0]
		var af := t.acceleration(5.0) / Train.TIME_SCALE
		info.text = "Hmotnost prázdného vlaku: %d t, plného: %d t (náklad %d t)\nRozjezd prázdný %.2f m/s², plný %.2f m/s²%s\nBrzdění prázdný 0,90 m/s², plný %.2f m/s² (počet lokomotiv ho nemění)\nDélka %d m, nejvyšší rychlost %d km/h\nCena: %s" % [int(me), int(me + full), int(full), ae, af, "  – POZOR: plný vlak se sotva rozjede, přidej lokomotivu" if af < 0.05 else "", t.braking() / Train.TIME_SCALE, int(t.length_m()), int(t.vmax() * 3.6), Game.fmt_money(int((int(t.loco.price) * t.n_locos + int(t.wagon.price) * t.wagons.size()) * game.cost_index()))]
		t.free()
	lo.item_selected.connect(func(_i): upd.call()); wo.item_selected.connect(func(_i): upd.call())
	nl.value_changed.connect(func(_v): upd.call()); nw.value_changed.connect(func(_v): upd.call())
	upd.call()
	var hb := HBoxContainer.new(); vb.add_child(hb)
	var buy := Button.new(); buy.text = "Koupit vlak"
	buy.pressed.connect(func():
		if not locos.is_empty() and game.add_train(li, locos[lo.selected], int(nl.value), Train.WAGONS[wo.selected], int(nw.value)):
			train_dlg.queue_free(); train_dlg = null; _refresh_lines())
	var cancel := Button.new(); cancel.text = "Zavřít"
	cancel.pressed.connect(func(): train_dlg.queue_free(); train_dlg = null)
	hb.add_child(buy); hb.add_child(cancel)

func _toggle_fin() -> void:
	fin_panel.visible = not fin_panel.visible
	_refresh_fin()

func _refresh_fin() -> void:
	if not fin_panel.visible:
		return
	var l: Dictionary = game.ledger
	var tc: Dictionary = game.tax_calc(l)
	var f := func(v) -> String: return Game.fmt_money(int(v))
	var t := "FINANCE – rok %d (průběžně)\n\n" % game.year
	t += "Tržby z přepravy:            %s\nNáklady – provoz vozidel:    %s\nNáklady – údržba a správa:   %s\nNáklady – ostatní:           %s\nOdpisy majetku:              %s\n" % [f.call(l.income), f.call(l.running), f.call(l.maintenance), f.call(l.other), f.call(tc.depreciation)]
	t += "Hospodářský výsledek:        %s\nUplatněná ztráta z minulých let: %s\nZáklad daně (na tisíce dolů): %s\nDaň z příjmů 21 %%:           %s\n\n" % [f.call(tc.profit), f.call(tc.loss_used), f.call(tc.base), f.call(tc.tax)]
	t += "Investice letos – infrastruktura: %s, vozidla: %s\n(investice se do nákladů počítají postupně: vozidla 5 let, stavby 30 let)\n" % [f.call(l.infra), f.call(l.vehicles)]
	if not game.ledger_last.is_empty():
		var c: Dictionary = game.ledger_last.calc
		t += "\nRok %d: tržby %s, výsledek %s, daň %s%s\n" % [game.ledger_last.year, f.call(game.ledger_last.income), f.call(c.profit), f.call(c.tax), "  (splatná 1. dubna)" if game.tax_due > 0 else ""]
	t += "\nCeny rostou: náklady %d %%, jízdné %d %% proti začátku hry.\n" % [int(game.cost_index() * 100), int(game.fare_index() * 100)]
	t += "\nBURZA: hodnocení firmy %d / 100, kurz akcie %s, nehod celkem %d\nPojištění vozidel: %.0f %% základní sazby (horší hodnocení = dražší)\nÚvěr: %s z limitu %s, úrok %.1f %% ročně" % [int(game.rating), Game.fmt_money(game.share_price()), game.accidents, game.insurance_factor() * 100.0, f.call(game.loan), f.call(game.loan_limit()), game.loan_rate() * 100.0]
	fin_label.text = t

func _update_top() -> void:
	lbl_money.text = Game.fmt_money(game.money)
	lbl_date.text = game.date_string()
	lbl_pop.text = "Obyvatel: %d   Cestujících: %d   Náklad: %d t" % [game.total_pop(), game.delivered_total, game.delivered_cargo]

func toast(t: String) -> void:
	if lbl_toast == null:
		var dlg := AcceptDialog.new()
		dlg.title = "Tranzit"; dlg.dialog_text = t
		add_child(dlg); dlg.popup_centered()
		return
	lbl_toast.text = t; toast_time = 5.0

func set_tool(t: int) -> void:
	tool = t
	drag_start = Vector2i(-1, -1)
	if t != Tool.LINE:
		line_draft.clear()
	var hints := {
		Tool.INFO: "Klikni na budovu, zastávku nebo průmysl. Kamera: pravé tlačítko posun, prostřední otáčení, kolečko zoom.",
		Tool.ROAD: "Silnice: táhni levým tlačítkem (%s za políčko)." % Game.fmt_money(int(Game.ROAD_COST * game.cost_index())),
		Tool.STOP: "Zastávka: klikni na rovný úsek silnice (%s). Obsluhuje domy i průmysl do 4 políček." % Game.fmt_money(int(Game.STOP_COST * game.cost_index())),
		Tool.DEPOT: "Depo: klikni na volný pozemek vedle silnice (%s)." % Game.fmt_money(int(Game.DEPOT_COST * game.cost_index())),
		Tool.LINE: "%s: klikej na zastávky v pořadí, Enter linku vytvoří." % {"bus": "Autobusová linka", "truck": "Nákladní linka", "train": "Vlaková linka (klikej na nádraží)"}[line_kind],
		Tool.BULLDOZE: "Bourání: klikni na silnici, koleje, zastávku nebo budovu.",
		Tool.RAIL: "Koleje: táhni levým tlačítkem (%s za políčko). Vlaky zvládnou oblouky nejvýš 45°." % Game.fmt_money(int(Game.RAIL_COST * game.cost_index())),
		Tool.STATION: "Nádraží: táhni po rovné koleji (%s za políčko). Souběžná kolej vedle nádraží se k němu připojí." % Game.fmt_money(int(Game.STATION_COST * game.cost_index())),
		Tool.RDEPOT: "Vlakové depo: klikni na kolej (%s). Parní a dieselové vlaky tu doplňují palivo." % Game.fmt_money(int(Game.RAIL_DEPOT_COST * game.cost_index())),
	}
	lbl_hint.text = hints[t]
	if tool_buttons.has("select"):
		tool_buttons["select"].button_pressed = t == Tool.INFO
		tool_buttons["bulldoze"].button_pressed = t == Tool.BULLDOZE

func toggle_lines() -> void:
	lines_panel.visible = not lines_panel.visible
	view_panel.visible = false
	_refresh_lines()

func _refresh_lines() -> void:
	for c in lines_box.get_children():
		c.queue_free()
	var title := Label.new(); title.text = "Linky a vozidla"; title.add_theme_font_size_override("font_size", 20)
	lines_box.add_child(title)
	var any := false
	for li in game.lines.size():
		var l: Dictionary = game.lines[li]
		if not l.alive:
			continue
		any = true
		var row := HBoxContainer.new()
		var sw := TextureRect.new(); sw.texture = Icons.tex({"bus": "bus", "truck": "truck", "train": "train"}[l.kind], 48); sw.custom_minimum_size = Vector2(26, 26)
		sw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; sw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(sw)
		var lb := Label.new()
		var profit := 0
		for b in l.buses:
			profit += b.profit_year
		lb.text = "%s: %d zast., %d voz., tržby %s" % [l.name, l.stops.size(), l.buses.size(), Game.fmt_money(profit)]
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lb)
		var liv := li
		if l.kind == "train":
			var tb := Button.new(); tb.text = "+ vlak"
			tb.pressed.connect(func(): _train_dialog(liv))
			var tr2 := Button.new(); tr2.text = "− vlak"
			tr2.pressed.connect(func(): game.remove_bus(liv); _refresh_lines())
			row.add_child(tb); row.add_child(tr2)
			lines_box.add_child(row)
			for tv in l.buses:
				var tl := Label.new()
				tl.text = "      %d× %s + %d× %s: %d t, %d km/h, palivo %s" % [tv.n_locos, tv.loco.name, tv.wagons.size(), tv.wagon.name, int(tv.mass_t()), int(tv.speed * 3.6), ("%d %%" % int(100.0 * tv.fuel / maxf(1.0, float(tv.loco.tank) * tv.n_locos))) if tv.loco.fuel != "electric" else "elektřina"]
				tl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9)); tl.add_theme_font_size_override("font_size", 14)
				lines_box.add_child(tl)
			continue
		var buy := MenuButton.new(); buy.text = "+ vozidlo"; buy.flat = false
		var models: Array = game.current_models(l.kind)
		for mi in models.size():
			buy.get_popup().add_item("%s – %d %s, %d km/h, %s" % [models[mi].name, models[mi].cap, "míst" if l.kind == "bus" else "t", int(models[mi].speed), Game.fmt_money(int(models[mi].price * game.cost_index()))], mi)
		buy.get_popup().id_pressed.connect(func(id): game.add_bus(liv, models[id]); _refresh_lines())
		var rem := Button.new(); rem.text = "− vozidlo"
		rem.pressed.connect(func(): game.remove_bus(liv); _refresh_lines())
		row.add_child(buy); row.add_child(rem)
		lines_box.add_child(row)
	if not any:
		var e := Label.new(); e.text = "Zatím žádné linky. Postav zastávky a depo (ikona silnice),\npak zvol novou autobusovou nebo nákladní linku a klikej na zastávky."
		lines_box.add_child(e)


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
				if tool != Tool.INFO or info_panel.visible or fin_panel.visible or lines_panel.visible or view_panel.visible:
					set_tool(Tool.INFO); info_panel.visible = false; fin_panel.visible = false; lines_panel.visible = false; view_panel.visible = false
				else:
					_open_menu(true)
			KEY_R: _show_sub("road"); set_tool(Tool.ROAD)
			KEY_Z: _show_sub("road"); set_tool(Tool.STOP)
			KEY_T: _show_sub("rail"); set_tool(Tool.RAIL)
			KEY_N: _show_sub("road"); line_kind = "truck"; set_tool(Tool.LINE)
			KEY_F: _toggle_fin()
			KEY_V: view_panel.visible = not view_panel.visible
			KEY_P: _show_sub("road"); set_tool(Tool.DEPOT)
			KEY_L: _show_sub("road"); line_kind = "bus"; set_tool(Tool.LINE)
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
		elif (tool == Tool.ROAD or tool == Tool.RAIL or tool == Tool.STATION) and drag_start.x >= 0:
			if t.x >= 0:
				if tool == Tool.ROAD:
					game.build_road(drag_start, t)
				elif tool == Tool.STATION:
					if game.build_station(drag_start, t) >= 0: toast("Nádraží postaveno.")
				else:
					game.build_rail(drag_start, t)
			drag_start = Vector2i(-1, -1)
			_update_ghost()

func _click(t: Vector2i) -> void:
	if not game.world.inside(t.x, t.y):
		return
	match tool:
		Tool.ROAD, Tool.RAIL, Tool.STATION:
			drag_start = t
		Tool.RDEPOT:
			if game.build_rail_depot(t) >= 0:
				toast("Vlakové depo postaveno. Vlaky sem jezdí pro palivo.")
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
	var li := game.create_line(line_draft, line_kind)
	if li >= 0 and line_kind == "train":
		toast("%s vytvořena. Vlak kup v okně Linky tlačítkem + vlak." % game.lines[li].name)
		lines_panel.visible = true
		_refresh_lines()
	elif li >= 0:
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
	if w.industry[i] >= 0:
		var ind: Dictionary = game.industries[w.industry[i]]
		var ty: Dictionary = Industry.TYPES[ind.kind]
		txt = ind.name + "\n"
		for c in ty.out: txt += "Vyrábí: %s, %d t denně\n" % [Industry.cargo_name(c), ty.out[c]]
		for c in ty.inp: txt += "Přijímá: %s\n" % Industry.cargo_name(c)
		if ty.has("make"): txt += "Z dodaných surovin vyrábí: %s\n" % Industry.cargo_name(ty.make[0])
		txt += "Dodáno celkem: %d t\nZastávek v dosahu: %d" % [ind.delivered, ind.nstops]
	elif w.stop[i] >= 0:
		var s: Dictionary = game.stops[w.stop[i]]
		txt = "%s\nČeká cestujících: %d\nObyvatel v dosahu: %d\n%s" % [s.name, s.waiting, s.catchment, "Přijímá cestující" if s.accepts else "Málo obyvatel, cestující tu nevystoupí"]
		for c in s.cargo:
			if int(s.cargo[c]) > 0: txt += "\nČeká: %s %d t" % [Industry.cargo_name(c), s.cargo[c]]
		for ii in s.inds: txt += "\nV dosahu: %s" % game.industries[ii].name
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
	elif tool == Tool.STATION and drag_start.x >= 0 and hover.x >= 0 and (drag_start.x == hover.x or drag_start.y == hover.y):
		var pp := drag_start
		while true:
			tiles.append(pp)
			if pp == hover: break
			pp += Vector2i(signi(hover.x - pp.x), signi(hover.y - pp.y))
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
		if lines_panel.visible and Engine.get_process_frames() % 240 == 0:
			_refresh_lines()
		if Engine.get_process_frames() % 60 == 0:
			_refresh_fin()
