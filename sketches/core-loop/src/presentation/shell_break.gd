extends RefCounted

const Metal := preload("res://src/core/craft_prop_meshes.gd")
const PackRat := preload("res://src/combat/pack_rat.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")

const IRON := Color("222332")
const STEEL := Color("91a3ac")
const COPPER := Color("cf6231")
const CUT := Color("ffd295")

# The first three pieces define the silhouette, including on the low preset.
# The two flight multipliers tune lateral separation and height for each rig.
const KITS := {
	"Rat":       {"parts": ["Motor", "LeftEar", "RightEar", "RatFace"], "rolls": ["Wheel", "Wheel"], "own": true, "peel": 1.0, "loft": 1.0},
	"Plated":    {"parts": ["Motor", "Shield", "Visor", "Strut"], "peel": 0.97, "loft": 0.98},
	"Safe":      {"parts": ["Lock", "Shield", "Louvers"], "peel": 1.18, "loft": 1.07},
	"Mortar":    {"parts": ["Barrel", "Louvers", "Visor"], "peel": 1.04, "loft": 1.0},
	"Winch":     {"parts": ["Spool", "Louvers", "Strut"], "peel": 1.10, "loft": 1.0},
	"SkyWinch":  {"rolls": ["Spool"], "parts": ["Spool", "Wing", "Rotor"], "peel": 0.90, "loft": 0.32},
	"Shield":    {"rolls": ["Wheel"], "parts": ["Lock", "Shield", "Strut"], "peel": 1.0, "loft": 0.95},
	"Rotor":     {"rolls": ["Wheel"], "parts": ["Rotor", "Guard", "Motor"], "peel": 1.15, "loft": 1.06},
	"Jaws":      {"rolls": ["Wheel"], "parts": ["Jaw", "Jaw", "Strut"], "peel": 1.03, "loft": 1.28},
	"Beacon":    {"parts": ["Lamp", "Louvers", "Strut"], "peel": 1.07, "loft": 1.01},
	"Reactor":   {"parts": ["Spool", "Guard", "Lamp"], "peel": 1.04, "loft": 1.15},
	"Roof":      {"parts": ["Jack", "Timber", "Strut"], "peel": 1.20, "loft": 1.10, "radius": 1.12},
	"Bore":      {"rolls": ["Wheel"], "parts": ["Auger", "Louvers", "Jaw"], "peel": 1.10, "loft": 1.56, "radius": 1.30},
	"Lantern":   {"rolls": ["Lamp"], "parts": ["Lamp", "Rotor", "Wing"], "peel": 0.94, "loft": 0.35},
	"Drone":     {"rolls": ["Bearing"], "parts": ["Rotor", "Wing", "Wing"], "peel": 0.87, "loft": 0.25},
	"Paint":     {"parts": ["Guard", "Louvers", "Guard"], "peel": 1.0, "loft": 1.6},
	"Tools":     {"parts": ["Strut", "Timber"], "peel": 0.9, "loft": 1.0},
	"Rigging":   {"parts": ["Bearing", "Strut", "Bearing"], "peel": 1.0, "loft": 1.0},
	"Pods":      {"parts": ["Lock", "Guard", "Visor"], "peel": 1.14, "loft": 1.14},
}


# Everything lets go in one moment and leaves the ball's line to one side or
# the other, so that nothing hangs over the ball or runs along in front of it.
const PARTS := [
	{"part": "Motor", "side": -4.8, "lift": 6.4, "carry": 0.34, "spin": 11.0, "dust": true},
	{"part": "Louvers", "side": 6.6, "lift": 1.6, "carry": 0.46, "spin": -10.0, "dust": true},
	{"part": "Visor", "side": -5.5, "lift": 5.2, "carry": 0.62, "spin": 13.0, "dust": false},
	{"part": "Strut", "side": 7.8, "lift": 6.7, "carry": 0.27, "spin": 18.0, "dust": false},
	{"part": "Guard", "side": -7.4, "lift": 0.9, "carry": 0.28, "spin": -8.0, "dust": true},
	{"part": "Strut", "side": -3.8, "lift": 6.1, "carry": 0.42, "spin": -16.0, "dust": false},
	{"part": "Guard", "side": 5.2, "lift": 4.7, "carry": 0.73, "spin": 7.5, "dust": false},
	{"part": "Bearing", "side": -4.4, "lift": 3.6, "carry": 0.34, "spin": -14.0, "dust": false},
]


# Round parts land on their rims and run on along the way the hit went.
# Radius and half the width.
const ROLLS := {"Wheel": Vector2(0.62, 0.25), "Lamp": Vector2(0.77, 0.42), "Bearing": Vector2(0.77, 0.4), "Spool": Vector2(0.69, 0.86)}
const ROLL_SIDE := [3.4, -4.6, 5.2]


static func rolls(shell: Dictionary) -> Array:
	return KITS[shell.kit].get("rolls", [])


static func mount_roll(view: MeshInstance3D, index: int, shell: Dictionary, forward: Vector3, speed: float) -> Dictionary:
	var part := String(rolls(shell)[index])
	var paint: Color = shell.paint
	var size := float(shell.size)
	view.name = "%sRoll" % part
	view.mesh = Metal.cached_mesh("wreck/%s/%s" % [part, paint.to_html()], _build.bind(part, paint))
	view.material_override = _wreck_material()
	var side := Vector3.UP.cross(forward)
	var lane: float = ROLL_SIDE[index % ROLL_SIDE.size()]
	view.position = side * signf(lane) * 0.6 * size
	view.basis = Basis(-side, Vector3.UP, -forward) * size
	return {"velocity": side * lane + forward * (6.0 + speed * 0.42) + Vector3.UP * (4.2 + index), "spin": side * (8.5 + index),
		"dust": false, "roll": ROLLS[part].x * size, "rim": ROLLS[part], "size": size, "rolled": 0.0, "tip": 0.0, "curl": -signf(lane) * 0.22}


static func _wreck_material() -> Material:
	return EnemyModelKit.shared_archetype_material("wreck_shell", {
		"use_vertex_color": true, "metallic": 0.14, "roughness": 0.5, "tex_scale": 0.7,
	})


static func mount(view: MeshInstance3D, index: int, shell: Dictionary, forward: Vector3, speed: float, motion: float, crest: ArrayMesh = null) -> Dictionary:
	var row: Dictionary = PARTS[index]
	var paint: Color = shell.paint
	var size := float(shell.size)
	var kit: Dictionary = KITS[shell.kit]
	var part := String(kit.parts[index] if index < kit.parts.size() else row.part)
	if crest != null:
		part = "AffixCrown"
		view.mesh = crest
		size = 1.0
	else:
		view.mesh = Metal.cached_mesh("wreck/%s/%s" % [part, paint.to_html()], _build.bind(part, paint))
	view.name = part
	# The same sightline cutaway as the living shell protects the rolling ball.
	view.material_override = _wreck_material()
	var side := Vector3.UP.cross(forward)
	var peel := float(row.side) * float(kit.peel)
	view.position = side * signf(peel) * 0.42 * size
	view.basis = Basis.looking_at(forward) * Basis(Vector3.UP, index * 1.65) * size
	var velocity := side * peel + forward * (3.6 + speed * float(row.carry)) + Vector3.UP * float(row.lift) * float(kit.loft)
	var axis := (side + forward * (peel * 0.21) + Vector3.UP * (index * 0.19)).normalized()
	if part == "RatFace":
		view.position = (side * 0.66 + Vector3.UP * 0.42 - forward * 0.32) * size
		view.basis = _rat_pose(view, forward) * (1.36 * size)
		axis = (side * 0.29 - view.basis.z.normalized()).normalized() * 0.25
		velocity = side * 7.1 + forward * (1.0 + speed * 0.12) + Vector3.UP * 7.65
	elif part in ["LeftEar", "RightEar"]:
		view.basis = _rat_pose(view, forward) * (1.32 * size)
		axis = (side * 0.45 - view.basis.z.normalized() + Vector3.UP * (0.24 if peel > 0.0 else -0.36)).normalized()
	elif part in ["Rotor", "Auger"]:
		view.rotate_object_local(Vector3.RIGHT, 0.6)
		axis = view.basis.y.normalized()
	elif part == "AffixCrown":
		view.position.y += 1.0
		velocity.y = 8.5
	return {"velocity": velocity * motion, "spin": axis * float(row.spin) * motion, "dust": row.dust}


# An elite's crest as it flies off the wreck.
static func warm_crest(crest: ArrayMesh) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = "AffixCrown"
	view.mesh = crest
	view.material_override = _wreck_material()
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	EnemyModelKit.wear(view)
	LoosePaint.wear_view(view, LoosePaint.size_of(view, [view]))
	return view


# Present the lenses and brass inlays broadside at release, then let
# each free axle tumble without tracking the camera.
static func _rat_pose(view: Node3D, forward: Vector3) -> Basis:
	var front := (Vector3.UP * 0.42 - forward).normalized()
	var camera := view.get_viewport().get_camera_3d() if view.is_inside_tree() else null
	if camera != null:
		front = front.lerp(view.global_position.direction_to(camera.global_position), 0.7).normalized()
	return Basis.looking_at(front, Vector3.UP if absf(front.y) < 0.98 else forward)


static func _build(part: String, paint: Color) -> ArrayMesh:
	if part in ["RatFace", "LeftEar", "RightEar"]:
		return PackRat.wreck_piece(part)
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
		"Auger":
			_cylinder(tool, -0.75, 0.50, 0.58, 0.3, paint)
			_cylinder(tool, 0.10, 0.42, 0.045, 1.48, IRON)
			# Two helical flutes catch the light as the bit spins free.
			for flute in 2:
				for tooth in 11:
					var f := tooth / 10.0
					var yaw := Basis(Vector3.UP, PI * flute + f * TAU)
					var shaft := Vector3(lerpf(0.47, 0.085, f), lerpf(-0.55, 0.77, f), 0.0)
					_box(tool, yaw * shaft, Vector3(0.28, 0.15, lerpf(0.44, 0.18, f)),
						STEEL if flute == 0 else paint, yaw * Basis(Vector3.RIGHT, 0.48))
		"Rotor":
			_cylinder(tool, 0.0, 0.43, 0.37, 0.46, IRON)
			_cylinder(tool, 0.27, 0.30, 0.21, 0.15, COPPER)
			for i in 3:
				var blade := Basis(Vector3.UP, i * TAU / 3.0)
				var pitch := blade * Basis(Vector3.RIGHT, 0.26)
				_box(tool, blade * Vector3(0.77, 0, 0), Vector3(1.05, 0.15, 0.34), paint, pitch)
				_box(tool, blade * Vector3(1.20, 0, 0), Vector3(0.18, 0.18, 0.35), CUT, pitch)
		"Wing":
			for i in 3:
				var y := (i - 1) * 0.30
				_box(tool, Vector3(y * 0.7, y, 0), Vector3(1.94 - 0.27 * i, 0.34, 0.16), paint)
				_box(tool, Vector3(-0.39, y, 0.09), Vector3(0.19, 0.33, 0.07), CUT)
			_box(tool, Vector3(0, -0.35, -0.11), Vector3(2.02, 0.19, 0.24), IRON)
		"Wheel":
			_drum(tool, 0.0, 0.62, 0.34, IRON)
			_drum(tool, 0.0, 0.42, 0.40, paint)
			_drum(tool, 0.0, 0.17, 0.50, STEEL)
			# Uneven spokes, so that turning shows.
			for spoke in 3:
				_box(tool, Basis(Vector3.RIGHT, spoke * TAU / 3.0) * Vector3(0, 0.3, 0), Vector3(0.44, 0.24, 0.13), CUT if spoke == 0 else IRON, Basis(Vector3.RIGHT, spoke * TAU / 3.0))
		"Lamp", "Lock", "Bearing":
			_drum(tool, -0.12, 0.50, 0.48, IRON)
			_drum(tool, 0.15, 0.77, 0.22, paint)
			_drum(tool, 0.29, 0.62, 0.09, STEEL)
			_drum(tool, 0.36, 0.48, 0.095, IRON)
			if part == "Lamp":
				_drum(tool, 0.42, 0.32, 0.1, PackRat.SPENT_GLASS)
			elif part == "Lock":
				for i in 3:
					_box(tool, Vector3(0.44, 0, 0), Vector3(0.13, 1.22, 0.125), COPPER, Basis(Vector3.RIGHT, i * PI / 3.0))
		"Barrel", "Spool":
			_drum(tool, 0.0, 0.51, 1.44, paint)
			for end in [-1.0, 1.0]:
				_drum(tool, end * 0.66, 0.69, 0.19, IRON)
				_drum(tool, end * 0.77, 0.54, 0.1, STEEL)
				_drum(tool, end * 0.83, 0.40, 0.06, IRON)
			if part == "Spool":
				for i in 6:
					_drum(tool, -0.45 + i * 0.18, 0.58, 0.15, COPPER)
			else:
				_drum(tool, -0.35, 0.59, 0.20, COPPER)
				_box(tool, Vector3(-0.21, 0.50, 0), Vector3(0.85, 0.35, 0.36), IRON)
		"Jaw":
			_box(tool, Vector3(0, -0.22, 0), Vector3(1.75, 0.44, 0.44), paint)
			for tooth in 4:
				_box(tool, Vector3(-0.61 + 0.40 * tooth, 0.17, 0), Vector3(0.26, 0.58, 0.29),
					STEEL, Basis(Vector3.FORWARD, 0.33))
			_box(tool, Vector3(0, -0.19, 0.22), Vector3(1.54, 0.14, 0.08), IRON)
		"Jack":
			_cylinder(tool, -0.36, 0.29, 0.29, 1.04, paint)
			_cylinder(tool, 0.42, 0.20, 0.20, 0.84, STEEL)
			_cylinder(tool, 0.15, 0.36, 0.36, 0.22, IRON)
			for end in [-1.0, 1.0]:
				_box(tool, Vector3(0, end * 0.92, 0), Vector3(0.96, 0.21, 0.73), IRON)
				_box(tool, Vector3(0, end * 1.02, 0), Vector3(0.86, 0.10, 0.68), CUT)
			_box(tool, Vector3(0.35, -0.24, 0), Vector3(0.23, 0.67, 0.28), COPPER)
		"Timber":
			# Short, uneven splinters keep the broken edge visible in silhouette.
			for board in 3:
				var end := 0.94 - 0.16 * board
				var y := 0.29 * (board - 1)
				_box(tool, Vector3(end - 0.94, y, 0), Vector3(2.0 * end, 0.27, 0.28), paint.lerp(IRON, board * 0.12))
				_box(tool, Vector3(2.0 * end - 0.89, y - 0.05, 0), Vector3(0.18, 0.12, 0.26), CUT)
			_box(tool, Vector3(-0.64, 0, 0), Vector3(0.22, 0.99, 0.39), IRON)
			for y in [-0.3, 0.3]:
				_box(tool, Vector3(-0.64, y, 0.21), Vector3(0.12, 0.13, 0.09), STEEL)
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
			if part == "Shield":
				for side in [-1.0, 1.0]:
					var tilt := Basis(Vector3.FORWARD, 0.58 * side)
					_box(tool, Vector3(side * 0.32, 0.15, 0.14), Vector3(0.85, 0.26, 0.12), IRON, tilt)
					_box(tool, Vector3(side * 0.32, 0.15, 0.215), Vector3(0.78, 0.10, 0.06), PackRat.SPENT_GLASS, tilt)
				_box(tool, Vector3(0, -0.5, 0.12), Vector3(1.55, 0.23, 0.27), STEEL)
			elif part == "Visor":
				_box(tool, Vector3(0.0, 0.13, 0.13), Vector3(1.18, 0.56, 0.19), IRON)
				_box(tool, Vector3(0.0, 0.13, 0.22), Vector3(0.96, 0.28, 0.07), PackRat.SPENT_GLASS)
				_box(tool, Vector3(0.0, 0.13, 0.26), Vector3(0.74, 0.09, 0.05), IRON)
			else:
				for slat in 3:
					_box(tool, Vector3(0.0, (slat - 1) * 0.28, 0.09), Vector3(0.88, 0.14, 0.10), IRON)
					_box(tool, Vector3(0.0, (slat - 1) * 0.28 + 0.07, 0.13), Vector3(0.92, 0.06, 0.09), STEEL)
	tool.index()
	return tool.commit()


static func _box(tool: SurfaceTool, at: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY) -> void:
	tool.set_color(color.srgb_to_linear())
	Metal.bevel_box(tool, Vector3.ZERO, size, 0.06, 0.5, Transform3D(turn, at))


static func _cylinder(tool: SurfaceTool, y: float, lower: float, upper: float, height: float, color: Color) -> void:
	tool.set_color(color.srgb_to_linear())
	Metal.bevel_cyl(tool, Vector3(0, y, 0), lower, upper, height, 12, 0.035)


static func _drum(tool: SurfaceTool, x: float, radius: float, width: float, color: Color) -> void:
	tool.set_color(color.srgb_to_linear())
	Metal.bevel_cyl(tool, Vector3(0, x, 0), radius, radius, width, 12, 0.04, 0.5,
		Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO))
