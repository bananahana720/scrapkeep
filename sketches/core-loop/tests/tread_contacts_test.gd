extends SceneTree

const Cast := preload("res://src/combat/salvage_cast.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("tread_contacts_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var first := Node3D.new()
	var second := Node3D.new()
	root.add_child(first)
	root.add_child(second)
	var a := Cast.Contacts.new(first, Cast.Contacts.patch(), 0.0, 0.94, 0.54)
	var b := Cast.Contacts.new(second, Cast.Contacts.patch(), 0.0, 0.79, 0.39)
	for handle in [a, b]:
		handle.project(Transform3D.IDENTITY, Vector3.UP, Vector3.LEFT, Vector3.RIGHT)
	var batch := a.multimesh
	_t.check("two rigs share eight patches", batch == b.multimesh and batch.visible_instance_count == 8)
	_t.check("local tread offsets survive growth", a.patch_pose(0).origin.is_equal_approx(Vector3(-1, 0, -0.54)))
	first.hide()
	_t.eq("hidden parent releases four patches", batch.visible_instance_count, 4)
	second.position = Vector3(13, 2, -8)
	second.rotation.y = 0.6
	await process_frame
	if DisplayServer.get_name() != "headless":
		for i in 4:
			_t.check("compacted patch %d follows the moving rig" % i,
				batch.get_instance_transform(i).is_equal_approx(second.global_transform * b.patch_pose(i)))
	first.show()
	b.visible = false
	_t.eq("direct hide releases four patches", batch.visible_instance_count, 4)
	b.show()
	root.remove_child(first)
	_t.eq("detach releases four patches", batch.visible_instance_count, 4)
	root.add_child(first)
	_t.eq("reattach restores four patches", batch.visible_instance_count, 8)
	first.free()
	_t.eq("free releases four patches", batch.visible_instance_count, 4)
	_reset()
	_t.eq("reset empties the batch", batch.visible_instance_count, 0)
	_t.check("reset removes the renderer", get_nodes_in_group(Cast.TreadBatch.GROUP).is_empty())
	second.free()
	quit(_t.verdict())


func _reset() -> void:
	Cast.Contacts.reset_for_tests()
