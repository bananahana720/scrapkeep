extends Node3D

const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")

# A tally board that hangs over a machine with its point down: four strokes and one across. It turns to
# the camera and grows with the way to it, so the shape reads at 40 m without its colour.
const SHARE := 0.075
const SMALLEST := 1.6
const LARGEST := 6.0
const EDGE := [Vector2(-0.42, 1.0), Vector2(0.42, 1.0), Vector2(0.42, 0.36), Vector2(0.0, 0.0), Vector2(-0.42, 0.36)]
const STROKES := [[-0.24, 0.48, -0.24, 0.88], [-0.08, 0.48, -0.08, 0.88], [0.08, 0.48, 0.08, 0.88], [0.24, 0.48, 0.24, 0.88], [-0.34, 0.54, 0.34, 0.82]]

# Asked every frame where the point stands, for a sign over something that moves.
var _over := Callable()


# Without the tally the board only says "here".
func _init(tally := true) -> void:
	name = "TagSign"
	top_level = true
	_plate(1.16, -0.02, PropMeshes.weathered_material(Palette.CHARCOAL, 0.8, 0.1, 0.0, "tag_rim", false))
	_plate(1.0, 0.0, PropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.7, 0.0, 0.9, "tag_board", false))
	var ink := PropMeshes.weathered_material(Palette.CHARCOAL, 0.8, 0.1, 0.0, "tag_rim", false)
	for row in STROKES if tally else []:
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


func stand(tip: Vector3) -> void:
	visible = true
	global_position = tip
	_face()


# Stands over what `at` answers for so many seconds, then goes.
func stand_over(at: Callable, seconds: float) -> void:
	_over = at
	stand(at.call())
	create_tween().tween_interval(seconds).finished.connect(queue_free)


func _process(_delta: float) -> void:
	if _over.is_valid():
		var tip: Vector3 = _over.call()
		if not tip.is_finite():
			visible = false
			return
		global_position = tip
	if visible:
		_face()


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
