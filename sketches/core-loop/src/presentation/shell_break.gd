extends RefCounted

const Metal := preload("res://src/core/craft_prop_meshes.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

const IRON := Color("222332")
const STEEL := Color("91a3ac")
const COPPER := Color("cf6231")
const CUT := Color("ffd295")

# The motor stays on the bowling line. The doors peel off on opposite
# sides, leaving the space behind the motor free for returning pickups.
const PARTS := [
	{"part": "Motor", "side": 0.0, "lift": 5.0, "carry": 0.50, "spin": 11.0, "dust": true},
	{"part": "Louvers", "side": 6.6, "lift": 1.6, "carry": 0.46, "spin": -10.0, "dust": true},
	{"part": "Visor", "side": -5.5, "lift": 5.2, "carry": 0.62, "spin": 13.0, "dust": false},
	{"part": "Strut", "side": 7.8, "lift": 6.7, "carry": 0.27, "spin": 18.0, "dust": false},
	{"part": "Guard", "side": -7.4, "lift": 0.9, "carry": 0.28, "spin": -8.0, "dust": true},
	{"part": "Strut", "side": -2.9, "lift": 6.1, "carry": 0.42, "spin": -16.0, "dust": false},
	{"part": "Guard", "side": 5.2, "lift": 4.7, "carry": 0.73, "spin": 7.5, "dust": false},
]


static func mount(view: MeshInstance3D, index: int, shell: Dictionary, forward: Vector3, speed: float, motion: float) -> Dictionary:
	var row: Dictionary = PARTS[index]
	var paint: Color = shell.paint
	var size := float(shell.size)
	var part := String(row.part)
	view.name = part
	view.mesh = Metal.cached_mesh("wreck/%s/%s" % [part, paint.to_html()], _build.bind(part, paint))
	# The same sightline cutaway as the living shell protects the rolling ball.
	view.material_override = EnemyModelKit.shared_archetype_material("wreck_shell", {
		"use_vertex_color": true, "metallic": 0.14, "roughness": 0.5, "tex_scale": 0.7,
	})
	var side := Vector3.UP.cross(forward)
	var peel := float(row.side)
	view.position = side * signf(peel) * 0.42 * size
	view.basis = Basis.looking_at(forward) * Basis(Vector3.UP, index * 1.65) * size
	var velocity := side * peel + forward * (3.6 + speed * float(row.carry)) + Vector3.UP * float(row.lift)
	var axis := (side + forward * (peel * 0.21) + Vector3.UP * (index * 0.19)).normalized()
	return {"velocity": velocity * motion, "spin": axis * float(row.spin) * motion, "dust": row.dust}


static func _build(part: String, paint: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match part:
		"Motor":
			# A copper winding and two ribbed bearing races on a cut axle.
			_drum(tool, 0.0, 0.16, 1.88, STEEL)
			_drum(tool, 0.0, 0.47, 1.28, IRON)
			for band in 5:
				_drum(tool, (band - 2) * 0.15, 0.53, 0.12, COPPER)
			for end in [-1.0, 1.0]:
				_drum(tool, end * 0.51, 0.61, 0.22, paint)
				_drum(tool, end * 0.64, 0.49, 0.09, STEEL)
				_drum(tool, end * 0.74, 0.32, 0.16, IRON)
			_box(tool, Vector3(0.0, -0.42, -0.42), Vector3(1.58, 0.22, 0.26), IRON)
		"Strut":
			_box(tool, Vector3.ZERO, Vector3(0.32, 1.24, 0.32), IRON)
			_box(tool, Vector3(0.0, 0.15, 0.0), Vector3(0.39, 0.58, 0.39), STEEL)
			_box(tool, Vector3(0.0, -0.53, 0.08), Vector3(0.67, 0.28, 0.72), IRON)
			_box(tool, Vector3(0.0, 0.57, 0.0), Vector3(0.52, 0.23, 0.56), COPPER)
		_:
			# Folded returns, a bright sheared edge and dark ribs on the reverse.
			_box(tool, Vector3.ZERO, Vector3(1.36, 1.56, 0.16), paint)
			for end in [-1.0, 1.0]:
				_box(tool, Vector3(end * 0.60, 0.0, -0.12), Vector3(0.16, 1.52, 0.36), paint)
				_box(tool, Vector3(end * 0.41, 0.0, -0.12), Vector3(0.09, 1.36, 0.10), IRON)
				_box(tool, Vector3(end * 0.51, 0.59, 0.10), Vector3(0.14, 0.14, 0.08), STEEL)
			_box(tool, Vector3(0.0, -0.74, 0.0), Vector3(1.30, 0.08, 0.19), CUT)
			if part == "Visor":
				_box(tool, Vector3(0.0, 0.13, 0.13), Vector3(1.18, 0.56, 0.19), IRON)
				_box(tool, Vector3(0.0, 0.13, 0.22), Vector3(0.96, 0.28, 0.07), COPPER)
				_box(tool, Vector3(0.0, 0.13, 0.26), Vector3(0.74, 0.09, 0.05), IRON)
			else:
				for slat in 3:
					_box(tool, Vector3(0.0, (slat - 1) * 0.28, 0.09), Vector3(0.88, 0.14, 0.10), IRON)
					_box(tool, Vector3(0.0, (slat - 1) * 0.28 + 0.07, 0.13), Vector3(0.92, 0.06, 0.09), STEEL)
	tool.index()
	return tool.commit()


static func _box(tool: SurfaceTool, at: Vector3, size: Vector3, color: Color) -> void:
	tool.set_color(color.srgb_to_linear())
	Metal.bevel_box(tool, at, size, 0.06)


static func _drum(tool: SurfaceTool, x: float, radius: float, width: float, color: Color) -> void:
	tool.set_color(color.srgb_to_linear())
	Metal.bevel_cyl(tool, Vector3(0, x, 0), radius, radius, width, 12, 0.04, 0.5,
		Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO))
