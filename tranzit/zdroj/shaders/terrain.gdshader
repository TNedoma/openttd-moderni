shader_type spatial;
// Terrain: vertex colour x two noise textures (as before), plus everything that makes height readable:
// a gentle elevation tint, slope shading, contour lines and a tile grid while building.

uniform sampler2D tex_big : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float h_min = 0.0;
uniform float h_max = 40.0;
uniform float tint = 1.0;          // elevation tint strength
uniform float contours = 1.0;      // 0 = off
uniform float minor_step = 2.0;    // metres between thin contour lines
uniform float grid = 0.0;          // 1 = tile grid visible
uniform float tile = 10.0;
// photo textures (when photo = 1): COLOR.r is brightness; weights are packed in UV, UV2 and COLOR.g
uniform float photo = 0.0;
uniform int climate = 0;
uniform sampler2D t_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_dry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_snow : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_forest : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_wheat : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_plough : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_rape : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec4 wts;
varying float field;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// UV = sand, rock; UV2 = field type + 1, forest floor; COLOR.g = snow
	wts = vec4(UV.x, UV.y, UV2.y, COLOR.g);
	field = UV2.x;
}

// two scales mixed, so the repetition of a texture does not show
vec3 ground(sampler2D t, vec2 p, float s) {
	vec3 a = texture(t, p / s).rgb;
	vec3 b = texture(t, p / (s * 2.83) + vec2(0.37, 0.71)).rgb;
	return mix(a, b, 0.35);
}

vec3 tri(sampler2D t, vec3 p, vec3 n, float s) {
	vec3 b = pow(abs(n), vec3(4.0));
	b /= (b.x + b.y + b.z);
	return texture(t, p.zy * s).rgb * b.x + texture(t, p.xz * s).rgb * b.y + texture(t, p.xy * s).rgb * b.z;
}

// Anti-aliased line every step_ units; fades away when lines would be closer than a few pixels.
float line_at(float v, float step_, float width_px) {
	float f = abs(fract(v / step_ + 0.5) - 0.5) * step_;
	float fw = max(fwidth(v), 1e-4);
	float dense = 1.0 - smoothstep(0.12, 0.3, fw / step_);
	return (1.0 - smoothstep(0.0, fw * width_px, f)) * dense;
}

void fragment() {
	vec3 c;
	if (photo > 0.5) {
		vec2 p = wpos.xz;
		vec3 base = climate == 2 ? ground(t_snow, p, 22.0) : (climate == 1 ? ground(t_dry, p, 22.0) : ground(t_grass, p, 22.0));
		int f = int(round(field));
		if (f == 1) base = ground(t_wheat, p, 18.0);
		else if (f == 2) base = ground(t_grass, p, 14.0) * vec3(0.85, 1.05, 0.8);
		else if (f == 3) base = ground(t_plough, p, 18.0);
		else if (f == 4) base = ground(t_rape, p, 18.0);
		else if (f == 5) base = ground(t_grass, p, 16.0) * vec3(1.05, 1.08, 0.9);
		vec3 rock = tri(t_rock, wpos, wnrm, 1.0 / 16.0);
		base = mix(base, ground(t_forest, p, 14.0), wts.b);
		base = mix(base, ground(t_sand, p, 16.0), wts.r);
		base = mix(base, ground(t_snow, p, 22.0), wts.a);
		base = mix(base, rock, wts.g);
		// large-scale variation from the old noise texture breaks up uniform areas
		base *= mix(0.88, 1.08, tri(tex_big, wpos, wnrm, 0.011).r);
		c = base * COLOR.r;
	} else {
		c = COLOR.rgb * tri(tex_big, wpos, wnrm, 0.011) * (tri(tex_detail, wpos, wnrm, 0.15) * 1.15);
	}
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	// elevation tint: valleys a touch darker and greener, hill tops lighter and warmer
	float t = clamp((wpos.y - h_min) / max(h_max - h_min, 1.0), 0.0, 1.0);
	c *= mix(vec3(1.0), mix(vec3(0.80, 0.90, 0.80), vec3(1.16, 1.08, 0.94), t), (photo > 0.5 ? 0.3 : 0.55) * tint);
	// steeper ground darker, so slopes read even under flat light
	float slope = 1.0 - clamp(wnrm.y, 0.0, 1.0);
	c *= 1.0 - clamp(slope * 1.3, 0.0, 0.18) * tint;
	if (contours > 0.5 && wpos.y > -0.5) {
		float fade = 1.0;
		float minor = line_at(wpos.y, minor_step, 0.9);
		float major = line_at(wpos.y, minor_step * 5.0, 1.7);
		c = mix(c, vec3(0.30, 0.22, 0.12), (minor * 0.2 + major * 0.42) * fade);
	}
	if (grid > 0.5) {
		float fade_g = 1.0;
		float g = max(line_at(wpos.x, tile, 1.0), line_at(wpos.z, tile, 1.0));
		c = mix(c, vec3(0.08, 0.08, 0.08), g * 0.45 * fade_g);
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
}
