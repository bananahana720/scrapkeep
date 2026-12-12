extends RefCounted


const ClassDef := preload("res://src/core/class_def.gd")
const WORK_LIGHT := preload("res://src/world/wire_room.gdshader")
const ROOMS := "res://assets/models/world_one/wire_rooms.glb"
const ROOM_PARTS := ["WireRack", "Kettle", "Switchboard", "Dish"]
const BENCH_DEPTH := 2.05
const ModelKit := preload("res://src/world/model_kit.gd")
const MODEL := "res://assets/models/world_one/find_kit.glb"
const REQUIRED := ["FindBoardFrame", "FindBoard", "FindAerial", "FindSeep"]


static func part(part_name: String, parent: Node3D) -> MeshInstance3D:
	return ModelKit.part(MODEL, REQUIRED, part_name, parent)


static func workshop(parent: Node3D, row: Dictionary, at: Vector3, ctx) -> bool:
	var rack := ModelKit.part(ROOMS, ROOM_PARTS, "WireRack", parent)
	if rack == null:
		return false
	rack.position = at
	var light := ShaderMaterial.new()
	light.shader = WORK_LIGHT
	rack.material_override = light
	ModelKit.part(ROOMS, ROOM_PARTS, row.workshop, rack).material_override = light
	var presentation = ctx.root.get_node_or_null("Presentation")
	if row.has("pilot") and ctx.run.class_id() != row.pilot and presentation != null and presentation.hero_assets != null:
		var fitted: Dictionary = presentation.hero_assets.fit_pilot_into(rack, row.pilot, ClassDef.by_id(row.pilot).color)
		if not fitted.is_empty():
			var guest: Node3D = fitted.pilot
			guest.position = Vector3(3.0, 3.33, 1.09)
			guest.rotation_degrees = Vector3(0, 180, 83)
			guest.scale = Vector3.ONE * 3.2
			for face: MeshInstance3D in guest.find_children("*", "MeshInstance3D", true, false):
				var blink := face.find_blend_shape_by_name("blink")
				if blink >= 0:
					face.set_blend_shape_value(blink, 1.0)
	return true
