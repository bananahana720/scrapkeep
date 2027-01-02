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


# sleeper: the pilot who lies in it, "" for nobody.
static func workshop(parent: Node3D, row: Dictionary, at: Vector3, ctx, fit := 1.0, sleeper := "") -> bool:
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
	if sleeper != "" and ctx.run.class_id() != sleeper and presentation != null and presentation.hero_assets != null:
		var hero = presentation.hero_assets
		var pilot_color: Color = ClassDef.by_id(sleeper).color
		var threaded: bool = ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds() and not AppShell.headless()
		if threaded and hero.has_method("has_pilot_scene") and not hero.has_pilot_scene(sleeper):
			hero.request_pilot_scene(sleeper)
			parent.set_meta("pending_guest_pilot", {"rack": rack, "pilot": sleeper, "color": pilot_color})
		else:
			attach_guest_pilot(rack, sleeper, pilot_color, hero)
	return true


# As large as anybody who comes out of a cage (rescue_site.gd).
const AWAKE_SCALE := 1.6
const SLEEPER := "WireRoomSleeper"


static func attach_guest_pilot(rack: Node3D, pilot_id: String, pilot_color: Color, hero) -> void:
	var fitted: Dictionary = hero.fit_pilot_into(rack, pilot_id, pilot_color)
	if not fitted.is_empty():
		var guest: Node3D = fitted.pilot
		guest.set_meta(SLEEPER, fitted.animator)
		guest.position = Vector3(3.0, 3.33, 1.09)
		guest.rotation_degrees = Vector3(0, 180, 83)
		guest.scale = Vector3.ONE * 3.2
		for face: MeshInstance3D in guest.find_children("*", "MeshInstance3D", true, false):
			var blink := face.find_blend_shape_by_name("blink")
			if blink >= 0:
				face.set_blend_shape_value(blink, 1.0)


# Who lies in this room gets up: their body stands in the world under a node of its own, as somebody out of a cage does.
# {"body", "animator"}, or {} when nobody lies here.
static func wake(room: Node3D) -> Dictionary:
	for guest: Node3D in room.find_children("*", "Node3D", true, false):
		if not guest.has_meta(SLEEPER):
			continue
		var body := Node3D.new()
		body.name = "Woken"
		body.scale = Vector3.ONE * AWAKE_SCALE
		room.add_child(body)
		body.global_position = guest.global_position
		guest.get_parent().remove_child(guest)
		guest.transform = Transform3D.IDENTITY
		body.add_child(guest)
		for face: MeshInstance3D in guest.find_children("*", "MeshInstance3D", true, false):
			var blink := face.find_blend_shape_by_name("blink")
			if blink >= 0:
				face.set_blend_shape_value(blink, 0.0)
		return {"body": body, "animator": guest.get_meta(SLEEPER)}
	return {}
