extends Node3D

const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")

# A tally board that hangs over a machine with its point down: four strokes and one across. It turns to
# the camera and grows with the way to it, so the shape reads at 40 m without its colour.
const SHARE := 0.075
const SMALLEST := 1.6
const LARGEST := 6.0
const PICTURE_M := 0.6
const EDGE := [Vector2(-0.42, 1.0), Vector2(0.42, 1.0), Vector2(0.42, 0.36), Vector2(0.0, 0.0), Vector2(-0.42, 0.36)]
const STROKES := [[-0.24, 0.48, -0.24, 0.88], [-0.08, 0.48, -0.08, 0.88], [0.08, 0.48, 0.08, 0.88], [0.24, 0.48, 0.24, 0.88], [-0.34, 0.54, 0.34, 0.82]]

# Asked every frame where the point stands, for a sign over something that moves.
var _over := Callable()
var _following := false
var _left := 0.0
var _patience := 0.0


# With a picture the board shows that in place of the tally, and nothing in the world hides it.
func _init(picture: Texture2D = null) -> void:
	name = "TagSign"
	top_level = true
	if picture != null:
		_show_picture(picture)
		return
	_plate(1.16, -0.02, PropMeshes.weathered_material(Palette.CHARCOAL, 0.8, 0.1, 0.0, "tag_rim", false))
	_plate(1.0, 0.0, PropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.7, 0.0, 0.9, "tag_board", false))
	var ink := PropMeshes.weathered_material(Palette.CHARCOAL, 0.8, 0.1, 0.0, "tag_rim", false)
	for row in STROKES:
		var from := Vector2(row[0], row[1])
		var to := Vector2(row[2], row[3])
		var stroke := MeshInstance3D.new()
		stroke.mesh = PropMeshes.bevel_prop_box(Vector3(0.075, from.distance_to(to), 0.03))
		stroke.material_override = ink
		stroke.position = Vector3((from.x + to.x) * 0.5, (from.y + to.y) * 0.5, 0.03)
		stroke.rotation.z = (to - from).angle() - PI * 0.5
		add_child(stroke)
	for part in get_children():
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _show_picture(picture: Texture2D) -> void:
	_plate(1.16, 0.0, _in_front(Palette.LEDGER_CREAM, 100))
	_plate(1.0, 0.0, _in_front(Palette.CHARCOAL, 101))
	var ink := _in_front(Color.WHITE, 102)
	ink.albedo_texture = picture
	var face := MeshInstance3D.new()
	face.name = "Picture"
	face.mesh = QuadMesh.new()
	(face.mesh as QuadMesh).size = Vector2.ONE * PICTURE_M
	face.material_override = ink
	face.position = Vector3(0.0, 0.64, 0.0)
	add_child(face)
	for part in get_children():
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _in_front(colour: Color, order: int) -> StandardMaterial3D:
	var out: StandardMaterial3D = PropMeshes.weathered_material(colour, 0.8, 0.1, 0.0, "tag_rim", false).duplicate()
	out.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	out.no_depth_test = true
	out.disable_fog = true
	out.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	out.render_priority = order
	return out


func stand(tip: Vector3) -> void:
	visible = true
	global_position = tip
	_face()


# Stands over what `at` answers for so many seconds, then goes. While the answer is INF it waits, `patience` seconds long.
func stand_over(at: Callable, seconds: float, patience := 0.0) -> void:
	_over = at
	_following = true
	_left = seconds
	_patience = patience
	_follow(0.0)


func _process(delta: float) -> void:
	if _following:
		_follow(delta)
	elif visible:
		_face()


func _follow(delta: float) -> void:
	if not _over.is_valid():
		visible = false
		queue_free()
		return
	var tip: Vector3 = _over.call()
	visible = tip.is_finite()
	if visible:
		_left -= delta
		stand(tip)
	else:
		_patience -= delta
	if _left <= 0.0 or _patience < 0.0:
		visible = false
		queue_free()


func _face() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	var way := camera.global_position - global_position
	var tall := clampf(way.length() * SHARE, SMALLEST, LARGEST)
	global_basis = Basis(Vector3.UP, atan2(way.x, way.z)).scaled(Vector3.ONE * tall)


func _plate(grow: float, deep: float, material: Material) -> void:
	var middle := Vector2(0.0, 0.58)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.BACK)
	for i in EDGE.size():
		for point in [middle, EDGE[i], EDGE[(i + 1) % EDGE.size()]]:
			var at: Vector2 = middle + (point - middle) * grow
			tool.set_uv(at)
			tool.add_vertex(Vector3(at.x, at.y, deep))
	var plate := MeshInstance3D.new()
	plate.mesh = tool.commit()
	plate.material_override = material
	add_child(plate)
