extends RefCounted
# What the kilns and all that is fired with them are made of: one shader and a paint for each stuff the models name
# (tools/blender/kilns), and the stacks of clay boxes.

const FiredClay := preload("res://src/world/fired_clay.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const SHARD := &"shard"
const SAGGARS := preload("res://assets/models/kilns/saggars.glb")
const BRICK := preload("res://assets/shaders/kiln_brick.gdshader")
const FIRED := preload("res://assets/shaders/kiln_fired.gdshader")
const IRON_ALBEDO := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_albedo.png")
const IRON_NORMAL := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_normal.png")
const IRON_ROUGHNESS := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_roughness.png")
const CLAY_ALBEDO := preload("res://assets/textures/pbr/nb3_w3_cloud_stone_albedo.png")
const CLAY_NORMAL := preload("res://assets/textures/pbr/nb3_w3_cloud_stone_normal.png")
const CLAY_ROUGHNESS := preload("res://assets/textures/pbr/nb3_w3_cloud_stone_roughness.png")
const CRUST := preload("res://assets/textures/pbr/salvage_slag_crust_mask.png")

# One tile of the scan is 64 courses.
const COURSES_M := 16.0
# Colour, relief and roughness of each scan.
const SCANS := {
	"brick": [FiredClay.ALBEDO, FiredClay.NORMAL, FiredClay.ROUGHNESS],
	"iron": [IRON_ALBEDO, IRON_NORMAL, IRON_ROUGHNESS],
	"clay": [CLAY_ALBEDO, CLAY_NORMAL, CLAY_ROUGHNESS],
}
# The slots of the models. "glow" is at rest and what a firing adds.
const STUFF := {
	"fired_brick": {"tint": Color(0.98, 0.84, 0.74)},
	"soot_brick": {"tint": Color(0.75, 0.6, 0.52), "glow": Vector2(0.55, 2.6), "lit_up_m": 11.0},
	"glazed_brick_green": {"tint": Color(0.43, 0.52, 0.42), "scan": 0.25, "rough": 0.22, "relief": 0.35},
	"glazed_brick_brown": {"tint": Color(0.34, 0.17, 0.07), "scan": 0.25, "rough": 0.22, "relief": 0.35},
	"iron_belt": {"tint": Color(0.62, 0.6, 0.6), "metal": 0.7, "tile_m": 2.0, "relief": 1.0, "glow": Vector2(0.0, 2.2), "of": "iron"},
	"iron_frame": {"tint": Color(0.62, 0.6, 0.6), "metal": 0.7, "tile_m": 2.0, "relief": 1.0, "of": "iron"},
	"fire_bar": {"tint": Color(0.42, 0.38, 0.37), "metal": 0.55, "tile_m": 2.0, "relief": 1.2, "glow": Vector2(0.10, 0.0), "of": "iron"},
	"coal": {"tint": Color(0.055, 0.055, 0.065), "scan": 0.5, "rough": 0.6, "tile_m": 1.3, "relief": 1.4, "of": "clay"},
	"clay": {"tint": Color(0.60, 0.42, 0.29), "scan": 0.6, "tile_m": 2.6, "relief": 1.4, "of": "clay"},
	# No box is fired like the next.
	"clay_pale": {"tint": Color(0.74, 0.58, 0.43), "scan": 0.6, "tile_m": 2.6, "relief": 1.4, "of": "clay"},
	"clay_dark": {"tint": Color(0.40, 0.26, 0.19), "scan": 0.6, "tile_m": 2.6, "relief": 1.4, "of": "clay"},
	"ash": {"tint": Color(0.5, 0.48, 0.46), "scan": 0.3, "relief": 0.4},
	"ember_hole": {"tint": Color(0.2, 0.1, 0.06), "scan": 0.2, "glow": Vector2(1.6, 2.4)},
}
const CLAYS: Array[String] = ["clay", "clay_pale", "clay", "clay_dark", "clay_pale"]
const SAGGARS_SEEN_M := 340.0

static var _paints: Dictionary[String, ShaderMaterial] = {}


static func reset_for_tests() -> void:
	_paints.clear()


# `fired`: its meshes take heat, each its own ("heat").
static func paint(slot: String, fired := false) -> ShaderMaterial:
	var own := slot + ("!" if fired else "")
	if _paints.has(own):
		return _paints[own]
	var stuff: Dictionary = STUFF[slot]
	var scan: Array = SCANS[stuff.get("of", "brick")]
	var out := ShaderMaterial.new()
	out.shader = FIRED if fired else BRICK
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
	_paints[own] = out
	return out


static func dress(root: Node, fired := false) -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			view.set_surface_override_material(i, paint(view.mesh.surface_get_material(i).resource_name, fired))


# A stack of clay boxes, `count` high, about the middle of its solid. Nobody sets the next one down quite straight. `falls`: one
# that goes over, and each box knows the shard that is left of it (SHARD).
static func saggars(size: Vector3, count: int, index: int, half_height: float, falls := false) -> Node3D:
	var out := Node3D.new()
	var model := SAGGARS.instantiate()
	var kinds := model.find_children("Saggar_*", "MeshInstance3D", true, false)
	var lean := 0.0
	for i in count:
		var odd := fposmod(sin(index * 7.1 + i * 12.9) * 437.5, 1.0)
		# Mostly lidded, some open, one in seven cracked. The top one wears a lid.
		var kind := 0 if odd < 0.5 or i == count - 1 else (1 if odd < 0.85 else 2)
		var view := MeshInstance3D.new()
		view.mesh = (kinds[kind] as MeshInstance3D).mesh
		for s in view.mesh.get_surface_count():
			var slot := view.mesh.surface_get_material(s).resource_name
			view.set_surface_override_material(s, paint(CLAYS[(index + i * 2) % CLAYS.size()] if slot == "clay" else slot))
		lean += (odd - 0.5) * 0.12
		var way := index * 2.4 + i * 0.7
		view.position = Vector3(cos(way) * lean, (i + 0.5) * size.y * 1.05 - half_height, sin(way) * lean)
		view.rotation = Vector3((odd - 0.5) * 0.03, PI * 0.5 * (i % 4) + (odd - 0.5) * 0.12, 0.0)
		view.visibility_range_end = SAGGARS_SEEN_M
		if falls:
			view.set_meta(SHARD, (kinds[3] as MeshInstance3D).mesh)
		out.add_child(view)
	model.free()
	return out
