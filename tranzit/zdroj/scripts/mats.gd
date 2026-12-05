class_name Mats
extends RefCounted
## Shared materials and procedural textures.

static var _cache := {}

static func _noise_tex(freq: float, size: int = 256, seamless := true) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.width = size; t.height = size; t.seamless = seamless
	var n := FastNoiseLite.new(); n.frequency = freq; n.fractal_octaves = 4
	t.noise = n
	return t

## Bright, low-contrast noise so vertex colours stay readable.
static func _ground_tex(freq: float, floor_v: float) -> NoiseTexture2D:
	var t := _noise_tex(freq, 512)
	var g := Gradient.new()
	g.set_color(0, Color(floor_v, floor_v, floor_v)); g.set_color(1, Color(1, 1, 1))
	t.color_ramp = g
	return t

## Height readability: elevation range for the tint and spacing of contour lines.
static func set_terrain_range(h0: float, h1: float) -> void:
	var m: ShaderMaterial = get_mat("terrain")
	m.set_shader_parameter("h_min", h0); m.set_shader_parameter("h_max", h1)
	var span := maxf(h1 - h0, 1.0)
	var step := 1.0
	for s in [2.0, 5.0, 10.0, 20.0, 50.0]:
		step = s
		if span / s <= 14.0: break
	m.set_shader_parameter("minor_step", step)

static func set_terrain_flag(param: String, v: float) -> void:
	(get_mat("terrain") as ShaderMaterial).set_shader_parameter(param, v)

## Photo textures from assets/tex (made for the game with an image generator). Off = the old look.
static var photo := true

static func tex(name: String) -> Texture2D:
	var path := "res://assets/tex/%s.png" % name
	if not ResourceLoader.exists(path): return null
	return load(path)

## Material with a photo texture repeated every `metres` in world space (top-down and on walls).
static func _photo(name: String, metres: float, tint := Color.WHITE, rough := 0.9) -> StandardMaterial3D:
	var m := _std(tint, rough)
	m.albedo_texture = tex(name)
	m.uv1_triplanar = true; m.uv1_world_triplanar = true
	var sc := 1.0 / metres
	m.uv1_scale = Vector3(sc, sc, sc)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

static func photo_ok() -> bool:
	return photo and tex("trava") != null

## Year whose style new buildings, streets and roofs get (photo textures by period, 1900–2050).
static var era := 2000
static var _mk_era := 2000
const ERA_NAMES := ["asphalt", "sidewalk", "roof_tile", "roof_dark", "roof_flat"]

static func get_mat(name: String) -> Material:
	var key := name
	if photo_ok() and (ERA_NAMES.has(name) or name.begins_with("facade:") or name.begins_with("glass_curtain")):
		key = "%s@%d" % [name, era_pick(name, era)]
	if _cache.has(key):
		return _cache[key]
	_mk_era = era
	var m: Material = _make(name)
	_cache[key] = m
	return m

## The period variant: returns the first year of the style used, so the cache keeps one material per style.
static func era_pick(name: String, y: int) -> int:
	var cuts: Array = [1930, 1990, 2040]
	if name == "sidewalk": cuts = [1950, 1995]
	elif name == "roof_tile": cuts = [1950]
	elif name == "roof_dark": cuts = [1930, 1990]
	elif name == "roof_flat": cuts = [1990, 2030, 2040]
	elif name.begins_with("glass_curtain"): cuts = [1990, 2035]
	elif name.begins_with("facade:"):
		var kind := name.split(":")[2]
		cuts = {"old": [1950], "normal": [1920, 1945, 1960, 1990, 2015, 2035], "wide": [1960, 1990, 2015], "office": [1960, 1990, 2035], "shop": [1960]}.get(kind, [1960])
	var r := 0
	for c in cuts:
		if y >= int(c): r = int(c)
	return r

## Photo texture name for a material in the period of _mk_era.
static func _era_tex(name: String, variant := 0) -> String:
	var y := _mk_era
	match name:
		"asphalt": return "u1900_kostky" if y < 1930 else ("u1950_asfalt_stary" if y < 1990 else ("asfalt" if y < 2040 else "u2040_povrch"))
		"sidewalk": return "u1900_mozaika" if y < 1950 else ("dlazba" if y < 1995 else "u2000_zamkova")
		"roof_tile": return "r1900_tasky_stare" if y < 1950 else "strecha_tasky"
		"roof_dark": return "r1900_bridlice" if y < 1930 else ("r1950_eternit" if y < 1990 else "strecha_plech")
		"roof_flat": return "r1970_lepenka" if y < 1990 else ("strecha_plocha" if y < 2030 else ("r2020_zelena" if y < 2040 else "r2040_solar"))
		"old": return "f1900_tovarna" if y < 1950 else "fasada_cihla"
		"normal":
			if y < 1920: return "f1900_secese" if variant % 3 == 0 else "f1900_cinzak"
			if y < 1945: return "f1930_funkcionalismus"
			if y < 1960: return "f1950_sorela"
			if y < 1990: return "f1970_panel"
			if y < 2015: return "f1990_zatepleni"
			if y < 2035: return "f2020_bytovy"
			return "f2040_budoucnost"
		"wide": return "f1950_sorela" if y < 1960 else ("f1970_panel" if y < 1990 else ("f1990_zatepleni" if y < 2015 else "f2020_bytovy"))
		"office", "glass": return "f1930_funkcionalismus" if y < 1960 else ("f1970_obchodni_dum" if y < 1990 else ("f2000_kancelar" if y < 2035 else "f2040_solar"))
		"shop": return "f1930_obchod" if y < 1960 else "fasada_obchod"
	return ""

static func _std(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = rough; m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _make(name: String) -> Material:
	match name:
		"terrain":
			var sm := ShaderMaterial.new()
			sm.shader = load("res://shaders/terrain.gdshader")
			sm.set_shader_parameter("tex_big", _ground_tex(0.012, 0.86))
			sm.set_shader_parameter("tex_detail", _ground_tex(0.15, 0.8))
			sm.set_shader_parameter("tile", World.TS)
			if photo_ok():
				sm.set_shader_parameter("photo", 1.0)
				sm.set_shader_parameter("climate", World.climate)
				for e in [["t_grass", "trava"], ["t_dry", "trava_sucha"], ["t_snow", "snih"], ["t_sand", "pisek"], ["t_rock", "skala"], ["t_forest", "les_pud"], ["t_wheat", "pole_obili"], ["t_plough", "pole_orane"], ["t_rape", "pole_repka"]]:
					sm.set_shader_parameter(e[0], tex(e[1]))
			return sm
		"asphalt":
			if photo_ok(): return _photo(_era_tex("asphalt"), 4.0 if _mk_era < 1930 else 8.0, Color(0.95, 0.95, 0.95), 0.88)
			var m := _std(Color(0.3, 0.305, 0.32), 0.88)
			m.albedo_texture = _noise_tex(0.3, 128)
			m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3(0.15, 0.15, 0.15)
			return m
		"sidewalk":
			if photo_ok(): return _photo(_era_tex("sidewalk"), 2.4 if _mk_era >= 1950 and _mk_era < 1995 else 4.0, Color.WHITE, 0.85)
			var m := _std(Color(0.72, 0.71, 0.68), 0.85)
			m.albedo_texture = _paving_tex()
			m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			return m
		"gravel":
			if photo_ok(): return _photo("sterk", 2.5, Color(0.9, 0.88, 0.82), 0.95)
			var gm := _std(Color(0.52, 0.5, 0.45), 0.95)
			gm.albedo_texture = _noise_tex(0.5, 128)
			gm.uv1_triplanar = true; gm.uv1_world_triplanar = true; gm.uv1_scale = Vector3(0.4, 0.4, 0.4)
			return gm
		"ballast":
			if photo_ok(): return _photo("sterk", 2.0, Color.WHITE, 0.95)
			var bm := _std(Color(0.5, 0.47, 0.44), 0.95)
			bm.albedo_texture = _noise_tex(0.6, 128)
			bm.uv1_triplanar = true; bm.uv1_world_triplanar = true; bm.uv1_scale = Vector3(0.6, 0.6, 0.6)
			return bm
		"sleeper":
			return _std(Color(0.3, 0.24, 0.19), 0.9)
		"rail":
			return _std(Color(0.55, 0.56, 0.6), 0.3, 0.9)
		"lamp_pole":
			return _std(Color(0.25, 0.27, 0.3), 0.5, 0.6)
		"marking":
			return _std(Color(0.93, 0.93, 0.9), 0.6)
		"curb":
			return _std(Color(0.6, 0.6, 0.6), 0.8)
		"water":
			var sh := Shader.new()
			sh.code = WATER_SHADER
			var m := ShaderMaterial.new(); m.shader = sh
			m.set_shader_parameter("normal_tex", _noise_tex(0.05, 256))
			return m
		"trunk":
			return _std(Color(0.33, 0.25, 0.18), 0.95)
		"leaf":
			var lsh := Shader.new()
			lsh.code = LEAF_SHADER
			var lm := ShaderMaterial.new(); lm.shader = lsh
			return lm
		"rock":
			var rk := _std(Color(0.5, 0.49, 0.47), 0.95)
			rk.vertex_color_use_as_albedo = true
			return rk
		"birch":
			return _std(Color(0.85, 0.85, 0.8), 0.9)
		"roof_flat":
			if photo_ok(): return _photo(_era_tex("roof_flat"), 6.0, Color.WHITE, 0.9)
			return _std(Color(0.42, 0.43, 0.45), 0.9)
		"roof_tile":
			if photo_ok(): return _photo(_era_tex("roof_tile"), 4.0, Color.WHITE, 0.8)
			var m := _std(Color(0.55, 0.22, 0.16), 0.8)
			m.albedo_texture = _stripe_tex()
			return m
		"roof_dark":
			if photo_ok(): return _photo(_era_tex("roof_dark"), 4.0, Color.WHITE, 0.6)
			var m := _std(Color(0.25, 0.26, 0.28), 0.75)
			m.albedo_texture = _stripe_tex()
			return m
		"glass_curtain":
			if photo_ok():
				var gp := _std(Color.WHITE, 0.15, 0.3)
				gp.albedo_texture = tex(_era_tex("glass")); gp.uv1_scale = Vector3(0.25, 0.25, 0.25)
				return gp
			var m := _std(Color(0.55, 0.68, 0.8), 0.08, 0.35)
			m.albedo_texture = _curtain_tex()
			return m
		"bus_glass":
			return _std(Color(0.05, 0.08, 0.11), 0.03, 0.75)
		"tyre":
			return _std(Color(0.07, 0.07, 0.07), 0.9)
		"metal":
			return _std(Color(0.62, 0.64, 0.67), 0.4, 0.6)
		"stop_roof":
			return _std(Color(0.15, 0.4, 0.75), 0.5, 0.2)
		"canal_water":
			var cw := _std(Color(0.16, 0.36, 0.5), 0.15, 0.1)
			cw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			cw.albedo_color.a = 0.85
			return cw
		"gate_arm":
			var ga := _std(Color(0.9, 0.12, 0.1), 0.6)
			return ga
		"dirt":
			if photo_ok(): return _photo("prasna_cesta", 8.0, Color.WHITE, 0.95)
			var dm := _std(Color(0.55, 0.45, 0.32), 0.95)
			dm.albedo_texture = _noise_tex(0.4, 128)
			dm.uv1_triplanar = true; dm.uv1_world_triplanar = true; dm.uv1_scale = Vector3(0.2, 0.2, 0.2)
			return dm
		"asphalt_dark":
			if photo_ok(): return _photo("asfalt_novy", 8.0, Color.WHITE, 0.85)
			var ad := _std(Color(0.2, 0.205, 0.22), 0.85)
			ad.albedo_texture = _noise_tex(0.3, 128)
			ad.uv1_triplanar = true; ad.uv1_world_triplanar = true; ad.uv1_scale = Vector3(0.15, 0.15, 0.15)
			return ad
		"catenary":
			return _std(Color(0.3, 0.3, 0.32), 0.5, 0.6)
		"portal":
			return _std(Color(0.6, 0.58, 0.54), 0.9)
		"tunnel_dark":
			return _std(Color(0.03, 0.03, 0.035), 1.0)
		"bridge_wood":
			return _std(Color(0.47, 0.33, 0.2), 0.9)
		"bridge_concrete":
			return _std(Color(0.68, 0.67, 0.64), 0.85)
		"bridge_side":
			return _std(Color(0.55, 0.55, 0.53), 0.85)
		"bridge_steel":
			return _std(Color(0.25, 0.42, 0.55), 0.5, 0.5)
		"bridge_rail":
			return _std(Color(0.8, 0.8, 0.82), 0.5, 0.4)
		"rail_steel":
			return _std(Color(0.7, 0.72, 0.75), 0.35, 0.8)
		"wood":
			return _std(Color(0.55, 0.4, 0.25), 0.9)
		"flag":
			return _std(Color(0.9, 0.15, 0.12), 0.7)
		"mast_red":
			return _std(Color(0.85, 0.15, 0.1), 0.6, 0.2)
		"mast_white":
			return _std(Color(0.93, 0.93, 0.93), 0.6, 0.2)
		"concrete":
			if photo_ok(): return _photo("beton", 20.0, Color.WHITE, 0.9)
			return _std(Color(0.62, 0.62, 0.6), 0.9)
		"glass_lamp":
			var gl := _std(Color(1.0, 0.9, 0.5), 0.3)
			gl.emission_enabled = true; gl.emission = Color(1.0, 0.85, 0.4); gl.emission_energy_multiplier = 2.0
			return gl
		"signal_pole":
			return _std(Color(0.18, 0.19, 0.2), 0.6, 0.3)
		"signal_plate":
			return _std(Color(0.95, 0.95, 0.92), 0.6)
		"lamp_red", "lamp_green":
			var lmat := _std(Color(1, 0.12, 0.08) if name == "lamp_red" else Color(0.15, 1, 0.3), 0.4)
			lmat.emission_enabled = true; lmat.emission = lmat.albedo_color; lmat.emission_energy_multiplier = 3.0
			return lmat
		"ghost_prev":
			var gp := StandardMaterial3D.new()
			gp.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gp.vertex_color_use_as_albedo = true
			gp.cull_mode = BaseMaterial3D.CULL_DISABLED
			gp.roughness = 0.7
			gp.emission_enabled = true; gp.emission = Color(0.12, 0.12, 0.12)
			return gp
		"ghost_ok":
			var m := _std(Color(0.2, 0.8, 0.3, 0.45), 0.5)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			return m
		"ghost_bad":
			var m := _std(Color(0.9, 0.2, 0.15, 0.45), 0.5)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			return m
	if name.begins_with("light_"):
		var lc: Color = {"light_white": Color(1, 0.97, 0.85), "light_red": Color(1, 0.1, 0.08), "light_amber": Color(1, 0.6, 0.1), "light_cyan": Color(0.2, 0.9, 1.0)}.get(name, Color.WHITE)
		var lm := _std(lc, 0.3)
		lm.emission_enabled = true; lm.emission = lc; lm.emission_energy_multiplier = 1.6
		return lm
	if name.begins_with("glass_curtain") and photo_ok():
		var gm := _std(Color.WHITE, 0.15, 0.3)
		gm.albedo_texture = tex(_era_tex("glass"))
		gm.uv1_scale = Vector3(0.25, 0.25, 0.25)
		return gm
	if name.begins_with("photo:"):
		# photo:<texture>:<metres per repeat>
		var pp := name.split(":")
		if photo_ok() and tex(pp[1]) != null: return _photo(pp[1], float(pp[2]))
		return _std(Color(0.5, 0.48, 0.45), 0.9)
	if name.begins_with("glass_curtain:"):
		var c := name.substr(14).split(",")
		var m := _std(Color(float(c[0]), float(c[1]), float(c[2])), 0.08, 0.35)
		m.albedo_texture = _curtain_tex()
		return m
	if name.begins_with("facade:"):
		# facade:<r>,<g>,<b>:<kind>
		var parts := name.split(":")
		var c := parts[1].split(",")
		var m := _std(Color(float(c[0]), float(c[1]), float(c[2])), 0.8)
		var ph: String = _era_tex(parts[2], int(c[0].to_float() * 100.0))
		if photo_ok() and ph != "" and tex(ph) != null:
			# two by two windows in one image: one window per 3 m facade cell
			m.albedo_texture = tex(ph)
			m.albedo_color = Color(float(c[0]), float(c[1]), float(c[2])).lerp(Color.WHITE, 0.7)
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			return m
		m.albedo_texture = _window_tex(parts[2])
		return m
	if name.begins_with("paint:"):
		var c := name.substr(6).split(",")
		var pm := _std(Color(float(c[0]), float(c[1]), float(c[2])), 0.32, 0.3)
		pm.clearcoat_enabled = true; pm.clearcoat = 0.6; pm.clearcoat_roughness = 0.15
		return pm
	if name.begins_with("plain:"):
		var c := name.substr(6).split(",")
		return _std(Color(float(c[0]), float(c[1]), float(c[2])), 0.8)
	return _std(Color.MAGENTA)

## One facade cell = 3 m wide x 3 m high (one floor). White wall (tinted by albedo), dark window.
static func _window_tex(kind: String) -> ImageTexture:
	var key := "win_" + kind
	if _cache.has(key):
		return _cache[key]
	var S := 64
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	img.fill(Color(1, 1, 1))
	var wx0 := 14; var wx1 := 50; var wy0 := 14; var wy1 := 48
	if kind == "wide":
		wx0 = 4; wx1 = 60; wy0 = 12; wy1 = 50
	elif kind == "shop":
		wx0 = 3; wx1 = 61; wy0 = 8; wy1 = 58
	elif kind == "old":
		wx0 = 20; wx1 = 44; wy0 = 10; wy1 = 50
	for y in S:
		for x in S:
			var shade := 1.0 - 0.06 * float((x * 7 + y * 13) % 5) / 5.0
			img.set_pixel(x, y, Color(shade, shade, shade))
	for y in range(wy0 - 2, wy1 + 2):
		for x in range(wx0 - 2, wx1 + 2):
			img.set_pixel(x, y, Color(0.32, 0.33, 0.35))
	for y in range(wy0, wy1):
		for x in range(wx0, wx1):
			var t := float(y - wy0) / float(wy1 - wy0)
			var refl := 0.10 + 0.10 * (1.0 - t) + (0.08 if (x - wx0) < (wx1 - wx0) / 3 else 0.0)
			img.set_pixel(x, y, Color(refl * 0.8, refl * 0.95, refl * 1.3))
	if kind != "shop" and kind != "wide":
		for y in range(wy0, wy1):
			img.set_pixel((wx0 + wx1) / 2, y, Color(0.32, 0.33, 0.35))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t

static func _curtain_tex() -> ImageTexture:
	var S := 64
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	for y in S:
		for x in S:
			var v := 0.55 + 0.25 * float(y) / S
			var c := Color(v * 0.75, v * 0.85, v)
			if x < 3 or y < 4:
				c = Color(0.82, 0.84, 0.86)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _stripe_tex() -> ImageTexture:
	var S := 32
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	for y in S:
		for x in S:
			var v := 0.85 if (y % 8) < 6 else 0.6
			v *= 0.95 + 0.05 * float((x / 4 + y / 8) % 3)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _paving_tex() -> ImageTexture:
	var S := 64
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	for y in S:
		for x in S:
			var v := 0.95 - 0.04 * float((x / 16 + y / 16) % 2)
			if x % 32 == 0 or y % 32 == 0:
				v = 0.7
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

const LEAF_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.3 + wpos.x * 0.21 + wpos.z * 0.17) * 0.035 + sin(TIME * 2.9 + wpos.x * 0.7) * 0.012;
	VERTEX.x += sway * VERTEX.y;
	VERTEX.z += sway * 0.6 * VERTEX.y;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	BACKLIGHT = vec3(0.12, 0.2, 0.05);
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_always;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
void fragment() {
	vec2 uv = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz * 0.02;
	vec3 n1 = texture(normal_tex, uv + vec2(TIME * 0.01, 0.0)).xyz;
	vec3 n2 = texture(normal_tex, uv * 1.7 - vec2(0.0, TIME * 0.013)).xyz;
	NORMAL_MAP = mix(n1, n2, 0.5);
	NORMAL_MAP_DEPTH = 0.6;
	ALBEDO = vec3(0.05, 0.22, 0.3);
	ROUGHNESS = 0.06;
	METALLIC = 0.1;
	SPECULAR = 0.6;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALPHA = clamp(0.78 + fres * 0.2, 0.0, 1.0);
}
"""
