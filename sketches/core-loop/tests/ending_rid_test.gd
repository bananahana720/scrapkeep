extends SceneTree

const Stage := preload("res://src/presentation/ending_stage.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")

# Every ending picture, built cold in its own process: no engine errors, and every mesh it draws
# keeps its surfaces.
const EVERYONE: Array[String] = ["runner_gunner", "demolitions_caster", "tally"]


func _initialize() -> void:
	if "--child" in OS.get_cmdline_user_args():
		_child.call_deferred()
	else:
		_parent.call_deferred()


func _parent() -> void:
	var t := T.new("ending_rid_test")
	var jobs := []
	for i in 2:
		jobs.append({"script": "res://tests/ending_rid_test.gd", "args": ["--child"]})
	var results := ChildRuns.run(jobs, 90.0)
	for i in results.size():
		var result: Dictionary = results[i]
		var summary := ChildRuns.summary(result)
		t.check("cold ending %d has no engine errors" % i, summary["errors"].is_empty(), str(summary["errors"]))
		t.check("cold ending %d builds every picture" % i,
			not result["timed_out"] and summary["verdict"] == "ending_rid_child: PASS", str(summary["verdict"]))
		if not summary["errors"].is_empty():
			print(result["log"])
	quit(t.verdict())


func _child() -> void:
	var t := T.new("ending_rid_child")
	for key in Stage.ROWS:
		var stage := Stage.new()
		root.add_child(stage)
		stage.build(key, EVERYONE, "pylon_engineer", null, 1.0)
		await process_frame
		t.check("picture %s has draw meshes" % str(key),
			not stage.find_children("*", "MeshInstance3D", true, false).is_empty())
		var invalid := _invalid_meshes(stage)
		t.check("picture %s keeps mesh RID surfaces" % str(key), invalid.is_empty(), str(invalid))
		stage.free()
	quit(t.verdict())


func _invalid_meshes(parent: Node) -> Array:
	var invalid := []
	for view: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
		if view.mesh != null and RenderingServer.mesh_get_surface_count(view.mesh.get_rid()) != view.mesh.get_surface_count():
			invalid.append("%s mesh=%s resource=%s" % [view.get_path(), view.mesh.get_class(), view.mesh.resource_path])
	return invalid
