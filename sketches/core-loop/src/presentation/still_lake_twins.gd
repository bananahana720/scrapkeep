extends Node3D
## Parts of the park once more, in the small world the still lake's mirror looks at, so its eye never has to search the
## whole park. They stand without their drawn outlines: nobody misses those in dark water, and each of them would draw
## its part a second time.

const CaveVault := preload("res://src/presentation/cave_vault.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const WORN := "instance_shader_parameters/"

# The twin of each part, by the part's instance id, and each material without what is drawn after it.
var _twins := {}
var _plain := {}
# The same as pairs of part and twin, for the walk through all of them each frame.
var _pairs := []


func has(id: int) -> bool:
	return _twins.has(id)


## These parts and no others.
func keep(parts: Array) -> void:
	var gone := _twins.keys()
	for part: GeometryInstance3D in parts:
		gone.erase(part.get_instance_id())
		add(part)
	for id: int in gone:
		drop(id)


## A part that is in already is dressed anew.
func add(part: GeometryInstance3D) -> void:
	var id := part.get_instance_id()
	var twin: GeometryInstance3D = _twins.get(id)
	if twin == null:
		twin = MultiMeshInstance3D.new() if part is MultiMeshInstance3D else MeshInstance3D.new()
		# Not the part's own name: whoever looks for the part must not find its twin.
		twin.name = "Mirrored%s" % part.name
		twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(twin)
		_twins[id] = twin
		_pairs.append([part, twin])
		_place(part, twin)
	_dress(part, twin)


func drop(id: int) -> void:
	if not _twins.has(id):
		return
	var twin: GeometryInstance3D = _twins[id]
	_pairs = _pairs.filter(func(pair: Array) -> bool: return pair[1] != twin)
	_twins.erase(id)
	twin.queue_free()


func follow() -> void:
	for pair: Array in _pairs:
		if is_instance_valid(pair[0]):
			_place(pair[0], pair[1])
		else:
			pair[1].visible = false


func _place(part: GeometryInstance3D, twin: GeometryInstance3D) -> void:
	var shown := part.is_visible_in_tree() and part.layers & (1 | CaveVault.ROOFED)
	if shown != twin.visible:
		twin.visible = shown
	if shown:
		twin.transform = part.get_global_transform_interpolated()


func _dress(part: GeometryInstance3D, twin: GeometryInstance3D) -> void:
	if part is MultiMeshInstance3D:
		twin.multimesh = part.multimesh
	elif twin.mesh != part.mesh:
		_take_values(part, twin)
		twin.mesh = part.mesh
		twin.skin = part.skin
		var bones := part.get_node_or_null(part.skeleton) as Skeleton3D
		twin.skeleton = twin.get_path_to(bones) if bones != null else NodePath()
	twin.custom_aabb = part.custom_aabb
	twin.material_override = _without_outline(part.material_override)
	if part is MeshInstance3D and part.mesh != null and part.material_override == null:
		for i in part.mesh.get_surface_count():
			twin.set_surface_override_material(i, _without_outline(part.get_active_material(i)))


# Reading the list of a part's own shader values is slow, so it happens once.
func _take_values(part: GeometryInstance3D, twin: GeometryInstance3D) -> void:
	for row: Dictionary in part.get_property_list():
		if row["name"].begins_with(WORN):
			twin.set(row["name"], part.get(row["name"]))


func _without_outline(worn: Material) -> Material:
	var bare := InkOutline.strip(worn)
	if bare == null or bare.next_pass == null:
		return bare
	if not _plain.has(bare):
		_plain[bare] = bare.duplicate()
		_plain[bare].next_pass = null
	return _plain[bare]
