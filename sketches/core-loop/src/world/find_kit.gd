extends RefCounted


const AppShell := preload("res://src/core/app_shell.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const WORK_LIGHT := preload("res://src/world/wire_room.gdshader")
const ROOMS := "res://assets/models/world_one/wire_rooms.glb"
const ROOM_PARTS := ["WireRack", "Kettle", "Switchboard", "Dish"]
const BENCH_DEPTH := 2.05
const RACK_WIDTH_M := 12.0
const ModelKit := preload("res://src/world/model_kit.gd")
const MODEL := "res://assets/models/world_one/find_kit.glb"
const REQUIRED := ["FindBoardFrame", "FindBoard", "FindAerial", "FindSeep"]


static func part(part_name: String, parent: Node3D) -> MeshInstance3D:
	return ModelKit.part(MODEL, REQUIRED, part_name, parent)


static func workshop(parent: Node3D, row: Dictionary, at: Vector3, ctx, fit := 1.0) -> bool:
	var rack := ModelKit.part(ROOMS, ROOM_PARTS, "WireRack", parent)
	if rack == null:
		return false
	rack.position = at
	rack.scale = Vector3.ONE * fit
	var light := ShaderMaterial.new()
	light.shader = WORK_LIGHT
	rack.material_override = light
	ModelKit.part(ROOMS, ROOM_PARTS, row.workshop, rack).material_override = light
	var presentation = ctx.root.get_node_or_null("Presentation")
	if row.has("pilot") and ctx.run.class_id() != row.pilot and presentation != null and presentation.hero_assets != null:
		var hero = presentation.hero_assets
		var pilot_color: Color = ClassDef.by_id(row.pilot).color
		var threaded: bool = ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds() and not AppShell.headless()
		if threaded and hero.has_method("has_pilot_scene") and not hero.has_pilot_scene(String(row.pilot)):
			hero.request_pilot_scene(String(row.pilot))
			parent.set_meta("pending_guest_pilot", {"rack": rack, "pilot": String(row.pilot), "color": pilot_color})
		else:
			attach_guest_pilot(rack, String(row.pilot), pilot_color, hero)
	return true


static func attach_guest_pilot(rack: Node3D, pilot_id: String, pilot_color: Color, hero) -> void:
	var fitted: Dictionary = hero.fit_pilot_into(rack, pilot_id, pilot_color)
	if not fitted.is_empty():
		var guest: Node3D = fitted.pilot
		guest.position = Vector3(3.0, 3.33, 1.09)
		guest.rotation_degrees = Vector3(0, 180, 83)
		guest.scale = Vector3.ONE * 3.2
		for face: MeshInstance3D in guest.find_children("*", "MeshInstance3D", true, false):
			var blink := face.find_blend_shape_by_name("blink")
			if blink >= 0:
				face.set_blend_shape_value(blink, 1.0)
