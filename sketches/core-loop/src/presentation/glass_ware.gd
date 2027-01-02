extends RefCounted
# What the glass places are made of: the pieces of a model kit with their stuffs on, and one shared material for each stuff.

const FiredClay := preload("res://src/world/fired_clay.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const WARE := preload("res://assets/shaders/kiln_ware.gdshader")
const COOLING := preload("res://assets/shaders/cooling_glass.gdshader")
const MOUTH := preload("res://assets/shaders/furnace_mouth.gdshader")
const IRON_ALBEDO := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_albedo.png")
const IRON_NORMAL := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_normal.png")
const IRON_ROUGH := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_roughness.png")
const TIMBER_ALBEDO := preload("res://assets/textures/pbr/w1_timber_albedo.png")
const TIMBER_NORMAL := preload("res://assets/textures/pbr/w1_timber_normal.png")
const TIMBER_ROUGH := preload("res://assets/textures/pbr/w1_timber_roughness.png")
const SAND_ALBEDO := preload("res://assets/textures/sand_ground/sand_ground_albedo.png")
const SAND_NORMAL := preload("res://assets/textures/sand_ground/sand_ground_normal.png")
const SAND_ROUGH := preload("res://assets/textures/sand_ground/sand_ground_roughness.png")

const LAMP := Color(1.0, 0.90, 0.70)
const LAMP_GLOWS := 2.2

# Each stuff: scan, tint, tiles in a metre, metal, how much of the scan's roughness.
const STUFFS := {
	"iron_belt": ["iron", Color(0.62, 0.64, 0.70), 0.9, 0.55, 0.9],
	"bronze_worn": ["iron", Color(1.0, 0.72, 0.42), 0.9, 0.85, 0.55],
	"timber_old": ["timber", Color(0.80, 0.68, 0.56), 0.7, 0.0, 1.0],
	"fired_brick": ["brick", Color(0.95, 0.68, 0.52), 0.4, 0.0, 1.0],
	"soot_brick": ["brick", Color(0.46, 0.36, 0.32), 0.4, 0.0, 1.0],
	"lava_old": ["brick", Color(0.34, 0.35, 0.38), 0.13, 0.0, 1.0],
	"salt": ["sand", Color(2.2, 3.3, 5.8), 0.5, 0.0, 1.0],
	"lamp_pale": ["timber", LAMP, 0.2, 0.0, 0.5],
	"clay": ["timber", Color(0.95, 0.80, 0.50), 1.6, 0.0, 1.0],
}
const SCANS := {
	"brick": [FiredClay.ALBEDO, FiredClay.NORMAL, FiredClay.ROUGHNESS],
	"iron": [IRON_ALBEDO, IRON_NORMAL, IRON_ROUGH],
	"timber": [TIMBER_ALBEDO, TIMBER_NORMAL, TIMBER_ROUGH],
	"sand": [SAND_ALBEDO, SAND_NORMAL, SAND_ROUGH],
}

static var _paints := {}
static var _kits := {}


static func reset() -> void:
	_paints = {}
	_kits = {}


# The pieces of a kit by name, dressed.
static func parts(kit: PackedScene) -> Dictionary:
	if _kits.has(kit):
		return _kits[kit]
	var out := {}
	var scene := kit.instantiate()
	for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := view.mesh
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, stuff(mesh.surface_get_material(i).resource_name))
		out[String(view.name)] = mesh
	scene.free()
	_kits[kit] = out
	return out


static func stuff(slot: String) -> Material:
	if _paints.has(slot):
		return _paints[slot]
	match slot:
		"glass_thick":
			return shaded(slot, COOLING)
		"ember_hole":
			return shaded(slot, MOUTH)
	var row: Array = STUFFS[slot]
	var scan: Array = SCANS[row[0]]
	var look := shaded(slot, WARE)
	look.set_shader_parameter("pigment", scan[0])
	look.set_shader_parameter("bumps", scan[1])
	look.set_shader_parameter("grain", scan[2])
	look.set_shader_parameter("tint", row[1])
	look.set_shader_parameter("per_metre", row[2])
	look.set_shader_parameter("metal", row[3])
	look.set_shader_parameter("rough", row[4])
	look.set_shader_parameter("lens_fade", LoosePaint.WHOLE)
	if slot == "salt":
		# It stays white: no ash and no soot settles on it.
		look.set_shader_parameter("dust", Color(0.86, 0.90, 0.92))
		look.set_shader_parameter("sooty", 0.12)
	if slot == "lamp_pale":
		look.set_shader_parameter("glow", LAMP * LAMP_GLOWS)
	return look


# The one material of that name. What moves by itself in it stands still for who asked for that.
static func shaded(slot: String, shader: Shader) -> ShaderMaterial:
	if not _paints.has(slot):
		var look := ShaderMaterial.new()
		look.shader = shader
		look.resource_name = slot
		_paints[slot] = look
	var out: ShaderMaterial = _paints[slot]
	out.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	return out


# Many of one piece in one draw.
static func many(on: Node3D, mesh: Mesh, at: Array[Transform3D], seen_m := 0.0) -> MultiMeshInstance3D:
	var crowd := MultiMesh.new()
	crowd.transform_format = MultiMesh.TRANSFORM_3D
	crowd.mesh = mesh
	crowd.instance_count = at.size()
	for i in at.size():
		crowd.set_instance_transform(i, at[i])
	var out := MultiMeshInstance3D.new()
	out.multimesh = crowd
	on.add_child(out)
	if seen_m > 0.0:
		# Measured from the middle of all of them, so how far they stand apart comes on top.
		out.visibility_range_end = seen_m + out.get_aabb().size.length() * 0.5
	return out
