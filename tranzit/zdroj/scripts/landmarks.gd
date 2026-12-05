class_name Landmarks
extends RefCounted
## Meshes of big buildings that cover several tiles (10 m each): church, town hall, school, bank,
## department store, hospital, stadium, skyscraper, exhibition hall. Facades follow the building year.

static func mesh(b: Dictionary) -> ArrayMesh:
	var mb := MeshBuilder.new()
	var W: float = int(b.w) * World.TS; var D: float = int(b.h) * World.TS
	var hx := W * 0.5 - 1.2; var hz := D * 0.5 - 1.2
	var v: int = b.variant
	var col: String = Meshes.PLASTER[v % Meshes.PLASTER.size()]
	mb.box("sidewalk", "sidewalk", -W * 0.5 + 0.2, W * 0.5 - 0.2, -1.0, 0.15, -D * 0.5 + 0.2, D * 0.5 - 0.2)
	var long_x := W >= D
	match b.kind:
		"church":
			var nx := hx - 1.5; var nz := hz - 1.5
			mb.box("facade:0.9,0.87,0.78:old", "", -nx, nx, 0.15, 11.0, -nz, nz, 3.0, 5.5, 0.15)
			if long_x: mb.gable_x("roof_tile", "plain:0.9,0.87,0.78", -nx, nx, 11.0, -nz, nz, 6.0)
			else: mb.gable_x("roof_tile", "plain:0.9,0.87,0.78", -nx, nx, 11.0, -nz, nz, 6.0)
			var tx := (-nx + 3.0) if long_x else 0.0; var tz := 0.0 if long_x else (-nz + 3.0)
			mb.box("facade:0.9,0.87,0.78:old", "", tx - 3.0, tx + 3.0, 0.15, 24.0, tz - 3.0, tz + 3.0, 3.0, 6.0, 0.15)
			for k in 5:
				var r := 3.2 - k * 0.65
				mb.box("roof_dark", "roof_dark", tx - r, tx + r, 24.0 + k * 2.2, 26.2 + k * 2.2, tz - r, tz + r)
			mb.box("plain:0.85,0.7,0.2", "plain:0.85,0.7,0.2", tx - 0.1, tx + 0.1, 35.0, 38.0, tz - 0.1, tz + 0.1)
			mb.box("plain:0.85,0.7,0.2", "plain:0.85,0.7,0.2", tx - 0.7, tx + 0.7, 36.6, 36.8, tz - 0.1, tz + 0.1)
		"townhall":
			mb.box("facade:%s:normal" % col, "roof_tile", -hx, hx, 0.15, 12.2, -hz, hz, 3.0, 4.0, 0.15)
			mb.box("facade:%s:normal" % col, "", -2.6, 2.6, 12.2, 22.0, -2.6, 2.6, 3.0, 4.9, 12.2)
			mb.box("plain:0.95,0.95,0.9", "plain:0.95,0.95,0.9", -1.2, 1.2, 17.5, 19.9, 2.6, 2.7)
			for k in 4:
				var r2 := 2.9 - k * 0.7
				mb.box("roof_dark", "roof_dark", -r2, r2, 22.0 + k * 1.8, 23.8 + k * 1.8, -r2, r2)
			mb.box("flag", "flag", -0.1, 1.6, 30.0, 31.0, -0.05, 0.05)
		"school":
			mb.box("facade:%s:normal" % col, "roof_tile", -hx, hx, 0.15, 12.2, -hz + 4.0, hz - 6.0, 3.0, 4.0, 0.15)
			mb.box("facade:%s:normal" % col, "roof_flat", -hx, -hx + 8.0, 0.15, 8.2, hz - 6.0, hz, 3.0, 4.0, 0.15)
			mb.box("plain:0.35,0.6,0.3", "plain:0.35,0.6,0.3", -hx + 9.0, hx, 0.15, 0.25, hz - 5.0, hz)
		"bank":
			mb.box("facade:0.82,0.8,0.74:normal", "roof_flat", -hx, hx, 0.15, 16.2, -hz, hz, 3.0, 4.0, 0.15)
			var n := 6
			for k in n:
				var px := lerpf(-hx + 1.0, hx - 1.0, float(k) / (n - 1)) if not long_x else lerpf(-hx + 1.0, hx - 1.0, float(k) / (n - 1))
				mb.box("plain:0.9,0.88,0.82", "plain:0.9,0.88,0.82", px - 0.5, px + 0.5, 0.15, 12.0, hz, hz + 1.0)
			mb.box("plain:0.9,0.88,0.82", "plain:0.9,0.88,0.82", -hx, hx, 12.0, 14.0, hz, hz + 1.3)
		"store":
			mb.box("facade:%s:shop" % col, "", -hx, hx, 0.15, 4.2, -hz, hz, 4.6, 4.0, 0.15)
			mb.box("glass_curtain", "roof_flat", -hx, hx, 4.2, 20.0, -hz, hz, 1.6, 3.6, 4.2)
			mb.box("plain:0.9,0.2,0.15", "plain:0.9,0.2,0.15", -hx - 0.2, hx + 0.2, 20.0, 21.2, -hz - 0.2, hz + 0.2)
			mb.box("plain:0.6,0.6,0.62", "roof_flat", -4.0, 4.0, 21.2, 24.0, -3.0, 3.0)
		"hospital":
			var wz := hz * 0.45
			mb.box("facade:0.94,0.94,0.92:wide", "roof_flat", -hx, hx, 0.15, 22.0, -wz, wz, 3.0, 3.6, 0.15)
			for sx in [-1.0, 1.0]:
				mb.box("facade:0.94,0.94,0.92:wide", "roof_flat", sx * hx - (0.0 if sx < 0 else 9.0), sx * hx + (9.0 if sx < 0 else 0.0), 0.15, 15.0, -hz, hz, 3.0, 3.6, 0.15)
			# red cross and a rooftop helipad
			mb.box("flag", "flag", -0.6, 0.6, 16.0, 20.0, wz, wz + 0.1); mb.box("flag", "flag", -2.0, 2.0, 17.4, 18.6, wz, wz + 0.1)
			mb.box("concrete", "concrete", -5.0, 5.0, 22.0, 22.5, -5.0, 5.0)
			mb.box("marking", "marking", -2.0, -1.4, 22.5, 22.56, -2.2, 2.2); mb.box("marking", "marking", 1.4, 2.0, 22.5, 22.56, -2.2, 2.2); mb.box("marking", "marking", -1.4, 1.4, 22.5, 22.56, -0.3, 0.3)
		"stadium":
			mb.box("plain:0.25,0.55,0.22", "plain:0.25,0.55,0.22", -hx + 12.0, hx - 12.0, 0.15, 0.3, -hz + 12.0, hz - 12.0)
			mb.box("marking", "marking", -0.15, 0.15, 0.3, 0.33, -hz + 12.0, hz - 12.0)
			for k in 5:
				var o := k * 2.2; var y0 := 0.15 + k * 2.4
				mb.box("concrete", "plain:0.3,0.4,0.7", -hx + o, -hx + o + 2.2, 0.15, y0 + 2.4, -hz + o, hz - o)
				mb.box("concrete", "plain:0.3,0.4,0.7", hx - o - 2.2, hx - o, 0.15, y0 + 2.4, -hz + o, hz - o)
				mb.box("concrete", "plain:0.3,0.4,0.7", -hx + o, hx - o, 0.15, y0 + 2.4, -hz + o, -hz + o + 2.2)
				mb.box("concrete", "plain:0.3,0.4,0.7", -hx + o, hx - o, 0.15, y0 + 2.4, hz - o - 2.2, hz - o)
			for cx in [-hx, hx]:
				for cz in [-hz, hz]:
					mb.box("metal", "metal", cx - 0.4, cx + 0.4, 0.15, 30.0, cz - 0.4, cz + 0.4)
					mb.box("light_white", "light_white", cx - 2.0, cx + 2.0, 30.0, 32.0, cz - 0.5, cz + 0.5)
		"tower":
			var top := 6.0 + int(b.floors) * 3.6
			mb.box("facade:0.3,0.32,0.36:shop", "roof_flat", -hx, hx, 0.15, 6.0, -hz, hz, 4.6, 5.8, 0.15)
			var gl: String = ["glass_curtain", "glass_curtain:0.45,0.55,0.5", "glass_curtain:0.6,0.6,0.62", "glass_curtain:0.35,0.45,0.6"][v % 4]
			var s1 := 0.65 if v % 3 == 0 else 1.0
			mb.box(gl, "roof_flat", -hx + 1.5, hx - 1.5, 6.0, 6.0 + (top - 6.0) * s1, -hz + 1.5, hz - 1.5, 1.6, 3.6, 6.0)
			if s1 < 1.0:
				mb.box(gl, "roof_flat", -hx + 5.0, hx - 5.0, 6.0 + (top - 6.0) * s1, top, -hz + 5.0, hz - 5.0, 1.6, 3.6, 6.0)
			mb.box("metal", "metal", -0.25, 0.25, top, top + 14.0, -0.25, 0.25)
			mb.box("light_red", "light_red", -0.4, 0.4, top + 14.0, top + 14.8, -0.4, 0.4)
		"hall":
			mb.box("facade:0.8,0.82,0.85:wide", "roof_dark", -hx, hx, 0.15, 12.0, -hz, hz, 3.0, 6.0, 0.15)
			mb.box("glass_curtain", "roof_flat", -hx * 0.4, hx * 0.4, 0.15, 15.0, hz, hz + 4.0, 1.6, 3.6, 0.15)
			for k in 5:
				var px2 := lerpf(-hx + 3.0, hx - 3.0, k / 4.0)
				mb.box("metal", "metal", px2 - 0.2, px2 + 0.2, 12.0, 14.5, -hz, hz)
	return mb.commit()
