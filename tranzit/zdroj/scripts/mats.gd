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

static func get_mat(name: String) -> Material:
	if _cache.has(name):
		return _cache[name]
	var m: Material = _make(name)
	_cache[name] = m
	return m

static func _std(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = rough; m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _make(name: String) -> Material:
	match name:
		"terrain":
			var m := _std(Color.WHITE, 0.95)
			m.cull_mode = BaseMaterial3D.CULL_BACK
			m.vertex_color_use_as_albedo = true
			m.albedo_texture = _noise_tex(0.02)
			m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3(0.04, 0.04, 0.04)
			m.detail_enabled = true
			m.detail_albedo = _noise_tex(0.08)
			m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
			return m
		"asphalt":
			var m := _std(Color(0.23, 0.235, 0.25), 0.9)
			m.albedo_texture = _noise_tex(0.3, 128)
			m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3(0.15, 0.15, 0.15)
			return m
		"sidewalk":
			var m := _std(Color(0.72, 0.71, 0.68), 0.85)
			m.albedo_texture = _paving_tex()
			m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			return m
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
			var m := _std(Color.WHITE, 0.9)
			m.vertex_color_use_as_albedo = true
			return m
		"roof_flat":
			return _std(Color(0.42, 0.43, 0.45), 0.9)
		"roof_tile":
			var m := _std(Color(0.55, 0.22, 0.16), 0.8)
			m.albedo_texture = _stripe_tex()
			return m
		"roof_dark":
			var m := _std(Color(0.25, 0.26, 0.28), 0.75)
			m.albedo_texture = _stripe_tex()
			return m
		"glass_curtain":
			var m := _std(Color(0.55, 0.68, 0.8), 0.08, 0.35)
			m.albedo_texture = _curtain_tex()
			return m
		"bus_glass":
			return _std(Color(0.08, 0.11, 0.15), 0.05, 0.4)
		"tyre":
			return _std(Color(0.07, 0.07, 0.07), 0.9)
		"metal":
			return _std(Color(0.62, 0.64, 0.67), 0.4, 0.6)
		"stop_roof":
			return _std(Color(0.15, 0.4, 0.75), 0.5, 0.2)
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
		m.albedo_texture = _window_tex(parts[2])
		return m
	if name.begins_with("paint:"):
		var c := name.substr(6).split(",")
		return _std(Color(float(c[0]), float(c[1]), float(c[2])), 0.35, 0.25)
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
