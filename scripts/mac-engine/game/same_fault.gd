extends "res://tools/look_walk.gd"

# One start of the first park. At one place in the loading, named by --late=, the card gets 1.6 s of other work in the same
# picture as everything the game sends there. When all is at rest, the models, crowds and textures of the scene are read back
# and its sum is written to held.json. same-fault.mjs compares the sums of many starts.
# Not read: the ground's own meshes, and textures that only the engine or a list in a shader holds.
# The three places are those where a wait ran out in starts that were seen damaged. Nothing in the checkout is changed: the
# line goes into the loaded script only.
const PLACES := {
	"ground": ["res://src/world/park/park_terrain.gd", "static func renew_map(data: Object, at: int) -> int:"],
	"scene": ["res://src/game.gd", "func _prepare_presentation() -> void:"],
	"pilot": ["res://src/presentation/craft_ball.gd", "static func seat_pilot(pilot: String) -> Node3D:"],
}

var late_at := ""
var spoil := false
var card: RefCounted
var times := 0
var rest := 240
# Builds the ground at the menu and reads back there, for a try on a software card that cannot draw a whole park.
var at_menu := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--late="):
			late_at = arg.trim_prefix("--late=")
		spoil = spoil or arg == "--spoil"
		at_menu = at_menu or arg == "--at-menu"
		if arg.begins_with("--rest="):
			rest = arg.trim_prefix("--rest=").to_int()
	if PLACES.has(late_at):
		card = (load(OS.get_environment("LATE_CARD")) as GDScript).new()
		card.call("setup", 1.6)
		Engine.set_meta("late_card", _hold_up)
		var place: Array = PLACES[late_at]
		var script := load(place[0]) as GDScript
		var head: String = place[1]
		if script.source_code.count(head) != 1:
			print("PLACE not found: ", late_at)
			quit(3)
			return
		script.source_code = script.source_code.replace(head, head + "\n\tEngine.get_meta(\"late_card\").call()")
		var failed := script.reload(true)
		if failed != OK:
			print("PLACE not changed: ", late_at)
			quit(3)
			return
	super._initialize()


func _hold_up() -> void:
	times += 1
	card.call("keep_busy")


func _run() -> void:
	if at_menu:
		game = Game.new()
		root.add_child(game)
		while game.flow == null or not game.gameplay_ready():
			await process_frame
		var _ground: Node3D = game.ctx.terrain.geometry_root(1)
		while not game.ctx.terrain.is_ready(1):
			await process_frame
	elif not await _start():
		return
	print("FRAME_MS %.1f" % await _usual_frame(rest))
	OS.delay_msec(3000)
	await _frames(10)
	if spoil:
		_spoil()
	await _look("start")
	print("LATE %d times at %s" % [times, late_at if late_at != "" else "no place"])
	# A late card can also spoil the reading itself, and then the game is whole. So everything is read twice, and what differs
	# a third time. Only what two readings agree on counts.
	var held := _all()
	OS.delay_msec(1500)
	await _frames(2)
	var again := _all()
	var misread := 0
	var unsteady := PackedStringArray()
	if held.hash() != again.hash():
		OS.delay_msec(1500)
		await _frames(2)
		var third := _sums(_all())
		var second := _sums(again)
		for row: Array in held:
			var at: String = row[3]
			if not second.has(at):
				# The game took it away between the two readings, such as the marks it only warms its shaders with.
				row[1] = "unsteady"
			elif second[at] != row[1]:
				misread += 1
				var _ok := unsteady.append(row[2])
				row[1] = second.get(at) if second.get(at) == third.get(at) else (row[1] if row[1] == third.get(at) else "unsteady")
		held = held.filter(func(row: Array) -> bool: return row[1] is String and row[1] != "unsteady")
	print("MISREAD %d %s" % [misread, ", ".join(unsteady)])
	await _look("start-again")
	# Without light, fog and shadow: bad here as well means a model or a texture, good here means the light.
	_light(Viewport.DEBUG_DRAW_UNSHADED)
	await _frames(4)
	await _look("start-unlit")
	_light(Viewport.DEBUG_DRAW_DISABLED)
	# Half a file would stop a series that goes on in the same folder.
	var file := FileAccess.open(out.path_join("held.part"), FileAccess.WRITE)
	var _ok := file.store_string(JSON.stringify(held))
	file.close()
	var _moved := DirAccess.rename_absolute(out.path_join("held.part"), out.path_join("held.json"))
	print("HELD %d" % held.size())
	if card != null:
		card.call("free_all")
	game.queue_free()
	await _frames(4)
	quit()


# The middle time of a picture. Far below the other starts: something is missing from what is drawn.
func _usual_frame(pictures: int) -> float:
	var each := PackedInt64Array()
	var last := Time.get_ticks_usec()
	for i in pictures:
		await process_frame
		var now := Time.get_ticks_usec()
		var _ok := each.append(now - last)
		last = now
	each.sort()
	return each[each.size() / 2] / 1000.0


func _all() -> Array:
	var held := _models()
	held.append_array(_pictures())
	return held


func _sums(held: Array) -> Dictionary:
	var out_of := {}
	for row: Array in held:
		out_of[row[3]] = row[1]
	return out_of


func _light(how: Viewport.DebugDraw) -> void:
	root.debug_draw = how
	for view: Node in root.find_children("*", "SubViewport", true, false):
		(view as SubViewport).debug_draw = how


# The path in the tree, and the script that owns the thing, because many nodes have no name of their own.
func _named(node: Node) -> String:
	var owner_node := node
	while owner_node != null and owner_node.get_script() == null:
		owner_node = owner_node.get_parent()
	var coat: Material = (node as MeshInstance3D).get_active_material(0) if node is MeshInstance3D and (node as MeshInstance3D).mesh != null and (node as MeshInstance3D).mesh.get_surface_count() > 0 else null
	var made_of := "" if coat == null else (coat as ShaderMaterial).shader.resource_path.get_file() if coat is ShaderMaterial and (coat as ShaderMaterial).shader != null else coat.get_class()
	return "%s %s of %s" % [root.get_path_to(node), made_of, (owner_node.get_script() as Script).resource_path.get_file() if owner_node != null else "nobody"]


# Saves the picture and says what it shows in numbers: how bright, how much of it is black, and what the card was told to draw.
func _look(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var _ok := image.save_jpg(out.path_join(name + ".jpg"), 0.9)
	image.convert(Image.FORMAT_L8)
	image.resize(160, 90, Image.INTERPOLATE_BILINEAR)
	var sum := 0
	var black := 0
	var points := image.get_data()
	for point in points:
		sum += point
		black += int(point < 6)
	print("LOOK %s light=%.1f black=%.3f draws=%d triangles=%d" % [name, float(sum) / points.size(), float(black) / points.size(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _models() -> Array:
	var said: Array = []
	var seen := {}
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
			var crowd := (node as MultiMeshInstance3D).multimesh
			mesh = crowd.mesh
			var places := RenderingServer.multimesh_get_buffer_rd_rid(crowd.get_rid())
			if places.is_valid() and not seen.has(crowd.get_rid()):
				seen[crowd.get_rid()] = true
				said.append(["crowd", _sum([RenderingServer.get_rendering_device().buffer_get_data(places)]), _named(node), "c%d" % crowd.get_rid().get_id()])
		if mesh == null or seen.has(mesh.get_rid()):
			continue
		seen[mesh.get_rid()] = true
		var label: String = mesh.resource_path if mesh.resource_path != "" else _named(node)
		for at in mesh.get_surface_count():
			var part := RenderingServer.mesh_get_surface(mesh.get_rid(), at)
			var all_of_it: Array = ["vertex_data", "attribute_data", "skin_data", "blend_shape_data", "index_data"].map(func(key: String) -> Variant: return part.get(key))
			for simpler: Dictionary in part.get("lods", []):
				all_of_it.append(simpler.get("index_data"))
			said.append(["model", _sum(all_of_it), "%s/%d" % [label, at], "%d/%d" % [mesh.get_rid().get_id(), at]])
	return said


# The pictures of every material in the scene, of the ground's surface, and the ground's own maps.
func _pictures() -> Array:
	var found := {}
	var seen := {}
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var shape := node as GeometryInstance3D
		var coats: Array = [shape.material_override, shape.material_overlay]
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
			for at in (node as MeshInstance3D).get_surface_override_material_count():
				coats.append((node as MeshInstance3D).get_surface_override_material(at))
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
			mesh = (node as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for at in mesh.get_surface_count():
				coats.append(mesh.surface_get_material(at))
		for coat: Material in coats:
			while coat != null and not seen.has(coat):
				seen[coat] = true
				_of_coat(coat, found)
				coat = coat.next_pass
	var surface: Object = (load("res://src/presentation/world_surface.gd") as GDScript).get("_active")
	if surface != null:
		for row: Dictionary in surface.get_property_list():
			if surface.get(row.name) is Texture:
				found[(surface.get(row.name) as Texture).get_rid()] = "surface %s" % row.name
	for ground: Node in root.find_children("*", "Terrain3D", true, false):
		var data: Object = ground.get("data")
		if data != null:
			for kind: String in ["height", "control", "color"]:
				var rid: RID = data.call("get_%s_maps_rid" % kind)
				if rid.is_valid():
					found[rid] = "ground %s of %s" % [kind, root.get_path_to(ground)]
	var said: Array = []
	var device := RenderingServer.get_rendering_device()
	var skipped := 0
	for rid: RID in found:
		var on_card := RenderingServer.texture_get_rd_texture(rid)
		if not on_card.is_valid() or not device.texture_is_valid(on_card):
			skipped += 1
			continue
		var format := device.texture_get_format(on_card)
		if format.usage_bits & RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT == 0 or format.usage_bits & RenderingDevice.TEXTURE_USAGE_COLOR_ATTACHMENT_BIT != 0:
			skipped += 1
			continue
		for layer in format.array_layers:
			said.append(["picture", _sum([device.texture_get_data(on_card, layer)]), "%s/%d" % [found[rid], layer], "p%d/%d" % [rid.get_id(), layer]])
	print("SKIPPED %d pictures that are drawn into or cannot be read" % skipped)
	return said


func _of_coat(coat: Material, found: Dictionary) -> void:
	if coat is ShaderMaterial and (coat as ShaderMaterial).shader != null:
		for row: Dictionary in (coat as ShaderMaterial).shader.get_shader_uniform_list():
			_note((coat as ShaderMaterial).get_shader_parameter(row.name), str(row.name), found)
	elif coat is BaseMaterial3D:
		for at in BaseMaterial3D.TEXTURE_MAX:
			_note((coat as BaseMaterial3D).get_texture(at), "coat %d" % at, found)


func _note(value: Variant, name: String, found: Dictionary) -> void:
	if value is Texture and (value as Texture).get_rid().is_valid():
		var picture := value as Texture
		found[picture.get_rid()] = picture.resource_path if picture.resource_path != "" else name


func _sum(parts: Array) -> String:
	var made := HashingContext.new()
	var _ok := made.start(HashingContext.HASH_MD5)
	for part: Variant in parts:
		if part is PackedByteArray and not (part as PackedByteArray).is_empty():
			_ok = made.update(part)
	return made.finish().hex_encode()


# Changes one model on purpose, to see that the comparison names it.
func _spoil() -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh != null and mesh.get_surface_count() > 0 and mesh.resource_path != "":
			RenderingServer.mesh_surface_update_vertex_region(mesh.get_rid(), 0, 0, PackedByteArray([1, 2, 3, 4]))
			print("SPOILED ", mesh.resource_path)
			return
