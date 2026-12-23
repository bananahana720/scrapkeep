extends SceneTree

# The magnet frame folds with its feet on the floor, ends where ph_magnet_frame_folded.glb stands, and a
# plain blend of the two files (the wrong way) is shown to sink, so the measure can fail.
const MagnetFold := preload("res://src/presentation/magnet_fold.gd")
const STANDING := "res://assets/models/world_one/ph_magnet_frame.glb"
const FOLDED := "res://assets/models/world_one/ph_magnet_frame_folded.glb"
const FLOOR_M := 0.03
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _load(path: String) -> Node3D:
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	_check(doc.append_from_file(ProjectSettings.globalize_path(path), state) == OK, path.get_file() + " loads")
	return doc.generate_scene(state) as Node3D


func _part(model: Node3D, part_name: String) -> Node3D:
	return model.find_child(part_name, true, false) as Node3D


# The lowest point of either lower leg, in the frame's space.
func _feet(model: Node3D) -> float:
	var low := INF
	for leg in ["LegL", "LegR"]:
		var lower := _part(model, leg + "_Lower") as MeshInstance3D
		var to_frame := _part(model, leg).transform * lower.transform
		for s in lower.mesh.get_surface_count():
			for v: Vector3 in lower.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				low = minf(low, (to_frame * v).y)
	return low


func _run() -> void:
	var frame := _load(STANDING)
	var folded := _load(FOLDED)
	var stood := _part(frame, "Scrap").transform
	for t: float in [0.25, 0.5, 0.75, 1.0, 0.5]:
		MagnetFold.pose(frame, folded, t)
		var low := _feet(frame)
		_check(absf(low) <= FLOOR_M, "feet on the floor at %d%% (lowest %.3f m)" % [roundi(t * 100.0), low])
	MagnetFold.pose(frame, folded, 1.0)
	for part_name in ["LegL", "LegL_Lower", "LegR", "LegR_Lower", "Beam", "Magnet", "Scrap"]:
		var got := _part(frame, part_name).transform
		var want := _part(folded, part_name).transform
		var off := got.origin.distance_to(want.origin)
		var turn := got.basis.get_rotation_quaternion().angle_to(want.basis.get_rotation_quaternion())
		_check(off <= 0.02 and turn <= 0.02, "%s ends on the folded model (%.3f m, %.3f rad)" % [part_name, off, turn])
	_check((_part(frame, "Scrap") as MeshInstance3D).mesh == (_part(folded, "Scrap") as MeshInstance3D).mesh,
			"the scrap is the folded model's spill at the end")
	MagnetFold.pose(frame, folded, 0.0)
	_check(_part(frame, "Scrap").transform.is_equal_approx(stood), "t = 0 stands it up again")
	var blend := _load(STANDING)
	for part_name in ["LegL", "LegL_Lower", "LegR", "LegR_Lower"]:
		var part := _part(blend, part_name)
		part.transform = part.transform.interpolate_with(_part(folded, part_name).transform, 0.5)
	_check(_feet(blend) < -0.5, "planted: a plain blend sinks the feet (%.2f m)" % _feet(blend))
	for model: Node3D in [frame, folded, blend]:
		model.free()
	print("magnet_fold_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
