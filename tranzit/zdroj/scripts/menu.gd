class_name Menu
extends CanvasLayer
## Main menu, new game dialog, settings and the in-game pause menu.

signal start_game(params: Dictionary)
signal resume
signal to_main_menu
signal settings_changed
signal save_game(fname: String)

var root: Control
var page: Control
var in_game := false
var _seed_edit: LineEdit
var _year: SpinBox
var _towns: SpinBox
var _diff: OptionButton
var _rivals: OptionButton
var _editor: CheckButton
var _map: OptionButton
var _size: OptionButton
var _climate: OptionButton
const SIZES := [[128, 128, "Malá 128 × 128"], [192, 192, "Střední 192 × 192"], [256, 256, "Velká 256 × 256"], [512, 256, "Široká 512 × 256"], [512, 512, "Obří 512 × 512"]]

func _init(ingame := false) -> void:
	in_game = ingame
	layer = 10

func _ready() -> void:
	root = Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var th := OttdTheme.make(); th.default_font_size = 20
	root.theme = th
	add_child(root)
	var bg := ColorRect.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.08, 0.12, 0.72 if in_game else 1.0)
	root.add_child(bg)
	if not in_game:
		var grad := TextureRect.new(); grad.set_anchors_preset(Control.PRESET_FULL_RECT)
		var g := Gradient.new(); g.set_color(0, Color(0.1, 0.22, 0.38)); g.set_color(1, Color(0.04, 0.07, 0.11))
		var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0, 1)
		grad.texture = gt; grad.stretch_mode = TextureRect.STRETCH_SCALE
		root.add_child(grad)
		if ResourceLoader.exists("res://assets/tex/menu.png"):
			var pic := TextureRect.new(); pic.set_anchors_preset(Control.PRESET_FULL_RECT)
			pic.texture = load("res://assets/tex/menu.png")
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			root.add_child(pic)
			var shade := ColorRect.new(); shade.set_anchors_preset(Control.PRESET_FULL_RECT)
			shade.color = Color(0.02, 0.04, 0.07, 0.25)
			root.add_child(shade)
	show_main()

## compact: for long pages, so they fit a 720 pixel high screen
func _panel(compact := false) -> VBoxContainer:
	if page != null:
		page.queue_free()
	var center := CenterContainer.new(); center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	page = center
	var pc := PanelContainer.new()
	var sb := OttdTheme.panel(); sb.set_content_margin_all(14 if compact else 26)
	pc.add_theme_stylebox_override("panel", sb)
	center.add_child(pc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 4 if compact else 12)
	vb.custom_minimum_size = Vector2(460, 0)
	pc.add_child(vb)
	return vb

func _title(vb: VBoxContainer, text: String, size := 44) -> void:
	var l := Label.new(); l.text = text; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	vb.add_child(l)

func _button(vb: Container, text: String, cb: Callable) -> Button:
	var b := Button.new(); b.text = text; b.custom_minimum_size = Vector2(0, 48)
	b.pressed.connect(cb)
	vb.add_child(b)
	return b

func _row(vb: VBoxContainer, label: String, ctrl: Control) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new(); l.text = label; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l); ctrl.custom_minimum_size = Vector2(210, 0); hb.add_child(ctrl)
	vb.add_child(hb)

func show_main() -> void:
	var vb := _panel()
	if in_game:
		_title(vb, "Hra pozastavena", 32)
		_button(vb, "Pokračovat", func(): resume.emit())
		_button(vb, "Uložit hru", show_save)
		_button(vb, "Načíst hru", show_load)
		_button(vb, "Nastavení", show_settings)
		_button(vb, "Vyhledat aktualizaci", func(): Updater.check(get_parent(), true))
		_button(vb, "Hlavní menu", func(): to_main_menu.emit())
		_button(vb, "Ukončit hru", func(): get_tree().quit())
		return
	_title(vb, "TRANZIT")
	var sub := Label.new(); sub.text = "3D dopravní hra   ·   verze %s" % Updater.version()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; sub.add_theme_color_override("font_color", OttdTheme.DIM)
	vb.add_child(sub)
	vb.add_child(HSeparator.new())
	_button(vb, "Nová hra", show_new_game)
	_button(vb, "Načíst hru", show_load)
	_button(vb, "Nastavení", show_settings)
	_button(vb, "Vyhledat aktualizaci", func(): Updater.check(get_parent(), true))
	_button(vb, "Ukončit", func(): get_tree().quit())

func show_new_game() -> void:
	var vb := _panel()
	_title(vb, "Nová hra", 32)
	_map = OptionButton.new()
	_map.add_item("Náhodná mapa"); _map.add_item("Česká republika (1024 × 595)")
	_map.add_item("Vlastní výšková mapa (soubor vyska.png vedle hry)")
	_map.tooltip_text = "Vlastní mapa: ulož černobílý obrázek jako vyska.png do složky s hrou. Černá je moře, bílá hory. Velikost mapy zvolíš níž."
	_row(vb, "Mapa", _map)
	_size = OptionButton.new()
	for sz in SIZES: _size.add_item(sz[2])
	_size.selected = 1
	_row(vb, "Velikost mapy", _size)
	_climate = OptionButton.new()
	for cn in ["Vnitrozemí", "Přímoří / Středomoří", "Sibiř"]: _climate.add_item(cn)
	_row(vb, "Krajina", _climate)
	_seed_edit = LineEdit.new(); _seed_edit.text = str(randi() % 100000)
	_row(vb, "Číslo mapy (seed)", _seed_edit)
	_year = SpinBox.new(); _year.min_value = 1900; _year.max_value = 2050; _year.value = 1990
	_row(vb, "Počáteční rok", _year)
	_towns = SpinBox.new(); _towns.min_value = 3; _towns.max_value = 60; _towns.value = 10
	_map.item_selected.connect(func(i):
		for c in [_size, _climate, _towns, _seed_edit]:
			c.set("disabled", i == 1); c.set("editable", i != 1)
	)
	_row(vb, "Počet měst", _towns)
	_diff = OptionButton.new()
	for d in ["Lehká (10 mil. Kč)", "Normální (3 mil. Kč)", "Těžká (1 mil. Kč)"]:
		_diff.add_item(d)
	_diff.selected = 1
	_row(vb, "Obtížnost", _diff)
	_rivals = OptionButton.new()
	for d in ["žádní", "1 firma", "2 firmy", "3 firmy", "4 firmy"]:
		_rivals.add_item(d)
	_rivals.selected = 2
	_editor = CheckButton.new(); _editor.text = "stavíš zdarma, čas stojí"
	_editor.tooltip_text = "Připrav si mapu: města, průmysl, terén, tratě. Pak hru ulož jako scénář, nebo ji rovnou spusť v nabídce Firma."
	_rivals.tooltip_text = "Konkurenční firmy mají stejné peníze a pravidla jako ty. Sledují, kde vyděláváš."
	_row(vb, "Konkurenti", _rivals)
	_row(vb, "Editor scénáře", _editor)
	var note := Label.new(); note.text = "Vytvoření mapy trvá pár sekund, u velkých map déle."
	note.add_theme_color_override("font_color", OttdTheme.DIM); note.add_theme_font_size_override("font_size", 15)
	vb.add_child(note)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 12); vb.add_child(hb)
	var back := _button(hb, "Zpět", show_main); back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var go := _button(hb, "Spustit hru", _on_start); go.size_flags_horizontal = Control.SIZE_EXPAND_FILL

static func heightmap_path() -> String:
	return OS.get_executable_path().get_base_dir().path_join("vyska.png")

func _on_start() -> void:
	if _map.selected == 2 and not FileAccess.file_exists(heightmap_path()):
		_map.selected = 0
		_seed_edit.placeholder_text = "vyska.png nenalezena"
	var sv := int(_seed_edit.text) if _seed_edit.text.is_valid_int() else int(hash(_seed_edit.text) % 100000)
	var params := {"seed": sv, "year": int(_year.value), "towns": int(_towns.value), "money": [10000000, 3000000, 1000000][_diff.selected], "rivals": _rivals.selected, "editor": _editor.button_pressed,
		"nx": SIZES[_size.selected][0], "nz": SIZES[_size.selected][1], "climate": _climate.selected, "map": "cz" if _map.selected == 1 else "", "heightmap": heightmap_path() if _map.selected == 2 else ""}
	var vb := _panel()
	_title(vb, "Vytvářím mapu...", 28)
	await get_tree().process_frame
	await get_tree().process_frame
	start_game.emit(params)

func show_settings() -> void:
	var vb := _panel(true)
	_title(vb, "Nastavení", 26)
	var q := OptionButton.new()
	for n in Settings.QUALITY_NAMES: q.add_item(n)
	q.selected = Settings.quality
	q.item_selected.connect(func(i): Settings.quality = i; _changed())
	_row(vb, "Kvalita (stíny, vyhlazování)", q)
	var fs := CheckButton.new(); fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(func(v): Settings.fullscreen = v; _changed())
	_row(vb, "Celá obrazovka", fs)
	var vs := CheckButton.new(); vs.button_pressed = Settings.vsync
	vs.toggled.connect(func(v): Settings.vsync = v; _changed())
	_row(vb, "Svislá synchronizace (VSync)", vs)
	var rs := OptionButton.new()
	var scales := [50, 67, 75, 85, 100]
	for sc in scales: rs.add_item("%d %%" % sc)
	rs.selected = maxi(0, scales.find(Settings.render_scale))
	rs.item_selected.connect(func(i): Settings.render_scale = scales[i]; _changed())
	_row(vb, "Rozlišení vykreslování", rs)
	var tr := CheckButton.new(); tr.button_pressed = Settings.traffic
	tr.toggled.connect(func(v): Settings.traffic = v; _changed())
	_row(vb, "Auta ve městech (od příští hry)", tr)
	var ph := CheckButton.new(); ph.button_pressed = Settings.photo
	ph.toggled.connect(func(v): Settings.photo = v; _changed())
	_row(vb, "Fotorealistické textury (od příští hry)", ph)
	var rb := CheckButton.new(); rb.button_pressed = Settings.realistic_buildings
	rb.toggled.connect(func(v): Settings.realistic_buildings = v; _changed())
	_row(vb, "Budovy podle období 1900–2050 (jinak kreslené)", rb)
	var vo := CheckButton.new(); vo.button_pressed = Settings.view_ottd
	vo.toggled.connect(func(v): Settings.view_ottd = v; _changed())
	_row(vb, "Pevný pohled jako v OpenTTD (bez otáčení)", vo)
	var am := OptionButton.new()
	var am_vals := [3, 6, 12, 18, 24, 36]
	for v in am_vals: am.add_item("každých %d měsíců" % v)
	am.selected = maxi(0, am_vals.find(Settings.air_maint))
	am.item_selected.connect(func(i): Settings.air_maint = am_vals[i]; _changed())
	_row(vb, "Kompletní údržba letadel", am)
	var bd := OptionButton.new()
	for n in ["Žádné", "Snížené", "Normální"]: bd.add_item(n)
	bd.selected = Settings.breakdowns
	bd.item_selected.connect(func(i): Settings.breakdowns = i; _changed())
	_row(vb, "Poruchy vozidel", bd)
	var sv := OptionButton.new()
	var sv_vals := [0, 90, 150, 250, 365]
	for v in sv_vals: sv.add_item("bez servisu" if v == 0 else "každých %d dní" % v)
	sv.selected = maxi(0, sv_vals.find(Settings.service_days))
	sv.item_selected.connect(func(i): Settings.service_days = sv_vals[i]; _changed())
	_row(vb, "Servis vozidel v depu", sv)
	var ar := CheckButton.new(); ar.button_pressed = Settings.autorenew
	ar.toggled.connect(func(v): Settings.autorenew = v; _changed())
	_row(vb, "Autoobnova starých vozidel", ar)
	var snd := HSlider.new(); snd.min_value = 0; snd.max_value = 100; snd.step = 5; snd.value = Settings.sound
	snd.value_changed.connect(func(v): Settings.sound = int(v); _changed(); Sound.play("click"))
	_row(vb, "Hlasitost zvuků", snd)
	var hint := Label.new(); hint.text = "Když se hra seká, sniž kvalitu nebo rozlišení vykreslování."
	hint.add_theme_color_override("font_color", OttdTheme.DIM); hint.add_theme_font_size_override("font_size", 15)
	vb.add_child(hint)
	_button(vb, "Zpět", show_main)

func _changed() -> void:
	Settings.save_settings()
	settings_changed.emit()

func show_save() -> void:
	var vb := _panel()
	_title(vb, "Uložit hru", 32)
	var name_edit := LineEdit.new()
	var g = get_parent().game
	name_edit.text = "Hra rok %d" % g.year
	_row(vb, "Název", name_edit)
	_button(vb, "Uložit", func():
		var n: String = name_edit.text.strip_edges().validate_filename()
		if n == "": n = "hra"
		save_game.emit(n + ".tzs")
		show_main())
	_button(vb, "Zpět", show_main)

func show_load() -> void:
	var vb := _panel()
	_title(vb, "Načíst hru", 32)
	var files := SaveGame.list()
	if files.is_empty():
		var l := Label.new(); l.text = "Zatím není uložená žádná hra."
		vb.add_child(l)
	for i in mini(files.size(), 10):
		var fname: String = files[i][1]
		var when := Time.get_datetime_string_from_unix_time(int(files[i][0]), true).substr(0, 16)
		_button(vb, "%s   (%s)" % [fname.trim_suffix(".tzs"), when], func():
			var d := SaveGame.read(fname)
			if d.is_empty():
				return
			var vb2 := _panel()
			_title(vb2, "Načítám hru...", 28)
			await get_tree().process_frame
			await get_tree().process_frame
			start_game.emit({"load": d}))
	_button(vb, "Zpět", show_main)
