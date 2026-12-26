extends RefCounted

# What says "hit here" on a plain box beside a fast line: the round ringed plate that also marks a throwing machine
# (throw_mark.gd), on the side the ball comes from, and a dark shadow under the box, so that it stands and does not hover.
# Seen, never felt: nothing here is solid, and it goes with the box when that breaks.

const Palette := preload("res://src/core/palette.gd")
# Radius of each ring, as shares of the face, light and dark in turn.
const PLATE := [0.80, 0.60, 0.40, 0.20]
const CREAM := Color("f6e7c4")
const DARK := Color(0.055, 0.05, 0.048)
# Paint keeps this much of its own light in the shade of a wall.
const IN_SHADE := 0.4
const RING_M := 0.025
const SHADOW_OVER_M := 1.5
const SHADOW_LIFT_M := 0.08
const SHADOW := preload("res://assets/shaders/ram_shadow.gdshader")


# `half` is the box's half size and `side` which end of its long axis faces the ball, -1 or 1. `sunk_m` is how deep it stands
# in the ground.
static func hang(box: Node3D, half: Vector3, side: float, sunk_m: float) -> void:
	var plate := Node3D.new()
	plate.name = "RamMark"
	box.add_child(plate)
	plate.basis = Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT) if side > 0.0 else Basis(Vector3.FORWARD, Vector3.UP, Vector3.LEFT)
	plate.position = Vector3(side * half.x, sunk_m * 0.5, 0.0)
	for k in PLATE.size():
		var ring := CylinderMesh.new()
		ring.top_radius = PLATE[k] * half.y
		ring.bottom_radius = ring.top_radius
		ring.height = RING_M * 2.0
		ring.radial_segments = 32
		ring.rings = 0
		ring.material = _paint(CREAM if k % 2 == 0 else DARK)
		var view := MeshInstance3D.new()
		view.mesh = ring
		view.basis = Basis(Vector3.RIGHT, PI * 0.5)
		view.position.z = RING_M * (k + 1)
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plate.add_child(view)
	var inner := Vector2(half.x, half.z) - Vector2.ONE * 0.2
	var outer := inner + Vector2.ONE * SHADOW_OVER_M
	var dark := MeshInstance3D.new()
	dark.name = "RamShadow"
	var quad := PlaneMesh.new()
	quad.size = outer * 2.0
	dark.mesh = quad
	var look := ShaderMaterial.new()
	look.shader = SHADOW
	look.set_shader_parameter("inner", inner)
	look.set_shader_parameter("outer", outer)
	dark.material_override = look
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dark.position.y = sunk_m - half.y + SHADOW_LIFT_M
	box.add_child(dark)


static func _paint(colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.albedo_texture = Palette.look_texture("rusted-salvaged-plate-worn", true)
	mat.roughness = 0.75
	mat.emission_enabled = true
	mat.emission = colour * IN_SHADE
	return mat
