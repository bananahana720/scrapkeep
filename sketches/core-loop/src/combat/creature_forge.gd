extends RefCounted

const Kit := preload("res://src/combat/enemy_model_kit.gd")
const Geo := preload("res://src/combat/projectile.gd")
const Paint := preload("res://src/core/palette.gd")
const PartBox := preload("res://src/core/part_box.gd")

var _surface := SurfaceTool.new()


class Assembly extends MultiMeshInstance3D:
	var _poses: Array[Transform3D] = []
	var _box := AABB()
	var _moved := true

	func _init(batch: MultiMesh) -> void:
		multimesh = batch
		_poses.resize(batch.instance_count)

	func place(index: int, transform_local: Transform3D) -> void:
		_poses[index] = transform_local
		_moved = true
		multimesh.set_instance_transform(index, transform_local)

	func pose(index: int) -> Transform3D:
		return _poses[index]

	# Round all its pieces as they stand now.
	func box() -> AABB:
		if _moved:
			_box = PartBox.round_all(multimesh.mesh, _poses)
			_moved = false
		return _box


static func cluster(parent: Node3D, design: String, count: int, light: Color) -> Assembly:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = Kit.cached_mesh("creature:" + design, func(): return new().forge(design))
	batch.instance_count = count
	var part := Assembly.new(batch)
	part.name = design
	var fuse := design.begins_with("Fuse")
	part.material_override = Kit.shared_archetype_material("fuse_carapace" if fuse else "creature_carapace", {
		"use_vertex_color": true, "mask_reaction": true, "metallic": 0.32, "roughness": 0.34,
		"specular": 0.72, "albedo": Color.WHITE if fuse else Color(1.75, 1.75, 1.78),
	})
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	part.set_instance_shader_parameter(&"inst_emit_color", light.srgb_to_linear())
	part.set_instance_shader_parameter(&"inst_emit_energy", 1.35)
	return part


func _paint(color: Color, shine := 0.0) -> void:
	_surface.set_color(Color(color.srgb_to_linear(), shine))


func _block(at: Vector3, size: Vector3, color: Color, tilt := 0.0, shine := 0.0) -> void:
	_paint(color, shine)
	Geo.add_bevel_box(_surface, Vector3.ZERO, size, 0.055, Transform3D(Basis(Vector3.BACK, tilt), at))


func _pin(at: Vector3, radius: float, height: float, color: Color, shine := 0.0) -> void:
	_paint(color, shine)
	Geo.add_bevel_cyl(_surface, Vector3.ZERO, radius, radius, height, 8, 0.018,
		Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at))


func _blade(base: Vector3, tip: Vector3, width: float, depth: float, enamel: Color, edged := true) -> void:
	var axis := tip - base
	var edge := Vector3(-axis.y, axis.x, 0.0).normalized() * width
	var front := Vector3.BACK * depth
	var joint := base + axis * 0.32
	var rim := [base - edge * 0.52, joint - edge, tip - edge * 0.22, tip + edge * 0.22, joint + edge, base + edge * 0.52]
	for index in rim.size():
		var start: Vector3 = rim[index]
		var end: Vector3 = rim[(index + 1) % rim.size()]
		var normal := (end - start).cross(front).normalized()
		var lit := index == 2 or (edged and index == 3)
		_paint(Paint.LEDGER if lit else (Paint.STEEL if index == 3 else Paint.CHARCOAL), 0.7 if lit else 0.0)
		Geo.add_quad(_surface, start - front, end - front, end + front, start + front, normal)
		_paint(enamel.lightened(0.24) if index in [3, 4] else enamel, 0.72 if index == 2 else 0.09)
		for side in [-1.0, 1.0]:
			var offset: Vector3 = front * side
			var peak := joint + offset * 1.6
			var face := (end - start).cross(peak - start - offset).normalized() * float(side)
			Geo.add_tri(_surface, start + offset, end + offset, peak, face)


func _vane(design: String) -> void:
	var enamel := Paint.COPPER
	match design:
		"FlightFeathers", "Shutters", "HoistFins":
			enamel = Paint.BRASS
			var span := 1.0 if design == "FlightFeathers" else 0.65
			for index in (3 if design != "HoistFins" else 2):
				var root := Vector3(0.08, -0.13 * index, 0.0)
				var tip := Vector3(1.95 - 0.36 * index, 0.78 - 0.56 * index, 0.0) * span
				if design == "Shutters":
					tip = Vector3(0.95 - 0.16 * index, 1.06 - 0.63 * index, 0.0)
				_blade(root, tip, 0.18, 0.105, Paint.TURQUOISE if index == 0 else Paint.OLD_VERDIGRIS, false)
			_block(Vector3(0.5, 0.04, 0.0), Vector3(0.21, 0.72, 0.34), Paint.CHARCOAL, -0.23)
			_block(Vector3(0.5, 0.04, 0.0), Vector3(0.11, 0.76, 0.37), Paint.BRASS, -0.23)
			_pin(Vector3(0.0, 0.0, 0.0), 0.37, 0.32, Paint.SLATE_INK)
		"BullHorns", "Gouges", "Flukes":
			var span := 1.25 if design == "BullHorns" else 0.83
			_blade(Vector3.ZERO, Vector3(span, 0.22, 0.0), 0.29, 0.21, Paint.RUST)
			_blade(Vector3(span * 0.68, 0.18, 0.0), Vector3(span + 0.18, 1.06, 0.0), 0.19, 0.14, Paint.LEDGER)
			if design == "Gouges":
				_blade(Vector3(0.22, 0.0, 0.0), Vector3(0.53, 0.8, 0.0), 0.15, 0.13, Paint.AMBER)
			elif design == "Flukes":
				_blade(Vector3(span, 0.72, 0.0), Vector3(0.47, 0.48, 0.0), 0.14, 0.12, Paint.BRASS)
		"Receiver", "Fork", "Poles", "HornBells":
			var tall := 1.12 if design in ["Fork", "Receiver"] else 0.83
			for index in (2 if design == "Fork" else 1):
				var stem := Vector3(0.23 + index * 0.38, tall * 0.45, 0.0)
				_block(stem, Vector3(0.16, tall, 0.21), Paint.STEEL, -0.24)
				var head := stem + Vector3(0.12, tall * 0.45, 0.0)
				if design in ["Receiver", "HornBells"]:
					_paint(Paint.BRASS, 0.12)
					Geo.add_bevel_cyl(_surface, head, 0.12, 0.43, 0.55, 8)
					_paint(Paint.ICE, 1.0)
					Geo.add_bevel_ring(_surface, head + Vector3.UP * 0.28, 0.29, 0.45, 0.08, 8)
				else:
					_block(head, Vector3(0.32, 0.4, 0.37), Paint.RUST, -0.24)
					_block(head + Vector3.UP * 0.15, Vector3(0.34, 0.13, 0.38), Paint.ICE, -0.24, 1.0)
		"Shears", "Barbs", "Fangs", "Spurs":
			var tip := Vector3(1.17, 0.96, 0.0) if design == "Shears" else Vector3(0.61, 1.0, 0.0)
			_blade(Vector3.ZERO, tip, 0.21, 0.14, Paint.LEDGER)
			if design == "Barbs":
				_blade(tip * 0.87, Vector3(0.0, 0.62, 0.0), 0.13, 0.11, Paint.COPPER)
			elif design != "Fangs":
				_blade(Vector3(0.18, 0.0, 0.0), Vector3(0.96, 0.36, 0.0), 0.14, 0.1, Paint.AMBER)
		"Bucklers", "Jacks", "Paddles", "Floats", "Semaphores":
			enamel = Paint.TURQUOISE if design in ["Floats", "Bucklers"] else Paint.AMBER
			var length := 1.4 if design in ["Jacks", "Semaphores"] else 0.92
			var width := 0.85 if design in ["Bucklers", "Paddles"] else 0.45
			var head := Vector3(0.32, length * 0.51, 0.0)
			_block(head, Vector3(width, length, 0.34), enamel, -0.38, 0.08)
			_block(head, Vector3(width * 1.07, length * 0.48, 0.38), Paint.CHARCOAL, -0.38)
			_block(head, Vector3(width * 1.1, 0.13, 0.4), Paint.LEDGER, -0.38, 0.85)
		"FuseEars":
			enamel = Paint.BRASS
			_blade(Vector3.ZERO, Vector3(0.78, 1.02, 0.0), 0.28, 0.2, Paint.SODIUM, false)
			_block(Vector3(0.32, 0.42, 0.0), Vector3(0.49, 0.15, 0.47), Paint.VERDIGRIS, -0.64)
			_block(Vector3(0.45, 0.6, 0.0), Vector3(0.44, 0.105, 0.44), Paint.BRASS, -0.64, 0.74)
			_blade(Vector3(0.0, -0.09, 0.0), Vector3(0.91, 0.11, 0.0), 0.15, 0.13, Paint.COPPER, false)
		"BorerEars":
			_blade(Vector3.ZERO, Vector3(0.72, 0.88, 0.0), 0.26, 0.18, Color("8ea2b5"))
			_blade(Vector3(0.0, -0.11, 0.0), Vector3(0.83, 0.13, 0.0), 0.16, 0.12, Color("e89b32"))
	_pin(Vector3.ZERO, 0.32, 0.48, Paint.CHARCOAL)
	_pin(Vector3.ZERO, 0.245, 0.52, enamel, 0.14)
	_pin(Vector3.ZERO, 0.155, 0.57, Paint.ICE, 1.0)
	_block(Vector3(0.0, 0.18, 0.0), Vector3(0.52, 0.115, 0.61), Paint.CHARCOAL, 0.32)


func _fuse_mask() -> void:
	_block(Vector3(0.0, 0.01, 0.62), Vector3(0.87, 0.54, 0.48), Paint.COPPER)
	_block(Vector3(0.0, 0.06, 0.83), Vector3(0.88, 0.29, 0.21), Paint.CHARCOAL)
	_block(Vector3(0.0, -0.15, 0.84), Vector3(0.5, 0.19, 0.33), Paint.SLATE_INK)
	for side in [-1.0, 1.0]:
		_block(Vector3(side * 0.22, 0.24, 0.72), Vector3(0.49, 0.16, 0.54), Paint.SAND, 0.16 * side)
		_block(Vector3(side * 0.23, 0.065, 0.94), Vector3(0.23, 0.11, 0.08), Paint.ICE, 0.23 * side, 0.95)
		_block(Vector3(side * 0.44, 0.06, 0.82), Vector3(0.09, 0.11, 0.24), Paint.ICE, 0.0, 0.95)
		_pin(Vector3(side * 0.135, -0.15, 1.0), 0.058, 0.06, Paint.CABLE)


func _fuse_mantle() -> void:
	_block(Vector3(0.0, -0.12, -0.08), Vector3(0.94, 0.73, 1.13), Paint.VERDIGRIS)
	_paint(Paint.CHARCOAL)
	Geo.add_bevel_cyl(_surface, Vector3.ZERO, 0.27, 0.27, 1.55, 10, 0.04,
		Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, -0.11, -0.06)))
	_block(Vector3(0.0, 0.32, -0.17), Vector3(0.72, 0.23, 0.91), Paint.COPPER)
	for slot in 3:
		_block(Vector3(0.0, 0.46, 0.08 - 0.25 * slot), Vector3(0.57, 0.095, 0.13), Paint.SAND, 0.0, 0.72)


func _fuse_shoulder() -> void:
	_pin(Vector3.ZERO, 0.29, 0.81, Paint.CHARCOAL)
	_pin(Vector3.ZERO, 0.19, 0.88, Paint.BRASS)
	_pin(Vector3.ZERO, 0.105, 0.92, Paint.SLATE_INK)
	_paint(Paint.TURQUOISE)
	Geo.add_bevel_box(_surface, Vector3(0.05, 0.21, 0.0), Vector3(0.52, 0.48, 0.98), 0.1)
	_block(Vector3(0.06, 0.44, 0.0), Vector3(0.32, 0.09, 0.76), Paint.TURQUOISE, 0.0, 0.72)
	for side in [-1.0, 1.0]:
		_block(Vector3(0.29, 0.22, 0.15 * side), Vector3(0.09, 0.27, 0.13), Paint.CABLE, -0.22)
		_block(Vector3(0.04, 0.26, 0.48 * side), Vector3(0.3, 0.08, 0.07), Paint.SAND, 0.0, 0.72)


func _fuse_plunger() -> void:
	_pin(Vector3.ZERO, 0.2, 0.4, Paint.CHARCOAL)
	_pin(Vector3.ZERO, 0.12, 0.44, Paint.COPPER)
	_block(Vector3(0.0, 0.42, 0.0), Vector3(0.21, 0.82, 0.23), Paint.BRASS)
	_block(Vector3(0.0, 0.64, 0.0), Vector3(0.27, 0.23, 0.29), Paint.SLATE_INK)
	_block(Vector3(0.0, 0.82, 0.0), Vector3(0.43, 0.22, 0.36), Paint.ICE, 0.0, 1.0)
	_block(Vector3(0.0, 0.96, 0.0), Vector3(0.34, 0.12, 0.32), Paint.COPPER)


func forge(design: String) -> ArrayMesh:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	match design:
		"FlightYoke":
			_block(Vector3.ZERO, Vector3(1.24, 0.26, 0.43), Paint.SLATE)
			_block(Vector3(0.0, -0.16, 0.44), Vector3(0.79, 0.52, 0.67), Paint.COPPER)
			_block(Vector3(0.0, -0.12, 0.73), Vector3(0.85, 0.26, 0.25), Paint.CHARCOAL)
			_block(Vector3(0.0, 0.08, 0.55), Vector3(0.72, 0.18, 0.67), Paint.TURQUOISE)
			for side in [-1.0, 1.0]:
				_block(Vector3(0.22 * side, -0.11, 0.86), Vector3(0.26, 0.11, 0.1), Paint.LEDGER, 0.22 * side, 0.9)
				_blade(Vector3(0.29 * side, -0.22, 0.5), Vector3(0.14 * side, -0.66, 0.73), 0.11, 0.14, Paint.BRASS, false)
		"FuseMask":
			_fuse_mask()
		"FuseMantle":
			_fuse_mantle()
		"FuseShoulders":
			_fuse_shoulder()
		"FusePlungers":
			_fuse_plunger()
		"Treads":
			_block(Vector3(0.0, 0.115, 0.0), Vector3(0.53, 0.23, 0.83), Paint.CHARCOAL)
			_block(Vector3(0.0, 0.32, -0.09), Vector3(0.43, 0.44, 0.52), Color("7b8ea0"))
			_block(Vector3(0.0, 0.26, 0.23), Vector3(0.57, 0.23, 0.43), Color("e89b32"), 0.0, 0.13)
			_pin(Vector3(0.0, 0.52, -0.12), 0.23, 0.48, Paint.STEEL)
			_block(Vector3(0.0, 0.23, 0.45), Vector3(0.31, 0.085, 0.05), Color("ff9e24"), 0.0, 0.90)
		"Cutters":
			_blade(Vector3.ZERO, Vector3(0.32, 0.4, 0.0), 0.17, 0.12, Color("8ea2b5"))
			_block(Vector3(0.29, 0.35, 0.0), Vector3(0.21, 0.14, 0.28), Color("ff9e24"), -0.5, 0.90)
		"BreachClaws":
			_blade(Vector3.ZERO, Vector3(0.31, 0.76, 0.0), 0.25, 0.18, Color("7b8ea0"))
			_blade(Vector3(0.24, 0.55, 0.0), Vector3(-0.12, 0.95, 0.0), 0.15, 0.11, Color("c4d0da"))
			_block(Vector3(0.17, 0.33, 0.0), Vector3(0.48, 0.115, 0.41), Color("ff8c1a"), -0.32, 0.92)
		"HatchScutes":
			_block(Vector3.ZERO, Vector3(0.93, 0.43, 0.59), Color("7b8ea0"))
			for side in [-1.0, 1.0]:
				var at := Vector3(0.21 * side, 0.0, 0.0)
				_block(at, Vector3(0.32, 0.12, 0.67), Color("ff9e24"), 0.28 * side, 0.88)
				_blade(at, Vector3(0.54 * side, 0.72, 0.0), 0.21, 0.18, Color("e89b32"))
			_block(Vector3(0.0, 0.24, 0.0), Vector3(0.95, 0.22, 0.72), Paint.CHARCOAL)
		_:
			_vane(design)
	_surface.index()
	return _surface.commit()
