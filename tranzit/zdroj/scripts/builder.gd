class_name MeshBuilder
extends RefCounted
## Collects triangles per material and produces an ArrayMesh.

var tools := {}   # material name -> SurfaceTool

func _st(mat: String) -> SurfaceTool:
	if not tools.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[mat] = st
	return tools[mat]

## Quad with corners in counter-clockwise order as seen from the front.
func quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua := Vector2(0, 0), ub := Vector2(1, 0), uc := Vector2(1, 1), ud := Vector2(0, 1), col := Color.WHITE) -> void:
	var st := _st(mat)
	var n := (b - a).cross(c - a).normalized()
	if n.length_squared() < 0.5:
		n = (c - a).cross(d - a).normalized()
	for v in [[a, ua], [c, uc], [b, ub], [a, ua], [d, ud], [c, uc]]:
		st.set_normal(n); st.set_uv(v[1]); st.set_color(col); st.add_vertex(v[0])

func tri(mat: String, a: Vector3, b: Vector3, c: Vector3, ua := Vector2.ZERO, ub := Vector2(1, 0), uc := Vector2(0, 1), col := Color.WHITE) -> void:
	var st := _st(mat)
	var n := (b - a).cross(c - a).normalized()
	for v in [[a, ua], [c, uc], [b, ub]]:
		st.set_normal(n); st.set_uv(v[1]); st.set_color(col); st.add_vertex(v[0])

## Axis aligned box. Side UVs are in facade cells (cell_w x cell_h metres) measured from base_y.
func box(mat_side: String, mat_top: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, cell_w := 3.0, cell_h := 3.0, base_y := 0.0, bottom := false) -> void:
	var v0 := (y0 - base_y) / cell_h
	var v1 := (y1 - base_y) / cell_h
	var wx := (x1 - x0) / cell_w
	var wz := (z1 - z0) / cell_w
	# +z face (south)
	quad(mat_side, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector2(0, -v0), Vector2(wx, -v0), Vector2(wx, -v1), Vector2(0, -v1))
	# -z face
	quad(mat_side, Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector2(0, -v0), Vector2(wx, -v0), Vector2(wx, -v1), Vector2(0, -v1))
	# +x face
	quad(mat_side, Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector2(0, -v0), Vector2(wz, -v0), Vector2(wz, -v1), Vector2(0, -v1))
	# -x face
	quad(mat_side, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector2(0, -v0), Vector2(wz, -v0), Vector2(wz, -v1), Vector2(0, -v1))
	if mat_top != "":
		quad(mat_top, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector2(x0, z1) * 0.25, Vector2(x1, z1) * 0.25, Vector2(x1, z0) * 0.25, Vector2(x0, z0) * 0.25)
	if bottom:
		quad(mat_top, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1))

## Gable roof along x over [x0,x1]x[z0,z1] starting at y0 with ridge height h.
func gable_x(mat_roof: String, mat_end: String, x0: float, x1: float, y0: float, z0: float, z1: float, h: float, over := 0.4) -> void:
	var zm := (z0 + z1) * 0.5
	var a0 := x0 - over; var a1 := x1 + over
	var zl := z0 - over; var zr := z1 + over
	var yl := y0 - over * h / ((z1 - z0) * 0.5)
	var L := Vector2(0, 0).distance_to(Vector2((z1 - z0) * 0.5 + over, h + (y0 - yl)))
	quad(mat_roof, Vector3(a0, yl, zr), Vector3(a1, yl, zr), Vector3(a1, y0 + h, zm), Vector3(a0, y0 + h, zm), Vector2(0, L / 3), Vector2((a1 - a0) / 3, L / 3), Vector2((a1 - a0) / 3, 0), Vector2(0, 0))
	quad(mat_roof, Vector3(a1, yl, zl), Vector3(a0, yl, zl), Vector3(a0, y0 + h, zm), Vector3(a1, y0 + h, zm), Vector2(0, L / 3), Vector2((a1 - a0) / 3, L / 3), Vector2((a1 - a0) / 3, 0), Vector2(0, 0))
	tri(mat_end, Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y0 + h, zm), Vector2(0, 0), Vector2(1, 0), Vector2(0.5, -h / 3))
	tri(mat_end, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y0 + h, zm), Vector2(0, 0), Vector2(1, 0), Vector2(0.5, -h / 3))

func cylinder(mat: String, c: Vector3, r: float, h: float, seg := 10, axis := 1) -> void:
	for i in seg:
		var a0 := TAU * i / seg; var a1 := TAU * (i + 1) / seg
		var p0 := Vector3(cos(a0) * r, 0, sin(a0) * r); var p1 := Vector3(cos(a1) * r, 0, sin(a1) * r)
		var up := Vector3(0, h, 0)
		if axis == 2:  # along z
			p0 = Vector3(p0.x, p0.z, 0); p1 = Vector3(p1.x, p1.z, 0); up = Vector3(0, 0, h)
		elif axis == 0:  # along x
			p0 = Vector3(0, p0.x, p0.z); p1 = Vector3(0, p1.x, p1.z); up = Vector3(h, 0, 0)
		quad(mat, c + p1, c + p0, c + p0 + up, c + p1 + up)
		tri(mat, c + up, c + p1 + up, c + p0 + up)
		tri(mat, c, c + p0, c + p1)

func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for mat in tools:
		var st: SurfaceTool = tools[mat]
		st.set_material(Mats.get_mat(mat))
		st.commit(mesh)
	return mesh
