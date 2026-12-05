class_name Vehicles
extends RefCounted
## Procedural vehicle models for all transport modes. Front is +x, wheels touch y = 0.

static var _cache := {}
static var _len_cache := {}
const GLASS := "bus_glass"
const DARK := "plain:0.09,0.09,0.1"
const WHITE := "paint:0.93,0.94,0.95"
const SILVER := "metal"

static func names() -> Array:
	return ["bus0", "bus1", "bus2", "bus3", "icbus", "icbus2", "semi", "car0", "car1", "car2", "van", "truck_box", "truck_tank", "truck_flat",
		"tram_old", "tram_modern", "tram_horse", "loco_steam", "loco_diesel", "loco_electric", "coach", "wagon_box", "wagon_tank", "wagon_hopper",
		"emu_head", "emu_mid", "metro", "ship_cargo", "ship_ferry", "plane_prop", "plane_jet", "heli"]

static func length(name: String) -> float:
	var L := {"icbus": 12.5, "icbus2": 13.5, "semi": 16.5, "bus0": 10.0, "bus1": 12.0, "bus2": 18.0, "bus3": 12.5, "car0": 4.4, "car1": 4.2, "car2": 4.6, "van": 5.4,
		"truck_box": 9.0, "truck_tank": 9.0, "truck_flat": 9.0, "tram_old": 14.0, "tram_horse": 13.0, "tram_modern": 30.0,
		"loco_steam": 16.0, "loco_diesel": 17.0, "loco_electric": 17.0, "coach": 24.0, "wagon_box": 14.0, "wagon_tank": 14.0, "wagon_hopper": 14.0,
		"emu_head": 25.0, "emu_mid": 24.0, "metro": 19.0, "ship_cargo": 70.0, "ship_ferry": 40.0, "plane_prop": 14.0, "plane_jet": 38.0, "heli": 18.0}
	if _len_cache.has(name): return _len_cache[name]
	var out: float = L.get(name.get_slice("@", 0), 10.0)
	if name.contains("@") and Settings.photo:
		var d := dims(name)
		if d.x > 0.0: out = d.x
	_len_cache[name] = out
	return out

## Real sizes. The pictures give the proportions; the width is fixed by the kind of vehicle (a bus is
## 2.55 m wide, a railway wagon 3 m) and the length is the real length of that type, kept within
## 12 % of what the picture shows so nothing looks stretched.
const REAL_LEN := {"auto_1930": 4.3, "auto_1965": 4.1, "auto_1995": 4.0, "auto_2020": 4.4, "auto_2045": 4.3, "dodavka": 6.0, "nakl_10t": 9.0, "nakl_1935": 6.5,
	"nakl_1900_povoz": 7.5, "tahac_naves": 16.5, "bus_1900_omnibus": 8.5, "bus_1930": 9.0, "bus_1975": 11.0, "bus_kloubovy": 18.0, "bus_2025_elektro": 12.0,
	"bus_dalkovy": 12.5, "bus_patrovy": 13.5, "tram_1900_konka": 9.5, "tram_1910": 9.5, "tram_t3": 14.0, "tram_2015": 30.0, "metro_vuz": 19.0, "loko_parni": 20.0,
	"loko_diesel_1965": 16.5, "loko_diesel_1980": 16.5, "loko_el_1970": 16.8, "loko_el_2015": 18.9, "jednotka_2030": 25.0, "vuz_osobni": 24.5, "vuz_postovni": 24.5,
	"vuz_kryty": 10.0, "vuz_chladici": 12.0, "vuz_dobytek": 10.0, "vuz_vysypny_uhli": 12.5, "vuz_obili": 14.0, "vuz_klanicovy": 14.0, "vuz_cisterna": 12.5,
	"let_dc3": 19.7, "let_l410": 14.4, "let_tu134": 37.1, "let_concorde": 61.7, "let_a320": 37.6, "let_b787": 56.7, "let_a380": 72.7, "vrt_mi8": 18.2, "vrt_h145": 11.7}

static func class_width(base: String, sheet: String) -> float:
	if sheet.begins_with("metro"): return 2.7
	if sheet.begins_with("auto"): return 1.8
	if sheet.begins_with("dodavka"): return 2.0
	if sheet.contains("povoz") or sheet.contains("omnibus"): return 2.1
	if sheet.contains("konka"): return 2.2
	if sheet.begins_with("tram"): return 2.5
	if sheet.begins_with("loko") or sheet.begins_with("vuz") or sheet.begins_with("jednotka"): return 3.0
	if sheet.begins_with("bus") or sheet.begins_with("nakl") or sheet.begins_with("tahac"): return 2.55
	return 0.0          # ships and aircraft keep the proportions of their pictures

## Length, width and height in metres of a photo vehicle, or zero when the name has no 3D body.
static func dims(name: String) -> Vector3:
	var sheet := name.get_slice("@", 1)
	var meta := sheet_meta(sheet)
	if meta.is_empty(): return Vector3.ZERO
	var base := name.get_slice("@", 0)
	var Lb: float = {"icbus": 12.5, "icbus2": 13.5, "semi": 16.5, "bus0": 10.0, "bus1": 12.0, "bus2": 18.0, "bus3": 12.5, "car0": 4.4, "car1": 4.2, "car2": 4.6, "van": 5.4,
		"truck_box": 9.0, "truck_tank": 9.0, "truck_flat": 9.0, "tram_old": 14.0, "tram_horse": 13.0, "tram_modern": 30.0, "loco_steam": 16.0, "loco_diesel": 17.0,
		"loco_electric": 17.0, "coach": 24.0, "wagon_box": 14.0, "wagon_tank": 14.0, "wagon_hopper": 14.0, "emu_head": 25.0, "emu_mid": 24.0, "metro": 19.0,
		"ship_cargo": 70.0, "ship_ferry": 40.0, "plane_prop": 14.0, "plane_jet": 38.0, "heli": 18.0}.get(base, 10.0)
	var wl: float = float(meta.get("w_per_len", 0.0)); var hl: float = float(meta.h_per_len)
	var W := class_width(base, sheet)
	if W <= 0.0 or wl <= 0.0:
		var La: float = float(REAL_LEN.get(sheet, Lb))
		return Vector3(La, La * wl, La * hl)
	var natural := W / wl
	var key := sheet.trim_suffix("_prazdny").trim_suffix("_pul")
	var L: float = clampf(float(REAL_LEN.get(key, natural)), natural * 0.9, natural * 1.12)
	return Vector3(L, W, W * hl / wl)

## ------------------------------------------------------------------ photo vehicles
## A model can name a photo sheet after "@" (for example "bus1@bus_1975"). The sheet was cut into
## side, top, front and rear views (tools/sheets.py); the vehicle is a box wearing those views.
static var _meta := {}
static var _meta_loaded := false

static func sheet_meta(sheet: String) -> Dictionary:
	if not _meta_loaded:
		_meta_loaded = true
		if FileAccess.file_exists("res://assets/veh/meta.json"):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://assets/veh/meta.json"))
			if parsed is Dictionary: _meta = parsed
	return _meta.get(sheet, {})

## Freight vehicles look different empty, part loaded and full when the sheet has such variants
## (name_prazdny, name_pul). Returns the mesh name to use for a load fraction 0..1.
static func load_variant(name: String, frac: float) -> String:
	if not name.contains("@") or frac >= 0.7: return name
	var sheet := name.get_slice("@", 1)
	var want: String = sheet + ("_prazdny" if frac < 0.05 else "_pul")
	if not sheet_meta(want).is_empty(): return name.get_slice("@", 0) + "@" + want
	# no half-loaded picture: show it empty until it is at least a third full
	if frac >= 0.05 and frac < 0.35 and not sheet_meta(sheet + "_prazdny").is_empty(): return name.get_slice("@", 0) + "@" + sheet + "_prazdny"
	return name

static func _sheet_mat(path: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.75
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

static func _quad(am: ArrayMesh, mat: Material, v: Array, uv: Array, n: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n); st.set_uv(uv[i]); st.add_vertex(v[i])
	st.set_material(mat)
	st.commit(am)

## A real 3D body built from the three views (tools/hull.py), textured with the views themselves.
static func _load_vmesh(base: String, L: float, yz := -1.0) -> ArrayMesh:
	if yz <= 0.0: yz = L
	var f := FileAccess.open(base + ".vmesh", FileAccess.READ)
	if f == null: return null
	var am := ArrayMesh.new()
	var mats := {}
	var ns := f.get_32()
	for si in ns:
		var tex := f.get_32(); var nv := f.get_32(); var ni := f.get_32()
		var pos := f.get_buffer(nv * 12).to_float32_array()
		var nrm := f.get_buffer(nv * 12).to_float32_array()
		var uvs := f.get_buffer(nv * 8).to_float32_array()
		var idx := f.get_buffer(ni * 4).to_int32_array()
		var pv := PackedVector3Array(); pv.resize(nv)
		var nvv := PackedVector3Array(); nvv.resize(nv)
		var uv := PackedVector2Array(); uv.resize(nv)
		for i in nv:
			pv[i] = Vector3(pos[i * 3] * L, pos[i * 3 + 1] * yz, pos[i * 3 + 2] * yz)
			nvv[i] = Vector3(nrm[i * 3] / L, nrm[i * 3 + 1] / yz, nrm[i * 3 + 2] / yz).normalized()
			uv[i] = Vector2(uvs[i * 2], uvs[i * 2 + 1])
		# Godot wants clockwise triangles
		for i in range(0, ni, 3):
			var t := idx[i + 1]; idx[i + 1] = idx[i + 2]; idx[i + 2] = t
		var arr: Array = []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pv; arr[Mesh.ARRAY_NORMAL] = nvv; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_INDEX] = idx
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if not mats.has(tex):
			var m := StandardMaterial3D.new()
			m.roughness = 0.7
			if tex >= 0x1000000:
				m.albedo_color = Color8((tex >> 16) & 255, (tex >> 8) & 255, tex & 255); m.roughness = 0.5; m.metallic = 0.15
			elif tex == 4: m.albedo_color = Color(0.07, 0.07, 0.08)
			elif tex == 5:
				m.albedo_color = Color(0.86, 0.87, 0.89); m.metallic = 0.35; m.roughness = 0.45
			else:
				var path: String = base + ["_side.png", "_top.png", "_front.png", "_rear.png"][tex]
				if ResourceLoader.exists(path): m.albedo_texture = load(path)
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			mats[tex] = m
		am.surface_set_material(am.get_surface_count() - 1, mats[tex])
	return am

## Blades turning about an axis (0 x, 1 y, 2 z).
static func _blades(n: int, radius: float, axis: int, chord: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nrm: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][axis]
	for i in n:
		var a := TAU * i / n
		var dir: Vector3 = [Vector3(0, cos(a), sin(a)), Vector3(cos(a), 0, sin(a)), Vector3(cos(a), sin(a), 0)][axis]
		var side := nrm.cross(dir) * (radius * chord)
		var p0 := dir * (radius * 0.08); var p1 := dir * radius; var pm := dir * (radius * 0.55)
		for v in [p0 - side * 0.6, p0 + side * 0.6, pm + side, p0 - side * 0.6, pm + side, pm - side, pm - side, pm + side, p1 + side * 0.55, pm - side, p1 + side * 0.55, p1 - side * 0.55]:
			st.set_normal(nrm); st.add_vertex(v)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.13, 0.14, 0.16); mat.cull_mode = BaseMaterial3D.CULL_DISABLED; mat.roughness = 0.6
	st.set_material(mat)
	return st.commit()

## Spinning parts the body model does not have: the rotors of a helicopter, the propellers of a plane.
## Returns [[node, axis]]; the nodes belong under the node that shows the body.
static func spinners(name: String, is_heli: bool, model_scale := 1.0) -> Array:
	var out := []
	var d := dims(name)
	var L: float = d.x if d.x > 0.0 else length(name) * model_scale
	var meta := sheet_meta(name.get_slice("@", 1)) if name.contains("@") and Settings.photo and d.x > 0.0 else {}
	var yz: float = d.y / float(meta.w_per_len) if float(meta.get("w_per_len", 0.0)) > 0.0 else L
	if is_heli:
		var rotor := MeshInstance3D.new()
		if meta.has("rotor"):
			var r: Array = meta.rotor
			rotor.mesh = _blades(int(r[4]), float(r[3]) * L, 1, 0.032)
			rotor.position = Vector3(float(r[0]) * L, float(r[1]) * yz, 0.0)
		else:
			var H: float = d.z if d.z > 0.0 else L * 0.3
			rotor.mesh = _blades(5 if L > 15.0 else 4, L * 0.48, 1, 0.035)
			rotor.position = Vector3(L * 0.12, H * 0.97, 0.0)
		out.append([rotor, Vector3.UP])
		if meta.has("tail_rotor"):
			var t: Array = meta.tail_rotor
			var tr := MeshInstance3D.new()
			tr.mesh = _blades(int(t[4]), float(t[3]) * L, 2, 0.09)
			tr.position = Vector3(float(t[0]) * L, float(t[1]) * yz, float(t[2]) * yz)
			out.append([tr, Vector3.BACK])
		return out
	if not meta.has("props"): return out
	for p in meta.props:
		var prop := MeshInstance3D.new()
		prop.mesh = _blades(int(p[4]), float(p[3]) * yz, 0, 0.075)
		prop.position = Vector3(float(p[0]) * L, float(p[1]) * yz, float(p[2]) * yz)
		prop.rotation.z = float(meta.get("tilt", 0.0))
		out.append([prop, Vector3.RIGHT])
	return out

static func sheet_mesh(sheet: String, L: float, flat := false, yz := -1.0) -> ArrayMesh:
	var meta := sheet_meta(sheet)
	var base := "res://assets/veh/%s" % sheet
	if meta.is_empty() or not ResourceLoader.exists(base + "_side.png"): return null
	if FileAccess.file_exists(base + ".vmesh"):
		var vm := _load_vmesh(base, L, yz)
		if vm != null: return vm
	var H: float = L * float(meta.h_per_len)
	var W: float = L * float(meta.get("w_per_len", 0.0))
	if W <= 0.0: W = H * float(meta.get("front_w_per_h", 0.8))
	var hl := L * 0.5; var hw := W * 0.5
	var am := ArrayMesh.new()
	var side := _sheet_mat(base + "_side.png")
	var UV := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var UVM := [Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)]
	if flat:
		# aircraft: the fuselage as a profile in the middle, the wings as the top view
		_quad(am, side, [Vector3(-hl, 0, 0), Vector3(hl, 0, 0), Vector3(hl, H, 0), Vector3(-hl, H, 0)], UV, Vector3(0, 0, 1))
		if meta.get("top", false):
			var y := H * 0.42
			_quad(am, _sheet_mat(base + "_top.png"), [Vector3(-hl, y, hw), Vector3(hl, y, hw), Vector3(hl, y, -hw), Vector3(-hl, y, -hw)], UV, Vector3(0, 1, 0))
		return am
	# the side view faces +z as drawn; the other side is mirrored so the front stays in front
	_quad(am, side, [Vector3(-hl, 0, hw), Vector3(hl, 0, hw), Vector3(hl, H, hw), Vector3(-hl, H, hw)], UV, Vector3(0, 0, 1))
	_quad(am, side, [Vector3(hl, 0, -hw), Vector3(-hl, 0, -hw), Vector3(-hl, H, -hw), Vector3(hl, H, -hw)], UVM, Vector3(0, 0, -1))
	if meta.get("top", false):
		var yt := H * clampf(float(meta.get("roof", 1.0)), 0.5, 1.0) * 0.98
		_quad(am, _sheet_mat(base + "_top.png"), [Vector3(-hl, yt, hw), Vector3(hl, yt, hw), Vector3(hl, yt, -hw), Vector3(-hl, yt, -hw)], UV, Vector3(0, 1, 0))
	var xf := hl * 0.985
	if meta.get("front", false):
		var fm := _sheet_mat(base + "_front.png")
		_quad(am, fm, [Vector3(xf, 0, hw), Vector3(xf, 0, -hw), Vector3(xf, H, -hw), Vector3(xf, H, hw)], UV, Vector3(1, 0, 0))
		var rm: StandardMaterial3D = _sheet_mat(base + "_rear.png") if meta.get("rear", false) else fm
		_quad(am, rm, [Vector3(-xf, 0, -hw), Vector3(-xf, 0, hw), Vector3(-xf, H, hw), Vector3(-xf, H, -hw)], UV, Vector3(-1, 0, 0))
	return am

static func mesh(name: String, colour := "0.85,0.2,0.15") -> ArrayMesh:
	var key := name + "/" + colour
	if _cache.has(key):
		return _cache[key]
	if name.contains("@"):
		var base_name := name.get_slice("@", 0)
		var sm: ArrayMesh = null
		if Settings.photo:
			var d := dims(name)
			var meta := sheet_meta(name.get_slice("@", 1))
			var yz: float = d.y / float(meta.w_per_len) if d.y > 0.0 and float(meta.get("w_per_len", 0.0)) > 0.0 else -1.0
			sm = sheet_mesh(name.get_slice("@", 1), d.x if d.x > 0.0 else length(base_name), base_name.begins_with("plane") or base_name == "heli", yz)
		if sm == null: sm = mesh(base_name, colour)
		_cache[key] = sm
		return sm
	var b := MeshBuilder.new()
	var body := "paint:" + colour
	match name:
		"bus0": _bus(b, body, 10.0, 0)
		"bus1": _bus(b, body, 12.0, 1)
		"bus2": _bus(b, body, 18.0, 2)
		"bus3": _bus(b, body, 12.5, 3)
		"icbus": _intercity(b, body, false)
		"icbus2": _intercity(b, body, true)
		"semi": _semi(b, body)
		"car0": _car(b, body, 4.4, 0)
		"car1": _car(b, body, 4.2, 1)
		"car2": _car(b, body, 4.6, 2)
		"van": _car(b, body, 5.4, 3)
		"truck_box": _truck(b, body, 0)
		"truck_tank": _truck(b, body, 1)
		"truck_flat": _truck(b, body, 2)
		"tram_old": _tram(b, body, false)
		"tram_modern": _tram(b, body, true)
		"tram_horse": _horse_tram(b, body)
		"loco_steam": _steam(b, body)
		"loco_diesel": _loco(b, body, false)
		"loco_electric": _loco(b, body, true)
		"coach": _coach(b, body)
		"wagon_box": _wagon(b, body, 0)
		"wagon_tank": _wagon(b, body, 1)
		"wagon_hopper": _wagon(b, body, 2)
		"emu_head": _emu(b, body, true)
		"emu_mid": _emu(b, body, false)
		"metro": _metro(b, body)
		"ship_cargo": _ship(b, body, true)
		"ship_ferry": _ship(b, body, false)
		"plane_prop": _plane(b, body, false)
		"plane_jet": _plane(b, body, true)
		"heli": _heli(b, body)
	var m := b.commit()
	_cache[key] = m
	return m

# ------------------------------------------------------------------ parts

static func _wheel(b: MeshBuilder, x: float, z: float, r: float, w := 0.3) -> void:
	var s := signf(z)
	b.tube("tyre", Vector3(x, r, z - s * w), Vector3(x, r, z), r, r, 14)
	b.tube(SILVER, Vector3(x, r, z - s * 0.02), Vector3(x, r, z + s * 0.03), r * 0.55, r * 0.5, 10)

static func _wheels(b: MeshBuilder, xs: Array, hw: float, r: float, w := 0.3) -> void:
	for x in xs:
		_wheel(b, x, hw, r, w); _wheel(b, x, -hw, r, w)
		# dark arch
		b.box(DARK, DARK, x - r - 0.12, x + r + 0.12, r * 0.6, r * 2.0 + 0.12, -hw + 0.02, hw - 0.02)

## Glass strip on both flat sides between x0..x1, y0..y1, split by pillars every `pitch` metres.
static func _side_glass(b: MeshBuilder, x0: float, x1: float, y0: float, y1: float, hw: float, pitch := 0.0, mat := GLASS) -> void:
	for s in [-1.0, 1.0]:
		var za: float = s * hw; var zb: float = s * (hw + 0.025)
		if pitch <= 0.0:
			b.box(mat, mat, x0, x1, y0, y1, minf(za, zb), maxf(za, zb))
		else:
			var n := maxi(1, int(round((x1 - x0) / pitch)))
			var step := (x1 - x0) / n
			for i in n:
				b.box(mat, mat, x0 + i * step + 0.06, x0 + (i + 1) * step - 0.06, y0, y1, minf(za, zb), maxf(za, zb))

static func _side_strip(b: MeshBuilder, mat: String, x0: float, x1: float, y0: float, y1: float, hw: float) -> void:
	for s in [-1.0, 1.0]:
		var za: float = s * hw; var zb: float = s * (hw + 0.02)
		b.box(mat, mat, x0, x1, y0, y1, minf(za, zb), maxf(za, zb))

static func _lights(b: MeshBuilder, xf: float, xr: float, y: float, hw: float) -> void:
	for s in [-1.0, 1.0]:
		b.box("light_white", "light_white", xf - 0.02, xf + 0.04, y, y + 0.16, s * (hw - 0.5) - 0.18, s * (hw - 0.5) + 0.18)
		b.box("light_red", "light_red", xr - 0.04, xr + 0.02, y, y + 0.16, s * (hw - 0.45) - 0.15, s * (hw - 0.45) + 0.15)

static func _pantograph(b: MeshBuilder, x: float, y: float) -> void:
	b.box(DARK, DARK, x - 0.6, x + 0.6, y, y + 0.08, -0.5, 0.5)
	b.tube(DARK, Vector3(x - 0.5, y + 0.08, 0), Vector3(x + 0.1, y + 0.75, 0), 0.04, 0.04, 6)
	b.tube(DARK, Vector3(x + 0.1, y + 0.75, 0), Vector3(x - 0.3, y + 1.35, 0), 0.04, 0.04, 6)
	b.box(DARK, DARK, x - 0.42, x - 0.18, y + 1.33, y + 1.4, -0.8, 0.8)

static func _bogie(b: MeshBuilder, x: float, hw := 0.78, r := 0.46) -> void:
	b.box(DARK, DARK, x - 1.5, x + 1.5, 0.3, 0.75, -hw - 0.12, hw + 0.12)
	for dx in [-0.95, 0.95]:
		for s in [-1.0, 1.0]:
			b.tube(SILVER, Vector3(x + dx, r, s * hw - s * 0.07), Vector3(x + dx, r, s * hw + s * 0.07), r, r, 14)

# ------------------------------------------------------------------ road vehicles

static func _bus(b: MeshBuilder, body: String, L: float, model: int) -> void:
	var hx := L * 0.5; var W := 1.27; var H := 3.05
	if model == 0:
		# classic bus with a bonnet
		b.hull(body, [[-hx, W - 0.1, 0.5, H - 0.25, 0.35, 0.1], [-hx + 0.5, W, 0.45, H, 0.4, 0.1], [hx - 2.0, W, 0.45, H, 0.4, 0.1], [hx - 1.6, W, 0.45, H - 0.1, 0.4, 0.1]])
		b.hull(body, [[hx - 1.7, W - 0.12, 0.5, 1.75, 0.25, 0.1], [hx - 0.3, W - 0.2, 0.5, 1.6, 0.3, 0.1], [hx, W - 0.35, 0.6, 1.45, 0.3, 0.1]])
		b.hull(WHITE, [[-hx + 0.6, W - 0.25, H - 0.02, H + 0.12, 0.1, 0.02], [hx - 2.2, W - 0.25, H - 0.02, H + 0.12, 0.1, 0.02]])
		_side_glass(b, -hx + 0.7, hx - 2.2, 1.65, H - 0.5, W, 1.3)
		b.box(GLASS, GLASS, hx - 1.62, hx - 1.55, 1.8, H - 0.5, -W + 0.2, W - 0.2)
		_side_strip(b, WHITE, -hx + 0.2, hx - 1.7, 1.2, 1.36, W)
		b.box(SILVER, SILVER, hx - 0.02, hx + 0.06, 0.75, 1.3, -0.6, 0.6)
		_lights(b, hx - 0.02, -hx, 0.95, W - 0.1)
		_wheels(b, [hx - 1.0, -hx + 2.4], W - 0.02, 0.5)
	else:
		var nose := 0.25 if model < 3 else 0.9
		b.hull(WHITE, [[-hx, W - 0.06, 0.4, H - 0.1, 0.3, 0.08], [-hx + 0.3, W, 0.35, H, 0.35, 0.08], [hx - nose - 0.3, W, 0.35, H, 0.35, 0.08], [hx - nose * 0.4, W - 0.04, 0.38, H - 0.15 * nose * 2.0, 0.4, 0.1], [hx, W - 0.14 - nose * 0.15, 0.45, H - 0.5 * nose - 0.3, 0.45, 0.15]])
		_side_strip(b, body, -hx + 0.25, hx - nose - 0.2, 0.42, 1.3, W)
		_side_glass(b, -hx + 0.5, hx - nose - 0.5, 1.38, H - 0.48, W, 1.5 if model != 3 else 0.0)
		# doors
		var doors := [hx - 2.2, 0.0 - (0.0 if model != 2 else 2.5), -hx + 3.0] if model != 2 else [hx - 2.2, hx - 6.5, -2.6, -hx + 2.8]
		for dx in doors:
			b.box(GLASS, GLASS, dx - 0.6, dx + 0.6, 0.55, H - 0.5, W + 0.01, W + 0.04)
			b.box(SILVER, SILVER, dx - 0.03, dx + 0.03, 0.55, H - 0.5, W + 0.03, W + 0.05)
		# windscreen and destination display
		b.box(GLASS, GLASS, hx - nose * 0.5 - 0.05, hx + 0.02 - nose * 0.2, 1.0, H - 0.75 - nose * 0.3, -W + 0.22, W - 0.22)
		b.box("light_amber", "light_amber", hx - nose * 0.75 - 0.1, hx - nose * 0.6, H - 0.62, H - 0.3, -0.7, 0.7)
		b.box(GLASS, GLASS, -hx - 0.03, -hx + 0.05, 1.6, H - 0.55, -W + 0.3, W - 0.3)
		# roof equipment
		b.hull(SILVER if model != 3 else DARK, [[-hx + 1.2, W - 0.4, H - 0.03, H + 0.3, 0.12, 0.02], [hx - 3.0, W - 0.4, H - 0.03, H + 0.3, 0.12, 0.02]])
		if model == 3:
			_side_strip(b, "light_cyan", -hx + 0.3, hx - 1.2, 1.3, 1.37, W)
		_lights(b, hx - 0.03 - nose * 0.1, -hx, 0.7, W)
		if model == 2:
			b.hull(DARK, [[-1.2, W + 0.03, 0.42, H - 0.04, 0.3, 0.08], [-0.5, W + 0.03, 0.42, H - 0.04, 0.3, 0.08]])
			_wheels(b, [hx - 2.6, -2.9, -hx + 2.6], W - 0.02, 0.5)
		else:
			_wheels(b, [hx - 2.7, -hx + 3.0], W - 0.02, 0.5)

## Long-distance coach; double = double-decker.
static func _intercity(b: MeshBuilder, body: String, double: bool) -> void:
	var L := 13.5 if double else 12.5
	var hx := L * 0.5; var W := 1.27; var H := 4.0 if double else 3.55
	b.hull(body, [[-hx, W - 0.08, 0.45, H - 0.15, 0.4, 0.1], [-hx + 0.4, W, 0.38, H, 0.45, 0.1], [hx - 1.6, W, 0.38, H, 0.45, 0.1], [hx - 0.5, W - 0.03, 0.4, H - 0.25, 0.5, 0.12], [hx, W - 0.2, 0.5, H - 0.9, 0.5, 0.2]])
	_side_strip(b, WHITE, -hx + 0.3, hx - 1.2, 0.42, 1.0, W)
	if double:
		_side_glass(b, -hx + 0.6, hx - 1.3, 1.25, 2.1, W)
		_side_glass(b, -hx + 0.6, hx - 1.0, 2.55, 3.5, W)
		b.quad(GLASS, Vector3(hx - 0.02, 1.2, -W + 0.3), Vector3(hx - 0.02, 1.2, W - 0.3), Vector3(hx - 0.3, 2.15, W - 0.25), Vector3(hx - 0.3, 2.15, -W + 0.25))
		b.quad(GLASS, Vector3(hx - 0.33, 2.5, -W + 0.25), Vector3(hx - 0.33, 2.5, W - 0.25), Vector3(hx - 0.75, 3.55, W - 0.3), Vector3(hx - 0.75, 3.55, -W + 0.3))
	else:
		_side_glass(b, -hx + 0.6, hx - 1.1, 1.75, 3.0, W)
		b.quad(GLASS, Vector3(hx - 0.02, 1.3, -W + 0.3), Vector3(hx - 0.02, 1.3, W - 0.3), Vector3(hx - 0.7, 3.15, W - 0.3), Vector3(hx - 0.7, 3.15, -W + 0.3))
	b.box(GLASS, GLASS, hx - 2.4, hx - 1.5, 0.55, 3.0 if not double else 2.1, W + 0.01, W + 0.04)
	b.box(GLASS, GLASS, -hx - 0.03, -hx + 0.05, 2.0, H - 0.6, -W + 0.3, W - 0.3)
	b.hull(DARK, [[-hx + 1.5, W - 0.45, H - 0.03, H + 0.22, 0.1, 0.02], [-hx + 4.0, W - 0.45, H - 0.03, H + 0.22, 0.1, 0.02]])
	_lights(b, hx - 0.1, -hx, 0.75, W)
	_wheels(b, [hx - 2.9, -hx + 3.3, -hx + 2.1], W - 0.02, 0.52)

## Tractor unit with a 40-tonne curtain-side semi-trailer.
static func _semi(b: MeshBuilder, body: String) -> void:
	var W := 1.27
	b.hull(body, [[5.6, W, 0.6, 3.6, 0.2, 0.1], [7.6, W, 0.6, 3.6, 0.35, 0.1], [8.25, W - 0.06, 0.7, 3.3, 0.45, 0.15]])
	b.hull(body, [[5.5, W - 0.05, 3.5, 4.0, 0.3, 0.05], [7.3, W - 0.2, 3.5, 3.75, 0.25, 0.05]])
	b.box(GLASS, GLASS, 8.0, 8.27, 2.0, 3.15, -W + 0.15, W - 0.15)
	_side_glass(b, 6.9, 7.9, 2.1, 3.1, W)
	b.box(DARK, DARK, 8.2, 8.3, 0.8, 1.7, -0.85, 0.85)
	b.box(DARK, DARK, 3.0, 8.0, 0.6, 1.0, -0.9, 0.9)
	b.hull(WHITE, [[-8.25, W + 0.02, 1.25, 4.05, 0.06, 0.04], [5.2, W + 0.02, 1.25, 4.05, 0.06, 0.04]])
	_side_strip(b, body, -8.0, 5.0, 1.9, 2.7, W + 0.02)
	b.box(DARK, DARK, -8.25, 4.5, 0.85, 1.25, -1.0, 1.0)
	b.box(DARK, DARK, 0.5, 0.7, 0.1, 0.85, -0.5, 0.5)
	_lights(b, 8.27, -8.25, 0.9, W)
	_wheels(b, [7.2, 4.6, 3.4], W - 0.01, 0.52, 0.34)
	_wheels(b, [-4.6, -5.9, -7.2], W - 0.01, 0.52, 0.34)

static func _car(b: MeshBuilder, body: String, L: float, kind: int) -> void:
	var hx := L * 0.5; var W := 0.88
	if kind == 3:
		W = 1.0
		b.hull(body, [[-hx, W - 0.05, 0.35, 2.2, 0.2, 0.08], [-hx + 0.3, W, 0.3, 2.3, 0.22, 0.08], [hx - 1.5, W, 0.3, 2.3, 0.25, 0.08], [hx - 0.9, W, 0.3, 1.5, 0.3, 0.08], [hx, W - 0.1, 0.35, 1.05, 0.25, 0.1]])
		b.box(GLASS, GLASS, hx - 1.55, hx - 0.95, 1.45, 2.1, -W + 0.1, W - 0.1)
		_side_glass(b, hx - 2.5, hx - 1.6, 1.45, 2.05, W)
		_lights(b, hx - 0.02, -hx, 0.8, W + 0.3)
		_wheels(b, [hx - 0.95, -hx + 1.0], W - 0.02, 0.36, 0.24)
		return
	var hood: float = [1.3, 1.0, 1.5][kind]; var boot: float = [0.9, 0.35, 0.7][kind]
	var top: float = [1.42, 1.5, 1.62][kind]
	b.hull(body, [[-hx, W - 0.12, 0.4, 0.95, 0.2, 0.1], [-hx + 0.25, W, 0.28, 1.0, 0.18, 0.1], [hx - 0.4, W, 0.28, 0.95, 0.18, 0.1], [hx, W - 0.15, 0.38, 0.8, 0.22, 0.12]])
	b.hull(GLASS, [[-hx + boot, W - 0.14, 0.9, 1.0, 0.05, 0.02], [-hx + boot + 0.45, W - 0.14, 0.9, top - 0.04, 0.22, 0.02], [hx - hood - 0.6, W - 0.14, 0.9, top - 0.04, 0.22, 0.02], [hx - hood, W - 0.14, 0.9, 1.0, 0.05, 0.02]])
	b.hull(body, [[-hx + boot + 0.5, W - 0.2, top - 0.08, top, 0.06, 0.02], [hx - hood - 0.65, W - 0.2, top - 0.08, top, 0.06, 0.02]])
	# pillars
	for px in [-hx + boot + 0.45 + 0.9, hx - hood - 0.65]:
		for s in [-1.0, 1.0]:
			b.box(body, body, px - 0.06, px + 0.06, 0.95, top - 0.06, s * (W - 0.15) - 0.015, s * (W - 0.15) + 0.015)
	_lights(b, hx - 0.03, -hx, 0.62, W + 0.28)
	_wheels(b, [hx - 0.85, -hx + 0.85], W - 0.01, 0.33, 0.22)

static func _truck(b: MeshBuilder, body: String, kind: int) -> void:
	var hx := 4.5; var W := 1.25
	# cab
	b.hull(body, [[hx - 2.1, W, 0.6, 3.1, 0.2, 0.1], [hx - 0.5, W, 0.6, 3.1, 0.3, 0.1], [hx, W - 0.08, 0.7, 2.8, 0.4, 0.15]])
	b.box(GLASS, GLASS, hx - 0.25, hx + 0.02, 1.75, 2.75, -W + 0.15, W - 0.15)
	_side_glass(b, hx - 1.2, hx - 0.35, 1.8, 2.7, W)
	b.box(DARK, DARK, hx - 0.02, hx + 0.05, 0.75, 1.5, -0.8, 0.8)
	_lights(b, hx, -hx, 0.85, W)
	# chassis
	b.box(DARK, DARK, -hx, hx - 2.0, 0.55, 0.95, -0.9, 0.9)
	match kind:
		0:
			b.hull(WHITE, [[-hx, W + 0.02, 0.95, 3.6, 0.08, 0.04], [hx - 2.3, W + 0.02, 0.95, 3.6, 0.08, 0.04]])
			_side_strip(b, body, -hx + 0.1, hx - 2.4, 1.6, 2.2, W + 0.02)
		1:
			b.hull(SILVER, [[-hx + 0.1, 0.5, 1.5, 2.6, 0.5, 0.5], [-hx + 0.5, 1.15, 1.0, 3.3, 1.1, 1.1], [hx - 2.8, 1.15, 1.0, 3.3, 1.1, 1.1], [hx - 2.4, 0.5, 1.5, 2.6, 0.5, 0.5]], 5)
			b.box(body, body, -1.9, -1.6, 0.98, 3.34, -1.17, 1.17)
			b.tube(DARK, Vector3(-1.0, 3.3, 0), Vector3(-1.0, 3.45, 0), 0.3)
		2:
			b.box(SILVER, SILVER, -hx, hx - 2.3, 0.95, 1.1, -W, W)
			b.box(body, body, -hx, hx - 2.3, 1.1, 1.7, -W, -W + 0.06)
			b.box(body, body, -hx, hx - 2.3, 1.1, 1.7, W - 0.06, W)
			b.box(body, body, -hx, -hx + 0.06, 1.1, 1.7, -W, W)
			b.hull("plain:0.45,0.36,0.25", [[-hx + 0.3, W - 0.2, 1.1, 1.9, 0.5, 0.05], [hx - 2.6, W - 0.2, 1.1, 2.1, 0.6, 0.05]])
	_wheels(b, [hx - 1.2, -hx + 2.4, -hx + 1.2], W - 0.01, 0.52, 0.34)

# ------------------------------------------------------------------ trams

static func _tram(b: MeshBuilder, body: String, modern: bool) -> void:
	var W := 1.2
	if not modern:
		var hx := 7.0; var H := 3.3
		b.hull(body, [[-hx, W - 0.35, 0.6, H - 0.2, 0.3, 0.1], [-hx + 0.8, W, 0.5, H, 0.3, 0.1], [hx - 0.8, W, 0.5, H, 0.3, 0.1], [hx, W - 0.35, 0.6, H - 0.2, 0.3, 0.1]])
		b.hull("paint:0.93,0.9,0.8", [[-hx + 0.85, W + 0.01, 1.75, H - 0.3, 0.05, 0.02], [hx - 0.85, W + 0.01, 1.75, H - 0.3, 0.05, 0.02]])
		_side_glass(b, -hx + 1.0, hx - 1.0, 1.85, H - 0.5, W + 0.01, 1.2)
		b.hull("plain:0.5,0.5,0.52", [[-hx + 0.7, W - 0.3, H - 0.02, H + 0.25, 0.2, 0.02], [hx - 0.7, W - 0.3, H - 0.02, H + 0.25, 0.2, 0.02]])
		for s in [-1.0, 1.0]:
			b.box(GLASS, GLASS, s * hx - 0.2, s * hx + 0.2, 1.85, H - 0.55, -W + 0.5, W - 0.5)
		_lights(b, hx - 0.02, -hx + 0.02, 1.0, W - 0.15)
		_pantograph(b, 0.5, H + 0.25)
		_bogie(b, hx - 2.6, 0.72, 0.36); _bogie(b, -hx + 2.6, 0.72, 0.36)
		return
	# modern low-floor tram: five sections
	var H2 := 3.35
	var secs := [[-15.0, -9.2, false, false], [-8.6, -4.0, false, false], [-3.4, 3.4, false, false], [4.0, 8.6, false, false], [9.2, 15.0, false, false]]
	for i in secs.size():
		var x0: float = secs[i][0]; var x1: float = secs[i][1]
		var st: Array = []
		if i == 0:
			st = [[x0, W - 0.5, 0.6, H2 - 1.2, 0.5, 0.2], [x0 + 0.8, W - 0.1, 0.4, H2 - 0.5, 0.5, 0.15], [x0 + 2.0, W, 0.3, H2, 0.35, 0.1], [x1, W, 0.3, H2, 0.35, 0.1]]
		elif i == 4:
			st = [[x0, W, 0.3, H2, 0.35, 0.1], [x1 - 2.0, W, 0.3, H2, 0.35, 0.1], [x1 - 0.8, W - 0.1, 0.4, H2 - 0.5, 0.5, 0.15], [x1, W - 0.5, 0.6, H2 - 1.2, 0.5, 0.2]]
		else:
			st = [[x0, W, 0.3, H2, 0.35, 0.1], [x1, W, 0.3, H2, 0.35, 0.1]]
		b.hull(WHITE, st)
		var gx0 := x0 + (2.2 if i == 0 else 0.25); var gx1 := x1 - (2.2 if i == 4 else 0.25)
		_side_glass(b, gx0, gx1, 1.15, H2 - 0.55, W)
		_side_strip(b, body, gx0, gx1, 0.35, 1.08, W)
		b.hull(DARK, [[x0 + 0.6, W - 0.35, H2 - 0.02, H2 + 0.28, 0.12, 0.02], [x1 - 0.6, W - 0.35, H2 - 0.02, H2 + 0.28, 0.12, 0.02]])
		if i < 4:
			b.hull(DARK, [[x1, W - 0.08, 0.35, H2 - 0.08, 0.3, 0.1], [secs[i + 1][0], W - 0.08, 0.35, H2 - 0.08, 0.3, 0.1]])
	# sloped cab windows
	for s in [-1.0, 1.0]:
		var xa: float = s * 15.0; var xb: float = s * 13.0
		b.quad(GLASS, Vector3(xa - s * 0.05, 1.3, -W + 0.55), Vector3(xa - s * 0.05, 1.3, W - 0.55), Vector3(xb + s * 0.25, H2 - 0.35, W - 0.2), Vector3(xb + s * 0.25, H2 - 0.35, -W + 0.2))
		b.quad(GLASS, Vector3(xa - s * 0.75, 1.25, W - 0.08), Vector3(xb, 1.25, W + 0.03), Vector3(xb, H2 - 0.55, W + 0.03), Vector3(xb + s * 0.2, H2 - 0.55, W - 0.02))
		b.quad(GLASS, Vector3(xa - s * 0.75, 1.25, -W + 0.08), Vector3(xb, 1.25, -W - 0.03), Vector3(xb, H2 - 0.55, -W - 0.03), Vector3(xb + s * 0.2, H2 - 0.55, -W + 0.02))
	_lights(b, 14.75, -14.75, 0.85, W - 0.25)
	_pantograph(b, 0.4, H2 + 0.28)
	for bx in [-12.0, -6.3, 0.0, 6.3, 12.0]:
		for s in [-1.0, 1.0]:
			b.box(DARK, DARK, bx - 1.1, bx + 1.1, 0.08, 0.5, s * (W - 0.12) - 0.1, s * (W - 0.12) + 0.1)

# ------------------------------------------------------------------ rail

## Horse-drawn tram: a small open car and a horse in front.
static func _horse_tram(b: MeshBuilder, body: String) -> void:
	var W := 1.0; var hx := 3.6; var H := 2.9
	b.box(body, body, -hx, hx, 0.5, 1.6, -W, W)
	b.box("paint:0.93,0.9,0.8", "paint:0.93,0.9,0.8", -hx, hx, 1.6, 1.75, -W, W)
	for x in [-hx + 0.1, -1.2, 1.2, hx - 0.1]:
		for z in [-W + 0.08, W - 0.08]:
			b.box("plain:0.35,0.25,0.15", "", x - 0.06, x + 0.06, 1.75, H, z - 0.06, z + 0.06)
	b.box("plain:0.3,0.22,0.15", "plain:0.3,0.22,0.15", -hx - 0.2, hx + 0.2, H, H + 0.15, -W - 0.15, W + 0.15)
	_wheel(b, -2.2, -0.7, 0.4, 0.15); _wheel(b, -2.2, 0.7, 0.4, 0.15)
	_wheel(b, 2.2, -0.7, 0.4, 0.15); _wheel(b, 2.2, 0.7, 0.4, 0.15)
	# shaft and horse
	b.box("plain:0.35,0.25,0.15", "", hx, hx + 1.6, 0.85, 0.95, -0.35, -0.28)
	b.box("plain:0.35,0.25,0.15", "", hx, hx + 1.6, 0.85, 0.95, 0.28, 0.35)
	var hc := "plain:0.42,0.27,0.16"
	b.box(hc, hc, hx + 1.4, hx + 3.6, 1.05, 1.85, -0.32, 0.32)
	for lx in [hx + 1.6, hx + 3.3]:
		for lz in [-0.22, 0.22]:
			b.box(hc, hc, lx - 0.09, lx + 0.09, 0.0, 1.1, lz - 0.09, lz + 0.09)
	b.box(hc, hc, hx + 3.4, hx + 3.9, 1.7, 2.5, -0.18, 0.18)
	b.box(hc, hc, hx + 3.8, hx + 4.5, 2.2, 2.55, -0.15, 0.15)
	b.box("plain:0.12,0.1,0.08", "", hx + 3.2, hx + 3.5, 1.85, 2.4, -0.06, 0.06)

static func _steam(b: MeshBuilder, body: String) -> void:
	var blk := "paint:0.08,0.08,0.09"
	# locomotive
	b.box(DARK, DARK, 0.5, 8.0, 0.9, 1.3, -1.15, 1.15)
	b.tube(blk, Vector3(2.6, 2.4, 0), Vector3(8.0, 2.4, 0), 1.05, 1.05, 18)
	b.tube(blk, Vector3(8.0, 2.4, 0), Vector3(8.25, 2.4, 0), 1.08, 0.9, 18)
	b.tube(blk, Vector3(7.2, 3.3, 0), Vector3(7.2, 4.25, 0), 0.28, 0.36, 12)
	b.tube("paint:0.75,0.6,0.2", Vector3(5.3, 3.35, 0), Vector3(5.3, 3.85, 0), 0.34, 0.3, 12)
	b.tube(blk, Vector3(3.9, 3.35, 0), Vector3(3.9, 3.7, 0), 0.3, 0.26, 12)
	b.hull(body, [[0.5, 1.4, 1.3, 4.0, 0.12, 0.05], [2.7, 1.4, 1.3, 4.0, 0.12, 0.05]])
	b.hull(blk, [[0.3, 1.5, 3.95, 4.15, 0.1, 0.02], [3.0, 1.5, 3.95, 4.15, 0.1, 0.02]])
	_side_glass(b, 1.2, 2.3, 2.7, 3.6, 1.4)
	_side_strip(b, "paint:0.7,0.1,0.1", 2.7, 8.0, 1.3, 1.45, 1.15)
	for wx in [3.3, 4.9, 6.5]:
		for s in [-1.0, 1.0]:
			b.tube("paint:0.7,0.1,0.1", Vector3(wx, 0.75, s * 0.72), Vector3(wx, 0.75, s * 0.9), 0.75, 0.75, 18)
	for s in [-1.0, 1.0]:
		b.tube(SILVER, Vector3(3.3, 0.75, s * 0.95), Vector3(6.5, 0.75, s * 0.95), 0.07)
		b.tube(blk, Vector3(7.0, 0.95, s * 1.0), Vector3(8.0, 0.95, s * 1.0), 0.3)
		b.tube(SILVER, Vector3(1.2, 0.45, s * 0.72), Vector3(1.2, 0.45, s * 0.86), 0.45, 0.45, 14)
		b.tube(SILVER, Vector3(7.7, 0.4, s * 0.72), Vector3(7.7, 0.4, s * 0.86), 0.4, 0.4, 14)
	b.box("paint:0.7,0.1,0.1", "paint:0.7,0.1,0.1", 8.0, 8.5, 0.5, 1.0, -1.2, 1.2)
	b.tube("light_white", Vector3(8.25, 3.0, 0), Vector3(8.35, 3.0, 0), 0.2)
	# tender
	b.hull(body, [[-8.0, 1.35, 1.2, 3.2, 0.15, 0.05], [-0.2, 1.35, 1.2, 3.2, 0.15, 0.05]])
	b.hull("plain:0.07,0.07,0.07", [[-7.6, 1.0, 3.1, 3.5, 0.3, 0.02], [-0.8, 1.0, 3.1, 3.55, 0.3, 0.02]])
	b.box(DARK, DARK, -8.0, -0.2, 0.9, 1.2, -1.15, 1.15)
	_bogie(b, -6.0); _bogie(b, -2.2)

static func _loco(b: MeshBuilder, body: String, electric: bool) -> void:
	var hx := 8.5; var W := 1.45; var H := 3.9
	b.hull(body, [[-hx, W - 0.25, 1.0, H - 0.7, 0.4, 0.1], [-hx + 0.7, W, 0.9, H, 0.45, 0.1], [hx - 0.7, W, 0.9, H, 0.45, 0.1], [hx, W - 0.25, 1.0, H - 0.7, 0.4, 0.1]])
	b.box(DARK, DARK, -hx + 0.2, hx - 0.2, 0.75, 0.95, -W + 0.1, W - 0.1)
	_side_strip(b, WHITE, -hx + 0.8, hx - 0.8, 1.35, 1.6, W)
	for s in [-1.0, 1.0]:
		b.quad(GLASS, Vector3(s * hx - s * 0.12, 2.3, -W + 0.4), Vector3(s * hx - s * 0.12, 2.3, W - 0.4), Vector3(s * hx - s * 0.62, H - 0.5, W - 0.3), Vector3(s * hx - s * 0.62, H - 0.5, -W + 0.3))
		_side_glass(b, s * hx - s * 1.9 - 0.5, s * hx - s * 1.9 + 0.5, 2.35, 3.25, W)
		b.box("light_white", "light_white", s * hx - 0.06, s * hx + 0.06, 1.5, 1.7, -0.95, -0.6)
		b.box("light_white", "light_white", s * hx - 0.06, s * hx + 0.06, 1.5, 1.7, 0.6, 0.95)
		b.box("paint:0.9,0.75,0.1", "paint:0.9,0.75,0.1", s * hx - 0.08, s * hx + 0.08, 1.0, 1.4, -W + 0.3, W - 0.3)
	if electric:
		b.hull("plain:0.55,0.56,0.58", [[-hx + 1.5, W - 0.4, H - 0.03, H + 0.25, 0.15, 0.02], [hx - 1.5, W - 0.4, H - 0.03, H + 0.25, 0.15, 0.02]])
		_pantograph(b, 4.0, H + 0.25); _pantograph(b, -3.2, H + 0.25)
		for gx in [-3.0, -1.0, 1.0, 3.0]:
			_side_strip(b, DARK, gx - 0.7, gx + 0.7, 2.3, 3.2, W)
	else:
		for gx in [-4.0, -2.0, 0.0, 2.0, 4.0]:
			_side_strip(b, DARK, gx - 0.75, gx + 0.75, 2.1, 3.3, W)
		for ex in [-2.5, 2.5]:
			b.tube(DARK, Vector3(ex, H - 0.05, 0), Vector3(ex, H + 0.2, 0), 0.6, 0.6, 14)
		b.box(DARK, DARK, -0.4, 0.4, H - 0.05, H + 0.3, -0.5, 0.5)
	_bogie(b, hx - 3.0); _bogie(b, -hx + 3.0)

static func _coach(b: MeshBuilder, body: String) -> void:
	var hx := 12.0; var W := 1.42; var H := 3.85
	b.hull(body, [[-hx, W - 0.05, 0.95, H - 0.1, 0.5, 0.1], [-hx + 0.3, W, 0.9, H, 0.55, 0.1], [hx - 0.3, W, 0.9, H, 0.55, 0.1], [hx, W - 0.05, 0.95, H - 0.1, 0.5, 0.1]])
	b.hull("plain:0.6,0.61,0.63", [[-hx + 0.4, W - 0.45, H - 0.05, H + 0.12, 0.1, 0.02], [hx - 0.4, W - 0.45, H - 0.05, H + 0.12, 0.1, 0.02]])
	_side_strip(b, WHITE, -hx + 0.3, hx - 0.3, 2.05, 3.25, W)
	_side_glass(b, -hx + 2.0, hx - 2.0, 2.2, 3.1, W + 0.005, 1.8)
	for dx in [-hx + 1.0, hx - 1.0]:
		_side_strip(b, SILVER, dx - 0.5, dx + 0.5, 1.0, 3.3, W + 0.01)
		_side_glass(b, dx - 0.3, dx + 0.3, 2.3, 3.0, W + 0.02)
	b.box(DARK, DARK, -hx + 0.3, hx - 0.3, 0.7, 0.95, -W + 0.15, W - 0.15)
	b.box(DARK, DARK, -4.0, 4.0, 0.35, 0.7, -0.9, 0.9)
	for s in [-1.0, 1.0]:
		b.box(DARK, DARK, s * hx - 0.15, s * hx + 0.15, 1.0, H - 0.3, -0.8, 0.8)
	_bogie(b, hx - 3.3); _bogie(b, -hx + 3.3)

static func _wagon(b: MeshBuilder, body: String, kind: int) -> void:
	var hx := 7.0; var W := 1.4
	b.box(DARK, DARK, -hx, hx, 0.8, 1.1, -W + 0.1, W - 0.1)
	match kind:
		0:
			b.hull(body, [[-hx + 0.1, W, 1.1, 3.9, 0.35, 0.05], [hx - 0.1, W, 1.1, 3.9, 0.35, 0.05]])
			for rx in range(-6, 7, 2):
				_side_strip(b, DARK, rx - 0.04, rx + 0.04, 1.15, 3.5, W + 0.01)
			_side_strip(b, WHITE, -1.4, 1.4, 1.2, 3.4, W + 0.005)
		1:
			b.hull(SILVER, [[-hx + 0.3, 0.6, 1.9, 3.1, 0.6, 0.6], [-hx + 0.9, 1.35, 1.15, 3.85, 1.3, 1.3], [hx - 0.9, 1.35, 1.15, 3.85, 1.3, 1.3], [hx - 0.3, 0.6, 1.9, 3.1, 0.6, 0.6]], 5)
			b.box(body, body, -0.5, 0.5, 1.13, 3.87, -1.37, 1.37)
			b.tube(DARK, Vector3(0, 3.8, 0), Vector3(0, 4.05, 0), 0.4)
			b.box(DARK, DARK, -hx + 0.3, hx - 0.3, 3.86, 3.92, -0.35, 0.35)
		2:
			for s in [-1.0, 1.0]:
				b.quad(body, Vector3(-hx + 0.2, 3.6, s * W), Vector3(hx - 0.2, 3.6, s * W), Vector3(hx - 1.4, 1.1, s * (W - 0.5)), Vector3(-hx + 1.4, 1.1, s * (W - 0.5)))
				b.box(body, body, -hx + 0.2, hx - 0.2, 3.3, 3.6, s * W - 0.04, s * W + 0.04)
			b.quad(body, Vector3(-hx + 0.2, 3.6, -W), Vector3(-hx + 0.2, 3.6, W), Vector3(-hx + 1.4, 1.1, W - 0.5), Vector3(-hx + 1.4, 1.1, -W + 0.5))
			b.quad(body, Vector3(hx - 0.2, 3.6, -W), Vector3(hx - 0.2, 3.6, W), Vector3(hx - 1.4, 1.1, W - 0.5), Vector3(hx - 1.4, 1.1, -W + 0.5))
			b.hull("plain:0.1,0.1,0.1", [[-hx + 0.5, W - 0.2, 3.4, 3.9, 0.45, 0.02], [hx - 0.5, W - 0.2, 3.4, 3.95, 0.45, 0.02]])
			for rx in range(-5, 6, 2):
				_side_strip(b, DARK, rx - 0.05, rx + 0.05, 3.25, 3.62, W + 0.03)
	_bogie(b, hx - 2.2); _bogie(b, -hx + 2.2)

static func _emu(b: MeshBuilder, body: String, head: bool) -> void:
	var W := 1.45; var H := 3.9
	var hx := 12.5 if head else 12.0
	var st: Array = [[-hx, W - 0.03, 0.75, H - 0.05, 0.6, 0.15], [-hx + 0.3, W, 0.7, H, 0.65, 0.15]]
	if head:
		st += [[hx - 6.0, W, 0.7, H, 0.65, 0.15], [hx - 4.0, W - 0.04, 0.7, H - 0.2, 0.7, 0.2], [hx - 2.2, W - 0.22, 0.7, H - 0.95, 0.75, 0.25], [hx - 0.9, W - 0.55, 0.72, 2.2, 0.6, 0.3], [hx, W - 1.0, 0.85, 1.45, 0.3, 0.25]]
	else:
		st += [[hx - 0.3, W, 0.7, H, 0.65, 0.15], [hx, W - 0.03, 0.75, H - 0.05, 0.6, 0.15]]
	b.hull(WHITE, st, 4)
	var gx1 := hx - (6.3 if head else 1.6)
	_side_strip(b, DARK, -hx + 1.4, gx1, 2.25, 3.05, W)
	_side_glass(b, -hx + 1.5, gx1 - 0.1, 2.3, 3.0, W + 0.005, 1.5)
	_side_strip(b, body, -hx + 0.3, gx1 + (0.8 if head else 1.2), 1.25, 1.75, W)
	for dx in [-hx + 0.85] + ([] if head else [hx - 0.85]):
		_side_strip(b, SILVER, dx - 0.45, dx + 0.45, 0.85, 3.2, W + 0.01)
		_side_glass(b, dx - 0.25, dx + 0.25, 2.3, 3.0, W + 0.02)
	if head:
		b.quad(GLASS, Vector3(hx - 0.95, 2.25, -0.75), Vector3(hx - 0.95, 2.25, 0.75), Vector3(hx - 2.9, 3.35, 0.95), Vector3(hx - 2.9, 3.35, -0.95))
		for s in [-1.0, 1.0]:
			b.quad(GLASS, Vector3(hx - 1.5, 2.2, s * 0.98), Vector3(hx - 3.4, 2.3, s * 1.36), Vector3(hx - 3.4, 3.1, s * 1.3), Vector3(hx - 2.6, 3.05, s * 1.12))
			b.box("light_white", "light_white", hx - 0.55, hx - 0.25, 1.45, 1.6, s * 0.45 - 0.14, s * 0.45 + 0.14)
		_pantograph(b, -4.0, H)
	b.box(DARK, DARK, -hx + 0.4, hx - (3.0 if head else 0.4), 0.4, 0.75, -W + 0.2, W - 0.2)
	_bogie(b, hx - (5.2 if head else 3.2)); _bogie(b, -hx + 3.2)

static func _metro(b: MeshBuilder, body: String) -> void:
	var hx := 9.5; var W := 1.38; var H := 3.55
	b.hull(SILVER, [[-hx, W - 0.1, 0.7, H - 0.15, 0.4, 0.1], [-hx + 0.4, W, 0.65, H, 0.45, 0.1], [hx - 0.4, W, 0.65, H, 0.45, 0.1], [hx, W - 0.1, 0.7, H - 0.15, 0.4, 0.1]])
	_side_strip(b, body, -hx + 0.4, hx - 0.4, 0.95, 1.5, W)
	_side_strip(b, body, -hx + 0.4, hx - 0.4, H - 0.6, H - 0.45, W)
	var doors := [-6.6, -2.2, 2.2, 6.6]
	for dx in doors:
		_side_strip(b, body, dx - 0.72, dx + 0.72, 0.75, H - 0.6, W + 0.01)
		_side_glass(b, dx - 0.6, dx - 0.06, 1.8, H - 0.85, W + 0.02)
		_side_glass(b, dx + 0.06, dx + 0.6, 1.8, H - 0.85, W + 0.02)
	for wx in [-4.4, 0.0, 4.4]:
		_side_glass(b, wx - 1.25, wx + 1.25, 1.75, H - 0.85, W + 0.005)
	for wx in [-8.4, 8.4]:
		_side_glass(b, wx - 0.6, wx + 0.6, 1.75, H - 0.85, W + 0.005)
	for s in [-1.0, 1.0]:
		b.box(GLASS, GLASS, s * hx - 0.06, s * hx + 0.06, 1.7, H - 0.6, -W + 0.3, W - 0.3)
		b.box("light_white", "light_white", s * hx - 0.08, s * hx + 0.08, 1.05, 1.25, -1.0, -0.65)
		b.box("light_white", "light_white", s * hx - 0.08, s * hx + 0.08, 1.05, 1.25, 0.65, 1.0)
	b.hull("plain:0.5,0.5,0.52", [[-hx + 1.0, W - 0.45, H - 0.03, H + 0.2, 0.1, 0.02], [hx - 1.0, W - 0.45, H - 0.03, H + 0.2, 0.1, 0.02]])
	b.box(DARK, DARK, -hx + 0.5, hx - 0.5, 0.35, 0.7, -W + 0.2, W - 0.2)
	_bogie(b, hx - 2.8); _bogie(b, -hx + 2.8)

# ------------------------------------------------------------------ ships and planes

static func _ship(b: MeshBuilder, body: String, cargo: bool) -> void:
	# water line at y = 0
	if cargo:
		var hx := 35.0; var W := 6.0
		b.hull("paint:0.12,0.14,0.2", [[-hx, W - 1.5, 0.5, 4.5, 0.3, 1.5], [-hx + 3.0, W, -1.5, 4.5, 0.2, 2.0], [hx - 12.0, W, -1.5, 4.5, 0.2, 2.0], [hx - 4.0, W - 2.8, -1.2, 5.0, 0.2, 1.8], [hx, 0.25, 1.0, 5.6, 0.1, 0.2]], 4)
		_side_strip(b, "paint:0.6,0.12,0.1", -hx + 3.0, hx - 12.0, -0.6, 0.6, W)
		b.box("plain:0.5,0.25,0.2", "plain:0.5,0.25,0.2", -hx + 2.0, hx - 6.0, 4.4, 4.55, -W + 0.4, W - 0.4)
		# superstructure at the stern
		b.hull(WHITE, [[-hx + 3.0, W - 0.8, 4.5, 13.5, 0.3, 0.05], [-hx + 10.0, W - 0.8, 4.5, 13.5, 0.3, 0.05]])
		for fy in [6.6, 9.0, 11.4]:
			_side_glass(b, -hx + 3.5, -hx + 9.5, fy, fy + 1.0, W - 0.8, 1.0)
			b.box(GLASS, GLASS, -hx + 10.0, -hx + 10.06, fy, fy + 1.0, -W + 1.2, W - 1.2)
		b.hull(body, [[-hx + 4.0, 1.2, 13.5, 17.0, 0.4, 0.1], [-hx + 6.5, 1.2, 13.5, 17.0, 0.4, 0.1]])
		b.box(DARK, DARK, -hx + 4.0, -hx + 6.5, 16.6, 17.2, -1.25, 1.25)
		# containers
		var cols := ["paint:0.7,0.2,0.15", "paint:0.15,0.35,0.65", "paint:0.2,0.55,0.3", "paint:0.85,0.6,0.1", "paint:0.6,0.6,0.62", "paint:0.45,0.2,0.5"]
		var k := 0
		for cx in range(-hx + 13, hx - 9, 7):
			for cz in [-3.9, -1.3, 1.3, 3.9]:
				var layers := 2 + ((k * 7) % 3)
				for ly in layers:
					var c: String = cols[(k * 5 + ly * 3) % cols.size()]
					b.box(c, c, cx, cx + 6.1, 4.55 + ly * 2.6, 4.55 + ly * 2.6 + 2.5, cz - 1.2, cz + 1.2)
				k += 1
	else:
		var hx := 20.0; var W := 5.0
		b.hull(WHITE, [[-hx, W - 1.0, 0.3, 3.5, 0.3, 1.0], [-hx + 2.5, W, -1.0, 3.5, 0.2, 1.6], [hx - 8.0, W, -1.0, 3.5, 0.2, 1.6], [hx - 2.5, W - 2.4, -0.8, 3.9, 0.2, 1.4], [hx, 0.25, 1.0, 4.4, 0.1, 0.2]], 4)
		_side_strip(b, body, -hx + 2.5, hx - 8.0, -0.3, 0.9, W)
		b.hull(WHITE, [[-hx + 3.0, W - 0.7, 3.5, 6.3, 0.3, 0.05], [hx - 9.0, W - 0.7, 3.5, 6.3, 0.3, 0.05], [hx - 7.0, W - 1.4, 3.5, 6.0, 0.4, 0.05]])
		_side_glass(b, -hx + 3.6, hx - 9.4, 4.3, 5.5, W - 0.7, 1.6)
		b.hull(WHITE, [[-hx + 6.0, W - 1.8, 6.3, 8.8, 0.3, 0.05], [hx - 11.0, W - 1.8, 6.3, 8.8, 0.3, 0.05], [hx - 10.0, W - 2.2, 6.3, 8.5, 0.4, 0.05]])
		_side_glass(b, -hx + 6.5, hx - 11.3, 7.1, 8.2, W - 1.8, 1.4)
		b.box(GLASS, GLASS, hx - 10.3, hx - 10.0, 7.1, 8.2, -W + 2.4, W - 2.4)
		b.hull(body, [[-hx + 9.0, 1.0, 8.8, 11.5, 0.4, 0.1], [-hx + 11.5, 1.0, 8.8, 11.5, 0.4, 0.1]])
		b.box(DARK, DARK, -hx + 9.0, -hx + 11.5, 11.2, 11.7, -1.05, 1.05)

## Helicopter: cabin, tail boom with a small rotor, skids and the main rotor blades.
static func _heli(b: MeshBuilder, body: String) -> void:
	b.hull(body, [[-3.0, 0.6, 1.2, 2.6, 0.4, 0.2], [-1.5, 1.2, 0.8, 3.2, 0.5, 0.4], [2.5, 1.2, 0.8, 3.2, 0.5, 0.4], [4.0, 0.8, 1.0, 2.8, 0.4, 0.3], [4.8, 0.2, 1.6, 2.2, 0.15, 0.15]], 4)
	_side_glass(b, 1.5, 4.2, 2.0, 2.9, 1.15, 1.0)
	b.box(body, body, -11.0, -3.0, 2.2, 2.7, -0.22, 0.22)
	b.box(body, body, -11.5, -10.5, 2.2, 4.0, -0.12, 0.12)
	b.box("plain:0.2,0.2,0.22", "plain:0.2,0.2,0.22", -11.2, -10.6, 2.6, 4.4, 0.15, 0.2)
	for z in [-1.0, 1.0]:
		b.box("plain:0.25,0.25,0.27", "", -2.5, 3.5, 0.0, 0.12, z - 0.06, z + 0.06)
		for x in [-1.5, 2.5]:
			b.box("plain:0.25,0.25,0.27", "", x - 0.05, x + 0.05, 0.0, 0.9, z * 0.9 - 0.05, z * 0.9 + 0.05)
	b.box("plain:0.25,0.25,0.27", "plain:0.25,0.25,0.27", -0.15, 0.15, 3.2, 3.8, -0.15, 0.15)
	b.box("plain:0.15,0.15,0.17", "plain:0.15,0.15,0.17", -8.5, 8.5, 3.8, 3.9, -0.25, 0.25)
	b.box("plain:0.15,0.15,0.17", "plain:0.15,0.15,0.17", -0.25, 0.25, 3.8, 3.9, -8.5, 8.5)

static func _wing(b: MeshBuilder, mat: String, root: Vector3, tip: Vector3, c_root: float, c_tip: float, t: float) -> void:
	# root/tip are leading-edge points; chord goes toward -x
	var a := root; var bb := tip; var c := tip - Vector3(c_tip, 0, 0); var d := root - Vector3(c_root, 0, 0)
	var up := Vector3(0, t, 0)
	b.quad(mat, a + up, bb + up * 0.5, c + up * 0.5, d + up)
	b.quad(mat, a, d, c, bb)
	b.quad(mat, a, bb, bb + up * 0.5, a + up)
	b.quad(mat, d, d + up, c + up * 0.5, c)
	b.quad(mat, bb, c, c + up * 0.5, bb + up * 0.5)

static func _plane(b: MeshBuilder, body: String, jet: bool) -> void:
	# wheels down at y = 0, fuselage axis at height fy
	if jet:
		var hx := 19.0; var R := 1.9; var fy := 3.6
		b.hull(WHITE, [[-hx, 0.25, fy + 0.9, fy + 1.5, 0.25, 0.25], [-hx + 5.0, R * 0.7, fy - 0.3, fy + R, R * 0.7, R * 0.7], [-hx + 9.0, R, fy - R, fy + R, R, R], [hx - 6.0, R, fy - R, fy + R, R, R], [hx - 3.0, R * 0.85, fy - R * 0.9, fy + R * 0.8, R * 0.85, R * 0.85], [hx - 1.0, R * 0.5, fy - R * 0.6, fy + R * 0.25, R * 0.5, R * 0.5], [hx, 0.15, fy - 0.35, fy - 0.05, 0.15, 0.15]], 5)
		_side_strip(b, body, -hx + 9.0, hx - 6.0, fy - 0.5, fy - 0.2, R + 0.0)
		_side_glass(b, -hx + 9.5, hx - 6.5, fy + 0.25, fy + 0.6, R - 0.03, 0.7)
		b.quad(GLASS, Vector3(hx - 2.0, fy + 0.3, -1.0), Vector3(hx - 2.0, fy + 0.3, 1.0), Vector3(hx - 3.1, fy + 1.15, 1.1), Vector3(hx - 3.1, fy + 1.15, -1.1))
		for s in [-1.0, 1.0]:
			_wing(b, WHITE, Vector3(3.5, fy - 1.2, s * 1.5), Vector3(-5.5, fy - 0.2, s * 17.0), 7.0, 1.8, 0.5)
			_wing(b, WHITE, Vector3(-hx + 5.0, fy + 0.6, s * 0.8), Vector3(-hx + 1.2, fy + 1.0, s * 6.5), 3.6, 1.3, 0.25)
			b.hull(SILVER, [[-2.0, 1.0, fy - 3.0, fy - 1.0, 1.0, 1.0, s * 6.0], [1.5, 1.05, fy - 3.05, fy - 0.95, 1.05, 1.05, s * 6.0], [2.0, 0.9, fy - 2.9, fy - 1.1, 0.9, 0.9, s * 6.0]], 4)
			b.tube(DARK, Vector3(2.0, fy - 2.0, s * 6.0), Vector3(2.05, fy - 2.0, s * 6.0), 0.8)
			b.tube(DARK, Vector3(-1.0, 1.1, s * 3.0), Vector3(-1.0, fy - 1.4, s * 3.0), 0.15)
			_wheel(b, -1.0, s * 3.0 + s * 0.25, 0.6, 0.4)
		# fin
		b.quad(body, Vector3(-hx + 6.5, fy + 1.6, 0.12), Vector3(-hx + 1.0, fy + 7.5, 0.06), Vector3(-hx - 0.8, fy + 7.5, 0.06), Vector3(-hx + 0.3, fy + 1.3, 0.12))
		b.quad(body, Vector3(-hx + 6.5, fy + 1.6, -0.12), Vector3(-hx + 0.3, fy + 1.3, -0.12), Vector3(-hx - 0.8, fy + 7.5, -0.06), Vector3(-hx + 1.0, fy + 7.5, -0.06))
		b.tube(DARK, Vector3(hx - 4.5, 0.9, 0), Vector3(hx - 4.5, fy - 1.6, 0), 0.12)
		_wheel(b, hx - 4.5, 0.3, 0.45, 0.25); _wheel(b, hx - 4.5, -0.3, 0.45, 0.25)
	else:
		var hx := 7.0; var R := 0.85; var fy := 1.9
		b.hull(WHITE, [[-hx, 0.12, fy + 0.3, fy + 0.6, 0.12, 0.12], [-hx + 4.0, R * 0.75, fy - 0.5, fy + R, R * 0.7, R * 0.7], [1.5, R, fy - R, fy + R + 0.15, R, R], [hx - 2.2, R * 0.95, fy - R, fy + R * 0.9, R * 0.9, R * 0.9], [hx - 0.4, R * 0.55, fy - R * 0.6, fy + R * 0.5, 0.5, 0.5], [hx, 0.2, fy - 0.2, fy + 0.2, 0.2, 0.2]], 4)
		_side_strip(b, body, -hx + 4.0, hx - 2.2, fy - 0.3, fy - 0.05, R)
		_side_glass(b, -1.5, 2.2, fy + 0.35, fy + 0.8, R - 0.02, 0.9)
		b.quad(GLASS, Vector3(hx - 2.3, fy + 0.25, -0.7), Vector3(hx - 2.3, fy + 0.25, 0.7), Vector3(hx - 3.2, fy + 0.95, 0.75), Vector3(hx - 3.2, fy + 0.95, -0.75))
		for s in [-1.0, 1.0]:
			_wing(b, WHITE, Vector3(1.8, fy + R + 0.1, s * 0.3), Vector3(1.3, fy + R + 0.25, s * 8.5), 2.1, 1.3, 0.22)
			_wing(b, WHITE, Vector3(-hx + 2.0, fy + 0.4, s * 0.2), Vector3(-hx + 1.2, fy + 0.45, s * 3.0), 1.5, 0.9, 0.12)
			b.tube(DARK, Vector3(1.0, 0.5, s * 1.5), Vector3(1.0, fy - 0.5, s * 0.7), 0.07)
			_wheel(b, 1.0, s * 1.5 + s * 0.1, 0.35, 0.18)
		b.quad(body, Vector3(-hx + 3.0, fy + 0.6, 0.06), Vector3(-hx + 0.6, fy + 2.9, 0.04), Vector3(-hx - 0.3, fy + 2.9, 0.04), Vector3(-hx + 0.2, fy + 0.5, 0.06))
		b.quad(body, Vector3(-hx + 3.0, fy + 0.6, -0.06), Vector3(-hx + 0.2, fy + 0.5, -0.06), Vector3(-hx - 0.3, fy + 2.9, -0.04), Vector3(-hx + 0.6, fy + 2.9, -0.04))
		b.tube(SILVER, Vector3(hx, fy, 0), Vector3(hx + 0.35, fy, 0), 0.22, 0.05)
		b.box(DARK, DARK, hx + 0.12, hx + 0.18, fy - 1.3, fy + 1.3, -0.09, 0.09)
		b.tube(DARK, Vector3(hx - 1.5, 0.4, 0), Vector3(hx - 1.5, fy - 0.7, 0), 0.06)
		_wheel(b, hx - 1.5, 0.12, 0.3, 0.14)
