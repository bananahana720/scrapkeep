extends RefCounted

# Names what stands between the eye and the ball in a recorded drive
# (--film-cover). Five sight lines, ten times a second: a row for every mesh
# at least two of them cross, and for every small HUD panel over the ball.

const Tuning := preload("res://src/movement/tuning.gd")

const EVERY := 6
const SPREAD := 0.7
const NEEDED := 2
const HUD_MAX_SHARE := 0.4
const HUD_MIN_OVER := 0.25

var _meshes := {}
var _frame := 0


func sample(game: Node, seconds: float) -> void:
	_frame += 1
	if _frame % EVERY != 0:
		return
	var camera: Camera3D = game.get_viewport().get_camera_3d()
	var centre: Vector3 = game.player.shown_position()
	if camera == null or camera.is_position_behind(centre):
		return
	var right := camera.global_basis.x * Tuning.RADIUS * SPREAD
	var up := camera.global_basis.y * Tuning.RADIUS * SPREAD
	var targets: Array[Vector3] = [centre, centre + right, centre - right, centre + up, centre - up]
	var lines: Array = []
	for target: Vector3 in targets:
		var way := (target - camera.global_position).normalized()
		lines.append([camera.global_position + way * camera.near, target - way * Tuning.RADIUS])
	var place := "%.0f,%.0f,%.0f" % [centre.x, centre.y, centre.z]
	for view: Node in game.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if game.player == view or game.player.is_ancestor_of(view):
			continue
		var hits := _hits(view as GeometryInstance3D, camera, lines)
		if hits >= NEEDED:
			print("SCRAPKEEP_COVER %.2f %s %d %s %s" % [seconds, place, hits, view.get_path(), _paint_of(view as GeometryInstance3D) + _maker_of(view, game)])
	_sample_hud(game, camera, centre, seconds, place)


func _hits(view: GeometryInstance3D, camera: Camera3D, lines: Array) -> int:
	if not view.is_visible_in_tree() or view.layers & camera.cull_mask == 0 or view.transparency >= 0.9:
		return 0
	var away := camera.global_position.distance_to(view.global_position)
	if (view.visibility_range_end > 0.0 and away > view.visibility_range_end) or away < view.visibility_range_begin:
		return 0
	var mesh: Mesh = null
	var places: Array[Transform3D] = []
	if view is MeshInstance3D:
		mesh = (view as MeshInstance3D).mesh
		places = [view.global_transform]
	elif view is MultiMeshInstance3D and (view as MultiMeshInstance3D).multimesh != null:
		var many := (view as MultiMeshInstance3D).multimesh
		mesh = many.mesh
		var shown := many.visible_instance_count if many.visible_instance_count >= 0 else many.instance_count
		for i in shown:
			places.append(view.global_transform * many.get_instance_transform(i))
	if mesh == null:
		return 0
	var box := mesh.get_aabb()
	var crossed := PackedByteArray()
	crossed.resize(lines.size())
	for place: Transform3D in places:
		if is_zero_approx(place.basis.determinant()):
			continue
		var back := place.affine_inverse()
		for i in lines.size():
			var from: Vector3 = back * (lines[i][0] as Vector3)
			var to: Vector3 = back * (lines[i][1] as Vector3)
			if crossed[i] == 1 or box.intersects_segment(from, to) == null:
				continue
			var shape := _shape(mesh)
			if shape != null and not shape.intersect_segment(from, to).is_empty():
				crossed[i] = 1
	return crossed.count(1)


func _shape(mesh: Mesh) -> TriangleMesh:
	if not _meshes.has(mesh):
		_meshes[mesh] = mesh.generate_triangle_mesh()
	return _meshes[mesh]


func _paint_of(view: GeometryInstance3D) -> String:
	var paint: Material = view.material_override
	if paint == null and view is MeshInstance3D:
		paint = (view as MeshInstance3D).get_active_material(0)
	if paint is ShaderMaterial and (paint as ShaderMaterial).shader != null:
		return (paint as ShaderMaterial).shader.resource_path.get_file()
	if paint is BaseMaterial3D:
		return "alpha %.2f" % (paint as BaseMaterial3D).albedo_color.a
	return "-"


# Effects are often built without names: say which script's node holds the mesh.
func _maker_of(view: Node, game: Node) -> String:
	var node := view
	while node != null and node != game:
		var script := node.get_script() as Script
		if script != null:
			return " by " + script.resource_path.get_file()
		node = node.get_parent()
	return " by ?"


func _sample_hud(game: Node, camera: Camera3D, centre: Vector3, seconds: float, place: String) -> void:
	var at := camera.unproject_position(centre)
	var reach := camera.unproject_position(centre + camera.global_basis.x * Tuning.RADIUS).distance_to(at)
	var disc := Rect2(at - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)
	var screen := game.get_viewport().get_visible_rect().get_area()
	for panel: Node in game.get_tree().root.find_children("*", "Control", true, false):
		var control := panel as Control
		if not (control is PanelContainer or control is Panel or control is Label) or not control.is_visible_in_tree() or control.modulate.a < 0.2:
			continue
		var rect := control.get_global_rect()
		if rect.get_area() > screen * HUD_MAX_SHARE:
			continue
		var over := rect.intersection(disc).get_area() / disc.get_area()
		if over >= HUD_MIN_OVER:
			print("SCRAPKEEP_COVER %.2f %s hud:%.2f %s -" % [seconds, place, over, control.get_path()])
