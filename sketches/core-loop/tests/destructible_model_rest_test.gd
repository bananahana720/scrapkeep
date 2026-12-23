extends SceneTree

# Every park destructible dressed with a model, through the same builder and owner the game uses: the model on
# screen stands where its body stands, so its bottom lies on the body's bottom and nothing floats.

const Destructibles := preload("res://src/world/destructibles.gd")
const DestructibleVisuals := preload("res://src/presentation/destructible_visuals.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")

# A model's own foot may miss the box's by a modelling hair.
const SLACK_M := 0.06

var t := preload("res://tests/support/t.gd").new("destructible_model_rest_test")


func _initialize() -> void:
	await process_frame
	PieceSurfaces.set_visual_builder(DestructibleVisuals.build)
	var seen := 0
	for file in DirAccess.get_files_at("res://src/world/park"):
		if file.ends_with(".json"):
			seen += _park(file)
	t.check("some park has a dressed row", seen > 0, str(seen))
	PieceSurfaces.reset_for_tests()
	quit(t.verdict())


func _park(file: String) -> int:
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/" + file))
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"cruise": 14.0})
	var seen := 0
	for row: Dictionary in map.get("destructible_rows", []):
		if not row.has("glb"):
			continue
		seen += 1
		var dressed := row.duplicate(true)
		dressed["visual"] = PieceSurfaces.build_visual(row)
		var label := "%s %s" % [file.get_basename(), row.id]
		if not t.check(label + " is dressed", dressed.visual != null and pieces.add_piece(dressed), str(row.glb)):
			continue
		var foot: float = float(row.at[1]) - float(row.size[1]) * 0.5
		var low := _lowest(dressed.visual)
		t.check(label + " stands on its body's foot", absf(low - foot) < SLACK_M, "model %.2f, body %.2f" % [low, foot])
	pieces.free()
	return seen


func _lowest(view: Node3D) -> float:
	var low := INF
	for mesh: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		low = minf(low, (mesh.global_transform * mesh.get_aabb()).position.y)
	if view is MeshInstance3D:
		low = minf(low, ((view as MeshInstance3D).global_transform * (view as MeshInstance3D).get_aabb()).position.y)
	return low
