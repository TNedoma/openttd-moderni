extends Node3D
## Tranzit: scene setup, tools, input and UI.

enum Tool { INFO, ROAD, STOP, DEPOT, LINE, BULLDOZE, RAIL, STATION, RDEPOT, SIGNAL, RAISE, LOWER, LEVEL, TREES, BUYLAND, SIGN, OBJECT, BRIDGE, TUNNEL, CONVROAD, ONEWAY, TRAM, WAYPOINT, ELECTRIFY, CANAL, RIVER, DOCK, SDEPOT, BUOY, AIRPORT, FOUNDTOWN, METRO, COPY, PASTE }
var win: PanelContainer
var ap_kind := 0
var ap_rot := 0
var road_kind := 0
var stop_mode := "bus"
var rail_el_mode := false
var link_way := "rail"
var bridge_dlg: PanelContainer
var obj_kind := "vysilac"
var sign_dlg: PanelContainer
const HELP := -1
const HELP_TOWNS := -2
const HELP_INDS := -3
const HELP_SUBS := -4
const WIN_VEH := -5
const WIN_GRAPH := -6
const WIN_NEWS := -7
const WIN_CHEAT := -8
const WIN_LEAGUE := -9
const WIN_MAP := -10
const WIN_GOALS := -11
const WIN_STARTSC := -12
const WIN_BP := -13
const WIN_RULES := -14
const WIN_SCORE := -15
const WIN_STATIONS := -16
const WIN_RATES := -17
var sig_type := 1
var help_panel: PanelContainer
var minimap: Minimap
var blueprint: Dictionary = {}
var line_bar: PanelContainer
var sub_title: Label
var status_bar: PanelContainer
var st_date: Label
var st_news: Label
var st_money: Label
var line_bar_label: Label
var pending_model: Dictionary = {}     # vehicle chosen in a depot, bought when the new line is finished
var sig_gap := 4
var veh_group := ""
var append_li := -1                    # line that gets more stops from the line tool
var st_tracks := 1
var st_len := 4
var st_rot := 0
var station_bar: PanelContainer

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
	# graphics live in their own pack next to the game, so updates of the game stay small
	if not ResourceLoader.exists("res://assets/tex/trava.png") or OS.has_feature("template"):
		var gp := OS.get_executable_path().get_base_dir() + "/grafika.pck"
		if FileAccess.file_exists(gp): ProjectSettings.load_resource_pack(gp, false)
		print("grafika.pck: ", FileAccess.file_exists(gp), ", textury: ", ResourceLoader.exists("res://assets/tex/trava.png"), ", modely: ", ResourceLoader.exists("res://assets/sfx/click.wav"))
	args = OS.get_cmdline_user_args()
	Settings.load_settings()
	_setup_environment()
	Settings.apply(get_viewport(), env, sun)
	if DisplayServer.get_name() != "headless":
		add_child(Sound.new())
	var auto := "--test" in args or "--uishot" in args or "--uiflow" in args or "--gallery" in args or "--shot" in args or "--airtest" in args or "--destcmp" in args
	if auto:
		var seed_value := 7
		for a in args:
			if a.begins_with("--seed="):
				seed_value = int(a.substr(7))
		var gp := {"seed": seed_value, "year": 1990, "towns": 8, "money": 3000000}
		for a in args:
			if a.begins_with("--map="): gp["map"] = a.substr(6)
			if a.begins_with("--climate="): gp["climate"] = int(a.substr(10))
			if a.begins_with("--rivals="): gp["rivals"] = int(a.substr(9))
			if a.begins_with("--year="): gp["year"] = int(a.substr(7))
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
	if rig != null: rig.set_view_mode()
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
		if p.get("editor", false):
			game.editor = true; game.editor_money = game.money; game.editor_rivals = int(p.get("rivals", 0))
		else:
			Rival.create(game, int(p.get("rivals", 0)), game.money)
	game.ensure_companies()
	if not p.has("load"): game.rules = Settings.rules.duplicate()
	Game.no_expire = bool(game.rule("never_expire"))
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
	game.message.connect(game.add_news)
	game.sfx.connect(func(n): Sound.play(n))
	if Sound.inst != null: Sound.inst.game = game
	_update_top()
	set_tool(Tool.INFO)
	if "--uishot" in args:
		_uishot(); return
	if "--uiflow" in args:
		var fb := preload("res://tests/uiflow.gd").new()
		add_child(fb)
		fb.run(self)
		return
	if "--test" in args:
		var bot := preload("res://tests/bot.gd").new()
		add_child(bot)
		bot.run(self)
	elif "--gallery" in args:
		var gal := preload("res://tests/gallery.gd").new()
		add_child(gal)
		gal.run(self)
	elif "--destcmp" in args:
		# how much the rule "passengers have a destination" changes the takings of the same network
		var bot2 := preload("res://tests/bot.gd").new()
		add_child(bot2)
		bot2.build_demo(self)
		game.rules["destinations"] = not ("--dest=0" in args)
		var m0 := game.money; var d0 := game.delivered_total; var y0 := game.year
		for i in 60000:
			game.step(0.05)
			if game.year >= y0 + 3: break
		print("DEST %s: years %d, money change %d, delivered %d, vehicles %d" % [str(game.rule("destinations")), game.year - y0, game.money - m0, game.delivered_total - d0, game.buses.size() + game.trains.size()])
		get_tree().quit()
	elif "--airtest" in args:
		var at := preload("res://tests/airtest.gd").new()
		add_child(at)
		at.run(self)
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
	if "--preview" in args:
		var a := Vector2i(home.center.x + 6, home.center.y + 9)
		var found := false
		for r in range(4, 40):
			for dz in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if found or maxi(absi(dx), absi(dz)) != r: continue
					var ok := true
					for zz in 5:
						for xx in 10:
							var tt: Vector2i = home.center + Vector2i(dx + xx, dz + zz)
							if not game.world.inside(tt.x, tt.y) or not game.world.is_free(tt.x, tt.y) or game.world.field_id(tt.x, tt.y) < 0: ok = false
					if ok: a = home.center + Vector2i(dx, dz + 1); found = true
		var shots := [[Tool.RAIL, a, a + Vector2i(9, 4)], [Tool.STATION, a, a + Vector2i(4, 0)], [Tool.INFO, a, a]]
		game.speed = 0.0
		for i in shots.size():
			set_tool(shots[i][0]); drag_start = shots[i][1] if shots[i][0] != Tool.INFO else Vector2i(-1, -1); hover = shots[i][2]
			_update_ghost()
			var c := game.world.center(a.x + 4, a.y + 2)
			rig.yaw = deg_to_rad(30.0); rig.pitch = deg_to_rad(38.0 if i < 2 else 45.0)
			rig.look_at_point(c, 140.0 if i < 2 else 900.0)
			game.focus = rig.target; game.view_dist = rig.dist
			for w8 in 60:
				await get_tree().process_frame
				if game.pending.is_empty() and w8 > 8: break
			await get_tree().create_timer(1.5).timeout
			get_viewport().get_texture().get_image().save_png("/tmp/tz_pv%d.png" % i)
		get_tree().quit()
		return
	if "--air" in args:
		bot._test_water(game)
		bot._test_air(game)
		views = []
		for st in game.stops:
			if st.alive and st.get("airport", false):
				views.append([st.gate, 160.0, 35.0, 30.0]); break
		for st in game.stops:
			if st.alive and st.get("dock", false):
				views.append([game.world.center(st.tile.x, st.tile.y), 110.0, 35.0, -40.0]); break
		if not game.planes.is_empty():
			var pl0: Aircraft = game.planes[0]
			for i in 400:
				game.step(0.05)
				if pl0.flying and pl0.position.y > game.world.height_at(pl0.position.x, pl0.position.z) + 20.0: break
			views.append([pl0.position, 120.0, 25.0, 60.0])
	elif "--roads" in args:
		bot._test_roads(game)
		views = []
		for l in game.lines:
			if l.kind == "tram" and not l.buses.is_empty():
				views.append([l.buses[0].position, 90.0, 32.0, 40.0])
		views.append([hc, 600.0, 40.0, 10.0])
	elif "--links" in args:
		bot._test_links(game)
		views = []
		for l in game.world.links:
			if l.is_empty(): continue
			var mc := game.world.center(l.a.x, l.a.y).lerp(game.world.center(l.b.x, l.b.y), 0.5)
			mc.y = game.world.height_at(mc.x, mc.z)
			views.append([mc, 120.0, 30.0, -60.0 if l.kind == "bridge" else 120.0])
	elif bot.rail_spot != Vector3.ZERO:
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

func _panel_style(_alpha := 0.82) -> StyleBoxFlat:
	return OttdTheme.panel()

func _panel_style_old(alpha := 0.82) -> StyleBoxFlat:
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
var view_checks := {}
var grid_always := false
var line_kind := "bus"
var cur_cat := ""
## Categories of the top toolbar: [id, icon, tooltip, tools]; a tool is [Tool, icon, tooltip, line kind]
var CATS := [
	["select", "select", "Výběr a informace (Esc)", []],
	["road", "road", "Silniční doprava (Shift+F8)", [[Tool.ROAD, "road", "Silnice, 90 km/h, ve městě 50 – táhni myší, i šikmo (3)", "", 0], [Tool.ROAD, "road_dirt", "Prašná cesta, levná, 30 km/h", "", 1], [Tool.ROAD, "road_fast", "Rychlostní silnice, 130 km/h i ve městě (od roku 1955)", "", 2], [Tool.CONVROAD, "convert", "Přestavět silnici na naposledy zvolený typ (C)", ""], [Tool.ONEWAY, "oneway", "Jednosměrka (8) – táhni po silnici ve směru jízdy, klikem otáčíš", ""], [Tool.STOP, "bus_stop", "Autobusová zastávka průjezdná (6)", "", "bus"], [Tool.STOP, "bay", "Autobusová zastávka zálivová – na volné políčko vedle silnice", "", "bus_bay"], [Tool.STOP, "truck_stop", "Nákladní rampa průjezdná (7)", "", "truck"], [Tool.STOP, "bay", "Nákladní rampa zálivová – na volné políčko vedle silnice", "", "truck_bay"], [Tool.DEPOT, "depot", "Depo (5)", ""], [Tool.BRIDGE, "bridge", "Silniční most (B) – táhni přes údolí, řeku nebo cestu", ""], [Tool.TUNNEL, "tunnel", "Silniční tunel (T) – táhni skrz kopec", ""], [Tool.LINE, "bus", "Nová autobusová linka", "bus"], [Tool.LINE, "truck", "Nová nákladní linka", "truck"]]],
	["rail", "train", "Železnice (Shift+F7)", [[Tool.RAIL, "rail", "Koleje – táhni myší, i šikmo (A)", "", "plain"], [Tool.RAIL, "rail_el", "Elektrizované koleje (pro elektrické lokomotivy)", "", "el"], [Tool.ELECTRIFY, "convert", "Elektrizovat trať tažením (C), s Ctrl trolej odstranit", ""], [Tool.WAYPOINT, "waypoint", "Průjezdný bod (8) – vlak jím projede bez zastavení, určuje trasu", ""], [Tool.STATION, "stop", "Nádraží i s kolejí – táhni v řadě (9)", ""], [Tool.RDEPOT, "depot", "Vlakové depo – klikni na kolej (doplňování paliva) (7)", ""], [Tool.SIGNAL, "signal_block", "Blokové návěstidlo (S)", "", 0], [Tool.SIGNAL, "signal_path", "Cestové návěstidlo", "", 1], [Tool.SIGNAL, "signal_oneway", "Jednosměrné cestové návěstidlo", "", 2], [HELP, "help", "Co znamenají jednotlivá návěstidla", ""], [Tool.BRIDGE, "bridge", "Železniční most (B) – táhni přes údolí, řeku nebo cestu", ""], [Tool.TUNNEL, "tunnel", "Železniční tunel (T) – táhni skrz kopec", ""], [Tool.LINE, "train", "Nová vlaková linka – klikej na nádraží", "train"]]],
	["land", "terrain", "Úpravy krajiny (L)", [[Tool.LOWER, "lower", "Snížit terén (Q) – klikni na roh nebo táhni plochu", ""], [Tool.RAISE, "raise", "Zvýšit terén (W) – klikni na roh nebo táhni plochu", ""], [Tool.LEVEL, "level", "Srovnat terén (E) – táhni plochu, výška podle prvního rohu", ""], [Tool.BULLDOZE, "bulldoze", "Dynamit (D) – klikni nebo táhni plochu", ""], [Tool.BUYLAND, "buyland", "Koupit pozemek (U) – město tu nebude stavět", ""], [Tool.TREES, "trees", "Sázet stromy (I) – klikni nebo táhni plochu", ""], [Tool.SIGN, "sign", "Cedule s textem (O)", ""], [Tool.OBJECT, "transmitter", "Vysílač (P)", "", "vysilac"], [Tool.OBJECT, "lighthouse", "Maják", "", "majak"], [Tool.OBJECT, "hq", "Sídlo firmy", "", "sidlo"], [Tool.COPY, "convert", "Kopírovat stavby (Ctrl+C) – táhni plochu se silnicemi, kolejemi a návěstidly", ""], [Tool.PASTE, "level", "Vložit zkopírované stavby (Ctrl+V) – R otáčí, klik postaví", ""], [WIN_BP, "lines", "Uložené sekce (Ctrl+B) – uložit zkopírovanou sekci a vkládat ji opakovaně", ""]]],
	["tram", "tram", "Tramvaje", [[Tool.TRAM, "tram_track", "Tramvajová trať – po silnici i mimo ni, táhni myší", ""], [Tool.STOP, "stop", "Tramvajová zastávka na rovné trati", "", "tram"], [Tool.DEPOT, "depot", "Depo vedle tramvajové trati", ""], [Tool.LINE, "tram", "Nová tramvajová linka", "tram"]]],
	["metro", "metro", "Metro – podzemní dráha (od roku 1900)", [[Tool.METRO, "tunnel", "Tunel metra – táhni myší, vede pod čímkoli, i šikmo. Velmi drahý.", ""], [Tool.STOP, "stop", "Stanice metra – na rovný úsek tunelu nebo na jeho konec", "", "metro"], [Tool.LINE, "metro", "Nová linka metra – klikej na stanice", "metro"], [Tool.BULLDOZE, "bulldoze", "Zrušit tunel nebo stanici metra – klikni", ""]]],
	["ship", "ship", "Vodní doprava (Shift+F9)", [[Tool.CANAL, "canal", "Kanál (1) – táhni, na svahu vznikne plavební komora", ""], [Tool.RIVER, "river", "Řeka (7) – táhni", ""], [Tool.DOCK, "dock", "Přístav (5) – na břeh u vody", ""], [Tool.SDEPOT, "ship_depot", "Lodní depo (4) – na vodu", ""], [Tool.BUOY, "buoy", "Bóje (6) – loď kolem ní propluje, určuje trasu", ""], [Tool.BRIDGE, "aqueduct", "Akvadukt (8) – most pro kanál, táhni mezi dvěma kanály", ""], [Tool.LINE, "ship", "Nová lodní linka – klikej na přístavy a bóje", "ship"]]],
	["plane", "plane", "Letecká doprava (Shift+F10)", [[Tool.AIRPORT, "airport", "Malé letiště 4×6 (od 1920) – R otočí", "", 0], [Tool.AIRPORT, "airport", "Městské letiště 6×9 (od 1950)", "", 1], [Tool.AIRPORT, "airport", "Metropolitní letiště 8×12 (od 1970)", "", 2], [Tool.AIRPORT, "airport", "Mezinárodní letiště 10×15 (od 1990)", "", 3], [Tool.AIRPORT, "airport", "Mezikontinentální letiště 12×20 (od 2005)", "", 4], [Tool.AIRPORT, "heliport", "Heliport (od 1960)", "", 5], [Tool.AIRPORT, "heli", "Helidepo s hangárem (od 1965)", "", 6], [Tool.AIRPORT, "hq", "Heliport na střeše budovy s aspoň 4 patry (od 1975)", "", 7], [Tool.LINE, "plane", "Nová letecká linka – klikej na letiště", "air"]]],
	["towns", "city", "Města, průmysl a dotace (F5, F6, F12)", [[HELP_TOWNS, "city", "Seznam měst (F5)", ""], [HELP_INDS, "factory", "Průmysl (F12)", ""], [HELP_SUBS, "subsidy", "Dotace (F6)", ""], [Tool.FOUNDTOWN, "newtown", "Založit nové město", ""]]],
	["firm", "hq", "Firma: vozidla, grafy, zprávy", [[WIN_VEH, "bus", "Seznam vozidel (F9)", ""], [WIN_GRAPH, "money", "Grafy firmy (F11)", ""], [WIN_NEWS, "sign", "Zprávy (F10)", ""], [WIN_LEAGUE, "hq", "Firmy a žebříček (F4)", ""], [WIN_MAP, "terrain", "Mapa světa (M)", ""], [WIN_GOALS, "subsidy", "Cíle firmy", ""], [WIN_SCORE, "money", "Hodnocení výkonu firmy (0 až 1000)", ""], [WIN_STATIONS, "stop", "Seznam stanic", ""], [WIN_RATES, "subsidy", "Výkupní ceny nákladu", ""], [WIN_RULES, "menu", "Nastavení hry (ekonomika, vozidla, města, katastrofy)", ""], [WIN_STARTSC, "newtown", "Editor scénáře: spustit hru", ""], [WIN_CHEAT, "help", "Cheaty (Ctrl+Alt+C)", ""]]],
	["bulldoze", "bulldoze", "Bourání (D)", []],
	["lines", "lines", "Linky a vozidla (Shift+F1, Shift+F2)", []],
	["money", "money", "Finance a daně (F8)", []],
	["eye", "eye", "Průhlednost a zobrazení (X)", []],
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
	var theme := OttdTheme.make()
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
	# the build toolbar floats like in OpenTTD: drag it by its caption wherever you want it
	var sub_v := VBoxContainer.new(); sub_v.add_theme_constant_override("separation", 2); sub_panel.add_child(sub_v)
	var sub_cap := PanelContainer.new()
	var scs := StyleBoxFlat.new(); scs.bg_color = OttdTheme.CAPTION; scs.content_margin_left = 6; scs.content_margin_right = 6; scs.content_margin_top = 1; scs.content_margin_bottom = 1
	sub_cap.add_theme_stylebox_override("panel", scs); sub_cap.mouse_default_cursor_shape = Control.CURSOR_MOVE
	sub_cap.tooltip_text = "Tažením lištu přesuneš. Dvojklik ji vrátí pod horní lištu."
	sub_title = Label.new(); sub_title.add_theme_font_size_override("font_size", 13); sub_title.add_theme_color_override("font_color", Color(1, 1, 1))
	sub_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_cap.add_child(sub_title)
	sub_cap.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			sub_panel.position += e.relative
		elif e is InputEventMouseButton and e.double_click:
			sub_panel.position = Vector2(8, 74))
	sub_v.add_child(sub_cap)
	sub_bar = HBoxContainer.new(); sub_bar.add_theme_constant_override("separation", 4); sub_v.add_child(sub_bar)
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
	lbl_pop.add_theme_color_override("font_color", Color(1, 1, 1))
	root.add_child(lbl_pop)
	# hint
	lbl_hint = Label.new(); lbl_hint.anchor_top = 1.0; lbl_hint.anchor_bottom = 1.0; lbl_hint.offset_left = 12; lbl_hint.offset_top = -66
	lbl_hint.add_theme_color_override("font_color", Color(1, 1, 1))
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
	for o in [["Průhledné budovy (X, Ctrl+3)", "bld"], ["Skrýt stromy (Ctrl+2)", "trees"], ["Skrýt popisky (Ctrl+1)", "labels"], ["Skrýt auta ve městech", "cars"], ["Vrstevnice a barva podle výšky", "contours"], ["Mřížka políček", "grid"], ["Podzemí: tunely a vlaky metra", "metro"]]:
		var cb := CheckButton.new(); cb.text = o[0]
		var key: String = o[1]
		cb.button_pressed = key == "contours"
		cb.toggled.connect(func(on): _set_view(key, on))
		vv.add_child(cb); view_checks[key] = cb
	root.add_child(view_panel)
	line_bar = PanelContainer.new(); line_bar.add_theme_stylebox_override("panel", _panel_style(0.95))
	line_bar.anchor_left = 0.5; line_bar.anchor_right = 0.5; line_bar.anchor_top = 1.0; line_bar.anchor_bottom = 1.0
	line_bar.offset_left = -330; line_bar.offset_right = 330; line_bar.offset_top = -120; line_bar.offset_bottom = -64
	line_bar.visible = false
	var lbh := HBoxContainer.new(); line_bar.add_child(lbh)
	line_bar_label = Label.new(); line_bar_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; line_bar_label.add_theme_font_size_override("font_size", 16)
	lbh.add_child(line_bar_label)
	var lbf := Button.new(); lbf.text = "Dokončit linku (Enter)"; lbf.focus_mode = Control.FOCUS_NONE; lbf.pressed.connect(_finish_line); lbh.add_child(lbf)
	var lbc := Button.new(); lbc.text = "Zrušit"; lbc.focus_mode = Control.FOCUS_NONE
	lbc.pressed.connect(func(): pending_model = {}; set_tool(Tool.INFO))
	lbh.add_child(lbc)
	root.add_child(line_bar)
	# status bar along the bottom like OpenTTD: date, last message, money
	status_bar = PanelContainer.new()
	status_bar.anchor_left = 0.0; status_bar.anchor_right = 1.0; status_bar.anchor_top = 1.0; status_bar.anchor_bottom = 1.0
	status_bar.offset_top = -32; status_bar.offset_bottom = 0
	var sth := HBoxContainer.new(); status_bar.add_child(sth)
	st_date = Label.new(); st_date.custom_minimum_size = Vector2(170, 0); sth.add_child(st_date)
	st_news = Label.new(); st_news.size_flags_horizontal = Control.SIZE_EXPAND_FILL; st_news.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; st_news.clip_text = true
	st_news.mouse_filter = Control.MOUSE_FILTER_STOP; st_news.tooltip_text = "Klikni pro historii zpráv (F10)."
	st_news.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed: Windows.news(self))
	sth.add_child(st_news)
	st_money = Label.new(); st_money.custom_minimum_size = Vector2(190, 0); st_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; sth.add_child(st_money)
	root.add_child(status_bar)
	station_bar = PanelContainer.new(); station_bar.add_theme_stylebox_override("panel", _panel_style(0.95))
	station_bar.anchor_left = 0.5; station_bar.anchor_right = 0.5; station_bar.anchor_top = 1.0; station_bar.anchor_bottom = 1.0
	station_bar.offset_left = -330; station_bar.offset_right = 330; station_bar.offset_top = -120; station_bar.offset_bottom = -64
	station_bar.visible = false
	var sbh := HBoxContainer.new(); station_bar.add_child(sbh)
	var mk := func(text: String, lo: int, hi: int, val: int, fn: Callable) -> void:
		var l := Label.new(); l.text = text; sbh.add_child(l)
		var spn := SpinBox.new(); spn.min_value = lo; spn.max_value = hi; spn.value = val; spn.focus_mode = Control.FOCUS_NONE
		spn.get_line_edit().focus_mode = Control.FOCUS_NONE
		spn.value_changed.connect(fn); sbh.add_child(spn)
	mk.call("Nádraží – kolejí: ", 1, 8, st_tracks, func(v: float): st_tracks = int(v); _update_ghost())
	mk.call("  délka: ", 1, 14, st_len, func(v: float): st_len = int(v); _update_ghost())
	var rb := Button.new(); rb.text = "Otočit (R)"; rb.focus_mode = Control.FOCUS_NONE
	rb.pressed.connect(func(): st_rot = 1 - st_rot; _update_ghost())
	sbh.add_child(rb)
	var sl := Label.new(); sl.text = "  Klik postaví, tažení určí délku a směr."; sl.add_theme_font_size_override("font_size", 13); sbh.add_child(sl)
	root.add_child(station_bar)
	minimap = Minimap.new(game, rig, _panel_style(0.92))
	minimap.anchor_left = 1.0; minimap.anchor_right = 1.0; minimap.anchor_top = 1.0; minimap.anchor_bottom = 1.0
	minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN; minimap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	minimap.offset_right = -8; minimap.offset_bottom = -8
	minimap.visible = false
	root.add_child(minimap)

func _set_view(key: String, on: bool) -> void:
	match key:
		"contours":
			Mats.set_terrain_flag("contours", 1.0 if on else 0.0); Mats.set_terrain_flag("tint", 1.0 if on else 0.35)
		"grid":
			grid_always = on; _update_grid()
		"bld": game.set_buildings_transparent(on)
		"metro": game.set_metro_view(on)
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
	if game != null and view_checks.has("metro"):
		if cid == "metro": view_checks["metro"].button_pressed = true
	for ch in sub_bar.get_children(): ch.queue_free()
	cur_cat = ""
	sub_panel.visible = false
	for c in CATS:
		if c[0] == cid and not c[3].is_empty():
			cur_cat = cid
			sub_panel.visible = true
			if sub_title != null: sub_title.text = str(c[2])
			for t in c[3]:
				var b := _icon_button(t[1], t[2], 42)
				var tv: int = t[0]; var lk: String = t[3]
				var prm = t[4] if t.size() > 4 else null
				b.toggle_mode = false
				b.pressed.connect(func():
					if tv == HELP:
						_signal_help(); return
					if tv == HELP_TOWNS: _towns_window(); return
					if tv == HELP_INDS: _industry_window(); return
					if tv == HELP_SUBS: _subsidy_window(); return
					if tv == WIN_VEH: Windows.vehicles(self); return
					if tv == WIN_GRAPH: Windows.graphs(self); return
					if tv == WIN_NEWS: Windows.news(self); return
					if tv == WIN_CHEAT: Windows.cheats(self); return
					if tv == WIN_LEAGUE: Windows.league(self); return
					if tv == WIN_MAP: _toggle_minimap(); return
					if tv == WIN_GOALS: Windows.goals(self); return
					if tv == WIN_BP: Windows.blueprints(self); return
					if tv == WIN_RULES: Windows.rules(self); return
					if tv == WIN_SCORE: Windows.score(self); return
					if tv == WIN_STATIONS: Windows.stations(self); return
					if tv == WIN_RATES: Windows.cargo_rates(self); return
					if tv == WIN_STARTSC:
						if game.editor: game.start_scenario()
						else: toast("Editor scénáře zapneš při zakládání nové hry.")
						_update_top(); return
					if lk != "": line_kind = lk
					if prm != null: _set_param(tv, prm)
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
	lbl_money.text = "EDITOR – zdarma" if game.editor else Game.fmt_money(game.money)
	lbl_date.text = game.date_string()
	if st_date != null:
		st_date.text = game.date_string()
		st_money.text = lbl_money.text
		st_money.add_theme_color_override("font_color", Color(0.7, 0.05, 0.05) if game.money < 0 else OttdTheme.TEXT)
		if not game.news.is_empty(): st_news.text = str(game.news[game.news.size() - 1][1])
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
	if t != Tool.LINE:
		pending_model = {}; append_li = -1
	call_deferred("_update_line_bar")
	if cur_cat == "rail" or cur_cat == "road": link_way = cur_cat
	elif cur_cat == "ship": link_way = "water"
	drag_start = Vector2i(-1, -1)
	if t != Tool.LINE:
		line_draft.clear()
	var hints := {
		Tool.INFO: "Klikni na budovu, zastávku nebo průmysl. Kamera: pravé tlačítko posun, prostřední otáčení, kolečko zoom.",
		Tool.ROAD: "%s: táhni levým tlačítkem (%s za políčko, nejvýš %d km/h)." % [World.ROAD_TYPES[road_kind].name, Game.fmt_money(int(World.ROAD_TYPES[road_kind].cost * game.cost_index())), int(World.ROAD_TYPES[road_kind].speed)],
		Tool.STOP: {"bus": "Autobusová zastávka: klikni na rovný úsek silnice.", "bus_bay": "Zálivová autobusová zastávka: klikni na volné políčko vedle silnice.", "truck": "Nákladní rampa: klikni na rovný úsek silnice. Nakládá a vykládá zboží z průmyslu do 4 políček.", "truck_bay": "Zálivová nákladní rampa: klikni na volné políčko vedle silnice.", "metro": "Stanice metra: klikni na rovný úsek tunelu (%s). Lidé k ní chodí z větší dálky než na zastávku." % Game.fmt_money(int(Game.METRO_STATION_COST * game.cost_index())), "tram": "Tramvajová zastávka: klikni na rovný úsek tramvajové trati."}.get(stop_mode, "Zastávka") + " (%s)" % Game.fmt_money(int(Game.STOP_COST * game.cost_index())),
		Tool.AIRPORT: "%s, dráha %d m: klikni na levý horní roh volné plochy (%s). R otočí dráhu. Hlučnost %d – města snesou jen omezený hluk." % [Game.AIRPORTS[ap_kind].name, Game.AIRPORTS[ap_kind].runway, Game.fmt_money(int(Game.AIRPORTS[ap_kind].price * game.cost_index())), Game.AIRPORTS[ap_kind].noise],
		Tool.FOUNDTOWN: "Založit město: klikni na volnou zem aspoň 16 políček od jiných měst (%s)." % Game.fmt_money(int(Game.FOUND_TOWN_COST * game.cost_index())),
		Tool.CANAL: "Kanál: táhni po zemi (%s za políčko). Na svahu vznikne plavební komora (%s). Kanál se napojí na moře, jezero nebo řeku." % [Game.fmt_money(int(Game.CANAL_COST * game.cost_index())), Game.fmt_money(int(Game.LOCK_COST * game.cost_index()))],
		Tool.RIVER: "Řeka: táhni po rovném nebo mírně svažitém terénu (%s za políčko)." % Game.fmt_money(int(Game.RIVER_COST * game.cost_index())),
		Tool.DOCK: "Přístav: klikni na volný břeh u vody (%s). Obsluhuje okolí do 4 políček." % Game.fmt_money(int(Game.DOCK_COST * game.cost_index())),
		Tool.SDEPOT: "Lodní depo: klikni na vodu (%s). Odtud vyplouvají nové lodě." % Game.fmt_money(int(Game.SHIP_DEPOT_COST * game.cost_index())),
		Tool.BUOY: "Bóje: klikni na vodu. Přidej ji do lodní linky a loď popluje kolem ní.",
		Tool.CONVROAD: "Přestavba silnice na typ %s: táhni po silnici." % World.ROAD_TYPES[road_kind].name,
		Tool.ONEWAY: "Jednosměrka: táhni po rovné silnici ve směru jízdy. Klik na políčko směr otočí, další klik jednosměrku zruší.",
		Tool.METRO: "Tunel metra: táhni kudykoli, i pod domy a vodou (%s za políčko, pod vodou o 60 %% víc). Depo není potřeba." % Game.fmt_money(int(Game.METRO_COST * game.cost_index())),
		Tool.TRAM: "Tramvajová trať: táhni po silnici nebo volném terénu (%s za políčko). Vozy jezdí v obou směrech." % Game.fmt_money(int(Game.TRAM_COST * game.cost_index())),
		Tool.WAYPOINT: "Průjezdný bod: klikni na rovnou kolej. Přidej ho do vlakové linky a vlak pojede přes něj, ale nezastaví.",
		Tool.ELECTRIFY: "Elektrizace: táhni po trati (%s za políčko). S klávesou Ctrl trolej odstraníš. Elektrické lokomotivy jezdí jen pod trolejí." % Game.fmt_money(int(Game.ELECTRIFY_COST * game.cost_index())),
		Tool.DEPOT: "Depo: klikni na volný pozemek vedle silnice (%s)." % Game.fmt_money(int(Game.DEPOT_COST * game.cost_index())),
		Tool.LINE: "%s: klikej na zastávky v pořadí, Enter linku vytvoří." % {"bus": "Autobusová linka", "truck": "Nákladní linka", "train": "Vlaková linka (klikej na nádraží a průjezdné body)", "metro": "Linka metra (klikej na stanice metra)", "tram": "Tramvajová linka", "ship": "Lodní linka (klikej na přístavy a bóje)", "air": "Letecká linka (klikej na letiště a heliporty)"}[line_kind],
		Tool.BULLDOZE: "Dynamit: klikni nebo táhni plochu. Zbourá stavby, vykácí stromy, smaže cedule.",
		Tool.RAIL: "%s: táhni levým tlačítkem (%s za políčko). Vlaky zvládnou oblouky nejvýš 45°." % ["Elektrizované koleje" if rail_el_mode else "Koleje", Game.fmt_money(int((Game.RAIL_COST + (Game.ELECTRIFY_COST if rail_el_mode else 0)) * game.cost_index()))],
		Tool.STATION: "Nádraží: táhni po rovné koleji (%s za políčko). Souběžná kolej vedle nádraží se k němu připojí." % Game.fmt_money(int(Game.STATION_COST * game.cost_index())),
		Tool.RDEPOT: "Vlakové depo: klikni na kolej (%s). Parní a dieselové vlaky tu doplňují palivo." % Game.fmt_money(int(Game.RAIL_DEPOT_COST * game.cost_index())),
		Tool.RAISE: "Zvýšit terén o 1 m: klikni na roh políčka nebo táhni plochu (%s za roh)." % Game.fmt_money(int(Game.TERRA_COST * game.cost_index())),
		Tool.LOWER: "Snížit terén o 1 m: klikni na roh políčka nebo táhni plochu (%s za roh). Pod hladinou vznikne voda." % Game.fmt_money(int(Game.TERRA_COST * game.cost_index())),
		Tool.COPY: "Kopírovat: táhni plochu. Zkopírují se silnice, koleje, tramvajové tratě a návěstidla. Pak je vlož jinde.",
		Tool.PASTE: "Vložit: R otočí o čtvrt kruhu, klik postaví, vkládat můžeš opakovaně. Ctrl+B = uložené sekce.",
		Tool.LEVEL: "Srovnat terén: táhni plochu, srovná se na výšku rohu, kde začneš.",
		Tool.TREES: "Sázet stromy: klikni nebo táhni plochu (%s za políčko). Opakovaně = hustší les." % Game.fmt_money(int(Game.TREE_COST * game.cost_index())),
		Tool.BUYLAND: "Koupit pozemek (%s): město na něm nebude stavět. Prodáš ho bouráním." % Game.fmt_money(int(Game.LAND_COST * game.cost_index())),
		Tool.SIGN: "Cedule: klikni na místo a napiš text. Prázdný text ceduli smaže.",
		Tool.OBJECT: "%s: klikni na volné rovné políčko (%s)." % [Game.OBJECTS[obj_kind].name, Game.fmt_money(int(Game.OBJECTS[obj_kind].price * game.cost_index()))],
		Tool.BRIDGE: "Most: táhni od jednoho konce ke druhému, rovně (sever–jih nebo východ–západ). Pak vybereš typ mostu.",
		Tool.TUNNEL: "Tunel: táhni od jednoho portálu k druhému skrz kopec (%s za políčko). Nad tunelem musí být aspoň 4 m země." % Game.fmt_money(int(World.TUNNEL_PRICE * game.cost_index())),
		Tool.SIGNAL: "%s: klikni na kolej, nebo táhni po trati – návěstidla jdou za kolejí i do oblouku (každé %d. políčko, mezeru mění klávesy , a .). S Ctrl až k nejbližší výhybce nebo konci trati. %s za kus." % [Game.SIGNAL_NAMES[sig_type], sig_gap, Game.fmt_money(int(Game.SIGNAL_COST * game.cost_index()))],
	}
	lbl_hint.text = hints[t]
	_update_grid()
	_update_ghost()
	if tool_buttons.has("select"):
		tool_buttons["select"].button_pressed = t == Tool.INFO
		tool_buttons["bulldoze"].button_pressed = t == Tool.BULLDOZE

func _set_param(tv: int, prm) -> void:
	match tv:
		Tool.SIGNAL: sig_type = int(prm)
		Tool.OBJECT: obj_kind = str(prm)
		Tool.ROAD: road_kind = int(prm)
		Tool.STOP: stop_mode = str(prm)
		Tool.RAIL: rail_el_mode = str(prm) == "el"
		Tool.AIRPORT: ap_kind = int(prm)
		Tool.LINE: line_kind = str(prm)

func _update_grid() -> void:
	Mats.set_terrain_flag("grid", 1.0 if grid_always or (tool != Tool.INFO and tool != Tool.LINE) else 0.0)

func _signal_help() -> void:
	if help_panel != null:
		help_panel.queue_free(); help_panel = null; return
	help_panel = PanelContainer.new(); help_panel.add_theme_stylebox_override("panel", _panel_style(0.97))
	help_panel.anchor_left = 0.5; help_panel.anchor_right = 0.5; help_panel.offset_left = -360; help_panel.offset_right = 360; help_panel.offset_top = 130
	lines_panel.get_parent().add_child(help_panel)
	var vb := VBoxContainer.new(); help_panel.add_child(vb)
	var title := Label.new(); title.text = "Návěstidla – co které dělá"; title.add_theme_font_size_override("font_size", 22); vb.add_child(title)
	var rt := RichTextLabel.new(); rt.bbcode_enabled = true; rt.fit_content = true; rt.custom_minimum_size = Vector2(700, 0)
	rt.add_theme_font_size_override("normal_font_size", 15); rt.add_theme_font_size_override("bold_font_size", 15)
	rt.text = HELP_SIGNALS
	vb.add_child(rt)
	var close := Button.new(); close.text = "Zavřít"; close.pressed.connect(func(): help_panel.queue_free(); help_panel = null)
	vb.add_child(close)

const HELP_SIGNALS := """Návěstidla dělí trať na úseky. Vlak vjede do dalšího úseku jen tehdy, když je volný. Díky tomu po jedné trati jezdí víc vlaků za sebou a ve výhybnách se míjejí.

[b]Bez návěstidel[/b] si vlak zabere celou trať až do další stanice. Na jedné koleji pak jezdí jen jeden vlak.

[b]Blokové návěstidlo[/b] (červené a zelené světlo)
Úsek za ním je jeden celek až k dalším návěstidlům, včetně všech odboček. Když je kdekoli v něm jiný vlak, svítí červeně. Hodí se na rovnou trať mezi stanicemi. Volné svítí zeleně.

[b]Cestové návěstidlo[/b] (bílá tabulka pod světly)
Vlak si za ním zabere jen kolej, po které opravdu pojede. Dva vlaky tak projedou stejnou křižovatkou zároveň, když se jejich cesty nekříží. Patří ke křižovatkám a před nádraží. Normálně svítí červeně, zelenou ukáže, až si cestu zabere přijíždějící vlak.

[b]Jednosměrné cestové návěstidlo[/b] (oranžová šipka na ikoně)
Funguje jako cestové, ale proti směru jím vlak neprojede. Tak určíš, po které koleji jezdí vlaky jedním směrem, například na dvoukolejce nebo ve smyčce.

[b]Směr:[/b] nové návěstidlo platí jen ve směru, kterým táhneš myší. Z druhé strany ho vlak projede bez zastavení. Dalším kliknutím na postavené návěstidlo ho otočíš, dalším nastavíš oba směry a dalším ho vrátíš. Obousměrná návěstidla na jednokolejné trati nedávej: vlaky jedoucí proti sobě by se mezi nimi zasekly. Na jednokolejce se vlaky míjejí ve výhybnách nebo ve stanicích se dvěma kolejemi.

[b]Stavba:[/b] klikni na rovnou kolej, nebo táhni po trati a návěstidla se postaví na každé 4. políčko. Nejdou na nádraží, výhybku, přejezd ani do depa. Odstraníš je bouráním, kolej zůstane.

[b]Typy z OpenTTD, které tu nejsou:[/b] vjezdové, odjezdové a kombinované (takzvané předvěsti) slouží v OpenTTD k rozdělování vlaků na volná nástupiště. Tady to cestová návěstidla zvládnou sama, vlak si volné nástupiště najde."""

func toggle_lines() -> void:
	lines_panel.visible = not lines_panel.visible
	view_panel.visible = false
	_refresh_lines()

## One small button per stop of the line; its menu sets the orders (full load, no unloading, transfer...).
func _order_rows(l: Dictionary, li: int) -> Control:
	var flow := HFlowContainer.new()
	flow.custom_minimum_size = Vector2(540, 0)
	for k in l.stops.size():
		var mb := MenuButton.new(); mb.flat = false
		var kv: int = k
		var ot := game.orders_text(l, k)
		mb.text = "%d. %s%s" % [k + 1, game.stops[l.stops[k]].name, (" [%s]" % ot) if ot != "" else ""]
		mb.add_theme_font_size_override("font_size", 13)
		mb.tooltip_text = "Příkazy pro tuto zastávku"
		var pm := mb.get_popup()
		pm.hide_on_checkable_item_selection = false
		for f in Game.ORDER_NAMES:
			pm.add_check_item(f[1], int(f[0]))
			pm.set_item_checked(pm.get_item_index(int(f[0])), game.order_at(l, k) & int(f[0]) != 0)
		pm.add_separator()
		pm.add_item("Posunout v pořadí dřív", 1001); pm.add_item("Posunout v pořadí později", 1002); pm.add_item("Odebrat zastávku z linky", 1003)
		pm.id_pressed.connect(func(id):
			if id == 1001: game.line_move_stop(li, kv, -1)
			elif id == 1002: game.line_move_stop(li, kv, 1)
			elif id == 1003: game.line_remove_stop(li, kv)
			else: game.set_order(li, kv, id, game.order_at(game.lines[li], kv) & id == 0)
			Sound.play("click", -10.0)
			_refresh_lines())
		flow.add_child(mb)
	return flow

func _refresh_lines() -> void:
	for c in lines_box.get_children():
		c.queue_free()
	var title := Label.new(); title.text = "Linky a vozidla"; title.add_theme_font_size_override("font_size", 20)
	lines_box.add_child(title)
	var any := false
	for li in game.lines.size():
		var l: Dictionary = game.lines[li]
		if not l.alive or int(l.get("owner", 0)) != 0:
			continue
		any = true
		var row := HBoxContainer.new()
		var sw := TextureRect.new(); sw.texture = Icons.tex({"bus": "bus", "truck": "truck", "train": "train", "tram": "tram", "metro": "metro", "ship": "ship", "air": "plane"}[l.kind], 48); sw.custom_minimum_size = Vector2(26, 26)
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
		var ord_rows := _order_rows(l, liv)
		if l.kind == "train":
			var tb := Button.new(); tb.text = "+ vlak"
			tb.pressed.connect(func(): _train_dialog(liv))
			var tr2 := Button.new(); tr2.text = "− vlak"
			tr2.pressed.connect(func(): game.remove_bus(liv); _refresh_lines())
			row.add_child(tb); row.add_child(tr2)
			lines_box.add_child(row)
			lines_box.add_child(ord_rows)
			for tv in l.buses:
				var tl := Label.new()
				tl.text = "      %d× %s + %d× %s: %d t, %d km/h, palivo %s" % [tv.n_locos, tv.loco.name, tv.wagons.size(), tv.wagon.name, int(tv.mass_t()), int(tv.speed * 3.6), ("%d %%" % int(100.0 * tv.fuel / maxf(1.0, float(tv.loco.tank) * tv.n_locos))) if tv.loco.fuel != "electric" else "elektřina"]
				tl.add_theme_color_override("font_color", OttdTheme.DIM); tl.add_theme_font_size_override("font_size", 14)
				lines_box.add_child(tl)
			continue
		var addst := Button.new(); addst.text = "+ zastávka"; addst.focus_mode = Control.FOCUS_NONE
		addst.tooltip_text = "Přidat další zastávky na konec linky. Pořadí a mazání: klikni na zastávku v seznamu níž."
		var li_add: int = li
		addst.pressed.connect(func():
			line_kind = str(game.lines[li_add].kind)
			set_tool(Tool.LINE)
			append_li = li_add
			_update_line_bar())
		row.add_child(addst)
		var buy := MenuButton.new(); buy.text = "+ vozidlo"; buy.flat = false
		var models: Array = game.current_models(l.kind)
		for mi in models.size():
			buy.get_popup().add_item("%s – %d %s, %d km/h, %s" % [models[mi].name, models[mi].cap, "t" if l.kind == "truck" or models[mi].get("freight", false) else "míst", int(models[mi].speed), Game.fmt_money(int(models[mi].price * game.cost_index()))], mi)
		buy.get_popup().id_pressed.connect(func(id): game.add_bus(liv, models[id]); _refresh_lines())
		if l.kind == "air":
			for mi2 in models.size():
				buy.get_popup().set_item_text(mi2, "%s – %d míst, %d km/h, dolet %d km, dráha %d m, %s, provoz %s/rok" % [models[mi2].name, models[mi2].cap, int(models[mi2].speed), int(models[mi2].range), int(models[mi2].runway), Game.fmt_money(int(models[mi2].price * game.cost_index())), Game.fmt_money(int(models[mi2].run * game.cost_index()))])
		var rem := Button.new(); rem.text = "− vozidlo"
		rem.pressed.connect(func(): game.remove_bus(liv); _refresh_lines())
		row.add_child(buy); row.add_child(rem)
		lines_box.add_child(row)
		lines_box.add_child(ord_rows)
	if not any:
		var e := Label.new(); e.text = "Zatím žádné linky. Postav zastávky a depo (ikona silnice),\npak zvol novou autobusovou nebo nákladní linku a klikej na zastávky."
		lines_box.add_child(e)


# ------------------------------------------------------------------ input

var hover_corner := Vector2i(-1, -1)

func _pick_tile(mp: Vector2) -> Vector2i:
	var p := _pick_point(mp)
	if p.x < -1e8: return Vector2i(-1, -1)
	hover_corner = Vector2i(int(round(p.x / World.TS)), int(round(p.z / World.TS)))
	return Vector2i(int(floor(p.x / World.TS)), int(floor(p.z / World.TS)))

func _pick_point(mp: Vector2) -> Vector3:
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
			return o + d * hi
		t += 2.0
	return Vector3(-1e9, 0, 0)

func _unhandled_input(e: InputEvent) -> void:
	if game == null or menu != null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		_key(e)
	if e is InputEventMouseMotion:
		var oc := hover_corner
		var nh := _pick_tile(e.position)
		if nh != hover or oc != hover_corner:
			hover = nh
			_update_ghost()
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var t := _pick_tile(e.position)
		if e.pressed:
			_click(t)
		elif tool in [Tool.ROAD, Tool.RAIL, Tool.STATION, Tool.SIGNAL, Tool.LEVEL, Tool.COPY, Tool.TREES, Tool.BULLDOZE, Tool.RAISE, Tool.LOWER, Tool.BRIDGE, Tool.TUNNEL, Tool.CONVROAD, Tool.ONEWAY, Tool.TRAM, Tool.METRO, Tool.ELECTRIFY, Tool.CANAL, Tool.RIVER] and drag_start.x >= 0:
			if t.x >= 0:
				if tool == Tool.CANAL or tool == Tool.RIVER:
					game.build_canal(drag_start, t, World.CANAL if tool == Tool.CANAL else World.RIVER)
				elif tool == Tool.CONVROAD:
					var nc := game.convert_road(drag_start, t, road_kind)
					if nc > 0: toast("Přestavěno políček: %d." % nc)
				elif tool == Tool.ONEWAY:
					game.set_oneway(drag_start, t)
				elif tool == Tool.TRAM:
					game.build_tram(drag_start, t)
				elif tool == Tool.METRO:
					game.build_metro(drag_start, t)
				elif tool == Tool.ELECTRIFY:
					var ne := game.electrify(drag_start, t, not Input.is_key_pressed(KEY_CTRL))
					if ne > 0: toast("%s políček: %d." % ["Trolej odstraněna z" if Input.is_key_pressed(KEY_CTRL) else "Elektrizováno", ne])
				elif tool == Tool.TUNNEL:
					if game.build_link(drag_start, t, "tunnel", link_way) >= 0: toast("Tunel postaven.")
				elif tool == Tool.BRIDGE:
					_bridge_dialog(drag_start, t)
				elif tool == Tool.RAISE or tool == Tool.LOWER:
					game.terraform(drag_start, hover_corner, 1 if tool == Tool.RAISE else -1)
				elif tool == Tool.COPY:
					blueprint = Blueprint.copy(game, drag_start, t)
					if Blueprint.is_empty(blueprint): toast("V té ploše není nic ke zkopírování.")
					else:
						toast("Zkopírováno: %d úseků, %d návěstidel. Klikni, kam je vložit. R otáčí. Ctrl+B sekci uloží." % [blueprint.runs.size(), blueprint.signals.size()])
						drag_start = Vector2i(-1, -1); set_tool(Tool.PASTE); return
				elif tool == Tool.LEVEL:
					var c0 := game.level_land(drag_start, t)
					if c0 == 0: toast("Terén už je rovný.")
				elif tool == Tool.TREES:
					game.plant_trees(drag_start, t)
				elif tool == Tool.BULLDOZE:
					if drag_start == t:
						if not (game.metro_view and game.remove_metro_at(t)): game.bulldoze(t)
					else: game.bulldoze_area(drag_start, t)
				elif tool == Tool.SIGNAL:
					if t == drag_start:
						game.build_signal(t, sig_type)
					else:
						var n := game.build_signals_along(drag_start, t, sig_type, sig_gap, Input.is_key_pressed(KEY_CTRL))
						toast("Postaveno návěstidel: %d." % n)
				elif tool == Tool.ROAD:
					game.build_road(drag_start, t, road_kind)
				elif tool == Tool.STATION:
					var sb: Vector2i = t
					if t == drag_start: sb = t + (Vector2i(0, st_len - 1) if st_rot == 1 else Vector2i(st_len - 1, 0))
					if game.build_station_grid(drag_start, sb, st_tracks) >= 0:
						toast("Nádraží postaveno.")
						if rail_el_mode: game.electrify(drag_start, t, true)
				else:
					game.build_rail(drag_start, t, rail_el_mode)
			drag_start = Vector2i(-1, -1)
			_update_ghost()

## Keyboard shortcuts as in OpenTTD. Number keys work in the open toolbar (road or rail),
## A, D and the F keys work everywhere.
func _key(e: InputEventKey) -> void:
	var k := e.keycode
	if tool == Tool.STATION and k == KEY_R and not e.ctrl_pressed:
		st_rot = 1 - st_rot; _update_ghost(); return
	if tool == Tool.PASTE and k == KEY_R and not e.ctrl_pressed:
		if not Blueprint.is_empty(blueprint): blueprint = Blueprint.rotated(blueprint)
		_update_ghost(); return
	if e.ctrl_pressed:
		match k:
			KEY_1: _toggle_view("labels")
			KEY_2: _toggle_view("trees")
			KEY_3, KEY_X: _toggle_view("bld")
			KEY_S: _screenshot()
			KEY_C:
				if e.alt_pressed: Windows.cheats(self)
				else: set_tool(Tool.COPY)
			KEY_V: set_tool(Tool.PASTE)
			KEY_B: Windows.blueprints(self)
		return
	if e.shift_pressed:
		match k:
			KEY_F1, KEY_F2: toggle_lines()
			KEY_F5: rig.zoom(0.8)
			KEY_F6: rig.zoom(1.25)
			KEY_F7: _pick_cat("rail")
			KEY_F8: _pick_cat("road")
			KEY_F9: _pick_cat("ship")
			KEY_F10: _pick_cat("plane")
			KEY_EQUAL: rig.zoom(0.8)
		return
	match k:
		KEY_ESCAPE:
			if help_panel != null:
				help_panel.queue_free(); help_panel = null
			elif bridge_dlg != null:
				bridge_dlg.queue_free(); bridge_dlg = null
			elif tool != Tool.INFO or info_panel.visible or fin_panel.visible or lines_panel.visible or view_panel.visible:
				set_tool(Tool.INFO); info_panel.visible = false; fin_panel.visible = false; lines_panel.visible = false; view_panel.visible = false
			else:
				_open_menu(true)
		KEY_DELETE:
			_close_win()
			info_panel.visible = false; fin_panel.visible = false; lines_panel.visible = false; view_panel.visible = false
			if help_panel != null: help_panel.queue_free(); help_panel = null
			if train_dlg != null: train_dlg.queue_free(); train_dlg = null
		KEY_F1, KEY_PAUSE: game.speed = 0.0 if game.speed > 0.0 else 1.0
		KEY_F2, KEY_F3: _open_menu(true)
		KEY_F8: _toggle_fin()
		KEY_F5: _towns_window()
		KEY_F6: _subsidy_window()
		KEY_F12: _industry_window()
		KEY_F9: Windows.vehicles(self)
		KEY_M: _toggle_minimap()
		KEY_F4: Windows.league(self)
		KEY_F10: Windows.news(self)
		KEY_F11: Windows.graphs(self)
		KEY_A: _show_sub("rail"); set_tool(Tool.RAIL)
		KEY_D: set_tool(Tool.BULLDOZE)
		KEY_Q: set_tool(Tool.LOWER)
		KEY_W: set_tool(Tool.RAISE)
		KEY_E: set_tool(Tool.LEVEL)
		KEY_L: _pick_cat("land")
		KEY_X: _toggle_view("bld")
		KEY_C, KEY_Z:
			if hover.x >= 0:
				rig.look_at_point(game.world.center(hover.x, hover.y))
				if k == KEY_Z: rig.zoom(0.6)
		KEY_EQUAL, KEY_KP_ADD: rig.zoom(0.8)
		KEY_MINUS, KEY_KP_SUBTRACT: rig.zoom(1.25)
		KEY_ENTER, KEY_KP_ENTER: _finish_line()
		_:
			if tool == Tool.SIGNAL and (k == KEY_COMMA or k == KEY_PERIOD):
				sig_gap = clampi(sig_gap + (1 if k == KEY_PERIOD else -1), 2, 20); set_tool(Tool.SIGNAL)
				toast("Návěstidla každé %d. políčko." % sig_gap); return
			if cur_cat == "rail":
				match k:
					KEY_1, KEY_2, KEY_3, KEY_4, KEY_5: set_tool(Tool.RAIL)
					KEY_6, KEY_R: set_tool(Tool.BULLDOZE)
					KEY_7: set_tool(Tool.RDEPOT)
					KEY_9: set_tool(Tool.STATION)
					KEY_S: set_tool(Tool.SIGNAL)
					KEY_8: set_tool(Tool.WAYPOINT)
					KEY_C: set_tool(Tool.ELECTRIFY)
					KEY_B: set_tool(Tool.BRIDGE)
					KEY_T: set_tool(Tool.TUNNEL)
			elif cur_cat == "plane" and k == KEY_R:
				ap_rot = 1 - ap_rot; _update_ghost()
			elif cur_cat == "ship":
				match k:
					KEY_1: set_tool(Tool.CANAL)
					KEY_3, KEY_R: set_tool(Tool.BULLDOZE)
					KEY_4: set_tool(Tool.SDEPOT)
					KEY_5: set_tool(Tool.DOCK)
					KEY_6: set_tool(Tool.BUOY)
					KEY_7: set_tool(Tool.RIVER)
					KEY_8: set_tool(Tool.BRIDGE)
			elif cur_cat == "land":
				match k:
					KEY_U: set_tool(Tool.BUYLAND)
					KEY_I: set_tool(Tool.TREES)
					KEY_O: set_tool(Tool.SIGN)
					KEY_P: set_tool(Tool.OBJECT)
			elif cur_cat == "road" and (k == KEY_B or k == KEY_T):
				set_tool(Tool.BRIDGE if k == KEY_B else Tool.TUNNEL)
			elif cur_cat == "road":
				match k:
					KEY_1, KEY_2, KEY_3, KEY_G: set_tool(Tool.ROAD)
					KEY_4, KEY_R: set_tool(Tool.BULLDOZE)
					KEY_5: set_tool(Tool.DEPOT)
					KEY_6: stop_mode = "bus"; set_tool(Tool.STOP)
					KEY_7: stop_mode = "truck"; set_tool(Tool.STOP)
					KEY_8: set_tool(Tool.ONEWAY)
					KEY_C: set_tool(Tool.CONVROAD)

## Choose the bridge type, as in OpenTTD: only types long enough for the span and available this year.
func _bridge_dialog(a: Vector2i, b: Vector2i) -> void:
	var l := game.world.plan_link(a, b, "bridge", link_way)
	if l.is_empty():
		toast(game.world.link_error); Sound.play("error"); return
	var types := game.bridge_types(int(l.n))
	if types.is_empty():
		toast("Tak dlouhý most se v roce %d ještě stavět neumí." % game.year); return
	if bridge_dlg != null: bridge_dlg.queue_free()
	bridge_dlg = PanelContainer.new(); bridge_dlg.add_theme_stylebox_override("panel", _panel_style(0.97))
	bridge_dlg.anchor_left = 0.5; bridge_dlg.anchor_right = 0.5; bridge_dlg.offset_left = -260; bridge_dlg.offset_right = 260; bridge_dlg.offset_top = 170
	lines_panel.get_parent().add_child(bridge_dlg)
	var vb := VBoxContainer.new(); bridge_dlg.add_child(vb)
	var lb := Label.new(); lb.text = "Vyber most (%d políček, výška mostovky %d m nad koncem)" % [int(l.n) - 1, int(float(l.deck) - minf(float(l.ha), float(l.hb)))]; vb.add_child(lb)
	for ti in types:
		var bt: Dictionary = World.BRIDGE_TYPES[ti]
		l.type = ti
		var btn := Button.new()
		btn.text = "%s – nejvýš %d km/h, %s" % [bt.name, int(bt.speed), Game.fmt_money(game.link_cost(l))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var tiv: int = ti
		btn.pressed.connect(func():
			if game.build_link(a, b, "bridge", link_way, tiv) >= 0: toast("%s postaven." % bt.name)
			bridge_dlg.queue_free(); bridge_dlg = null)
		vb.add_child(btn)
	var cancel := Button.new(); cancel.text = "Zrušit"; cancel.pressed.connect(func(): bridge_dlg.queue_free(); bridge_dlg = null)
	vb.add_child(cancel)

func _close_win() -> void:
	if win != null: win.queue_free(); win = null

## A centred window with a title, a scrollable body and a close button.
func _window(title: String, width := 640) -> VBoxContainer:
	_close_win()
	win = PanelContainer.new(); win.add_theme_stylebox_override("panel", _panel_style(0.97))
	win.anchor_left = 0.5; win.anchor_right = 0.5; win.offset_left = -width / 2; win.offset_right = width / 2; win.offset_top = 130
	lines_panel.get_parent().add_child(win)
	var outer := VBoxContainer.new(); win.add_child(outer)
	# caption bar like OpenTTD: close box on the left, title in the middle, drag it to move the window
	var cap := PanelContainer.new()
	var cs := StyleBoxFlat.new(); cs.bg_color = OttdTheme.CAPTION; cs.content_margin_left = 4; cs.content_margin_right = 4; cs.content_margin_top = 2; cs.content_margin_bottom = 2
	cap.add_theme_stylebox_override("panel", cs)
	cap.mouse_default_cursor_shape = Control.CURSOR_MOVE
	outer.add_child(cap)
	var hb := HBoxContainer.new(); cap.add_child(hb)
	var wself := win
	var x := Button.new(); x.text = "✕"; x.focus_mode = Control.FOCUS_NONE
	x.pressed.connect(func():
		if win == wself: win = null
		if is_instance_valid(wself): wself.queue_free())
	hb.add_child(x)
	var lt := Label.new(); lt.text = title; lt.add_theme_font_size_override("font_size", 18); lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lt.add_theme_color_override("font_color", Color(1, 1, 1))
	lt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lt)
	# the pin keeps this window open while you open others (like the sticky pin in OpenTTD)
	var pin := Button.new(); pin.text = "📌"; pin.focus_mode = Control.FOCUS_NONE; pin.toggle_mode = true
	pin.tooltip_text = "Připíchnout: okno zůstane otevřené, i když otevřeš další. Zavřeš ho křížkem."
	pin.toggled.connect(func(on: bool):
		if on and win == wself:
			win = null
			wself.offset_left -= 60; wself.offset_right -= 60
		pin.disabled = true)
	hb.add_child(pin)
	var wref := win
	cap.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and is_instance_valid(wref):
			wref.offset_left += e.relative.x; wref.offset_right += e.relative.x
			wref.offset_top = maxf(0.0, wref.offset_top + e.relative.y))
	var sc := ScrollContainer.new(); sc.custom_minimum_size = Vector2(width - 30, 420); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var body := VBoxContainer.new(); body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(body)
	return body

func _towns_window() -> void:
	var body := _window("Města")
	var order: Array = range(game.towns.size())
	order.sort_custom(func(a, b): return game.towns[a].pop > game.towns[b].pop)
	for ti in order:
		var t: Dictionary = game.towns[ti]
		if not Towns.active(t): continue
		TownHall.ensure(t)
		var b := Button.new(); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s – %d obyv., hodnocení: %s" % [t.name, t.pop, TownHall.rating_name(t.rating)]
		var tiv: int = ti
		b.pressed.connect(func(): _town_window(tiv))
		body.add_child(b)

func _town_window(ti: int) -> void:
	var t: Dictionary = game.towns[ti]
	TownHall.ensure(t)
	var body := _window(t.name)
	var info := Label.new()
	var st := 0
	for s in game.stops:
		if s.alive and game.town_of(s.tile) == ti and not s.get("buoy", false): st += 1
	var dm: float = float(t.get("demand", 0.5))
	var head := "Růst: %s (poptávka %d %%)\n" % ["rychlý" if dm > 0.9 else ("běžný" if dm > 0.5 else ("pomalý" if dm >= 0.3 else "úpadek")), int(dm * 100)]
	if t.has("districts"): head = "Čtvrti: %s\n" % ", ".join(t.districts) + head
	info.text = head + "Obyvatel: %d\nVaše hodnocení u samosprávy: %s (%d)\nVaše stanice ve městě: %d\nPřepraveno cestujících tento měsíc: %d%s%s%s%s" % [t.pop, TownHall.rating_name(t.rating), int(t.rating), st, t.served,
		"\nSocha majitele firmy stojí." if t.statue else "", ("\nOprava silnic: %d dní" % int(t.roadworks_days)) if t.roadworks_days > 0 else "", ("\nVýhradní práva: %d dní" % int(t.exclusive_days)) if t.exclusive_days > 0 else "", ("\nSamospráva nejedná ještě %d dní." % int(t.ban_days)) if t.ban_days > 0 else ""]
	body.add_child(info)
	var go := Button.new(); go.text = "Ukázat na mapě"
	go.pressed.connect(func(): rig.look_at_point(game.world.center(t.center.x, t.center.y)))
	body.add_child(go)
	var hl := Label.new(); hl.text = "\nAkce místní samosprávy"; hl.add_theme_font_size_override("font_size", 18); body.add_child(hl)
	for a in TownHall.ACTIONS:
		var row := HBoxContainer.new()
		var bt := Button.new(); bt.custom_minimum_size = Vector2(300, 0); bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bt.text = "%s – %s" % [a[1], Game.fmt_money(TownHall.action_cost(game, t, a[0]))]
		var why := TownHall.can_do(t, a[0])
		bt.disabled = why != ""
		bt.tooltip_text = a[3] if why == "" else why
		var aid: String = a[0]
		bt.pressed.connect(func():
			if TownHall.do_action(game, ti, aid): Sound.play("cash")
			_town_window(ti))
		row.add_child(bt)
		var dl := Label.new(); dl.text = a[3]; dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.add_theme_font_size_override("font_size", 13); dl.add_theme_color_override("font_color", OttdTheme.DIM)
		row.add_child(dl)
		body.add_child(row)

func _industry_window() -> void:
	var body := _window("Průmysl", 720)
	for ind in game.industries:
		var ty: Dictionary = Industry.TYPES[ind.kind]
		var outs: Array = []
		for c in ty.out: outs.append("%s %d t/den" % [Industry.cargo_name(c), ty.out[c]])
		if ty.has("make"): outs.append("z dodávek: %s" % Industry.cargo_name(ty.make[0]))
		var b := Button.new(); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s – %s%s – obsluhuje %d stanic" % [ind.name, ", ".join(outs), (", přijímá " + ", ".join(ty.inp.map(func(c): return Industry.cargo_name(c)))) if not ty.inp.is_empty() else "", ind.nstops]
		var tt: Vector2i = ind.tile
		b.pressed.connect(func(): rig.look_at_point(game.world.center(tt.x + 1, tt.y + 1)))
		body.add_child(b)
	var hl := Label.new(); hl.text = "\nŘetězce: uhlí → elektrárna; dřevo → pila → zboží; ruda + uhlí → ocelárna → ocel → továrna → zboží;\nropa → rafinerie → zboží; obilí, dobytek, ryby → potravinárna → potraviny; zboží a potraviny → města."
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; body.add_child(hl)
	var fl := Label.new(); fl.text = "\nFinancovat nový závod (poblíž středu obrazovky). Doly a vrty vyžadují průzkum, který se může nepovést:"
	fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; body.add_child(fl)
	var flow := HFlowContainer.new(); body.add_child(flow)
	for k in Industry.TYPES:
		var fb := Button.new()
		var prim: bool = Industry.TYPES[k].inp.is_empty()
		fb.text = "%s (%s)" % [Industry.TYPES[k].name, Game.fmt_money(int((900000 if prim else 1500000) * game.cost_index()))]
		var kv: String = k
		fb.pressed.connect(func():
			var c := Vector2i(int(rig.target.x / World.TS), int(rig.target.z / World.TS))
			var ii := game.fund_industry(kv, c)
			if ii >= 0: rig.look_at_point(game.world.center(game.industries[ii].tile.x + 1, game.industries[ii].tile.y + 1))
			_industry_window())
		flow.add_child(fb)

func _subsidy_window() -> void:
	var body := _window("Dotace")
	var any := false
	for sub in game.subsidies:
		any = true
		var l := Label.new()
		if sub.awarded:
			l.text = "Získáno: %s – dvojnásobné tržby ještě %d dní" % [sub.label, int(sub.until) - game.abs_day()]
			l.add_theme_color_override("font_color", Color(0.05, 0.4, 0.1))
		else:
			l.text = "Nabídka: %s – platí ještě %d dní" % [sub.label, int(sub.offer_until) - game.abs_day()]
		body.add_child(l)
	if not any:
		var e := Label.new(); e.text = "Zatím žádné nabídky. Nové přicházejí během roku, ozve se zpráva."; body.add_child(e)

func _sign_dialog(t: Vector2i) -> void:
	if sign_dlg != null: sign_dlg.queue_free()
	sign_dlg = PanelContainer.new(); sign_dlg.add_theme_stylebox_override("panel", _panel_style(0.97))
	sign_dlg.anchor_left = 0.5; sign_dlg.anchor_right = 0.5; sign_dlg.offset_left = -220; sign_dlg.offset_right = 220; sign_dlg.offset_top = 200
	lines_panel.get_parent().add_child(sign_dlg)
	var vb := VBoxContainer.new(); sign_dlg.add_child(vb)
	var lb := Label.new(); lb.text = "Text cedule (prázdný ceduli smaže)"; vb.add_child(lb)
	var ed := LineEdit.new(); ed.text = game.signs.get(t, ""); ed.max_length = 60; vb.add_child(ed)
	var done := func(_x = null):
		game.place_sign(t, ed.text)
		sign_dlg.queue_free(); sign_dlg = null
	ed.text_submitted.connect(done)
	var ok := Button.new(); ok.text = "Hotovo"; ok.pressed.connect(done); vb.add_child(ok)
	ed.grab_focus.call_deferred()

func _toggle_minimap() -> void:
	minimap.visible = not minimap.visible
	if minimap.visible: minimap.redraw()

func _toggle_view(key: String) -> void:
	if view_checks.has(key):
		view_checks[key].button_pressed = not view_checks[key].button_pressed

func _screenshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://snimky")
	var fn := "user://snimky/tranzit-%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	get_viewport().get_texture().get_image().save_png(fn)
	toast("Snímek uložen: %s" % ProjectSettings.globalize_path(fn))

func _click(t: Vector2i) -> void:
	game.join_far = Input.is_key_pressed(KEY_CTRL)
	if not game.world.inside(t.x, t.y):
		return
	match tool:
		Tool.ROAD, Tool.RAIL, Tool.STATION, Tool.SIGNAL, Tool.LEVEL, Tool.COPY, Tool.TREES, Tool.BULLDOZE, Tool.BRIDGE, Tool.TUNNEL, Tool.CONVROAD, Tool.ONEWAY, Tool.TRAM, Tool.METRO, Tool.ELECTRIFY:
			drag_start = t
		Tool.FOUNDTOWN:
			if game.found_town(t) >= 0: Sound.play("build")
		Tool.PASTE:
			if Blueprint.is_empty(blueprint): toast("Nejdřív něco zkopíruj (Ctrl+C).")
			else: Blueprint.paste(game, blueprint, t - Vector2i(blueprint.w / 2, blueprint.h / 2))
		Tool.AIRPORT:
			if game.build_airport(t, ap_kind, ap_rot) >= 0: toast("%s postaveno." % Game.AIRPORTS[ap_kind].name)
		Tool.DOCK:
			if game.build_dock(t) >= 0: toast("Přístav postaven.")
		Tool.SDEPOT:
			if game.build_ship_depot(t) >= 0: toast("Lodní depo postaveno.")
		Tool.BUOY:
			if game.build_buoy(t) >= 0: toast("Bóje položena.")
		Tool.CANAL, Tool.RIVER:
			drag_start = t
		Tool.WAYPOINT:
			if game.build_waypoint(t) >= 0: toast("Průjezdný bod postaven. Přidej ho do linky jako zastávku.")
		Tool.RAISE, Tool.LOWER:
			drag_start = hover_corner
		Tool.BUYLAND:
			if game.buy_land(t): toast("Pozemek koupen.")
		Tool.SIGN:
			_sign_dialog(t)
		Tool.OBJECT:
			if game.place_object(t, obj_kind): toast("%s postaven." % Game.OBJECTS[obj_kind].name)
		Tool.RDEPOT:
			if game.build_rail_depot(t) >= 0:
				toast("Vlakové depo postaveno. Vlaky sem jezdí pro palivo.")
		Tool.STOP:
			if stop_mode == "metro":
				if game.build_metro_station(t) >= 0: toast("Stanice metra postavena.")
				_update_top(); return
			var sk: String = "both" if stop_mode == "tram" else stop_mode.trim_suffix("_bay")
			if game.build_stop(t, sk, stop_mode.ends_with("_bay")) >= 0:
				toast("Zastávka postavena.")
		Tool.DEPOT:
			if game.build_depot(t) >= 0:
				toast("Depo postaveno. Teď vytvoř linku a přidej autobusy.")
		Tool.LINE:
			var si: int = game.world.mstop.get(t, -1) if line_kind == "metro" else game.world.stop[game.world.idx(t.x, t.y)]
			if si < 0:
				toast("Klikni na zastávku.")
			elif append_li >= 0:
				if game.line_add_stop(append_li, si): Sound.play("click")
				_update_line_bar(); _update_top(); return
			elif not line_draft.is_empty() and line_draft[line_draft.size() - 1] == si and line_draft.size() >= 2:
				_finish_line(); return
			elif line_draft.is_empty() or line_draft[line_draft.size() - 1] != si:
				line_draft.append(si)
				toast("Linka: %d zastávek. Klikni na další, nebo linku dokonči (Enter, tlačítko dole, nebo znovu klik na poslední zastávku)." % line_draft.size())
			_update_line_bar()
		Tool.INFO:
			_show_info(t)
	_update_top()

## Screenshots of the interface for checking its look: --uishot
func _uishot() -> void:
	await get_tree().create_timer(4.0).timeout
	game.add_news("Nové modely v roce 1990: Kloubový 18. Koupíš je v depu.")
	_pick_cat("rail"); _update_top()
	if "--allwin" in OS.get_cmdline_user_args():
		# every window in turn, on a small demo network
		var bot := preload("res://tests/bot.gd").new()
		add_child(bot)
		bot.build_demo(self)
		for i in 600: game.step(0.05)
		var wins := {"vehicles": func(): Windows.vehicles(self), "graphs": func(): Windows.graphs(self), "news": func(): Windows.news(self),
			"league": func(): Windows.league(self), "goals": func(): Windows.goals(self), "score": func(): Windows.score(self),
			"stations": func(): Windows.stations(self), "rates": func(): Windows.cargo_rates(self), "blueprints": func(): Windows.blueprints(self),
			"cheats": func(): Windows.cheats(self), "towns": func(): _towns_window(), "town": func(): _town_window(0),
			"vehicle": func(): if not game.buses.is_empty(): Windows.vehicle(self, game.buses[0]),
			"station": func(): Windows.station(self, 0)}
		for k in wins:
			(wins[k] as Callable).call()
			await get_tree().create_timer(0.8).timeout
			get_viewport().get_texture().get_image().save_png("/tmp/win_%s.png" % k)
		get_tree().quit()
		return
	Windows.rules(self)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/ui_0.png")
	Windows.buy_window(self, "Depo", ["bus", "truck", "tram"])
	toggle_lines(); _toggle_fin()
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/ui_1.png")
	get_tree().quit()

func _update_line_bar() -> void:
	if line_bar == null: return
	line_bar.visible = tool == Tool.LINE
	if station_bar != null: station_bar.visible = tool == Tool.STATION
	if not line_bar.visible: return
	var names: Array = []
	for si in line_draft: names.append(str(game.stops[si].name))
	if append_li >= 0 and append_li < game.lines.size():
		line_bar_label.text = "Přidávání zastávek na linku %s: klikni na další zastávku. Hotovo = Dokončit." % game.lines[append_li].name
		return
	var what: String = ("Vozidlo: %s. " % pending_model.name) if not pending_model.is_empty() else ""
	line_bar_label.text = what + ("Klikej na zastávky v pořadí, jak má linka jet." if names.is_empty() else "%d: %s" % [names.size(), " → ".join(names)])

## Enter finishes the line even when a button or a text field has the keyboard focus.
func _input(e: InputEvent) -> void:
	if game != null and tool == Tool.LINE and e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER):
		var fo := get_viewport().gui_get_focus_owner()
		if fo is LineEdit: return
		get_viewport().set_input_as_handled()
		_finish_line()

func _finish_line() -> void:
	if tool != Tool.LINE:
		return
	if append_li >= 0:
		append_li = -1; set_tool(Tool.INFO); lines_panel.visible = true; _refresh_lines(); return
	if line_draft.size() < 2:
		toast("Linka potřebuje aspoň dvě zastávky. Klikni na další."); return
	var li := game.create_line(line_draft, line_kind)
	if li >= 0 and line_kind == "train":
		toast("%s vytvořena. Teď sestav vlak." % game.lines[li].name)
		lines_panel.visible = true
		_refresh_lines()
		_train_dialog(li)
	elif li >= 0 and not pending_model.is_empty():
		if game.add_bus(li, pending_model): toast("%s vytvořena, %s vyjíždí." % [game.lines[li].name, pending_model.name])
		lines_panel.visible = true
		_refresh_lines()
	elif li >= 0:
		toast("%s vytvořena. Přidej autobusy v okně Linky (K)." % game.lines[li].name)
		if game.add_bus(li):
			toast("%s vytvořena a vyjel první autobus." % game.lines[li].name)
		lines_panel.visible = true
		_refresh_lines()
	line_draft.clear()
	if li >= 0:
		pending_model = {}
		set_tool(Tool.INFO)
	_update_line_bar()

func _show_info(t: Vector2i) -> void:
	var w := game.world
	var i := w.idx(t.x, t.y)
	var txt := ""
	if w.depot[i] >= 0 and not game.depots[w.depot[i]].get("dead", false):
		Windows.depot(self, w.depot[i]); return
	for dri in game.depots.size():
		if game.depots[dri].get("rail", false) and game.depots[dri].tile == t and not game.depots[dri].get("dead", false):
			Windows.depot(self, dri); return
	if w.industry[i] >= 0:
		var ind: Dictionary = game.industries[w.industry[i]]
		var ty: Dictionary = Industry.TYPES[ind.kind]
		txt = ind.name + "\n"
		for c in ty.out: txt += "Vyrábí: %s, %d t denně\n" % [Industry.cargo_name(c), ty.out[c]]
		for c in ty.inp: txt += "Přijímá: %s\n" % Industry.cargo_name(c)
		if ty.has("make"): txt += "Z dodaných surovin vyrábí: %s\n" % Industry.cargo_name(ty.make[0])
		txt += "Dodáno celkem: %d t\nZastávek v dosahu: %d" % [ind.delivered, ind.nstops]
	elif w.stop[i] >= 0:
		Windows.station(self, w.stop[i])
		var s: Dictionary = game.stops[w.stop[i]]
		txt = "%s\nHodnocení stanice: %d %%\nČeká cestujících: %d\nObyvatel v dosahu: %d\n%s" % [s.name, int(s.get("rating", 50.0)), s.waiting, s.catchment, "Přijímá cestující" if s.accepts else "Málo obyvatel, cestující tu nevystoupí"]
		for c in s.cargo:
			if int(s.cargo[c]) > 0: txt += "\nČeká: %s %d t" % [Industry.cargo_name(c), s.cargo[c]]
		for ii in s.inds: txt += "\nV dosahu: %s" % game.industries[ii].name
		if int(s.get("owner", 0)) != 0: txt += "\nPatří firmě: %s" % game.companies[int(s.owner)].name
	elif w.building[i] >= 0:
		var b: Dictionary = w.buildings[w.building[i]]
		var tn: Dictionary = game.towns[b.town]
		const KN := {"house": "Rodinný dům", "apartment": "Bytový dům", "shop": "Obchody a byty", "office": "Kancelářská věž", "church": "Kostel", "townhall": "Radnice", "school": "Škola", "bank": "Banka", "store": "Obchodní dům", "hospital": "Nemocnice", "stadium": "Stadion", "tower": "Mrakodrap", "hall": "Výstaviště"}
		txt = "%s\n%s, %d podl.\nLidí: %d\n\nMěsto %s: %d obyvatel" % [tn.name, KN.get(b.kind, b.kind), b.floors, b.pop, tn.name, tn.pop]
		_town_window(b.town)
	else:
		var ti := game.town_of(t)
		if ti >= 0:
			var tn: Dictionary = game.towns[ti]
			txt = "Nejbližší město: %s\nObyvatel: %d\nVýška terénu: %.1f m" % [tn.name, tn.pop, w.tile_h(t.x, t.y)]
		else:
			txt = "Výška terénu: %.1f m" % w.tile_h(t.x, t.y)
		txt += "\nSklon políčka: %.1f m" % (w.tile_max(t.x, t.y) - w.tile_min(t.x, t.y))
		if w.road[i] != 0: txt += "\n%s, nejvýš %d km/h" % [World.ROAD_TYPES[w.road_type[i]].name, int(w.road_speed(t, Ways.is_urban(w, t.x, t.y)))]
		if w.rail[i] != 0: txt += "\nŽelezniční trať%s" % (", elektrizovaná" if w.rail_el[i] != 0 else "")
		if w.tram[i] != 0: txt += "\nTramvajová trať"
		if w.metro[i] != 0: txt += "\nPod zemí vede metro"
		if w.owned.has(t): txt += "\nPozemek patří tvojí firmě"
		if w.is_water(t.x, t.y): txt += "\nVoda"
	info_label.text = txt
	info_panel.visible = txt != ""

## The border of the area from which a stop collects passengers and cargo.
func _reach_ring(pv: Preview, tiles: Array, cov: int) -> void:
	var lo := Vector2i(1 << 30, 1 << 30); var hi := Vector2i(-(1 << 30), -(1 << 30))
	for t in tiles:
		lo = Vector2i(mini(lo.x, t.x), mini(lo.y, t.y)); hi = Vector2i(maxi(hi.x, t.x), maxi(hi.y, t.y))
	lo -= Vector2i(cov, cov); hi += Vector2i(cov, cov)
	var ring: Array = []
	for x in range(lo.x, hi.x + 1):
		for z in [lo.y, hi.y]:
			if game.world.inside(x, z): ring.append(Vector2i(x, z))
	for z in range(lo.y + 1, hi.y):
		for x in [lo.x, hi.x]:
			if game.world.inside(x, z): ring.append(Vector2i(x, z))
	var was := pv.bad
	pv.bad = false
	pv.footprint(ring)
	pv.bad = was

func _update_ghost() -> void:
	ghost_mesh.clear_surfaces()
	if game == null or hover.x < 0 or not game.world.inside(hover.x, hover.y):
		return
	var w := game.world
	var dragging := drag_start.x >= 0
	var hgt := "výška %d m" % int(round(w.tile_h(hover.x, hover.y)))
	match tool:
		Tool.CONVROAD, Tool.ONEWAY, Tool.ELECTRIFY:
			var tl2: Array = w.plan_road(drag_start, hover) if dragging else [hover]
			var pvc := Preview.new(ghost_mesh, w, false)
			for tt in tl2:
				pvc.bad = (w.rail[w.idx(tt.x, tt.y)] == 0) if tool == Tool.ELECTRIFY else (w.road[w.idx(tt.x, tt.y)] == 0)
				pvc.footprint([tt])
			pvc.finish()
		Tool.CANAL, Tool.RIVER:
			var tl3: Array = w.plan_road(drag_start, hover) if dragging else [hover]
			var pvk := Preview.new(ghost_mesh, w, false)
			for tt in tl3:
				pvk.bad = not w.can_have_canal(tt) and not w.navigable(tt)
				pvk.water(tt)
			pvk.finish()
		Tool.AIRPORT:
			var at: Array = [hover] if ap_kind == 7 else game.airport_tiles(hover, ap_kind, ap_rot)
			var pva := Preview.new(ghost_mesh, w, false)
			for q in at:
				pva.bad = (ap_kind == 7 and w.building[w.idx(q.x, q.y)] < 0) or (ap_kind != 7 and (not w.inside(q.x, q.y) or not w.is_free(q.x, q.y) or w.is_water(q.x, q.y)))
				pva.footprint([q])
			pva.finish()
		Tool.DOCK, Tool.SDEPOT, Tool.BUOY:
			var okd: bool = (not w.navigable(hover) and w.is_free(hover.x, hover.y)) if tool == Tool.DOCK else w.navigable(hover)
			var pvd := Preview.new(ghost_mesh, w, not okd)
			pvd.tile_box(hover, 2.0 if tool == Tool.BUOY else 6.0, Color(0.6, 0.65, 0.75), 3.0 if tool == Tool.BUOY else 8.0)
			pvd.finish()
		Tool.WAYPOINT:
			var pvw := Preview.new(ghost_mesh, w, w.straight_axis(hover).is_empty())
			pvw.tile_box(hover, 3.2, Color(0.9, 0.3, 0.3), 2.0); pvw.footprint([hover]); pvw.finish()
		Tool.RAIL, Tool.ROAD, Tool.TRAM, Tool.METRO:
			var tiles: Array = w.plan_road(drag_start, hover) if dragging else [hover]
			var ok: bool = true if tool == Tool.METRO else (w.rail_path_ok(tiles) if tool == Tool.RAIL else (w.tram_path_ok(tiles) if tool == Tool.TRAM else w.road_path_ok(tiles)))
			var pv := Preview.new(ghost_mesh, w, not ok)
			if tool == Tool.RAIL or tool == Tool.TRAM or tool == Tool.METRO: pv.rail(tiles)
			else: pv.road(tiles)
			pv.finish()
			if dragging:
				var dh := w.tile_h(hover.x, hover.y) - w.tile_h(drag_start.x, drag_start.y)
				var cost: int = int(tiles.size() * World.ROAD_TYPES[road_kind].cost * game.cost_index()) if tool == Tool.ROAD else int(tiles.size() * (Game.METRO_COST if tool == Tool.METRO else (Game.TRAM_COST if tool == Tool.TRAM else Game.RAIL_COST)) * game.cost_index())
				var slope := absf(dh) / maxf(tiles.size() * World.TS, 1.0) * 100.0
				lbl_hint.text = "%s: %d políček, cena nejvýš %s, převýšení %+d m (stoupání %.1f %%)%s" % [{Tool.RAIL: "Koleje", Tool.ROAD: World.ROAD_TYPES[road_kind].name, Tool.TRAM: "Tramvajová trať", Tool.METRO: "Tunel metra"}[tool], tiles.size(), Game.fmt_money(cost), int(round(dh)), slope, ("  – " + w.rail_error) if not ok and w.rail_error != "" else ""]
			else:
				lbl_hint.text = "Táhni levým tlačítkem. Tady: %s." % hgt
		Tool.STATION:
			var tiles2: Array = []
			if dragging and (drag_start.x == hover.x or drag_start.y == hover.y):
				var pp := drag_start
				while true:
					tiles2.append(pp)
					if pp == hover: break
					pp += Vector2i(signi(hover.x - pp.x), signi(hover.y - pp.y))
			elif not dragging:
				for q in st_len: tiles2.append(hover + (Vector2i(0, q) if st_rot == 1 else Vector2i(q, 0)))
			if tiles2.is_empty(): return
			if st_tracks > 1:
				var horiz: bool = tiles2.size() < 2 or tiles2[1].y == tiles2[0].y
				var base: Array = tiles2.duplicate()
				for r in range(1, st_tracks):
					for q in base: tiles2.append(q + (Vector2i(0, r) if horiz else Vector2i(r, 0)))
			var inside2 := true
			for q in tiles2:
				if not w.inside(q.x, q.y): inside2 = false
			if not inside2: return
			var ok2 := true
			for t in tiles2:
				var m := w.rail[w.idx(t.x, t.y)]
				if w.stop[w.idx(t.x, t.y)] >= 0 or w.road[w.idx(t.x, t.y)] != 0 or (m == 0 and not w.can_have_rail(t.x, t.y)): ok2 = false
			var pv2 := Preview.new(ghost_mesh, w, not ok2)
			pv2.station(tiles2)
			_reach_ring(pv2, tiles2, Game.COVER + 1)
			pv2.finish()
			lbl_hint.text = "Nádraží %d kolejí: %d políček, %s (i s kolejí). V dosahu %d obyvatel." % [st_tracks, tiles2.size(), Game.fmt_money(int(tiles2.size() * (Game.STATION_COST + Game.RAIL_COST) * game.cost_index())), game.reach_preview(tiles2, Game.COVER + 1)]
		Tool.SIGNAL:
			var tiles3: Array = w.plan_road(drag_start, hover) if dragging else [hover]
			var pv3 := Preview.new(ghost_mesh, w, false)
			for i in tiles3.size():
				if i % 4 != 0 and tiles3.size() > 1: continue
				var t: Vector2i = tiles3[i]
				pv3.bad = w.straight_axis(t).is_empty() or w.stop[w.idx(t.x, t.y)] >= 0
				var fk := -1
				if tiles3.size() > 1:
					var j: int = mini(i + 1, tiles3.size() - 1)
					fk = World.DIRS8.find(tiles3[j] - tiles3[j - 1])
				pv3.sig(t, sig_type, fk)
			pv3.finish()
		Tool.STOP:
			var pv4 := Preview.new(ghost_mesh, w, w.road[w.idx(hover.x, hover.y)] == 0 and stop_mode != "metro" and not stop_mode.ends_with("_bay"))
			pv4.stop(hover)
			var cv: int = Game.COVER + 2 if stop_mode == "metro" else Game.COVER
			_reach_ring(pv4, [hover], cv)
			pv4.finish()
			lbl_hint.text = "V dosahu zastávky (%d políček na každou stranu): %d obyvatel. Zastávka hned vedle jiné tvojí se s ní spojí v jednu stanici, s Ctrl i na dálku do %d políček." % [cv, game.reach_preview([hover], cv), Game.STATION_SPREAD]
		Tool.DEPOT:
			var pv5 := Preview.new(ghost_mesh, w, not w.is_free(hover.x, hover.y))
			pv5.depot(hover); pv5.finish()
		Tool.RDEPOT:
			var pv6 := Preview.new(ghost_mesh, w, w.rail[w.idx(hover.x, hover.y)] == 0)
			pv6.rail_depot(hover); pv6.finish()
		Tool.BULLDOZE:
			var pv7 := Preview.new(ghost_mesh, w, true)
			for t in (game._rect(drag_start, hover) if dragging else [hover]): pv7.demolish(t)
			pv7.finish()
		Tool.BRIDGE, Tool.TUNNEL:
			if not dragging:
				var pv10 := Preview.new(ghost_mesh, w, false); pv10.footprint([hover]); pv10.finish(); return
			var kind := "bridge" if tool == Tool.BRIDGE else "tunnel"
			var l := w.plan_link(drag_start, hover, kind, link_way)
			var pv11 := Preview.new(ghost_mesh, w, l.is_empty())
			if l.is_empty():
				var line: Array = []
				if drag_start.x == hover.x or drag_start.y == hover.y:
					var pp := drag_start
					while true:
						line.append(pp)
						if pp == hover or line.size() > 80: break
						pp += Vector2i(signi(hover.x - pp.x), signi(hover.y - pp.y))
				pv11.footprint(line if not line.is_empty() else [hover])
				lbl_hint.text = w.link_error
			else:
				pv11.span(l)
				if kind == "tunnel":
					lbl_hint.text = "Tunel: %d políček, %s" % [int(l.n) - 1, Game.fmt_money(game.link_cost(l))]
				else:
					lbl_hint.text = "Most: %d políček, mostovka %d m nad terénem. Pusť tlačítko a vyber typ." % [int(l.n) - 1, int(float(l.deck) - minf(float(l.ha), float(l.hb)))]
			pv11.finish()
		Tool.RAISE, Tool.LOWER:
			var a: Vector2i = drag_start if dragging else hover_corner
			var pv8 := Preview.new(ghost_mesh, w, false)
			for z in range(mini(a.y, hover_corner.y), maxi(a.y, hover_corner.y) + 1):
				for x in range(mini(a.x, hover_corner.x), maxi(a.x, hover_corner.x) + 1):
					pv8.bad = not w.corner_movable(Vector2i(x, z))
					pv8.corner(Vector2i(x, z), tool == Tool.RAISE)
			pv8.finish()
			lbl_hint.text = "%s terénu: roh ve výšce %d m, cena %s" % ["Zvýšení" if tool == Tool.RAISE else "Snížení", int(round(w.corner(hover_corner.x, hover_corner.y))), Game.fmt_money(game.terraform_cost(a, hover_corner))]
		Tool.COPY:
			var pvc := Preview.new(ghost_mesh, w, false)
			pvc.footprint(game._rect(drag_start, hover) if dragging else [hover]); pvc.finish()
		Tool.PASTE:
			var pvp := Preview.new(ghost_mesh, w, false)
			if not Blueprint.is_empty(blueprint):
				var org: Vector2i = hover - Vector2i(blueprint.w / 2, blueprint.h / 2)
				for r in blueprint.runs:
					var pth: Array = w.plan_road(org + r[1], org + r[2])
					var inside_all := true
					for q in pth:
						if not w.inside(q.x, q.y): inside_all = false
					if not inside_all: continue
					if r[0] == "road": pvp.road(pth)
					else: pvp.rail(pth)
				lbl_hint.text = "Vložit: %d úseků, cena asi %s. R otočí." % [blueprint.runs.size(), Game.fmt_money(Blueprint.cost(game, blueprint))]
			pvp.finish()
		Tool.LEVEL, Tool.TREES, Tool.BUYLAND, Tool.SIGN, Tool.OBJECT:
			var tl: Array = game._rect(drag_start, hover) if dragging and (tool == Tool.LEVEL or tool == Tool.TREES) else [hover]
			var pv9 := Preview.new(ghost_mesh, w, false)
			if tool == Tool.TREES:
				for t in tl: pv9.tree(t)
			elif tool == Tool.OBJECT:
				pv9.bad = not w.is_free(hover.x, hover.y); pv9.tile_box(hover, 12.0, Color(0.8, 0.8, 0.85), 8.0)
			else:
				pv9.footprint(tl)
			pv9.finish()
			if tool == Tool.LEVEL and dragging:
				lbl_hint.text = "Srovnat na %d m: %d políček, cena %s" % [int(round(w.corner(drag_start.x, drag_start.y))), tl.size(), Game.fmt_money(game.level_land(drag_start, hover, true))]
			elif tool == Tool.TREES:
				lbl_hint.text = "Stromy: %d políček, %s" % [tl.size(), Game.fmt_money(int(tl.size() * Game.TREE_COST * game.cost_index()))]

func _process(delta: float) -> void:
	if game == null:
		return
	game.focus = rig.target; game.view_dist = rig.dist
	var cd := rig.cam_distance()
	sun.directional_shadow_max_distance = maxf([350.0, 550.0, 800.0, 1200.0][Settings.quality], cd + rig.dist * 1.2) if Settings.view_ottd else [350.0, 550.0, 800.0, 1200.0][Settings.quality]
	env.fog_density = 0.00004 if Settings.view_ottd else 0.00012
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
