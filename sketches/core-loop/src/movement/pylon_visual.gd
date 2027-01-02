class_name PylonVisual
extends Node3D

const Palette := preload("res://src/core/palette.gd")

var plate_rim: MeshInstance3D


func build(accent: Color, height: float) -> void:
	name = "Pylon"
	var mast_mat := Palette.solid(Color(0.58, 0.52, 0.44))
	mast_mat.roughness = 0.46
	mast_mat.metallic = 0.44
	var post := MeshInstance3D.new()
	post.name = "CoiledMast"
	post.mesh = coiled_mast_mesh(height)
	post.material_override = mast_mat
	post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(post)

	var coil_mat := Palette.solid(Palette.CHARCOAL)
	coil_mat.roughness = 0.36
	coil_mat.metallic = 0.32
	var coils := MeshInstance3D.new()
	coils.name = "InsulatorCoils"
	coils.mesh = insulator_coils_mesh(height)
	coils.material_override = coil_mat
	coils.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(coils)

	var plate := MeshInstance3D.new()
	plate.name = "AnchorPlate"
	plate.mesh = pylon_plate_mesh()
	plate.material_override = coil_mat
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plate)

	plate_rim = MeshInstance3D.new()
	plate_rim.name = "AnchorRim"
	plate_rim.mesh = pylon_rim_mesh()
	plate_rim.material_override = Palette.solid(accent, 1.2)
	plate_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plate_rim)
	visible = false


func set_accent(accent: Color) -> void:
	if plate_rim != null:
		plate_rim.material_override = Palette.solid(accent, 1.2)


func sync_mount(mounted: bool, mount_normal: Vector3, mount_face: Vector3) -> void:
	visible = mounted
	if mounted:
		global_transform = Transform3D(align_up(mount_normal), mount_face)


static func align_up(normal: Vector3) -> Basis:
	var up := normal.normalized()
	var right := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	right = (right - up * right.dot(up)).normalized()
	return Basis(right, up, right.cross(up))


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	for v: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)


static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_add_tri(st, a, b, c)
	_add_tri(st, a, c, d)


static func _add_oct_band(st: SurfaceTool, y0: float, y1: float, r0: float, r1: float, segs: int = 8) -> void:
	for i: int in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p10 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		var p01 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		_add_quad(st, p00, p10, p11, p01)


static func _add_oct_cap(st: SurfaceTool, y: float, r: float, segs: int = 8) -> void:
	var center := Vector3(0.0, y, 0.0)
	for i: int in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cos(a0) * r, y, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, y, sin(a1) * r)
		_add_tri(st, center, p0, p1)


static func coiled_mast_mesh(height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_oct_band(st, 0.04, height - 0.06, 0.25, 0.15, 8)
	_add_oct_band(st, height - 0.06, height, 0.15, 0.21, 8)
	_add_oct_cap(st, height, 0.21, 8)
	for k: int in 3:
		var a := TAU * float(k) / 3.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var tan_v := Vector3(-dir.z, 0.0, dir.x) * 0.032
		var b0 := dir * 0.23
		var b1 := dir * 0.30
		var t0 := dir * 0.14
		var t1 := dir * 0.20
		var y_lo := 0.08
		var y_hi := height - 0.10
		_add_quad(st, b1 - tan_v + Vector3.UP * y_lo, b1 + tan_v + Vector3.UP * y_lo, t1 + tan_v + Vector3.UP * y_hi, t1 - tan_v + Vector3.UP * y_hi)
		_add_quad(st, b0 + tan_v + Vector3.UP * y_lo, t0 + tan_v + Vector3.UP * y_hi, t1 + tan_v + Vector3.UP * y_hi, b1 + tan_v + Vector3.UP * y_lo)
		_add_quad(st, b1 - tan_v + Vector3.UP * y_lo, t1 - tan_v + Vector3.UP * y_hi, t0 - tan_v + Vector3.UP * y_hi, b0 - tan_v + Vector3.UP * y_lo)
	return st.commit()


static func insulator_coils_mesh(height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for frac: float in [0.24, 0.44, 0.64, 0.84]:
		var yc := height * frac
		var base_r := lerpf(0.25, 0.15, frac)
		var r_out := base_r + 0.14
		var r_in := base_r + 0.02
		var half_h := 0.055
		_add_oct_band(st, yc - half_h, yc - half_h * 0.45, r_in, r_out, 10)
		_add_oct_band(st, yc - half_h * 0.45, yc + half_h * 0.45, r_out, r_out, 10)
		_add_oct_band(st, yc + half_h * 0.45, yc + half_h, r_out, r_in, 10)
	return st.commit()


static func pylon_plate_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_oct_band(st, 0.05, 0.08, 0.66, 0.60, 8)
	_add_oct_cap(st, 0.08, 0.60, 8)
	_add_oct_band(st, 0.08, 0.14, 0.36, 0.30, 8)
	_add_oct_cap(st, 0.14, 0.30, 8)
	return st.commit()


static func pylon_rim_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_oct_band(st, -0.02, 0.03, 0.72, 0.72, 8)
	_add_oct_band(st, 0.03, 0.05, 0.72, 0.66, 8)
	return st.commit()
