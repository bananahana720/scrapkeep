extends Node3D
## The ball as the still lake shows it: its larger parts once more, for the mirror's eye alone, without their drawn
## outlines. Nobody misses those in dark water, and each of them would draw its part a second time.

const InkOutline := preload("res://src/presentation/ink_outline.gd")
const PART_M := 1.0

var layer := 1
# The twin of each part, by the part's instance id, and each material without what is drawn after it.
var _twins := {}
var _plain := {}


## The ball's parts come and go with its build, so they are asked again now and then.
func look_again(player: Node3D) -> void:
	var gone := _twins.keys()
	for part: MeshInstance3D in player.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.layers & 1 or (part.global_transform * part.get_aabb()).get_longest_axis_size() < PART_M:
			continue
		gone.erase(part.get_instance_id())
		_dress(part)
	for id: int in gone:
		_twins[id].queue_free()
		_twins.erase(id)


func follow() -> void:
	for id: int in _twins:
		var part := instance_from_id(id) as MeshInstance3D
		var twin: MeshInstance3D = _twins[id]
		twin.visible = part != null and part.is_visible_in_tree() and part.layers & 1
		if twin.visible:
			twin.global_transform = part.get_global_transform_interpolated()


func _dress(part: MeshInstance3D) -> void:
	var twin: MeshInstance3D = _twins.get(part.get_instance_id())
	if twin == null:
		twin = MeshInstance3D.new()
		twin.layers = layer
		twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(twin)
		_twins[part.get_instance_id()] = twin
	if twin.mesh != part.mesh:
		twin.mesh = part.mesh
		twin.skin = part.skin
		var bones := part.get_node_or_null(part.skeleton) as Skeleton3D
		twin.skeleton = twin.get_path_to(bones) if bones != null else NodePath()
	for i in part.mesh.get_surface_count():
		twin.set_surface_override_material(i, _without_outline(part.get_active_material(i)))


func _without_outline(worn: Material) -> Material:
	var bare := InkOutline.strip(worn)
	if bare == null or bare.next_pass == null:
		return bare
	if not _plain.has(bare):
		_plain[bare] = bare.duplicate()
		_plain[bare].next_pass = null
	return _plain[bare]
