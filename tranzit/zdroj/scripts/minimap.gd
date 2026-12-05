class_name Minimap
extends PanelContainer
## Small map of the whole world after OpenTTD: modes for terrain, transport, towns and owners.
## Click or drag to move the view.

const MODES := [["terrain", "Terén"], ["routes", "Doprava"], ["towns", "Města"], ["owners", "Firmy"]]

var game: Game
var rig: CameraRig
var mode := "terrain"
var tex_rect := TextureRect.new()
var img: Image
var tex: ImageTexture
var timer := 0.0
var size_px := 260
var buttons := {}
var row := 1 << 30
var data := PackedByteArray()

func _init(g: Game, r: CameraRig, style: StyleBox) -> void:
	game = g; rig = r
	add_theme_stylebox_override("panel", style)
	var vb := VBoxContainer.new(); add_child(vb)
	var hb := HBoxContainer.new(); vb.add_child(hb)
	for m in MODES:
		var b := Button.new(); b.text = m[1]; b.toggle_mode = true; b.button_pressed = m[0] == mode
		b.add_theme_font_size_override("font_size", 12)
		var mk: String = m[0]
		b.pressed.connect(func(): set_mode(mk))
		hb.add_child(b); buttons[mk] = b
	var sv := Button.new(); sv.text = "Uložit"; sv.tooltip_text = "Uloží mapu celého světa jako obrázek do složky se snímky."; sv.add_theme_font_size_override("font_size", 12)
	sv.pressed.connect(save_png); hb.add_child(sv)
	var aspect := float(World.NZ) / float(World.NX)
	tex_rect.custom_minimum_size = Vector2(size_px, size_px * aspect)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tex_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	tex_rect.gui_input.connect(_on_input)
	vb.add_child(tex_rect)
	img = Image.create(World.NX, World.NZ, false, Image.FORMAT_RGB8)
	tex = ImageTexture.create_from_image(img)
	tex_rect.texture = tex

func save_png() -> void:
	DirAccess.make_dir_recursive_absolute("user://snimky")
	var fn := "user://snimky/mapa-%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	var big: Image = img.duplicate()
	var k := clampi(4096 / maxi(World.NX, World.NZ), 1, 8)
	big.resize(World.NX * k, World.NZ * k, Image.INTERPOLATE_NEAREST)
	big.save_png(fn)
	game.message.emit("Mapa uložena: %s" % ProjectSettings.globalize_path(fn))

func set_mode(m: String) -> void:
	mode = m
	for k in buttons: buttons[k].button_pressed = k == m
	redraw()

func _on_input(e: InputEvent) -> void:
	var press: bool = e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed
	var drag: bool = e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if press or drag:
		var f: Vector2 = e.position / tex_rect.size
		var t := Vector2i(clampi(int(f.x * World.NX), 0, World.NX - 1), clampi(int(f.y * World.NZ), 0, World.NZ - 1))
		rig.look_at_point(game.world.center(t.x, t.y))
		tex_rect.accept_event()

## The map is repainted a slice of rows per frame, so big maps do not stutter.
func _process(delta: float) -> void:
	if not visible: return
	if row >= World.NZ:
		timer -= delta
		if timer > 0.0: return
		timer = 1.5; row = 0
	_rows(maxi(1, 16000 / World.NX))
	if row >= World.NZ: _finish()

func redraw() -> void:
	row = 0
	if World.NX * World.NZ <= 70000:
		_rows(World.NZ); _finish()

static func _col(s: String) -> Color:
	var p: PackedStringArray = s.split(",")
	return Color(float(p[0]), float(p[1]), float(p[2])) if p.size() == 3 else Color(1, 1, 1)

func _owner_cols() -> Array:
	var owner_col: Array = []
	for co in game.companies: owner_col.append(_col(str(co.colour)).lightened(0.25))
	return owner_col

func _rows(n: int) -> void:
	var w := game.world
	if data.size() != World.NX * World.NZ * 3: data.resize(World.NX * World.NZ * 3)
	var owner_col := _owner_cols()
	var o := row * World.NX * 3
	var z_end := mini(World.NZ, row + n)
	for z in range(row, z_end):
		for x in World.NX:
			var i := w.idx(x, z)
			var c: Color
			var h := w.tile_h(x, z)
			if w.is_water(x, z):
				c = Color(0.16, 0.36, 0.62)
			elif mode == "terrain":
				var f := clampf(h / 60.0, 0.0, 1.0)
				c = Color(0.25, 0.5, 0.2).lerp(Color(0.75, 0.7, 0.5), f)
				if f > 0.7: c = c.lerp(Color(0.95, 0.95, 0.95), (f - 0.7) / 0.3)
			else:
				c = Color(0.2, 0.33, 0.18)
			if w.canal[i] != 0: c = Color(0.25, 0.5, 0.8)
			if mode != "routes" and mode != "owners":
				if w.building[i] >= 0: c = Color(0.82, 0.8, 0.76) if mode == "towns" else Color(0.6, 0.58, 0.55)
				if w.industry[i] >= 0: c = Color(0.85, 0.45, 0.2)
			if mode == "routes" or mode == "terrain":
				if w.road[i] != 0: c = Color(0.32, 0.32, 0.34) if mode == "terrain" else Color(0.9, 0.9, 0.9)
				if w.tram[i] != 0 and mode == "routes": c = Color(0.95, 0.75, 0.2)
				if w.rail[i] != 0: c = Color(0.1, 0.1, 0.1) if mode == "terrain" else Color(1.0, 0.55, 0.15)
				if w.metro[i] != 0 and mode == "routes": c = Color(0.9, 0.3, 0.85)
			if mode == "towns" and w.road[i] != 0: c = Color(0.3, 0.3, 0.3)
			if mode == "owners":
				if w.road[i] != 0 or w.rail[i] != 0: c = Color(0.36, 0.36, 0.36)
				if w.owned.has(Vector2i(x, z)): c = owner_col[0] if not owner_col.is_empty() else Color(1, 1, 1)
			data[o] = int(c.r * 255.0); data[o + 1] = int(c.g * 255.0); data[o + 2] = int(c.b * 255.0)
			o += 3
	row = z_end

func _finish() -> void:
	var owner_col := _owner_cols()
	img.set_data(World.NX, World.NZ, false, Image.FORMAT_RGB8, data)
	# stations and vehicles as dots
	for s in game.stops:
		if not s.alive or s.get("waypoint", false) or s.get("buoy", false): continue
		var sc: Color = Color(1, 1, 0.3) if mode != "owners" else (owner_col[int(s.get("owner", 0))] if int(s.get("owner", 0)) < owner_col.size() else Color(1, 1, 1))
		_dot(s.tile, sc, 1)
	if mode == "routes" or mode == "owners":
		for v in game.buses + game.trains + game.planes:
			if v is Car: continue
			var p: Vector3 = Windows.position(v)
			var vc: Color = Color(1, 0.2, 0.2) if mode == "routes" else (owner_col[game.owner_of(v)] if game.owner_of(v) < owner_col.size() else Color(1, 1, 1))
			_dot(Vector2i(int(p.x / World.TS), int(p.z / World.TS)), vc, 0)
	if mode == "towns":
		for t in game.towns:
			if Towns.active(t): _dot(t.center, Color(1, 1, 1), 1)
	# where the camera looks
	var ct := Vector2i(int(rig.target.x / World.TS), int(rig.target.z / World.TS))
	var r := clampi(int(rig.dist / World.TS * 0.6), 3, 60)
	for k in range(-r, r + 1):
		for q in [Vector2i(ct.x + k, ct.y - r), Vector2i(ct.x + k, ct.y + r), Vector2i(ct.x - r, ct.y + k), Vector2i(ct.x + r, ct.y + k)]:
			if q.x >= 0 and q.y >= 0 and q.x < World.NX and q.y < World.NZ: img.set_pixelv(q, Color(1, 1, 1))
	tex.update(img)

func _dot(t: Vector2i, c: Color, r: int) -> void:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var q := t + Vector2i(dx, dz)
			if q.x >= 0 and q.y >= 0 and q.x < World.NX and q.y < World.NZ: img.set_pixelv(q, c)
