extends RefCounted

# What people built on the high decks, after the lightning: charred masts and frames, smoked canvas, dead lamps, and landing
# cloths with scorch marks on the sheet and holes in the ends that hang below it. A park has it if its row in park_growth.gd
# has `kit`. Only the look changes. What throws, carries or marks a way for the ball keeps its own.

const PARTS := ["HdMasts", "HdCanvasEdges", "HdCanvasEnds", "HdDeckEdges", "HdWarpFrames", "HighdraftCloth"]
const KINDS := {
	"camp_w3_ash_beam": "wood", "camp_w3_ash_planks": "wood", "camp_w3_ash_spar": "wood",
	"camp_w3_canvas": "canvas", "camp_w3_tarred_rope": "rope", "lamp": "lamp",
}
const CLOTH := {"canvas": Color(0.86, 0.84, 0.82), "ochre": Color(0.36, 0.35, 0.36), "thread": Color(0.12, 0.11, 0.11), "burnt": 1.0}


static func dress(scenery: Node3D, kit: Dictionary) -> void:
	if kit.is_empty():
		return
	var burnt := {}
	for part: String in PARTS:
		for view: GeometryInstance3D in _views(scenery.find_child(part, true, false)):
			var sheet := view.material_override as ShaderMaterial
			if sheet != null and sheet.get_shader_parameter("strip_m") != null:
				for key: String in CLOTH:
					sheet.set_shader_parameter(key, CLOTH[key])
			elif view is MultiMeshInstance3D:
				_char((view as MultiMeshInstance3D).multimesh.mesh, kit, burnt)


static func _views(part: Node) -> Array:
	return part.find_children("*", "GeometryInstance3D", true, false) if part != null else []


# The meshes of these parts are copies of their own, so no other park changes with them.
static func _char(mesh: Mesh, kit: Dictionary, burnt: Dictionary) -> void:
	for s in mesh.get_surface_count():
		var own := mesh.surface_get_material(s) as BaseMaterial3D
		var kind: String = KINDS.get(own.resource_name, "") if own != null else ""
		if not kit.has(kind):
			continue
		if not burnt.has(own):
			var copy := own.duplicate() as BaseMaterial3D
			var by: Vector3 = kit[kind]
			copy.albedo_color = Color(own.albedo_color.r * by.x, own.albedo_color.g * by.y, own.albedo_color.b * by.z, own.albedo_color.a)
			if kind == "lamp":
				copy.emission_enabled = false
			burnt[own] = copy
		mesh.surface_set_material(s, burnt[own])
