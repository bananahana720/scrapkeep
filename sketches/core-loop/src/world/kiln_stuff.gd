extends RefCounted
# What the kilns and all that is fired with them are made of: one shader and a paint for each stuff the models name
# (tools/blender/kilns).

const FiredClay := preload("res://src/world/fired_clay.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const BRICK := preload("res://assets/shaders/kiln_brick.gdshader")
const IRON_ALBEDO := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_albedo.png")
const IRON_NORMAL := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_normal.png")
const IRON_ROUGHNESS := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_roughness.png")
const CRUST := preload("res://assets/textures/pbr/salvage_slag_crust_mask.png")

# One tile of the scan is 64 courses.
const COURSES_M := 16.0
# Colour, relief and roughness of each scan.
const SCANS := {
	"brick": [FiredClay.ALBEDO, FiredClay.NORMAL, FiredClay.ROUGHNESS],
	"iron": [IRON_ALBEDO, IRON_NORMAL, IRON_ROUGHNESS],
}
# The slots of the models. "glow" is at rest and what a firing adds.
const STUFF := {
	"fired_brick": {"tint": Color(0.98, 0.84, 0.74)},
	"soot_brick": {"tint": Color(0.75, 0.6, 0.52), "glow": Vector2(0.55, 2.6), "lit_up_m": 11.0},
	"glazed_brick_green": {"tint": Color(0.43, 0.52, 0.42), "scan": 0.25, "rough": 0.22, "relief": 0.35},
	"glazed_brick_brown": {"tint": Color(0.34, 0.17, 0.07), "scan": 0.25, "rough": 0.22, "relief": 0.35},
	"iron_belt": {"tint": Color(0.62, 0.6, 0.6), "metal": 0.7, "tile_m": 2.0, "relief": 1.0, "glow": Vector2(0.0, 2.2), "of": "iron"},
	"iron_frame": {"tint": Color(0.62, 0.6, 0.6), "metal": 0.7, "tile_m": 2.0, "relief": 1.0, "of": "iron"},
	"ash": {"tint": Color(0.5, 0.48, 0.46), "scan": 0.3, "relief": 0.4},
	"ember_hole": {"tint": Color(0.2, 0.1, 0.06), "scan": 0.2, "glow": Vector2(1.6, 2.4)},
}

static var _paints: Dictionary[String, ShaderMaterial] = {}


static func reset_for_tests() -> void:
	_paints.clear()


static func paint(slot: String) -> ShaderMaterial:
	if _paints.has(slot):
		return _paints[slot]
	var stuff: Dictionary = STUFF[slot]
	var scan: Array = SCANS[stuff.get("of", "brick")]
	var out := ShaderMaterial.new()
	out.shader = BRICK
	out.resource_name = slot
	out.set_shader_parameter("pigment", scan[0])
	out.set_shader_parameter("bumps", scan[1])
	out.set_shader_parameter("grain", scan[2])
	out.set_shader_parameter("crust", CRUST)
	out.set_shader_parameter("tile_m", COURSES_M)
	for key: String in stuff:
		if key != "of":
			out.set_shader_parameter(key, stuff[key])
	out.set_shader_parameter(LoosePaint.FIELD, LoosePaint.WHOLE)
	_paints[slot] = out
	return out


static func dress(root: Node) -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			view.set_surface_override_material(i, paint(view.mesh.surface_get_material(i).resource_name))
